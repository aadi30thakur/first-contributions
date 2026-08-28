import Foundation

/// Network half of the shared-destination parser.
///
/// Follows only rider-shared map links from `LocationParser`'s allow-list and reads
/// coordinates out of the redirect chain or the page body. It uses no Maps SDK, no map
/// tiles and no Maps web-service API — same as the Android implementation.
final class LocationResolver: NSObject {

    static let shared = LocationResolver()

    private static let maxBodyBytes = 256 * 1024
    private static let userAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 "
        + "(KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    private static let maxHops = 8
    /// Overall budget for the whole redirect chain, matching Android's
    /// `withTimeoutOrNull(12_000L)` around `LocationParser.resolve`.
    private static let overallDeadline: TimeInterval = 12

    private let session: URLSession

    override init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 9
        configuration.timeoutIntervalForResource = 20
        configuration.httpShouldSetCookies = false
        session = URLSession(configuration: configuration)
        super.init()
    }

    /// Network resolve of an accepted map URL → (coords, place-name).
    func resolve(_ url: String) async -> (coords: (Double, Double)?, name: String?) {
        guard LocationParser.isAllowedNetworkURL(url) else {
            LocationParser.safeLog { "resolve(): rejected URL" }
            return (nil, nil)
        }
        let (finalURL, body) = await fetchFollowing(url, deadline: Date().addingTimeInterval(Self.overallDeadline))
        var coords = LocationParser.extractCoords(finalURL)
        let name = LocationParser.extractPlaceName(finalURL)
        if coords == nil { coords = LocationParser.scanBody(body) }
        LocationParser.safeLog {
            "resolve() -> hasCoords=\(coords != nil) hasName=\(!(name ?? "").isEmpty) "
                + "finalHost=\(LocationParser.host(of: finalURL) ?? "unknown")"
        }
        return (coords, name)
    }

    /// Follow redirects manually (incl. http↔https), returning (finalUrl, body).
    private func fetchFollowing(_ start: String, deadline: Date) async -> (String, String) {
        var url = start
        var body = ""
        for hop in 0..<Self.maxHops {
            guard Date() < deadline else {
                LocationParser.safeWarn("fetchFollowing timed out")
                return (url, body)
            }
            guard LocationParser.isAllowedNetworkURL(url), let requestURL = URL(string: url) else {
                return (url, body)
            }
            var request = URLRequest(url: requestURL)
            request.httpMethod = "GET"
            request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
            request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
            request.timeoutInterval = max(1, deadline.timeIntervalSinceNow)
            do {
                let (data, response) = try await session.data(for: request, delegate: self)
                guard let http = response as? HTTPURLResponse else { return (url, body) }
                let location = http.value(forHTTPHeaderField: "Location")
                LocationParser.safeLog {
                    let host = location.map { LocationParser.resolvedRedirectURL(base: url, location: $0) }
                        .flatMap { LocationParser.host(of: $0) } ?? ""
                    return "hop \(hop): \(http.statusCode) locationHost=\(host)"
                }
                if (300..<400).contains(http.statusCode), let location, !location.isEmpty {
                    url = LocationParser.resolvedRedirectURL(base: url, location: location)
                    if !LocationParser.isAllowedNetworkURL(url) { return (url, "") }
                    if LocationParser.extractCoords(url) != nil { return (url, "") }
                } else {
                    body = String(decoding: data.prefix(Self.maxBodyBytes), as: UTF8.self)
                    return (url, body)
                }
            } catch {
                LocationParser.safeWarn("fetchFollowing failed: \(type(of: error))")
                return (url, body)
            }
        }
        return (url, body)
    }
}

extension LocationResolver: URLSessionTaskDelegate {
    /// Block automatic redirect following so each hop can be checked against the allow-list
    /// before OpenDash requests it.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
