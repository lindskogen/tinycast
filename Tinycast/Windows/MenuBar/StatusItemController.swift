import AppKit
import SwiftUI

/// What a status item shows: an image, a title, or both, plus what VoiceOver reads for it.
struct StatusItemLabel: Equatable {
    enum Glyph: Equatable {
        case asset(String)
        case symbol(String)
        /// Not a template, so the menu bar keeps the colour instead of inking it.
        case dot(NSColor)
    }

    var glyph: Glyph?
    var title = ""
    var accessibility: String
    var monospacedDigits = false
}

/// A menu-bar item in AppKit: `MenuBarExtra` re-renders every item whenever a window takes key.
@MainActor
final class StatusItemController {
    private let autosaveName: String
    private let isInserted: () -> Bool
    private let label: () -> StatusItemLabel?
    private let onRemovedByUser: () -> Void
    private let menu: NSMenu
    private var item: NSStatusItem?
    private var shown: StatusItemLabel?
    private var visibility: NSKeyValueObservation?

    init(
        autosaveName: String, isInserted: @escaping () -> Bool,
        label: @escaping () -> StatusItemLabel?, onRemovedByUser: @escaping () -> Void = {},
        @ViewBuilder menu: () -> some View
    ) {
        self.autosaveName = autosaveName
        self.isInserted = isInserted
        self.label = label
        self.onRemovedByUser = onRemovedByUser
        self.menu = NSHostingMenu(rootView: menu())
    }

    /// Re-arms on whatever the last pass read, so the item follows its feature without polling.
    func start() {
        let next = withObservationTracking {
            isInserted() ? label() : nil
        } onChange: { [weak self] in
            Task { @MainActor in self?.start() }
        }
        apply(next)
    }

    private func apply(_ next: StatusItemLabel?) {
        guard let next else {
            remove()
            return
        }
        let item = item ?? insert()
        guard next != shown, let button = item.button else { return }
        shown = next
        button.image = next.glyph.flatMap { Self.image(for: $0) }
        button.title = next.title
        button.imagePosition = next.title.isEmpty ? .imageOnly : .imageLeading
        let size = NSFont.menuBarFont(ofSize: 0).pointSize
        button.font =
            next.monospacedDigits
            ? .monospacedDigitSystemFont(ofSize: size, weight: .regular) : .menuBarFont(ofSize: size)
        button.setAccessibilityLabel(next.accessibility)
    }

    private static func image(for glyph: StatusItemLabel.Glyph) -> NSImage? {
        switch glyph {
        case .asset(let name):
            return NSImage(named: name)
        case .symbol(let name):
            return NSImage(systemSymbolName: name, accessibilityDescription: nil)
        case .dot(let color):
            let size = NSSize(width: Theme.Size.colorDot, height: Theme.Size.colorDot)
            let image = NSImage(size: size, flipped: false) { rect in
                color.setFill()
                NSBezierPath(ovalIn: rect).fill()
                return true
            }
            image.isTemplate = false
            return image
        }
    }

    private func insert() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = autosaveName
        item.behavior = .removalAllowed
        // AppKit remembers a ⌘-drag removal per autosave name; inserting again is an explicit ask.
        item.isVisible = true
        item.menu = menu
        visibility = item.observe(\.isVisible) { [weak self] item, _ in
            guard !item.isVisible else { return }
            MainActor.assumeIsolated { self?.onRemovedByUser() }
        }
        self.item = item
        return item
    }

    private func remove() {
        guard let item else { return }
        visibility = nil
        menu.cancelTracking()
        NSStatusBar.system.removeStatusItem(item)
        self.item = nil
        shown = nil
    }
}
