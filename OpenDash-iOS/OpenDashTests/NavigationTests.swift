import XCTest
@testable import OpenDash

/// OSRM response parsing for the default route-preview provider.
final class RouterTests: XCTestCase {

    private let response = """
    {"code":"Ok","routes":[{"geometry":"_p~iF~ps|U_ulLnnqC_mqNvxq`@","distance":12345.6,"duration":789.0,
    "legs":[{"steps":[
     {"name":"MG Road","maneuver":{"type":"depart","modifier":"","location":[-120.2,38.5]}},
     {"name":"Ring Road","maneuver":{"type":"turn","modifier":"left","location":[-120.95,40.7]}},
     {"name":"","maneuver":{"type":"arrive","modifier":"","location":[-126.453,43.252]}}]}]}]}
    """

    func testParsesGeometryDistanceAndDuration() throws {
        let route = try XCTUnwrap(Router.parse(Data(response.utf8)))
        XCTAssertEqual(route.geometry.count, 3)
        XCTAssertEqual(route.totalMeters, 12_345.6)
        XCTAssertEqual(route.totalSeconds, 789.0)
        XCTAssertEqual(route.destination?.lat ?? 0, 43.252, accuracy: 0.001)
    }

    func testBuildsReadableManeuverInstructions() throws {
        let route = try XCTUnwrap(Router.parse(Data(response.utf8)))
        XCTAssertEqual(route.maneuvers.count, 3)
        XCTAssertEqual(route.maneuvers[0].instruction, "Head out on MG Road")
        XCTAssertEqual(route.maneuvers[1].instruction, "Turn left onto Ring Road")
        XCTAssertEqual(route.maneuvers[1].type, .turnLeft)
        XCTAssertEqual(route.maneuvers[2].instruction, "Arrive at destination")
    }

    func testCumulativeDistanceIsMonotonic() throws {
        let route = try XCTUnwrap(Router.parse(Data(response.utf8)))
        XCTAssertEqual(route.cumulative.first, 0)
        for index in 1..<route.cumulative.count {
            XCTAssertGreaterThan(route.cumulative[index], route.cumulative[index - 1])
        }
    }

