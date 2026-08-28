import Combine
import Foundation

struct RouteState: Equatable {
    var destination: SharedLocation?
    var isResolving: Bool = false
    var pendingNavigate: Bool = false
    // Real routing results
    var route: Route?
    var routing: Bool = false
    var distanceText: String?   // "218 km"
    var durationText: String?   // "4h 50m"
    var etaText: String?        // "13:32"
}

@MainActor
final class RouteViewModel: ObservableObject {

    private let tag = "RouteViewModel"

    @Published private(set) var state = RouteState()
    /// Saved destinations the rider can tap to load + navigate again.
    @Published private(set) var saved: [SavedLocation] = []

    private let repo: SyncRepository
    private let location: LocationService
    private let resolver: LocationResolver
    private let observers = ObserverBag()
    private var resolveTask: Task<Void, Never>?
    private var routeTask: Task<Void, Never>?

    init(
        repo: SyncRepository = .shared,
        location: LocationService = .shared,
        resolver: LocationResolver = .shared
    ) {
        self.repo = repo
        self.location = location
        self.resolver = resolver
        reloadSaved()
        // Reflect saves made locally OR synced in from another device.
        observers.observe(.openDashDataChanged) { [weak self] in
            MainActor.assumeIsolated { self?.reloadSaved() }
        }
    }

    private func reloadSaved() {
        let repo = repo
        Task.detached(priority: .utility) {
            let rows = repo.savedLocations()
            await MainActor.run { self.saved = rows }
        }
    }

    /// Save the current resolved destination so it can be reused. No-op without coords.
    func saveCurrentDestination(name: String, note: String = "") {
        guard let destination = state.destination,
              let lat = destination.lat, let lng = destination.lng
        else { return }
        let finalName = name.isEmpty ? destination.name : name
        repo.async { self.repo.addSaved(name: finalName, lat: lat, lng: lng, note: note) }
    }

    func renameSaved(_ location: SavedLocation, name: String, note: String) {
        repo.async { self.repo.renameSaved(location, name: name, note: note) }
    }

    func deleteSaved(_ location: SavedLocation) {
        repo.async { self.repo.deleteSaved(location) }
    }

    /// Load a saved destination into the route preview (compute route; stay on the page).
    func selectSaved(_ location: SavedLocation) {
        state = RouteState(
            destination: SharedLocation(name: location.name, lat: location.lat, lng: location.lng),
            isResolving: false,
            pendingNavigate: false
        )
        computeRoute(destLat: location.lat, destLng: location.lng)
    }

    func handleSharedText(_ text: String) {
        let parsed = LocationParser.parse(text)
        state = RouteState(
            destination: parsed,
            isResolving: parsed.needsExpansion || (parsed.url != nil && parsed.lat == nil && parsed.lng == nil),
            pendingNavigate: true
        )
        if let lat = parsed.lat, let lng = parsed.lng {
            computeRoute(destLat: lat, destLng: lng)
            return
        }
        guard let url = parsed.url else { return }
        resolveTask?.cancel()
        resolveTask = Task { [weak self] in
            guard let self else { return }
            let resolved = await self.resolver.resolve(url)
            if Task.isCancelled { return }

            let name: String
            if !parsed.name.isEmpty && parsed.name != "Loading\u{2026}" {
                name = parsed.name
            } else if let resolvedName = resolved.1, !resolvedName.isEmpty {
                name = resolvedName
            } else if resolved.0 != nil {
                name = "Dropped pin"
            } else {
                name = "Shared location"
            }

            // Named places (e.g. "Third Wave Coffee, … Hyderabad") have no coords in the
            // URL — geocode the resolved address to get lat/lng.
            var coords = resolved.0
            if coords == nil, let resolvedName = resolved.1, !resolvedName.isEmpty {
                coords = await self.location.geocode(resolvedName)
            }
            if Task.isCancelled { return }

            var updated = parsed
            updated.name = name
            updated.lat = coords?.0
            updated.lng = coords?.1
            updated.needsExpansion = false
            self.state.destination = updated
            self.state.isResolving = false
            if let coords {
                self.computeRoute(destLat: coords.0, destLng: coords.1)
            } else {
                DebugLog.w(self.tag) { "No coords for '\(name)' (url+geocode both empty)" }
            }
        }
    }

    private func computeRoute(destLat: Double, destLng: Double) {
        routeTask?.cancel()
        routeTask = Task { [weak self] in
            guard let self else { return }
            guard let origin = await self.location.currentLocation() else { return }
            if Task.isCancelled { return }
            self.state.routing = true
            let result = await Router.route(
                from: GeoPoint(origin.coordinate.latitude, origin.coordinate.longitude),
                to: GeoPoint(destLat, destLng)
            )
            if Task.isCancelled { return }
            if let result {
                self.state.route = result
                self.state.routing = false
                self.state.distanceText = Self.formatKm(result.totalMeters)
                self.state.durationText = Self.formatDuration(result.totalSeconds)
                self.state.etaText = Self.formatEta(result.totalSeconds)
            } else {
                self.state.routing = false
            }
        }
    }

    func onNavigated() { state.pendingNavigate = false }

    func clear() {
        resolveTask?.cancel()
        routeTask?.cancel()
        state = RouteState()
    }

    func refreshRouteIfPossible() {
        guard let destination = state.destination,
              let lat = destination.lat, let lng = destination.lng
        else { return }
        computeRoute(destLat: lat, destLng: lng)
    }

    /// Requests location access when the rider has not been asked yet, so "Refresh route"
    /// can obtain an origin — the iOS counterpart of Android's location-settings deep link.
    func requestLocationAccess() {
        location.requestAuthorization()
    }

    // MARK: - Helpers

    static func formatKm(_ meters: Double) -> String {
        String(format: "%.0f km", meters / 1000.0)
    }

    static func formatDuration(_ seconds: Double) -> String {
        let total = Int(seconds / 60.0)
        return total >= 60 ? "\(total / 60)h \(total % 60)m" : "\(total)m"
    }

    static func formatEta(_ seconds: Double) -> String {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: Date().addingTimeInterval(seconds))
    }
}
