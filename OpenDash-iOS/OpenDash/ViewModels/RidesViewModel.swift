import Combine
import Foundation

/// Recorded rides for `RidesScreen`. Future app-only ride recording writes through
/// `SyncRepository`, exactly as on Android.
@MainActor
final class RidesViewModel: ObservableObject {

    @Published private(set) var rides: [Ride] = []

    private let repo: SyncRepository
    private let observers = ObserverBag()

    init(repo: SyncRepository = .shared) {
        self.repo = repo
        reload()
        // Reflect new rides + cross-device syncs.
        observers.observe(.openDashDataChanged) { [weak self] in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    func reload() {
        let repo = repo
        Task.detached(priority: .utility) {
            let rows = repo.rides()
            await MainActor.run { self.rides = rows }
        }
    }

    func deleteRide(_ ride: Ride) {
        repo.async { self.repo.deleteRide(ride) }
    }
}
