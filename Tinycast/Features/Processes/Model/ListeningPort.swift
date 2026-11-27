import Foundation

/// A TCP port some process on the Mac is listening on, and the account that process runs as.
struct ListeningPort: Identifiable, Equatable, Codable, Sendable {
    let identity: ProcessIdentity
    let port: Int
    /// "*" for every interface, else the address bound: "127.0.0.1", "::1".
    var address: String
    let path: String
    let uid: UInt32
    let user: String

    var pid: Int32 { identity.pid }
    var id: String { "\(pid):\(port)" }
    var name: String { ProcessPath.name(path) }
    var bundlePath: String? { ProcessPath.bundle(path) }

    /// One row per process and port, sorted by port: IPv4 and IPv6 sockets merged, a wildcard winning.
    static func merged(_ sockets: [ListeningPort]) -> [ListeningPort] {
        var ports: [ListeningPort] = []
        var rowByID: [String: Int] = [:]
        for socket in sockets {
            if let row = rowByID[socket.id] {
                if socket.address == "*" { ports[row].address = "*" }
                continue
            }
            rowByID[socket.id] = ports.count
            ports.append(socket)
        }
        return ports.sorted { ($0.port, $0.pid) < ($1.port, $1.pid) }
    }
}
