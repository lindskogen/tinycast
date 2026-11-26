import Foundation

/// What Tinycast asks its root helper, and how each channel names the helper's launchd job.
enum PowerModeHelperMessage {
    /// Plain XPC dictionary keys, since the helper reads them through `xpc_connection`.
    static let modeKey = "mode"
    static let succeededKey = "succeeded"

    /// The job's label and Mach service, keyed by the app's bundle id so channels never share one.
    static func label(forApp bundleID: String) -> String { bundleID + ".power-mode" }

    static func plistName(forApp bundleID: String) -> String { label(forApp: bundleID) + ".plist" }
}
