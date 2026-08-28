import XCTest
@testable import OpenDash

/// Vehicle profiles and the active-vehicle selection.
final class VehicleStoreTests: XCTestCase {

    private func makeStore() -> (VehicleStore, UserDefaults) {
        let defaults = UserDefaults(suiteName: "opendash.tests.vehicles.\(UUID().uuidString)")!
        let store = VehicleStore(defaults: defaults)
        store.initialize()
        return (store, defaults)
    }

    func testSeedsTheDefaultVehicle() {
        let (store, _) = makeStore()
        XCTAssertEqual(store.vehicles.count, 1)
        XCTAssertEqual(store.vehicles[0].title, "Himalayan 450")
        XCTAssertEqual(store.activeVehicleId, VehicleStore.defaultVehicleID)
    }

    func testAddingAVehicleGeneratesAnIdAndSelectsIt() {
        let (store, _) = makeStore()
        store.add(
            VehicleProfile(id: "", title: "Scram 440", nickname: "city",
                           puc: "Not set", insurance: "Not set", service: "Not set")
        )
        XCTAssertEqual(store.vehicles.count, 2)
        XCTAssertFalse(store.vehicles[1].id.isEmpty)
        XCTAssertEqual(store.activeVehicleId, store.vehicles[1].id)
    }

    func testUpdatingAVehicle() throws {
        let (store, _) = makeStore()
        store.add(VehicleProfile(id: "v2", title: "Scram 440", nickname: "",
                                 puc: "Not set", insurance: "Not set", service: "Not set"))
        store.update(VehicleProfile(id: "v2", title: "Scram 411", nickname: "city",
                                    puc: "01-Jan-2030", insurance: "Not set", service: "Not set"))
        let updated = try XCTUnwrap(store.vehicle(withId: "v2"))
        XCTAssertEqual(updated.title, "Scram 411")
        XCTAssertEqual(updated.puc, "01-Jan-2030")
    }

    func testSelectingAnUnknownVehicleIsIgnored() {
        let (store, _) = makeStore()
        store.select(vehicleId: "nope")
        XCTAssertEqual(store.activeVehicleId, VehicleStore.defaultVehicleID)
    }

    func testStatePersistsAcrossInstances() {
        let (store, defaults) = makeStore()
        store.add(VehicleProfile(id: "v2", title: "Scram 440", nickname: "",
                                 puc: "Not set", insurance: "Not set", service: "Not set"))
        store.select(vehicleId: VehicleStore.defaultVehicleID)

        let reloaded = VehicleStore(defaults: defaults)
        reloaded.initialize()
        XCTAssertEqual(reloaded.vehicles.count, 2)
        XCTAssertEqual(reloaded.activeVehicleId, VehicleStore.defaultVehicleID)
    }

    func testAnEmptyRemoteSnapshotRestoresTheDefault() {
        let (store, _) = makeStore()
        store.applySnapshot(VehicleStoreSnapshot(vehicles: [], activeVehicleId: "nope"))
        XCTAssertEqual(store.vehicles.count, 1)
        XCTAssertEqual(store.activeVehicleId, VehicleStore.defaultVehicleID)
    }

    func testASnapshotWithAnInvalidActiveIdFallsBackToTheFirstVehicle() {
        let (store, _) = makeStore()
        let vehicles = [
            VehicleProfile(id: "a", title: "A", nickname: "", puc: "", insurance: "", service: ""),
            VehicleProfile(id: "b", title: "B", nickname: "", puc: "", insurance: "", service: ""),
        ]
        store.applySnapshot(VehicleStoreSnapshot(vehicles: vehicles, activeVehicleId: "missing"))
        XCTAssertEqual(store.activeVehicleId, "a")
    }

