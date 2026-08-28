import Combine
import CoreLocation
import Foundation

/// Wraps `CLLocationManager` to give the route preview what Android reads from
/// `LocationManager.getLastKnownLocation(...)`: an origin fix, plus whether location is
/// usable at all so the "Location is off" card can offer a way to fix it.
///
/// Deliberately not actor-isolated: SwiftUI views read `isLocationUsable` during `body`, and
/// `CLLocationManager` delivers callbacks on the thread that created it. Published state is
/// therefore updated on the main queue explicitly.
final class LocationService: NSObject, ObservableObject {

    static let shared = LocationService()

    @Published private(set) var authorizationStatus: CLAuthorizationStatus
    @Published private(set) var lastKnownLocation: CLLocation?

    private let manager = CLLocationManager()
    private let lock = NSLock()
    private var pendingRequests: [CheckedContinuation<CLLocation?, Never>] = []

    override init() {
        authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        lastKnownLocation = manager.location
    }

    /// True when the rider has granted access and a fix is therefore obtainable.
    var isAuthorized: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    /// The iOS counterpart of Android's `isDeviceLocationEnabled` check.
    var isLocationUsable: Bool { isAuthorized }

    var needsPermissionPrompt: Bool { authorizationStatus == .notDetermined }

    func requestAuthorization() {
        manager.requestWhenInUseAuthorization()
    }

    /// Last known fix if we have one, otherwise a single fresh fix. Returns nil when
    /// location is unavailable or denied.
    func currentLocation() async -> CLLocation? {
        guard isAuthorized else { return nil }
        if let cached = manager.location {
            publish { self.lastKnownLocation = cached }
            return cached
        }
        return await withCheckedContinuation { continuation in
            lock.lock()
            pendingRequests.append(continuation)
            lock.unlock()
            manager.requestLocation()
        }
    }

    /// Geocode an address/place name to coordinates. Named places (e.g. a shared
    /// "Third Wave Coffee, … Hyderabad") carry no coordinates in the URL, so the resolved
    /// address is geocoded to get lat/lng — matching the Android `Geocoder` fallback.
    func geocode(_ query: String) async -> (Double, Double)? {
        do {
            let placemarks = try await CLGeocoder().geocodeAddressString(query)
            guard let coordinate = placemarks.first?.location?.coordinate else {
                DebugLog.w("LocationService") { "Geocoder: no result" }
                return nil
            }
            return (coordinate.latitude, coordinate.longitude)
        } catch {
            DebugLog.w("LocationService") { "Geocoder failed: \(error.localizedDescription)" }
            return nil
        }
    }

    // MARK: - Internals

    private func publish(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    private func resolvePending(with location: CLLocation?) {
        lock.lock()
        let waiting = pendingRequests
        pendingRequests.removeAll()
        lock.unlock()
        waiting.forEach { $0.resume(returning: location) }
    }
}

extension LocationService: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let latest = locations.last
        publish {
            if let latest { self.lastKnownLocation = latest }
        }
        resolvePending(with: latest)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        DebugLog.w("LocationService") { "location failed: \(error.localizedDescription)" }
        resolvePending(with: nil)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        publish { self.authorizationStatus = status }
        if status == .denied || status == .restricted { resolvePending(with: nil) }
    }
}
