import SwiftUI

@MainActor
extension StatusItemLabel {
    static func calendar(_ core: AppCore, appName: String) -> StatusItemLabel? {
        let coordinator = core.calendarCoordinator
        switch (core.settings.calendarMenuBarDisplay, coordinator.menuBarEvent) {
        case (.disabled, _):
            return nil
        case (.meetingIcon, let meeting?):
            let symbol = meeting.link?.provider.sfSymbol ?? "calendar"
            return StatusItemLabel(glyph: .symbol(symbol), accessibility: "\(appName): \(meeting.title)")
        case (.meetingTitle, let meeting?):
            let countdown = UpcomingWindow.menuBarCountdown(
                for: meeting, now: core.meetingClock.now, locale: .current)
            let text = "\(MenuBarSummary.title(meeting.title)) • \(countdown)"
            return StatusItemLabel(
                glyph: meeting.calendarColor.map { .dot($0.nsColor) }, title: text,
                accessibility: "\(appName): \(text)")
        case (.meetingTitle, nil) where !coordinator.hasUpcomingMenuBarEvent:
            let text = String(localized: "No upcoming events")
            return StatusItemLabel(title: text, accessibility: "\(appName): \(text)")
        case (_, nil):
            let description = String(localized: "no current meeting")
            return StatusItemLabel(glyph: .symbol("calendar"), accessibility: "\(appName): \(description)")
        }
    }
}

/// Calendar actions only: the launcher item carries the app's menu, and neither repeats the other.
struct CalendarMenuBarMenu: View {
    var body: some View {
        // A macOS menu drops a label's icon unless the style asks for it.
        Group {
            let coordinator = AppCore.shared.calendarCoordinator
            if let meeting = coordinator.menuBarEvent {
                Section {
                    if let link = meeting.link {
                        Button("Join \(meeting.title)", systemImage: link.provider.sfSymbol) {
                            coordinator.join(meeting)
                        }
                    }
                    Button("Open in Calendar", systemImage: "calendar") {
                        coordinator.openInCalendar(meeting)
                    }
                    Button("Dismiss Event", systemImage: "xmark.circle") {
                        coordinator.dismissMenuBarEvent(meeting)
                    }
                }
            }
            MenuBarAgenda()
            Section {
                Button("My Schedule", systemImage: "calendar.day.timeline.left") {
                    coordinator.showSchedule()
                }
                .keyboardShortcut("o")
                Button("Calendar Settings…", systemImage: "gearshape") {
                    AppCore.shared.settingsCoordinator.showSettings(tab: .calendar)
                }
                .keyboardShortcut(",")
            }
        }
        .labelStyle(.titleAndIcon)
    }
}

private struct MenuBarAgenda: View {
    var body: some View {
        let now = AppCore.shared.meetingClock.now
        ForEach(AppCore.shared.calendarCoordinator.menuBarAgenda) { group in
            Section(group.day.title(calendar: .current)) {
                ForEach(group.meetings) { meeting in
                    Button {
                        AppCore.shared.calendarCoordinator.join(meeting)
                    } label: {
                        Label {
                            Text(verbatim: "\(MeetingTimeFormat.range(of: meeting)) \(meeting.title)")
                        } icon: {
                            CalendarSymbol(
                                name: meeting.isInProgress(now: now) ? "circle.fill" : "circle",
                                color: meeting.calendarColor)
                        }
                    }
                }
            }
        }
    }
}

/// A symbol in the event's calendar colour, where a menu would otherwise ink it like its text.
private struct CalendarSymbol: View {
    let name: String
    let color: MeetingEvent.CalendarColor?

    var body: some View {
        if let image = color?.menuSymbol(name) {
            Image(nsImage: image)
        } else {
            Image(systemName: name)
        }
    }
}

/// Not a template, so the menu keeps the colour rather than ink it.
extension MeetingEvent.CalendarColor {
    fileprivate func menuSymbol(_ name: String) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(
            pointSize: NSFont.menuFont(ofSize: 0).pointSize, weight: .regular
        ).applying(NSImage.SymbolConfiguration(paletteColors: [nsColor]))
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        image?.isTemplate = false
        return image
    }
}
