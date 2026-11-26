import SwiftUI

extension AppCore {
    /// Independent items: one preference each, no state any can read off another.
    func makeMenuBarItems() -> [StatusItemController] {
        let appName = Bundle.main.appDisplayName
        return [
            StatusItemController(
                autosaveName: "Tinycast", isInserted: { [settings] in settings.showInMenuBar },
                label: { .app(named: appName) },
                onRemovedByUser: { [settings] in settings.showInMenuBar = false }
            ) { MenuBarMenu(appName: appName) },
            StatusItemController(
                autosaveName: "Calendar",
                isInserted: { [unowned self] in
                    settings.calendarMenuBarDisplay != .disabled && !isCalendarMenuBarHiddenWhenEmpty
                },
                label: { [unowned self] in .calendar(self, appName: appName) },
                // Only a drag-out turns it off; hiding while empty is not the reader's choice.
                onRemovedByUser: { [settings] in settings.calendarMenuBarDisplay = .disabled }
            ) { CalendarMenuBarMenu() },
            StatusItemController(
                autosaveName: "Pomodoro",
                isInserted: { [unowned self] in
                    settings.pomodoroMenuBarEnabled && pomodoroStore.timer != nil
                },
                label: { [unowned self] in .pomodoro(pomodoroCoordinator, appName: appName) },
                onRemovedByUser: { [settings] in settings.pomodoroMenuBarEnabled = false }
            ) { PomodoroMenuBarMenu() },
            StatusItemController(
                autosaveName: "Timers",
                isInserted: { [unowned self] in
                    !timerCoordinator.isMenuBarDismissed && !timerStore.timers.isEmpty
                },
                label: { [unowned self] in .timer(timerCoordinator, appName: appName) },
                onRemovedByUser: { [unowned self] in timerCoordinator.isMenuBarDismissed = true }
            ) { TimerMenuBarMenu() },
            StatusItemController(
                autosaveName: "Caffeinate",
                isInserted: { [unowned self] in
                    !caffeinateCoordinator.isMenuBarDismissed && caffeinateCoordinator.caffeination != nil
                },
                label: { [unowned self] in .caffeinate(caffeinateCoordinator, appName: appName) },
                onRemovedByUser: { [unowned self] in caffeinateCoordinator.isMenuBarDismissed = true }
            ) { CaffeinateMenuBarMenu() }
        ]
    }

    private var isCalendarMenuBarHiddenWhenEmpty: Bool {
        settings.calendarMenuBarHidesWhenEmpty && !calendarCoordinator.hasMenuBarEvent
    }
}

@MainActor
extension StatusItemLabel {
    /// Tinycast's own item. It carries no feature state, so no feature can hide or reshape it.
    static func app(named appName: String) -> StatusItemLabel {
        StatusItemLabel(glyph: .asset("MenuBarIcon"), accessibility: appName)
    }
}

struct MenuBarMenu: View {
    let appName: String

    var body: some View {
        Button("Open \(appName)") {
            AppCore.shared.paletteCoordinator.showPalette(mode: .launcher)
        }
        // Read through Observation, so switching the feature off takes the row with it.
        if AppCore.shared.settings.clipboardEnabled {
            Button("Clipboard History") {
                AppCore.shared.paletteCoordinator.showPalette(mode: .clipboard)
            }
        }
        Divider()
        Button("Check for Updates…") { AppCore.shared.updateCoordinator.checkForUpdates() }
        Button("Settings…") { AppCore.shared.settingsCoordinator.showSettings() }
            .keyboardShortcut(",")
        Divider()
        // No ⌘Q: the app menu binds it to Close Settings, and two contradictory ⌘Qs is a lie.
        Button("Quit \(appName)") { NSApp.terminate(nil) }
    }
}
