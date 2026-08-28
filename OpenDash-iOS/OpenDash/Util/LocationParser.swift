import Foundation

/// Pure (network-free) half of the shared-destination parser. `LocationResolver` adds the
/// redirect-following half. Split this way so the parsing rules — including the allow-list
/// that decides which shared links OpenDash will follow at all — stay unit-testable.
enum LocationParser {
    static let tag = "LocationParser"

    static let urlRegex = RegexHelper(#"https?://[^\s)]+"#)
    static let coord3d4d = RegexHelper(#"!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)"#)
    static let coordAt = RegexHelper(#"@(-?\d+\.\d+),(-?\d+\.\d+)"#)
    static let coordQ = RegexHelper(#"[?&](?:q|query|destination|daddr)=(-?\d+\.\d+),\s*(-?\d+\.\d+)"#)
    static let coordLl = RegexHelper(#"[?&]ll=(-?\d+\.\d+),(-?\d+\.\d+)"#)
    static let coordGeo = RegexHelper(#"geo:(-?\d+\.\d+),(-?\d+\.\d+)"#)
    static let coordSearch = RegexHelper(#"/search/(-?\d+\.\d+),\+?(-?\d+\.\d+)"#)
    static let placePath = RegexHelper(#"/place/([^/@?]+)"#)
    static let placeQ = RegexHelper(#"[?&]q=([^&0-9\-@][^&]*)"#)

    /// Body-scan patterns used for non-Google map pages that expose coordinates.
    static let bodyPatterns: [RegexHelper] = [
        coord3d4d,
        RegexHelper(#"\[null,null,(-?\d+\.\d{3,}),(-?\d+\.\d{3,})\]"#),
        RegexHelper(#"center=(-?\d+\.\d+)(?:%2C|,)(-?\d+\.\d+)"#),
        RegexHelper(#""latitude":\s*(-?\d+\.\d+)[^}]{0,60}?"longitude":\s*(-?\d+\.\d+)"#),
        coordAt,
    ]

    /// Synchronous parse of the raw shared text/URI (no network).
    static func parse(_ text: String) -> SharedLocation {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        safeLog { "parse(): input received" }
        // Strip trailing sentence punctuation that often clings to a shared link
        // ("...goo.gl/abc." / "(...)") so the redirect/resolve doesn't 404.
        let candidateURL: String? = {
            if var found = urlRegex.firstMatch(in: trimmed) {
                let junk: Set<Character> = [".", ",", ";", "!", "?", ")", "]", "\"", "'"]
                while let last = found.last, junk.contains(last) { found.removeLast() }
                return found
            }
            return trimmed.hasPrefix("geo:") ? trimmed : nil
        }()
        let url = candidateURL.flatMap { isAllowedShareURI($0) ? $0 : nil }
        let rejectedURL = candidateURL != nil && url == nil

        let textBefore = url.flatMap { found -> String? in
            guard let range = trimmed.range(of: found) else { return nil }
            return String(trimmed[trimmed.startIndex..<range.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let textName = textBefore?
            .split(separator: "\n", omittingEmptySubsequences: false)
            .last(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
            .map { line -> String in
                var value = String(line)
                if value.hasSuffix(":") { value.removeLast() }
                if value.hasPrefix("Check out") { value.removeFirst("Check out".count) }
                return value.trimmingCharacters(in: .whitespacesAndNewlines)
            }

        let coords: (Double, Double)?
        if let url {
            coords = extractCoords(url)
        } else if rejectedURL {
            coords = nil
        } else {
            coords = extractCoords(trimmed)
        }

        let name: String
        if let textName, !textName.isEmpty, textName != "Check out" {
            name = textName
        } else if let url {
            name = extractPlaceName(url) ?? "Shared location"
        } else if coords != nil {
            name = "Dropped pin"
        } else {
            name = "Loading\u{2026}"
        }

        safeLog { "parse() -> name='\(name)' hasCoords=\(coords != nil) acceptedUrl=\(url != nil)" }
        return SharedLocation(
            name: name,
            lat: coords?.0,
            lng: coords?.1,
            url: url,
            needsExpansion: url != nil && coords == nil
        )
    }

    static func extractCoords(_ value: String) -> (Double, Double)? {
        for regex in [coord3d4d, coordGeo, coordSearch, coordAt, coordQ, coordLl] {
            guard let groups = regex.firstMatchGroups(in: value), groups.count >= 3 else { continue }
            guard let lat = Double(groups[1]), let lng = Double(groups[2]) else { continue }
            if valid(lat, lng) { return (lat, lng) }
        }
        return nil
    }

    static func extractPlaceName(_ value: String) -> String? {
        if let groups = placePath.firstMatchGroups(in: value), groups.count >= 2 {
            let decoded = groups[1].replacingOccurrences(of: "+", with: " ").removingPercentEncoding
                ?? groups[1].replacingOccurrences(of: "+", with: " ")
            let cleaned = decoded.replacingOccurrences(of: "_", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty ? nil : cleaned
        }
        if let groups = placeQ.firstMatchGroups(in: value), groups.count >= 2 {
            let decoded = groups[1].replacingOccurrences(of: "+", with: " ").removingPercentEncoding
                ?? groups[1].replacingOccurrences(of: "+", with: " ")
            let cleaned = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty ? nil : cleaned
        }
        return nil
    }

    // MARK: - Internals

    static func valid(_ lat: Double, _ lng: Double) -> Bool {
        (-90.0...90.0).contains(lat) && (-180.0...180.0).contains(lng) && !(lat == 0 && lng == 0)
    }

    static func scanBody(_ body: String) -> (Double, Double)? {
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        for pattern in bodyPatterns {
            guard let groups = pattern.firstMatchGroups(in: body), groups.count >= 3 else { continue }
            guard let lat = Double(groups[1]), let lng = Double(groups[2]) else { continue }
            if valid(lat, lng) {
                safeLog { "scanBody matched \(pattern.pattern.prefix(24))" }
                return (lat, lng)
            }
        }
        return nil
    }

    static func isAllowedShareURI(_ value: String) -> Bool {
        value.hasPrefix("geo:") || isAllowedNetworkURL(value)
    }

    /// Allow-list of hosts OpenDash will follow. Everything else is dropped, so a shared
    /// link can never make the app fetch an arbitrary URL.
    static func isAllowedNetworkURL(_ value: String) -> Bool {
        guard let uri = URL(string: value) else { return false }
        guard uri.scheme?.lowercased() == "https" else { return false }
        guard let host = uri.host?.lowercased() else { return false }
        let path = uri.path
        if host.hasSuffix("openstreetmap.org") || host.hasSuffix("osm.org") { return true }
        if host == "maps.app.goo.gl" || host == "maps.google.com" { return true }
        if host == "goo.gl" { return path.hasPrefix("/maps") }
        if host == "www.google.com" || host == "google.com" { return path.hasPrefix("/maps") }
        return false
    }

    static func resolvedRedirectURL(base: String, location: String) -> String {
        if location.lowercased().hasPrefix("http") { return location }
        guard let baseURL = URL(string: base), let resolved = URL(string: location, relativeTo: baseURL) else {
            return location
        }
        return resolved.absoluteString
    }

    static func host(of value: String) -> String? {
        URL(string: value)?.host?.lowercased()
    }

    static func safeLog(_ message: () -> String) {
        DebugLog.d(tag, message)
    }

    static func safeWarn(_ message: String) {
        DebugLog.w(tag) { message }
    }
}