    func testRejectsFailedAndMalformedResponses() {
        XCTAssertNil(Router.parse(Data(#"{"code":"NoRoute","routes":[]}"#.utf8)))
        XCTAssertNil(Router.parse(Data(#"{"code":"Ok","routes":[]}"#.utf8)))
        XCTAssertNil(Router.parse(Data("not json".utf8)))
        XCTAssertNil(Router.parse(Data()))
    }

    func testOsrmManeuverMapping() {
        XCTAssertEqual(ManeuverType.fromOsrm(type: "depart", modifier: nil), .depart)
        XCTAssertEqual(ManeuverType.fromOsrm(type: "arrive", modifier: nil), .arrive)
        XCTAssertEqual(ManeuverType.fromOsrm(type: "rotary", modifier: nil), .roundabout)
        XCTAssertEqual(ManeuverType.fromOsrm(type: "turn", modifier: "sharp right"), .sharpRight)
        XCTAssertEqual(ManeuverType.fromOsrm(type: "turn", modifier: "uturn"), .uTurn)
        XCTAssertEqual(ManeuverType.fromOsrm(type: "turn", modifier: "nonsense"), .continue)
        XCTAssertEqual(ManeuverType.fromOsrm(type: "unknown-type", modifier: "left"), .continue)
    }

    func testDurationAndDistanceFormatting() {
        XCTAssertEqual(RouteViewModel.formatKm(218_400), "218 km")
        XCTAssertEqual(RouteViewModel.formatDuration(90), "1m")
        XCTAssertEqual(RouteViewModel.formatDuration(3_600), "1h 0m")
        XCTAssertEqual(RouteViewModel.formatDuration(17_400), "4h 50m")
    }
}

/// Mapbox Directions parsing and simulated progress.
final class MapboxNavigationProviderTests: XCTestCase {

    private let provider = MapboxNavigationProvider()

    private let response = """
    {"routes":[{"uuid":"abc","geometry":"_p~iF~ps|U_ulLnnqC_mqNvxq`@","distance":1000.0,"duration":100.0,
    "legs":[{"steps":[
     {"name":"NH44","maneuver":{"type":"depart","modifier":"","location":[-120.2,38.5]}},
     {"name":"Exit 4","maneuver":{"type":"off ramp","modifier":"right","location":[-126.453,43.252]}}]}]}]}
    """

    func testParsesADirectionsRoute() throws {
        let route = try provider.parseDirectionsRoute(Data(response.utf8))
        XCTAssertEqual(route.routeId, "abc")
        XCTAssertEqual(route.totalDistanceMeters, 1_000)
        XCTAssertEqual(route.totalDurationSeconds, 100)
        XCTAssertEqual(route.maneuvers.count, 2)
        XCTAssertEqual(route.maneuvers[0].instruction, "Head out on NH44")
        XCTAssertEqual(route.maneuvers[1].type, .merge)
    }

    func testRejectsEmptyRouteLists() {
        XCTAssertThrowsError(try provider.parseDirectionsRoute(Data(#"{"routes":[]}"#.utf8)))
        XCTAssertThrowsError(try provider.parseDirectionsRoute(Data("nope".utf8)))
    }

    func testProgressInterpolatesAndClamps() throws {
        let route = try provider.parseDirectionsRoute(Data(response.utf8))

        let halfway = provider.progress(from: route, elapsedSeconds: 50)
        XCTAssertEqual(halfway.remainingDistanceMeters, 500, accuracy: 0.001)
        XCTAssertEqual(halfway.remainingDurationSeconds, 50, accuracy: 0.001)

        let past = provider.progress(from: route, elapsedSeconds: 999)
        XCTAssertEqual(past.remainingDistanceMeters, 0, accuracy: 0.001)
        XCTAssertEqual(past.remainingDurationSeconds, 0, accuracy: 0.001)
        XCTAssertFalse(past.offRoute)
    }

    func testDirectionsUrlCarriesMotorcycleConstraints() {
        let url = provider.directionsURL(
            originLat: 12.9, originLng: 77.5, destinationLat: 13.0, destinationLng: 77.6, token: "tok"
        )
        XCTAssertTrue(url.contains("mapbox/driving"))
        XCTAssertTrue(url.contains("77.5,12.9;77.6,13.0"))
        XCTAssertTrue(url.contains("max_height=1.5"))
        XCTAssertTrue(url.contains("max_width=0.9"))
        XCTAssertTrue(url.contains("max_weight=0.4"))
        XCTAssertTrue(url.contains("alley_bias=0.25"))
        XCTAssertTrue(url.contains("access_token=tok"))
    }

    func testManeuverMapping() {
        XCTAssertEqual(MapboxManeuverMapper.toDashType(type: "depart", modifier: nil), .depart)
        XCTAssertEqual(MapboxManeuverMapper.toDashType(type: "rotary", modifier: nil), .roundabout)
        XCTAssertEqual(MapboxManeuverMapper.toDashType(type: "fork", modifier: "left"), .fork)
        XCTAssertEqual(MapboxManeuverMapper.toDashType(type: "turn", modifier: "uturn"), .uTurn)
        XCTAssertEqual(MapboxManeuverMapper.toDashType(type: "turn", modifier: "SLIGHT LEFT"), .slightLeft)
        XCTAssertEqual(MapboxManeuverMapper.toDashType(type: "notice", modifier: nil), .unknown)
    }
}

/// Remote document decoding shared by every sync listener.
final class CloudSyncDecodingTests: XCTestCase {

    func testFuelDecoding() {
        let fill = remoteFuelFillup(sid: "rf", fields: [
            "dateMs": Int64(42), "litres": 9.5, "cost": 700.0,
            "odometerKm": Int64(1_234), "location": "HP", "vehicleId": "bike-2",
        ])
        XCTAssertEqual(fill.sid, "rf")
        XCTAssertEqual(fill.odometerKm, 1_234)
        XCTAssertEqual(fill.vehicleId, "bike-2")
    }

    func testMissingFieldsFallBackToDefaults() {
        XCTAssertEqual(remoteFuelFillup(sid: "x", fields: [:]).vehicleId, VehicleStore.defaultVehicleID)
        XCTAssertEqual(remoteExpense(sid: "x", fields: [:]).category, "Others")
        XCTAssertEqual(remoteMaintenanceItem(sid: "x", fields: [:]).iconKey, "wrench")
        XCTAssertEqual(remoteRide(sid: "x", fields: [:]).distanceMeters, 0)
        XCTAssertNotEqual(remoteSavedLocation(sid: "x", fields: [:]).createdMs, 0)
    }

    func testNumericCoercion() {
        XCTAssertEqual(["a": NSNumber(value: 7)].fieldLong("a"), 7)
        XCTAssertEqual(["a": 7.9].fieldLong("a"), 7)
        XCTAssertEqual(["a": Int(7)].fieldDouble("a"), 7.0)
        XCTAssertNil(["a": "seven"].fieldLong("a"))
    }

    func testVehicleSnapshotDecoding() throws {
        let snapshot = try XCTUnwrap(remoteVehicleSnapshot(from: [
            "activeVehicleId": "v2",
            "vehicles": [
                ["id": "v1", "title": "Himalayan 450"],
                ["id": "v2", "title": ""],
                ["title": "no id — dropped"],
            ],
        ]))
        XCTAssertEqual(snapshot.vehicles.count, 2)
        XCTAssertEqual(snapshot.vehicles[1].title, "Motorcycle", "blank titles fall back")
        XCTAssertEqual(snapshot.vehicles[1].puc, "Not set")
        XCTAssertEqual(snapshot.activeVehicleId, "v2")
    }

    func testVehicleSnapshotRequiresAtLeastOneVehicle() {
        XCTAssertNil(remoteVehicleSnapshot(from: ["vehicles": []]))
        XCTAssertNil(remoteVehicleSnapshot(from: [:]))
    }
}
