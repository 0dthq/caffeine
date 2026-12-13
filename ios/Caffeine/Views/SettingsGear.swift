import SwiftUI

/// Settings opens from a gear at the top right of every main screen, as one sheet (as Rivolt opens its Settings).
private struct SettingsGear: ViewModifier {
    @State private var showing = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showing = true }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("settings-gear")
                }
            }
            .sheet(isPresented: $showing) { SettingsView() }
    }
}

extension View {
    func settingsGear() -> some View { modifier(SettingsGear()) }
}
