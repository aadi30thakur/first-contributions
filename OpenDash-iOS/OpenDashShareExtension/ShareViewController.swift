import UIKit
import UniformTypeIdentifiers

/// Receives a destination shared from Maps (or any app that shares a URL or plain text)
/// and hands it to OpenDash — the iOS counterpart of the Android `ACTION_SEND` intent
/// filter on `MainActivity`.
///
/// The text travels through a custom-scheme URL rather than an App Group, so the extension
/// needs no shared-container entitlement and the project builds with automatic signing.
final class ShareViewController: UIViewController {

    private static let appScheme = "opendash"

    private let statusLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.textAlignment = .center
        label.numberOfLines = 0
        label.text = "Sending to OpenDash…"
        return label
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        view.addSubview(statusLabel)
        NSLayoutConstraint.activate([
            statusLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            statusLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 32),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -32),
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        Task { await loadSharedText() }
    }

    private func loadSharedText() async {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
            finish(with: nil)
            return
        }
        for item in items {
            for provider in item.attachments ?? [] {
                if let url = await load(provider, type: UTType.url) {
                    finish(with: url)
                    return
                }
                if let text = await load(provider, type: UTType.plainText) {
                    finish(with: text)
                    return
                }
                if let text = await load(provider, type: UTType.text) {
                    finish(with: text)
                    return
                }
            }
            if let text = item.attributedContentText?.string, !text.isEmpty {
                finish(with: text)
                return
            }
        }
        finish(with: nil)
    }

    private func load(_ provider: NSItemProvider, type: UTType) async -> String? {
        guard provider.hasItemConformingToTypeIdentifier(type.identifier) else { return nil }
        return await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: type.identifier, options: nil) { item, _ in
                switch item {
                case let url as URL: continuation.resume(returning: url.absoluteString)
                case let text as String: continuation.resume(returning: text)
                case let data as Data: continuation.resume(returning: String(data: data, encoding: .utf8))
                default: continuation.resume(returning: nil)
                }
            }
        }
    }

    private func finish(with text: String?) {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            statusLabel.text = "Nothing to send to OpenDash."
            complete(after: 0.8)
            return
        }
        guard let url = shareURL(for: text) else {
            statusLabel.text = "Could not open OpenDash."
            complete(after: 0.8)
            return
        }
        open(url) { [weak self] opened in
            guard let self else { return }
            if !opened {
                // Some hosts refuse the hand-off; the rider can still paste the link from
                // the Route screen, which accepts exactly the same input.
                UIPasteboard.general.string = text
                self.statusLabel.text = "Copied the link. Open OpenDash and tap “Paste a map link”."
                self.complete(after: 2.0)
            } else {
                self.complete(after: 0.2)
            }
        }
    }

    private func shareURL(for text: String) -> URL? {
        var components = URLComponents()
        components.scheme = Self.appScheme
        components.host = "share"
        components.queryItems = [URLQueryItem(name: "text", value: text)]
        return components.url
    }

    /// Asks the system to open the host app. `NSExtensionContext.open` is the documented
    /// route; the responder-chain fallback covers hosts where it declines.
    private func open(_ url: URL, completion: @escaping (Bool) -> Void) {
        guard let context = extensionContext else {
            completion(openViaResponderChain(url))
            return
        }
        context.open(url) { [weak self] opened in
            guard let self else {
                completion(opened)
                return
            }
            completion(opened ? true : self.openViaResponderChain(url))
        }
    }

    @discardableResult
    private func openViaResponderChain(_ url: URL) -> Bool {
        var responder: UIResponder? = self
        while let current = responder {
            if let application = current as? UIApplication {
                application.open(url, options: [:], completionHandler: nil)
                return true
            }
            responder = current.next
        }
        return false
    }

    private func complete(after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }
}
