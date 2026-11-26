import SwiftUI

@MainActor
extension StatusItemLabel {
    static func caffeinate(_ coordinator: CaffeinateCoordinator, appName: String) -> StatusItemLabel {
        let status = coordinator.status ?? "Caffeinated"
        return StatusItemLabel(
            glyph: .symbol("cup.and.heat.waves.fill"),
            accessibility: "\(appName): \(status)")
    }
}

struct CaffeinateMenuBarMenu: View {
    private var coordinator: CaffeinateCoordinator { AppCore.shared.caffeinateCoordinator }

    var body: some View {
        if let status = coordinator.status {
            Text(status)
            Divider()
        }
        Button("Decaffeinate") { coordinator.decaffeinate() }
        Button("Caffeinate for Duration…") { coordinator.showDurations() }
    }
}
