import Combine
import Foundation
import SwiftUI

/// Republishes the Foundation-level stores (theme, currency, vehicles, Mapbox toggle) as
/// SwiftUI-observable state.
///
/// The Android build exposes these as Kotlin `StateFlow`s collected directly inside
/// composables; on iOS the stores stay plain Foundation types (so their logic is testable
/// off-device) and this object bridges them into the view tree.
@MainActor
final class AppEnvironment: ObservableObject {

    @Published private(set) var variant: OpenDashThemeVariant
    @Published private(set) var oledDark: Bool
    @Published private(set) var currency: OpenDashCurrency
    @Published private(set) var vehicles: [VehicleProfile]
    @Published private(set) var activeVehicleId: String
    @Published private(set) var mapboxNavigationEnabled: Bool

    private let themeController: OpenDashThemeController
    private let currencySettings: CurrencySettings
    private let vehicleStore: VehicleStore
    private let mapboxSettings: MapboxNavigationSettings
    private let observers = ObserverBag()

    init(
        themeController: OpenDashThemeController = .shared,
        currencySettings: CurrencySettings = .shared,
        vehicleStore: VehicleStore = .shared,
        mapboxSettings: MapboxNavigationSettings = .shared
    ) {
        self.themeController = themeController
        self.currencySettings = currencySettings
        self.vehicleStore = vehicleStore
        self.mapboxSettings = mapboxSettings

        themeController.initialize()
        currencySettings.initialize()
        vehicleStore.initialize()
        mapboxSettings.initialize()

        variant = themeController.variant
        oledDark = themeController.oledDark
        currency = currencySettings.currency
        vehicles = vehicleStore.vehicles
        activeVehicleId = vehicleStore.activeVehicleId
        mapboxNavigationEnabled = mapboxSettings.mapboxNavigationEnabled

        observe(.openDashThemeChanged) { [weak self] in
            guard let self else { return }
            self.variant = self.themeController.variant
            self.oledDark = self.themeController.oledDark
        }
        observe(.openDashCurrencyChanged) { [weak self] in
            guard let self else { return }
            self.currency = self.currencySettings.currency
        }
        observe(.openDashVehiclesChanged) { [weak self] in
            guard let self else { return }
            self.vehicles = self.vehicleStore.vehicles
            self.activeVehicleId = self.vehicleStore.activeVehicleId
        }
        observe(.openDashMapboxSettingsChanged) { [weak self] in
            guard let self else { return }
            self.mapboxNavigationEnabled = self.mapboxSettings.mapboxNavigationEnabled
        }
    }

    private func observe(_ name: Notification.Name, _ handler: @escaping @MainActor () -> Void) {
        observers.observe(name) { MainActor.assumeIsolated { handler() } }
    }

    // MARK: - Derived state

    func colorScheme(systemDark: Bool) -> OpenDashColorScheme {
        OpenDashColorScheme.resolve(variant: variant, systemDark: systemDark, oledDark: oledDark)
    }

    var activeVehicle: VehicleProfile {
        vehicles.first { $0.id == activeVehicleId } ?? vehicles.first
            ?? VehicleProfile(
                id: VehicleStore.defaultVehicleID, title: "Himalayan 450", nickname: "",
                puc: "Not set", insurance: "Not set", service: "Not set"
            )
    }

    // MARK: - Actions

    func selectTheme(_ variant: OpenDashThemeVariant) { themeController.select(variant) }
    func setOledDark(_ enabled: Bool) { themeController.setOledDark(enabled) }
    func selectCurrency(_ currency: OpenDashCurrency) { currencySettings.select(currency) }
    func setMapboxNavigationEnabled(_ enabled: Bool) { mapboxSettings.setMapboxNavigationEnabled(enabled) }

    func addVehicle(_ profile: VehicleProfile) { vehicleStore.add(profile) }
    func updateVehicle(_ profile: VehicleProfile) { vehicleStore.update(profile) }
    func selectVehicle(_ id: String) { vehicleStore.select(vehicleId: id) }
}
