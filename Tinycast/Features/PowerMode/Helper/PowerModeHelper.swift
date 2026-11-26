import Foundation
import XPC

/// Root's half of Toggle Low Power Mode: sets the battery's Energy Mode, and nothing else.
@main
nonisolated enum PowerModeHelper {
    static func main() {
        // launchd passes the app's bundle id, which names the service and is the only peer allowed.
        guard CommandLine.arguments.count == 2 else { exit(2) }
        let app = CommandLine.arguments[1]
        let requirement = "identifier \"\(app)\""
        // `xpc_connection`, as Sequoia's Swift `XPCListener` cannot require a peer's signature.
        let listener = xpc_connection_create_mach_service(
            PowerModeHelperMessage.label(forApp: app), nil,
            UInt64(XPC_CONNECTION_MACH_SERVICE_LISTENER))
        guard xpc_connection_set_peer_code_signing_requirement(listener, requirement) == 0 else {
            exit(1)
        }
        xpc_connection_set_event_handler(listener) { peer in
            guard xpc_get_type(peer) == XPC_TYPE_CONNECTION else { return }
            guard xpc_connection_set_peer_code_signing_requirement(peer, requirement) == 0 else {
                xpc_connection_cancel(peer)
                return
            }
            xpc_connection_set_event_handler(peer) { message in
                guard xpc_get_type(message) == XPC_TYPE_DICTIONARY,
                    let reply = xpc_dictionary_create_reply(message)
                else { return }
                let mode = XPCDictionary(message)[PowerModeHelperMessage.modeKey, as: Int.self]
                    .flatMap(PowerMode.init(rawValue:))
                let succeeded = mode.map(setBattery) ?? false
                xpc_dictionary_set_bool(reply, PowerModeHelperMessage.succeededKey, succeeded)
                xpc_connection_send_message(peer, reply)
            }
            xpc_connection_activate(peer)
        }
        xpc_connection_activate(listener)
        dispatchMain()
    }

    private static func setBattery(_ mode: PowerMode) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-b", "powermode", String(mode.rawValue)]
        guard let exit = try? process.runObservingExit() else { return false }
        exit.wait()
        return process.terminationStatus == 0
    }
}
