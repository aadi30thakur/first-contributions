import Foundation

#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseAuth)
import FirebaseAuth
#endif
#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

// Everything below compiles only when the Firebase SPM packages are linked. Without them
// the app builds and runs fully local through `NoopCloudSync` / `NoopCloudAuth`, which is
// the iOS counterpart of Android's "no google-services.json bundled" path.

#if canImport(FirebaseFirestore) && canImport(FirebaseAuth) && canImport(FirebaseCore)

final class FirestoreListener: CloudListener {
    private var registration: ListenerRegistration?

    init(_ registration: ListenerRegistration) { self.registration = registration }

    func remove() {
        registration?.remove()
        registration = nil
    }
}

/// Firestore mirror of the local database, under `users/{uid}/…`.
final class FirebaseCloudSync: CloudSync {
    private let firestore: Firestore?

    init() {
        firestore = FirebaseGate.isConfigured ? Firestore.firestore() : nil
    }

    var isConfigured: Bool { firestore != nil }

    var currentUserID: String? {
        guard FirebaseGate.isConfigured else { return nil }
        return Auth.auth().currentUser?.uid
    }

    private func collectionRef(_ collection: String) -> CollectionReference? {
        guard let firestore, let uid = currentUserID else { return nil }
        return firestore.collection("users").document(uid).collection(collection)
    }

    func set(collection: String, document: String, fields: [String: Any]) {
        collectionRef(collection)?.document(document).setData(fields)
    }

    func delete(collection: String, document: String) {
        collectionRef(collection)?.document(document).delete()
    }

    func isCollectionEmpty(_ collection: String, completion: @escaping (Bool) -> Void) {
        guard let ref = collectionRef(collection) else { completion(false); return }
        ref.getDocuments { snapshot, _ in
            completion(snapshot?.isEmpty ?? false)
        }
    }

    func documentExists(collection: String, document: String, completion: @escaping (Bool) -> Void) {
        guard let ref = collectionRef(collection) else { completion(false); return }
        ref.document(document).getDocument { snapshot, _ in
            completion(snapshot?.exists ?? false)
        }
    }

    func listen(collection: String, onChanges: @escaping ([CloudDocChange]) -> Void) -> CloudListener? {
        guard let ref = collectionRef(collection) else { return nil }
        let registration = ref.addSnapshotListener { snapshot, error in
            guard error == nil, let snapshot else { return }
            let changes: [CloudDocChange] = snapshot.documentChanges.map { change in
                switch change.type {
                case .added, .modified:
                    return CloudDocChange(kind: .upserted, id: change.document.documentID, fields: change.document.data())
                case .removed:
                    return CloudDocChange(kind: .removed, id: change.document.documentID, fields: [:])
                @unknown default:
                    return CloudDocChange(kind: .upserted, id: change.document.documentID, fields: change.document.data())
                }
            }
            guard !changes.isEmpty else { return }
            onChanges(changes)
        }
        return FirestoreListener(registration)
    }

    func listenDocument(
        collection: String,
        document: String,
        onChange: @escaping ([String: Any]?) -> Void
    ) -> CloudListener? {
        guard let ref = collectionRef(collection) else { return nil }
        let registration = ref.document(document).addSnapshotListener { snapshot, error in
            guard error == nil else { return }
            onChange(snapshot?.exists == true ? snapshot?.data() : nil)
        }
        return FirestoreListener(registration)
    }
}

final class FirebaseAuthListener: CloudListener {
    private var handle: AuthStateDidChangeListenerHandle?

    init(_ handle: AuthStateDidChangeListenerHandle) { self.handle = handle }

    func remove() {
        if let handle { Auth.auth().removeStateDidChangeListener(handle) }
        handle = nil
    }
}

final class FirebaseCloudAuth: CloudAuth {
    var isConfigured: Bool { FirebaseGate.isConfigured }

    var currentUser: CloudUser? {
        guard FirebaseGate.isConfigured, let user = Auth.auth().currentUser else { return nil }
        return CloudUser(uid: user.uid, email: user.email, displayName: user.displayName)
    }

    func signInWithGoogle(idToken: String, accessToken: String?) async throws {
        guard FirebaseGate.isConfigured else { throw CloudAuthUnavailable() }
        let credential = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: accessToken ?? "")
        _ = try await Auth.auth().signIn(with: credential)
    }

    func signOut() {
        guard FirebaseGate.isConfigured else { return }
        try? Auth.auth().signOut()
    }

    func addStateListener(_ listener: @escaping (CloudUser?) -> Void) -> CloudListener? {
        guard FirebaseGate.isConfigured else { listener(nil); return nil }
        let handle = Auth.auth().addStateDidChangeListener { _, user in
            listener(user.map { CloudUser(uid: $0.uid, email: $0.email, displayName: $0.displayName) })
        }
        return FirebaseAuthListener(handle)
    }
}

#endif
