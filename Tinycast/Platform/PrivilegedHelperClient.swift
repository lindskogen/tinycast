import ServiceManagement
import XPC

/// One root launchd daemon shipped in the bundle: its registration, and one request at a time.
@MainActor
final class PrivilegedHelperClient {
    enum Readiness {
        case ready
        /// Registered, waiting on the reader in System Settings › Login Items.
        case needsApproval
        /// Registration refused — an unsigned build, or a bundle missing the job's plist.
        case unavailable
    }

    private let label: String
    private let plistName: String

    init(label: String, plistName: String) {
        self.label = label
        self.plistName = plistName
    }

    private var service: SMAppService { .daemon(plistName: plistName) }

    /// Reads launchd's state without registering, so merely looking never adds a background item.
    var isReady: Bool { service.status == .enabled }

    /// Registers on first use, so the one step left to the reader is the approval.
    func prepare() -> Readiness {
        let service = service
        switch service.status {
        case .enabled:
            return .ready
        case .requiresApproval:
            return .needsApproval
        case .notRegistered, .notFound:
            // Registering a daemon that still needs approval throws, yet leaves it registered.
            try? service.register()
            switch service.status {
            case .enabled: return .ready
            case .requiresApproval: return .needsApproval
            default: return .unavailable
            }
        @unknown default:
            return .unavailable
        }
    }

    func openApproval() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// Nil when the helper is unreachable or answers with something else.
    func send<Request: Encodable & Sendable, Reply: Decodable & Sendable>(_ request: Request) async -> Reply? {
        let label = label
        return await Task.detached { Self.sendBlocking(request, to: label) }.value
    }

    /// Blocks its thread until the helper answers, which is why it only runs detached.
    nonisolated private static func sendBlocking<Request: Encodable, Reply: Decodable>(
        _ request: Request, to label: String
    ) -> Reply? {
        guard let session = try? XPCSession(machService: label, options: .privileged) else { return nil }
        defer { session.cancel(reason: "Done") }
        return try? session.sendSync(request)
    }
}
