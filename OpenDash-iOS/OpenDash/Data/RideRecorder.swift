import Foundation

/// Accumulates GPS fixes for one ride recording session and produces a `Ride` at the end.
/// Points are thinned to ~every `minMoveM` metres so the stored track stays small;
/// distance/speed are computed from the accepted points.
///
/// Not thread-safe — drive it from a single recording task.
final class RideRecorder {

    private static let minMoveM = 8.0        // thin track points to ~every 8 m
    private static let minRideM = 150.0
    private static let accuracyGateM = 20.0
    private static let stillSpeedMps = 0.7

    private var points: [GeoPoint] = []
    private var startMs: Int64 = 0
    private var lastMs: Int64 = 0
    private var distanceM: Double = 0
    private var maxSpeed: Double = 0
    private var last: GeoPoint?
    private var recording = false

    var isRecording: Bool { recording }

    /// Injected so tests can pin the clock; production uses the wall clock.
    var now: () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }

    init() {}

    func start() {
        points.removeAll()
        distanceM = 0
        maxSpeed = 0
        last = nil
        startMs = now()
        lastMs = startMs
        recording = true
    }

    func add(lat: Double, lng: Double, speedMps: Double, accuracyM: Double, timeMs: Int64) {
        guard recording else { return }
        guard accuracyM <= Self.accuracyGateM else { return }
        let point = GeoPoint(lat, lng)
        guard let previous = last else {
            points.append(point)
            last = point
            lastMs = timeMs
            return
        }
        let step = GeoPoint.distMeters(previous, point)
        guard step >= Self.minMoveM else { return }   // thin out jitter / stationary noise
        if speedMps >= Self.stillSpeedMps { distanceM += step }
        // Only count max speed on genuine movement, so parked GPS speed spikes don't inflate it.
        if speedMps > maxSpeed { maxSpeed = speedMps }
        points.append(point)
        last = point
        lastMs = timeMs
    }

    /// Finish the ride. Returns nil for a trivial session (barely moved / too short) so we
    /// don't litter the history with parking-lot blips.
    func stop() -> Ride? {
        recording = false
        let end = now()
        let durationS = max(0, (end - startMs) / 1000)
        guard points.count >= 2, distanceM >= Self.minRideM else { return nil }
        let avg = durationS > 0 ? distanceM / Double(durationS) : 0
        guard let first = points.first, let lastPoint = points.last else { return nil }
        return Ride(
            startMs: startMs,
            endMs: end,
            distanceMeters: distanceM,
            durationSec: durationS,
            avgSpeedMps: avg,
            maxSpeedMps: maxSpeed,
            trackPolyline: PolylineCodec.encode(points),
            startLat: first.lat,
            startLng: first.lng,
            endLat: lastPoint.lat,
            endLng: lastPoint.lng,
            sid: OpenDashDb.newSid()
        )
    }
}