    func testUserDrivenChangesTriggerTheCloudPush() {
        let (store, _) = makeStore()
        var pushes = 0
        store.onUserChange = { pushes += 1 }
        store.add(VehicleProfile(id: "v2", title: "X", nickname: "", puc: "", insurance: "", service: ""))
        store.select(vehicleId: VehicleStore.defaultVehicleID)
        XCTAssertEqual(pushes, 2)

        // A snapshot applied *from* the cloud must not push back.
        store.applySnapshot(store.snapshot())
        XCTAssertEqual(pushes, 2)
    }
}

/// Appearance persistence and the derived Material colour roles.
final class ThemeTests: XCTestCase {

    func testDefaultVariantIsHanleBlack() {
        XCTAssertEqual(openDashDefaultVariant.name, "Hanle Black")
        XCTAssertEqual(openDashThemeVariants.count, 8)
    }

    func testSelectionPersists() {
        let defaults = UserDefaults(suiteName: "opendash.tests.theme.\(UUID().uuidString)")!
        let controller = OpenDashThemeController(defaults: defaults)
        controller.initialize()
        XCTAssertEqual(controller.variant.name, "Hanle Black")
        XCTAssertFalse(controller.oledDark)

        let kamet = openDashThemeVariants.first { $0.name == "Kamet White" }!
        controller.select(kamet)
        controller.setOledDark(true)

        let reloaded = OpenDashThemeController(defaults: defaults)
        reloaded.initialize()
        XCTAssertEqual(reloaded.variant.name, "Kamet White")
        XCTAssertTrue(reloaded.oledDark)
    }

    func testDerivedSurfacesSitBetweenBackgroundAndText() {
        for variant in openDashThemeVariants {
            let background = variant.background
            let low = variant.surfaceLow
            let high = variant.surfaceHigh
            // Each surface is a lerp toward the text colour, so it moves monotonically.
            let toText = abs(variant.text.luminance - background.luminance)
            XCTAssertLessThanOrEqual(
                abs(low.luminance - background.luminance),
                abs(high.luminance - background.luminance) + 0.0001,
                variant.name
            )
            XCTAssertLessThanOrEqual(abs(high.luminance - background.luminance), toText + 0.0001, variant.name)
        }
    }

    func testLightVariantResolvesToALightScheme() {
        let kamet = openDashThemeVariants.first { $0.name == "Kamet White" }!
        XCTAssertFalse(OpenDashColorScheme.from(variant: kamet).isDark)

        let hanle = openDashThemeVariants.first { $0.name == "Hanle Black" }!
        XCTAssertTrue(OpenDashColorScheme.from(variant: hanle).isDark)
    }

    func testOledDarkForcesBlackSurfaces() {
        let hanle = openDashThemeVariants.first { $0.name == "Hanle Black" }!
        let scheme = OpenDashColorScheme.resolve(variant: hanle, systemDark: true, oledDark: true)
        XCTAssertEqual(scheme.background, ODColor.black)
        XCTAssertEqual(scheme.surface, ODColor.black)
        XCTAssertEqual(scheme.surfaceContainerLowest, ODColor.black)
    }

    func testSystemFollowingVariantsSwitchWithTheSystem() {
        for name in ["Auto Day/Night", "Dynamic Wallpaper"] {
            let variant = openDashThemeVariants.first { $0.name == name }!
            XCTAssertTrue(variant.followsSystemAppearance, name)
            XCTAssertTrue(OpenDashColorScheme.resolve(variant: variant, systemDark: true, oledDark: false).isDark, name)
            XCTAssertFalse(OpenDashColorScheme.resolve(variant: variant, systemDark: false, oledDark: false).isDark, name)
        }
    }

