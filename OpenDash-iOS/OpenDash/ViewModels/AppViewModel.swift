import Combine
import Foundation

enum ConnectionState { case connected, searching, offline }

@MainActor
final class AppViewModel: ObservableObject {
    @Published private(set) var conn: ConnectionState = .connected
    @Published private(set) var garageTab: String = "Maintenance"

    func setConn(_ state: ConnectionState) { conn = state }
    func setGarageTab(_ tab: String) { garageTab = tab }
}
