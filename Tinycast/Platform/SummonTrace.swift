import Foundation
import os

/// Hotkey-to-typing latency per summon: a signpost interval plus one debug log line of deltas.
@MainActor
enum SummonTrace {
    enum Milestone: String, CaseIterable {
        case handled, committed, shown, key, focused, idle, visible
    }

    private static let signposter = OSSignposter(subsystem: "com.tinycast.perf", category: "Performance")
    private static let logger = Logger(subsystem: "com.tinycast.perf", category: "Summon")
    /// Carbon's `GetEventTime`, the same uptime clock as `systemUptime`, so queueing is counted.
    private static var pendingHotKeyTime: TimeInterval?
    private static var origin: TimeInterval?
    private static var lastOrigin: TimeInterval?
    private static var marks: [Milestone: TimeInterval] = [:]
    private static var interval: OSSignpostIntervalState?

    static func noteHotKey(at eventTime: TimeInterval) {
        pendingHotKeyTime = eventTime
    }

    static func begin() {
        let now = ProcessInfo.processInfo.systemUptime
        let hotKey = pendingHotKeyTime.flatMap { now - $0 < 1 ? $0 : nil }
        pendingHotKeyTime = nil
        if let interval { signposter.endInterval("Palette.summon", interval) }
        origin = hotKey ?? now
        lastOrigin = origin
        marks = [.handled: now]
        interval = signposter.beginInterval("Palette.summon")
        observeFirstIdle()
    }

    /// The first time the main run loop waits again, the summon's own work is done.
    private static func observeFirstIdle() {
        let observer = CFRunLoopObserverCreateWithHandler(
            nil, CFRunLoopActivity.beforeWaiting.rawValue, false, Int.max
        ) { observer, _ in
            CFRunLoopObserverInvalidate(observer)
            MainActor.assumeIsolated { mark(.idle) }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    static func noteQuery(_ query: String) {
        guard let lastOrigin, !query.isEmpty else { return }
        let ms = (ProcessInfo.processInfo.systemUptime - lastOrigin) * 1000
        guard ms < 2000 else { return }
        logger.debug("typed \(query.count) chars at \(String(format: "%.1f", ms), privacy: .public)")
    }

    static func mark(_ milestone: Milestone) {
        guard let origin, marks[milestone] == nil else { return }
        marks[milestone] = ProcessInfo.processInfo.systemUptime
        signposter.emitEvent("Palette.summon.milestone", "\(milestone.rawValue)")
        guard marks[.visible] != nil, marks[.focused] != nil, marks[.idle] != nil, let interval else { return }
        signposter.endInterval("Palette.summon", interval)
        self.interval = nil
        self.origin = nil
        let deltas = Milestone.allCases.map { step in
            let ms = marks[step].map { String(format: "%.1f", ($0 - origin) * 1000) } ?? "-"
            return "\(step.rawValue)=\(ms)"
        }
        logger.debug("summon \(deltas.joined(separator: " "), privacy: .public)")
    }
}
