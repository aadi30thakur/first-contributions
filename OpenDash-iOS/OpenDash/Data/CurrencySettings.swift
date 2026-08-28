import Foundation

enum OpenDashCurrency: String, CaseIterable, Identifiable, Hashable {
    case inr, usd, eur, gbp, aud, cad, sgd, aed

    var id: String { code }

    var code: String {
        switch self {
        case .inr: return "INR"
        case .usd: return "USD"
        case .eur: return "EUR"
        case .gbp: return "GBP"
        case .aud: return "AUD"
        case .cad: return "CAD"
        case .sgd: return "SGD"
        case .aed: return "AED"
        }
    }

    var symbol: String {
        switch self {
        case .inr: return "\u{20b9}"
        case .usd: return "$"
        case .eur: return "\u{20ac}"
        case .gbp: return "\u{00a3}"
        case .aud: return "A$"
        case .cad: return "C$"
        case .sgd: return "S$"
        case .aed: return "AED"
        }
    }

    var displayName: String {
        switch self {
        case .inr: return "Indian rupee"
        case .usd: return "US dollar"
        case .eur: return "Euro"
        case .gbp: return "British pound"
        case .aud: return "Australian dollar"
        case .cad: return "Canadian dollar"
        case .sgd: return "Singapore dollar"
        case .aed: return "UAE dirham"
        }
    }

    static func from(code: String) -> OpenDashCurrency? {
        allCases.first { $0.code == code }
    }
}

final class CurrencySettings: @unchecked Sendable {
    static let shared = CurrencySettings()

    private static let key = "appearance.currency_code"

    private let defaults: UserDefaults
    private let lock = NSLock()
    private var _currency: OpenDashCurrency = .inr

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var currency: OpenDashCurrency {
        lock.lock(); defer { lock.unlock() }
        return _currency
    }

    func initialize() {
        let saved = defaults.string(forKey: Self.key) ?? OpenDashCurrency.inr.code
        lock.lock()
        _currency = OpenDashCurrency.from(code: saved) ?? .inr
        lock.unlock()
    }

    func select(_ currency: OpenDashCurrency) {
        lock.lock()
        _currency = currency
        lock.unlock()
        defaults.set(currency.code, forKey: Self.key)
        NotificationCenter.default.post(name: .openDashCurrencyChanged, object: nil)
    }
}

/// Mirrors the Kotlin `formatCurrencyAmount` helper: grouped digits, fixed decimals,
/// and a space after multi-character symbols ("AED 1,200" vs "₹1,200").
func formatCurrencyAmount(_ amount: Double, _ currency: OpenDashCurrency, decimals: Int = 0) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .decimal
    formatter.groupingSeparator = ","
    formatter.decimalSeparator = "."
    formatter.usesGroupingSeparator = true
    formatter.minimumFractionDigits = decimals
    formatter.maximumFractionDigits = decimals
    let formatted = formatter.string(from: NSNumber(value: amount)) ?? String(format: "%.\(decimals)f", amount)
    return currency.symbol.count > 1 ? "\(currency.symbol) \(formatted)" : "\(currency.symbol)\(formatted)"
}
