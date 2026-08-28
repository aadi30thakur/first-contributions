import Foundation

/// Thin `NSRegularExpression` wrapper giving Kotlin-`Regex`-shaped results, so the ported
/// parsers read the same as the originals.
struct RegexHelper {
    let pattern: String
    private let regex: NSRegularExpression?

    init(_ pattern: String, options: NSRegularExpression.Options = []) {
        self.pattern = pattern
        self.regex = try? NSRegularExpression(pattern: pattern, options: options)
    }

    /// Group values of the first match: index 0 is the whole match, 1... are capture groups.
    /// A group that did not participate is returned as an empty string, matching Kotlin.
    func firstMatchGroups(in text: String) -> [String]? {
        guard let regex else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        return (0..<match.numberOfRanges).map { index in
            let range = match.range(at: index)
            return range.location == NSNotFound ? "" : ns.substring(with: range)
        }
    }

    func firstMatch(in text: String) -> String? {
        firstMatchGroups(in: text)?.first
    }

    func matches(_ text: String) -> Bool {
        guard let regex else { return false }
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let match = regex.firstMatch(in: text, range: range) else { return false }
        // Kotlin's `String.matches(Regex)` requires the whole string to match.
        return match.range == range
    }

    func containsMatch(in text: String) -> Bool {
        firstMatchGroups(in: text) != nil
    }

    func replacingMatches(in text: String, with template: String) -> String {
        guard let regex else { return text }
        let ns = text as NSString
        return regex.stringByReplacingMatches(
            in: text,
            range: NSRange(location: 0, length: ns.length),
            withTemplate: template
        )
    }
}
