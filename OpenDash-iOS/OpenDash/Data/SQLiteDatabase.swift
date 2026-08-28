import Foundation

#if canImport(SQLite3)
import SQLite3
#else
// Linux type-check harness supplies the same module through a system module map.
import CSQLite
#endif

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

enum SQLValue {
    case int(Int64)
    case double(Double)
    case text(String)
    case null

    static func from(_ value: Int) -> SQLValue { .int(Int64(value)) }
    static func from(_ value: Bool) -> SQLValue { .int(value ? 1 : 0) }
}

struct SQLiteError: Error, CustomStringConvertible {
    let message: String
    var description: String { message }
}

/// One row of a query result, addressed by column index (mirrors Android's `Cursor`).
struct SQLRow {
    private let values: [SQLValue]

    init(values: [SQLValue]) { self.values = values }

    func isNull(_ index: Int) -> Bool {
        guard index < values.count else { return true }
        if case .null = values[index] { return true }
        return false
    }

    func int64(_ index: Int) -> Int64 {
        guard index < values.count else { return 0 }
        switch values[index] {
        case .int(let v): return v
        case .double(let v): return Int64(v)
        case .text(let v): return Int64(v) ?? 0
        case .null: return 0
        }
    }

    func int(_ index: Int) -> Int { Int(int64(index)) }

    func double(_ index: Int) -> Double {
        guard index < values.count else { return 0 }
        switch values[index] {
        case .int(let v): return Double(v)
        case .double(let v): return v
        case .text(let v): return Double(v) ?? 0
        case .null: return 0
        }
    }

    func string(_ index: Int) -> String {
        guard index < values.count else { return "" }
        switch values[index] {
        case .int(let v): return String(v)
        case .double(let v): return String(v)
        case .text(let v): return v
        case .null: return ""
        }
    }
}

/// Minimal synchronous wrapper over the system SQLite C API.
///
/// Replaces Android's `SQLiteOpenHelper`: same `PRAGMA user_version` upgrade model,
/// same "insert or update by sid" call shapes, all calls serialized on one queue so
/// background writes and reads never race.
final class SQLiteDatabase {
    private var handle: OpaquePointer?
    private let queue = DispatchQueue(label: "com.opendash.sqlite")

    init(path: String) throws {
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(path, &db, flags, nil) == SQLITE_OK, let opened = db else {
            let message = db.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            if db != nil { sqlite3_close_v2(db) }
            throw SQLiteError(message: "Could not open database at \(path): \(message)")
        }
        handle = opened
        sqlite3_busy_timeout(opened, 5_000)
    }

    deinit {
        if let handle { sqlite3_close_v2(handle) }
    }

    // MARK: - Statements

    @discardableResult
    func exec(_ sql: String) -> Bool {
        queue.sync { execLocked(sql) }
    }

    @discardableResult
    private func execLocked(_ sql: String) -> Bool {
        guard let handle else { return false }
        var error: UnsafeMutablePointer<CChar>?
        let status = sqlite3_exec(handle, sql, nil, nil, &error)
        if status != SQLITE_OK {
            let message = error.map { String(cString: $0) } ?? "unknown error"
            DebugLog.w("SQLiteDatabase") { "exec failed: \(message)" }
            sqlite3_free(error)
            return false
        }
        return true
    }

    /// Executes `sql` with bound arguments and returns the number of affected rows.
    @discardableResult
    func run(_ sql: String, _ args: [SQLValue] = []) -> Int {
        queue.sync { runLocked(sql, args) }
    }

    @discardableResult
    private func runLocked(_ sql: String, _ args: [SQLValue] = []) -> Int {
        guard let handle else { return 0 }
        guard let statement = prepare(sql, args) else { return 0 }
        defer { sqlite3_finalize(statement) }
        let status = sqlite3_step(statement)
        guard status == SQLITE_DONE || status == SQLITE_ROW else {
            DebugLog.w("SQLiteDatabase") { "run failed: \(String(cString: sqlite3_errmsg(handle)))" }
            return 0
        }
        return Int(sqlite3_changes(handle))
    }

    func query(_ sql: String, _ args: [SQLValue] = []) -> [SQLRow] {
        queue.sync { queryLocked(sql, args) }
    }

    private func queryLocked(_ sql: String, _ args: [SQLValue] = []) -> [SQLRow] {
        guard let statement = prepare(sql, args) else { return [] }
        defer { sqlite3_finalize(statement) }
        var rows: [SQLRow] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let columns = Int(sqlite3_column_count(statement))
            var values: [SQLValue] = []
            values.reserveCapacity(columns)
            for index in 0..<columns {
                let column = Int32(index)
                switch sqlite3_column_type(statement, column) {
                case SQLITE_INTEGER:
                    values.append(.int(sqlite3_column_int64(statement, column)))
                case SQLITE_FLOAT:
                    values.append(.double(sqlite3_column_double(statement, column)))
                case SQLITE_TEXT:
                    if let raw = sqlite3_column_text(statement, column) {
                        values.append(.text(String(cString: raw)))
                    } else {
                        values.append(.null)
                    }
                default:
                    values.append(.null)
                }
            }
            rows.append(SQLRow(values: values))
        }
        return rows
    }

    private func prepare(_ sql: String, _ args: [SQLValue]) -> OpaquePointer? {
        guard let handle else { return nil }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            DebugLog.w("SQLiteDatabase") { "prepare failed: \(String(cString: sqlite3_errmsg(handle)))" }
            if statement != nil { sqlite3_finalize(statement) }
            return nil
        }
        for (offset, value) in args.enumerated() {
            let index = Int32(offset + 1)
            switch value {
            case .int(let v): sqlite3_bind_int64(statement, index, v)
            case .double(let v): sqlite3_bind_double(statement, index, v)
            case .text(let v): sqlite3_bind_text(statement, index, v, -1, sqliteTransient)
            case .null: sqlite3_bind_null(statement, index)
            }
        }
        return statement
    }

    // MARK: - Schema version

    var userVersion: Int {
        get { query("PRAGMA user_version").first?.int(0) ?? 0 }
        set { exec("PRAGMA user_version = \(newValue)") }
    }
}
