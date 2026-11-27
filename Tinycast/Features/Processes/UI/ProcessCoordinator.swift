import AppKit

/// Kill Process and Listening Ports: a clean sweep on open, then quit or force-quit what is chosen.
@MainActor
final class ProcessCoordinator {
    private let session: ProcessSession
    private let paletteCoordinator: PaletteCoordinator
    /// The pill, so it stays owned by `AppCore`.
    private unowned let core: AppCore

    init(session: ProcessSession, paletteCoordinator: PaletteCoordinator, core: AppCore) {
        self.session = session
        self.paletteCoordinator = paletteCoordinator
        self.core = core
    }

    /// Tinycast leaves itself off the list: quitting it from its own palette is Quit Tinycast.
    static var ownPID: Int32 { ProcessInfo.processInfo.processIdentifier }

    func showProcesses() {
        paletteCoordinator.togglePalette(mode: .processes)
    }

    func showPorts() {
        paletteCoordinator.togglePalette(mode: .ports)
    }

    func screenOpening() {
        session.reset()
    }

    func reload() {
        session.reload()
    }

    /// SIGTERM lets the process clean up; force sends SIGKILL, which it cannot refuse.
    func quit(_ process: ProcessIdentity, name: String, force: Bool) {
        report(ProcessSignalRunner.send(force ? SIGKILL : SIGTERM, to: process), process, name: name, force: force)
    }

    /// Another account's listener goes through the root helper; the reader's own never needs it.
    func quit(_ port: ListeningPort, force: Bool) {
        guard port.uid != getuid() else {
            quit(port.identity, name: port.name, force: force)
            return
        }
        Task {
            let reply: ProcessHelperMessage.Reply? = await session.helper.send(
                ProcessHelperMessage.Request.signal(port.identity, force: force))
            guard case .signal(let outcome)? = reply else {
                core.showMessage("Couldn't reach Tinycast's helper to quit \(port.name)", tone: .danger)
                return
            }
            report(outcome, port.identity, name: port.name, force: force)
        }
    }

    /// Registers the root helper on first use; until it is approved, only the reader's ports show.
    func showEveryAccount() {
        switch session.helper.prepare() {
        case .ready:
            session.readEveryAccount()
        case .needsApproval:
            Task { await askForApproval() }
        case .unavailable:
            core.showMessage("This build can't run Tinycast's root helper", tone: .danger)
        }
    }

    private func askForApproval() async {
        paletteCoordinator.hidePalette(restoreFocus: false)
        let open = await core.confirm(
            title: "Allow Tinycast to Quit Any Process",
            message: "Seeing and quitting other accounts' ports needs a small helper that runs as root. "
                + "Turn Tinycast on under Allow in the Background, then open Listening Ports again.",
            symbol: "network", confirmTitle: "Open Login Items", tone: .neutral, confirmRole: .standard)
        if open { session.helper.openApproval() }
    }

    private func report(_ outcome: ProcessSignalOutcome, _ process: ProcessIdentity, name: String, force: Bool) {
        switch outcome {
        case .delivered:
            core.showMessage(force ? "Force quit \(name)" : "Quit \(name)")
        case .exited:
            core.showMessage("\(name) had already quit")
        case .refused(let reason):
            core.showMessage("Couldn't quit \(name): \(reason)", tone: .danger)
            return
        }
        session.forget(process.pid)
        session.sweepSoon()
    }

    func copy(_ text: String) {
        paletteCoordinator.hidePalette()
        Paster.copyPlainText(text)
        core.showMessage("Copied \(text)")
    }

    func showInFinder(path: String) {
        paletteCoordinator.hidePalette(restoreFocus: false)
        AppLauncher.showInFinder(URL(fileURLWithPath: path))
    }

    func openInBrowser(_ port: ListeningPort) {
        guard let url = URL(string: "http://localhost:\(port.port)") else { return }
        paletteCoordinator.hidePalette(restoreFocus: false)
        AppLauncher.open(url)
    }
}
