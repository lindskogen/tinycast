import Foundation

/// What Tinycast asks its root helper, and how each channel names the helper's launchd job.
enum ProcessHelperMessage {
    enum Request: Codable, Sendable {
        /// Every TCP listener on the Mac, whichever account holds it.
        case listeners
        /// Only a process listening on a TCP port at that moment, and never launchd.
        case signal(ProcessIdentity, force: Bool)
    }

    enum Reply: Codable, Sendable {
        case listeners([ListeningPort])
        case signal(ProcessSignalOutcome)
    }

    /// The job's label and Mach service, keyed by the app's bundle id so channels never share one.
    static func label(forApp bundleID: String) -> String { bundleID + ".processes" }

    static func plistName(forApp bundleID: String) -> String { label(forApp: bundleID) + ".plist" }

    /// The helper's whole policy for a signal: a live listener, and never pid 1.
    static func maySignal(_ target: ProcessIdentity, listeners: [ListeningPort]) -> Bool {
        target.pid > 1 && listeners.contains { $0.identity == target }
    }
}

enum ProcessSignalOutcome: Equatable, Codable, Sendable {
    case delivered
    case exited
    case refused(String)
}
