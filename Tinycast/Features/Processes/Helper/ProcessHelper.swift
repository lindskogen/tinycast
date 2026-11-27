import Foundation
import XPC

/// Root's half of Listening Ports: lists every TCP listener, and quits one, and nothing else.
@main
nonisolated enum ProcessHelper {
    static func main() {
        // launchd passes the app's bundle id, which names the service and is the only peer allowed.
        guard CommandLine.arguments.count == 2 else { exit(2) }
        let app = CommandLine.arguments[1]
        var facts = XPCDictionary()
        facts["signing-identifier"] = app
        do {
            let listener = try XPCListener(
                service: ProcessHelperMessage.label(forApp: app),
                requirement: XPCPeerRequirement(lightweightCodeRequirements: facts)
            ) { request in
                request.accept { (message: ProcessHelperMessage.Request) in answer(message) }
            }
            withExtendedLifetime(listener) { dispatchMain() }
        } catch {
            exit(1)
        }
    }

    private static func answer(_ request: ProcessHelperMessage.Request) -> ProcessHelperMessage.Reply {
        let listeners = ProcessSweep.ports(excluding: getpid(), owner: nil)
        switch request {
        case .listeners:
            return .listeners(listeners)
        case .signal(let target, let force):
            guard ProcessHelperMessage.maySignal(target, listeners: listeners) else {
                return .signal(.refused("it no longer listens on a port"))
            }
            return .signal(ProcessSignalRunner.send(force ? SIGKILL : SIGTERM, to: target))
        }
    }
}
