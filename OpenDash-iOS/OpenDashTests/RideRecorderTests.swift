import XCTest
@testable import OpenDash

/// Port of `RideRecorderTest.kt`, extended with a happy path.
final class RideRecorderTests: XCTestCase {

    func testRejectsInaccurateFixes() {
        let recorder = RideRecorder()
        recorder.start()
        recorder.add(lat: 12.0, lng: 77.0, speedMps: 10, accuracyM: 35, timeMs: 1_000)
        recorder.add(lat: 12.01, lng: 77.01, speedMps: 10, accuracyM: 35, timeMs: 2_000)

        XCTAssertNil(recorder.stop())
    }

    func testStationaryGpsDriftDoesNotCreateRide() {
        let recorder = RideRecorder()
        recorder.start()
        recorder.add(lat: 12.0, lng: 77.0, speedMps: 0, accuracyM: 5, timeMs: 1_000)
        recorder.add(lat: 12.002, lng: 77.002, speedMps: 0.2, accuracyM: 5, timeMs: 2_000)

        XCTAssertNil(recorder.stop())
    }

    func testARealRideIsRecorded() throws {
        let recorder = RideRecorder()
        var clock: Int64 = 0
        recorder.now = { clock }
        recorder.start()
        clock = 600_000   // ten minutes later
        for step in 0...60 {
            recorder.add(
                lat: 12.0 + Double(step) * 0.0009,
                lng: 77.0,
                speedMps: 12,
                accuracyM: 5,
                timeMs: Int64(step) * 10_000
            )
        }

        let ride = try XCTUnwrap(recorder.stop())
        XCTAssertEqual(ride.durationSec, 600)
        XCTAssertEqual(ride.maxSpeedMps, 12, accuracy: 0.001)
        XCTAssertGreaterThan(ride.distanceKm, 5.5)
        XCTAssertLessThan(ride.distanceKm, 6.5)
        XCTAssertFalse(ride.sid.isEmpty)
        XCTAssertEqual(PolylineCodec.decode(ride.trackPolyline).count, 61)
        XCTAssertEqual(ride.startLat, 12.0, accuracy: 0.0001)
        XCTAssertEqual(ride.avgSpeedKmh, ride.avgSpeedMps * 3.6, accuracy: 0.0001)
    }

    func testPointsClosherThanTheThinningDistanceAreDropped() throws {
        let recorder = RideRecorder()
        var clock: Int64 = 0
        recorder.now = { clock }
        recorder.start()
        clock = 300_000
        recorder.add(lat: 12.0, lng: 77.0, speedMps: 10, accuracyM: 5, timeMs: 0)
        // ~1 m apart: below the 8 m thinning threshold, so these never enter the track.
        for step in 1...20 {
            recorder.add(lat: 12.0 + Double(step) * 0.000009, lng: 77.0, speedMps: 10, accuracyM: 5, timeMs: 1_000)
        }
        XCTAssertNil(recorder.stop())
    }
}

/// The encoded-polyline codec, verified against Google's canonical example.
final class PolylineCodecTests: XCTestCase {

    private let canonical = "_p~iF~ps|U_ulLnnqC_mqNvxq`@"

    func testDecodesTheCanonicalExample() {
        let points = PolylineCodec.decode(canonical)
        XCTAssertEqual(points.count, 3)
        XCTAssertEqual(points[0].lat, 38.5, accuracy: 0.00001)
        XCTAssertEqual(points[0].lng, -120.2, accuracy: 0.00001)
        XCTAssertEqual(points[1].lat, 40.7, accuracy: 0.00001)
        XCTAssertEqual(points[1].lng, -120.95, accuracy: 0.00001)
        XCTAssertEqual(points[2].lat, 43.252, accuracy: 0.00001)
        XCTAssertEqual(points[2].lng, -126.453, accuracy: 0.00001)
    }

    func testEncodeIsTheInverseOfDecode() {
        XCTAssertEqual(PolylineCodec.encode(PolylineCodec.decode(canonical)), canonical)
    }

    func testRoundTripsRealTracksWithinPrecision() {
        let track = [
            GeoPoint(12.97160, 77.59460),
            GeoPoint(12.97260, 77.59560),
            GeoPoint(-33.86880, 151.20930),
            GeoPoint(0.00001, -0.00001),
        ]
        let round = PolylineCodec.decode(PolylineCodec.encode(track))
        XCTAssertEqual(round.count, track.count)
        for (original, decoded) in zip(track, round) {
            XCTAssertEqual(original.lat, decoded.lat, accuracy: 0.00001)
            XCTAssertEqual(original.lng, decoded.lng, accuracy: 0.00001)
        }
    }

    func testEmptyInputDecodesToNothing() {
        XCTAssertTrue(PolylineCodec.decode("").isEmpty)
        XCTAssertEqual(PolylineCodec.encode([]), "")
    }
}

/// Great-circle helpers used for distances, thinning and bearings.
final class GeoPointTests: XCTestCase {

    func testDistanceBetweenKnownCities() {
        let bangalore = GeoPoint(12.9716, 77.5946)
        let mysore = GeoPoint(12.2958, 76.6394)
        let km = GeoPoint.distMeters(bangalore, mysore) / 1000
        XCTAssertGreaterThan(km, 125)
        XCTAssertLessThan(km, 132)
    }

    func testZeroDistanceForTheSamePoint() {
        let point = GeoPoint(12.9716, 77.5946)
        XCTAssertEqual(GeoPoint.distMeters(point, point), 0, accuracy: 0.0001)
    }

    func testCardinalBearings() {
        XCTAssertEqual(GeoPoint.bearing(GeoPoint(0, 0), GeoPoint(1, 0)), 0, accuracy: 0.001)
        XCTAssertEqual(GeoPoint.bearing(GeoPoint(0, 0), GeoPoint(0, 1)), 90, accuracy: 0.001)
        XCTAssertEqual(GeoPoint.bearing(GeoPoint(1, 0), GeoPoint(0, 0)), 180, accuracy: 0.001)
        XCTAssertEqual(GeoPoint.bearing(GeoPoint(0, 1), GeoPoint(0, 0)), 270, accuracy: 0.001)
    }
}
