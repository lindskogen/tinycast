import SwiftUI

/// Listening Ports: TCP ports and who holds them; every account's once the root helper is allowed.
struct PortsScreen: PaletteScreen {
    struct Row: Identifiable {
        let port: ListeningPort
        var id: String { port.id }
    }

    let session: ProcessSession
    let core: AppCore
    let vm: PaletteState

    private var coordinator: ProcessCoordinator { core.processCoordinator }

    var rows: [Row] {
        ProcessQuery.filter(session.ports, query: vm.query).map(Row.init)
    }

    var primaryActionTitle: String { "Quit Process" }

    private func port(at selection: Int) -> ListeningPort? {
        let rows = rows
        return rows.indices.contains(selection) ? rows[selection].port : nil
    }

    func actions(at selection: Int) -> PopoverMenuContent? {
        guard let port = port(at: selection) else { return nil }
        var items = [
            PopoverMenuItem(title: "Quit Process", systemImage: "xmark.circle", shortcut: "↵") {
                quit(port, force: false)
            },
            PopoverMenuItem(
                title: "Force Quit Process", systemImage: "xmark.octagon", shortcut: "⌘↵",
                isDestructive: true
            ) { quit(port, force: true) },
            PopoverMenuItem(
                title: "Open in Browser", systemImage: "globe", startsSection: true
            ) { coordinator.openInBrowser(port) },
            PopoverMenuItem(title: "Copy Port", systemImage: "doc.on.doc") {
                coordinator.copy(String(port.port))
            },
            PopoverMenuItem(title: "Copy PID", systemImage: "doc.on.doc") {
                coordinator.copy(String(port.pid))
            },
            PopoverMenuItem(title: "Show in Finder", systemImage: "folder") {
                coordinator.showInFinder(path: port.bundlePath ?? port.path)
            },
            PopoverMenuItem(
                title: "Reload", systemImage: "arrow.clockwise", startsSection: true, shortcut: "⌘R"
            ) { coordinator.reload() }
        ]
        if !session.readsEveryAccount {
            items.append(
                PopoverMenuItem(title: "Show Every Account's Ports", systemImage: "person.2") {
                    coordinator.showEveryAccount()
                })
        }
        return PopoverMenuContent(header: ":\(port.port) – \(port.name)", items: items)
    }

    private func quit(_ port: ListeningPort, force: Bool) {
        coordinator.quit(port, force: force)
    }

    func activate(at selection: Int) {
        guard let port = port(at: selection) else { return }
        quit(port, force: false)
    }

    func secondary(at selection: Int) -> Bool {
        guard let port = port(at: selection) else { return false }
        quit(port, force: true)
        return true
    }

    func perform(_ shortcut: PaletteShortcut, at selection: Int) -> Bool {
        guard shortcut == .restart else { return false }
        coordinator.reload()
        return true
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        let rows = rows
        return AnyView(
            ProcessListHost(
                session: session, vm: vm, rowIDs: rows.map(\.id),
                content: list(rows, selection: selection, scroll: scroll)))
    }

    private func list(_ rows: [Row], selection: Int, scroll: ScrollIntent) -> AnyView {
        guard !rows.isEmpty else {
            let text = session.hasSwept ? "No listening ports found" : "Reading ports…"
            return AnyView(EmptyResults(text: text))
        }
        return AnyView(
            PaletteResultList(
                sections: [PaletteResultSection(title: nil, items: rows)],
                selectedID: rows.indices.contains(selection) ? rows[selection].id : nil,
                scroll: scroll, onActivate: { quit($0.port, force: false) }
            ) { row, selected in
                PaletteResultRow(
                    title: ":\(row.port.port)", subtitle: Self.subtitle(row.port), selected: selected
                ) {
                    ProcessIcon(bundlePath: row.port.bundlePath)
                } accessory: {
                    Text(row.port.address == "*" ? "All interfaces" : row.port.address)
                }
            })
    }

    private static func subtitle(_ port: ListeningPort) -> String {
        let holder = "\(port.name) – PID \(port.pid)"
        return port.uid == getuid() ? holder : "\(holder) – \(port.user)"
    }
}
