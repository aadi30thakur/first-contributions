import Foundation

/// Holds `NotificationCenter` tokens and cloud listeners for an owner, and tears them down
/// when the owner is released.
///
/// The view models are `@MainActor`-isolated, so their own `deinit` cannot touch isolated
/// state. Keeping the tokens in this plain class means cleanup happens in a `deinit` that
/// owns the storage outright — no isolation questions, and no view model needs a `deinit`.
final class ObserverBag {

    private var tokens: [NSObjectProtocol] = []
    private var listeners: [CloudListener] = []
    private let center: NotificationCenter

    init(center: NotificationCenter = .default) {
        self.center = center
    }

    deinit {
        tokens.forEach { center.removeObserver($0) }
        listeners.forEach { $0.remove() }
    }

    /// Observes `name` on the main queue and keeps the token for the bag's lifetime.
    func observe(_ name: Notification.Name, _ handler: @escaping () -> Void) {
        tokens.append(
            center.addObserver(forName: name, object: nil, queue: .main) { _ in handler() }
        )
    }

    func keep(_ listener: CloudListener?) {
        guard let listener else { return }
        listeners.append(listener)
    }
}
