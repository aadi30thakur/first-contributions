import Foundation

/// "All time" plus the twelve months of the current year — the Expenses screen's period filter.
struct ExpensePeriod: Identifiable, Hashable {
    let label: String
    var startMs: Int64?
    var endMs: Int64?

    var id: String { label }

    var fileLabel: String {
        label.lowercased(with: Locale(identifier: "en_US")).replacingOccurrences(of: " ", with: "-")
    }

    func includes(_ timestamp: Int64) -> Bool {
        (startMs == nil || timestamp >= startMs!) && (endMs == nil || timestamp < endMs!)
    }

    static func all(calendar: Calendar = .current, now: Date = Date()) -> [ExpensePeriod] {
        let year = calendar.component(.year, from: now)
        let monthFormatter = DateFormatter()
        monthFormatter.locale = .current
        monthFormatter.dateFormat = "MMMM"

        var periods: [ExpensePeriod] = [ExpensePeriod(label: "All time")]
        for month in 1...12 {
            var startComponents = DateComponents()
            startComponents.year = year
            startComponents.month = month
            startComponents.day = 1
            guard let start = calendar.date(from: startComponents),
                  let end = calendar.date(byAdding: .month, value: 1, to: start)
            else { continue }
            periods.append(
                ExpensePeriod(
                    label: "\(monthFormatter.string(from: start)) \(year)",
                    startMs: Int64(start.timeIntervalSince1970 * 1000),
                    endMs: Int64(end.timeIntervalSince1970 * 1000)
                )
            )
        }
        return periods
    }
}