    func testColorLerpAndHexRoundTrip() {
        let color = ODColor(argb: 0xFFC6_A46A)
        XCTAssertEqual(color.red, 0xC6 / 255.0, accuracy: 0.0001)
        XCTAssertEqual(color.green, 0xA4 / 255.0, accuracy: 0.0001)
        XCTAssertEqual(color.blue, 0x6A / 255.0, accuracy: 0.0001)
        XCTAssertEqual(color.alpha, 1.0, accuracy: 0.0001)

        let midpoint = ODColor.black.lerp(to: ODColor.white, 0.5)
        XCTAssertEqual(midpoint.red, 0.5, accuracy: 0.0001)
        XCTAssertEqual(ODColor.black.lerp(to: .white, -1).red, 0, "the fraction is clamped")
        XCTAssertEqual(ODColor.black.lerp(to: .white, 5).red, 1, "the fraction is clamped")
    }
}

/// The Mapbox toggle and its build-flag gate.
final class MapboxNavigationSettingsTests: XCTestCase {

    func testDisabledBuildsIgnoreTheToggle() {
        let defaults = UserDefaults(suiteName: "opendash.tests.mapbox.\(UUID().uuidString)")!
        let settings = MapboxNavigationSettings(defaults: defaults)
        settings.initialize()
        // The shipped default build has OD_USE_MAPBOX_NAVIGATION = NO.
        if !AppConfig.useMapboxNavigation {
            XCTAssertFalse(settings.mapboxNavigationEnabled)
            settings.setMapboxNavigationEnabled(true)
            XCTAssertFalse(settings.mapboxNavigationEnabled, "the build flag wins")
            XCTAssertFalse(settings.isMapboxNavigationEnabled())
        }
    }

    func testATokenIsAlwaysRequired() {
        if AppConfig.mapboxAccessToken.isEmpty {
            XCTAssertFalse(MapboxNavigationSettings.shared.isMapboxNavigationEnabled())
        }
    }
}

/// Crash-report redaction.
final class CrashReporterTests: XCTestCase {

    func testKeysAreSanitised() {
        XCTAssertEqual(CrashReporter.sanitizeKey("Google Sign In!"), "google_sign_in")
        XCTAssertEqual(CrashReporter.sanitizeKey("   "), "event")
        XCTAssertEqual(CrashReporter.sanitizeKey("already_ok-1"), "already_ok-1")
    }

    func testSensitiveValuesAreRedacted() {
        XCTAssertTrue(CrashReporter.sanitizeValue("failed for rider@example.com").contains("[email]"))
        XCTAssertTrue(CrashReporter.sanitizeValue("host 1.2.3.4 refused").contains("[ip]"))
        XCTAssertTrue(CrashReporter.sanitizeValue("token=abc123secret").contains("[redacted]"))
        XCTAssertTrue(CrashReporter.sanitizeValue("AIzaSyABcDeFgHiJkLmNoPqRsTuV").contains("AIza****"))
        // Long digit runs are caught by the phone-number rule first, as on Android.
        XCTAssertTrue(CrashReporter.sanitizeValue("host 192.168.1.44 refused").contains("[number]"))
    }

    func testValuesAreLengthCapped() {
        XCTAssertLessThanOrEqual(CrashReporter.sanitizeValue(String(repeating: "x", count: 500)).count, 80)
        XCTAssertEqual(CrashReporter.sanitizeValue("   "), "unspecified")
    }
}

/// The bundled wallpaper pack.
final class WallpaperCatalogTests: XCTestCase {

    func testTwelveWallpapersAreDeclared() {
        XCTAssertEqual(WallpaperCatalog.all.count, 12)
        XCTAssertEqual(WallpaperCatalog.all.first?.fileName, "opendash_wallpaper_01")
        XCTAssertEqual(WallpaperCatalog.all.first?.outputName, "OpenDash-Wallpaper-01.png")
        XCTAssertEqual(WallpaperCatalog.all.last?.outputName, "OpenDash-Wallpaper-12.png")
    }

    func testEveryWallpaperIsPresentInTheAppBundle() {
        // The test bundle loads the host app, so the app's resources are reachable.
        for asset in WallpaperCatalog.all {
            XCTAssertNotNil(asset.url, "missing bundled image for \(asset.fileName)")
        }
    }
}
