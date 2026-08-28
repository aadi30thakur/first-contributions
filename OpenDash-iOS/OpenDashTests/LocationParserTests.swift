import XCTest
@testable import OpenDash

/// Port of `LocationParserTest.kt`, plus coverage for the allow-list and name extraction.
final class LocationParserTests: XCTestCase {

    func testParseAcceptsGoogleMapsHostWithCoordinates() {
        let location = LocationParser.parse("Meet here https://maps.google.com/?q=12.9716,77.5946")

        XCTAssertEqual(location.url, "https://maps.google.com/?q=12.9716,77.5946")
        XCTAssertEqual(try XCTUnwrap(location.lat), 12.9716, accuracy: 0.000001)
        XCTAssertEqual(try XCTUnwrap(location.lng), 77.5946, accuracy: 0.000001)
        XCTAssertFalse(location.needsExpansion)
    }

    func testParseAcceptsGeoUriWithoutNetworkUrl() {
        let location = LocationParser.parse("geo:12.9716,77.5946")

        XCTAssertEqual(try XCTUnwrap(location.lat), 12.9716, accuracy: 0.000001)
        XCTAssertEqual(try XCTUnwrap(location.lng), 77.5946, accuracy: 0.000001)
        XCTAssertEqual(location.url, "geo:12.9716,77.5946")
        XCTAssertFalse(location.needsExpansion)
    }

    func testParseRejectsHttpMapUrlEvenWithCoordinates() {
        let location = LocationParser.parse("http://maps.google.com/?q=12.9716,77.5946")

        XCTAssertNil(location.url)
        XCTAssertNil(location.lat)
        XCTAssertNil(location.lng)
        XCTAssertFalse(location.needsExpansion)
    }

    func testParseRejectsUnknownHttpsHost() {
        let location = LocationParser.parse("https://example.com/?q=12.9716,77.5946")

        XCTAssertNil(location.url)
        XCTAssertNil(location.lat)
        XCTAssertNil(location.lng)
        XCTAssertFalse(location.needsExpansion)
    }

    func testParseAcceptsGoogleShortMapHostForExpansion() {
        let location = LocationParser.parse("https://maps.app.goo.gl/abc123")

        XCTAssertEqual(location.url, "https://maps.app.goo.gl/abc123")
        XCTAssertNil(location.lat)
        XCTAssertNil(location.lng)
        XCTAssertEqual(location.name, "Shared location")
        XCTAssertTrue(location.needsExpansion)
    }

    // MARK: - Additional coverage

    func testTrailingSentencePunctuationIsStripped() {
        let location = LocationParser.parse("Look at this https://maps.app.goo.gl/abc123.")
        XCTAssertEqual(location.url, "https://maps.app.goo.gl/abc123")
    }

    func testLeadingTextBecomesTheName() {
        let location = LocationParser.parse("Third Wave Coffee\nhttps://maps.app.goo.gl/xyz")
        XCTAssertEqual(location.name, "Third Wave Coffee")
    }

    func testPlaceNameIsReadFromThePlacePath() {
        let location = LocationParser.parse("https://www.google.com/maps/place/Third+Wave+Coffee/@12.9,77.5,17z")
        XCTAssertEqual(location.name, "Third Wave Coffee")
    }

    func testExactCoordinatesWinOverTheCameraPosition() {
        let coords = LocationParser.extractCoords(
            "https://www.google.com/maps/place/X/@1.0,2.0,17z/data=!3d12.34!4d56.78"
        )
        XCTAssertEqual(try XCTUnwrap(coords).0, 12.34, accuracy: 0.000001)
        XCTAssertEqual(try XCTUnwrap(coords).1, 56.78, accuracy: 0.000001)
    }

    func testNullIslandIsRejected() {
        XCTAssertNil(LocationParser.extractCoords("geo:0.0,0.0"))
    }

    func testHostAllowList() {
        XCTAssertTrue(LocationParser.isAllowedNetworkURL("https://www.openstreetmap.org/#map=12/1/2"))
        XCTAssertTrue(LocationParser.isAllowedNetworkURL("https://osm.org/go/abc"))
        XCTAssertTrue(LocationParser.isAllowedNetworkURL("https://goo.gl/maps/abc"))
        XCTAssertTrue(LocationParser.isAllowedNetworkURL("https://maps.app.goo.gl/abc"))
        XCTAssertFalse(LocationParser.isAllowedNetworkURL("https://goo.gl/other"))
        XCTAssertFalse(LocationParser.isAllowedNetworkURL("https://evil.example/maps"))
        XCTAssertFalse(LocationParser.isAllowedNetworkURL("http://maps.google.com/maps"))
    }

    func testBodyScanFindsCoordinatesInAPage() {
        let body = #"{"latitude": 12.9716, "longitude": 77.5946}"#
        let coords = LocationParser.scanBody(body)
        XCTAssertEqual(try XCTUnwrap(coords).0, 12.9716, accuracy: 0.000001)
        XCTAssertEqual(try XCTUnwrap(coords).1, 77.5946, accuracy: 0.000001)
    }

    func testRelativeRedirectsResolveAgainstTheBase() {
        XCTAssertEqual(
            LocationParser.resolvedRedirectURL(base: "https://maps.google.com/a/b", location: "/maps/place/X"),
            "https://maps.google.com/maps/place/X"
        )
        XCTAssertEqual(
            LocationParser.resolvedRedirectURL(base: "https://maps.google.com/", location: "https://osm.org/x"),
            "https://osm.org/x"
        )
    }
}
