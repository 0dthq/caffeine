import SwiftUI

/// Settings opens from a gear at the top right of every main screen, as one sheet (as Rivolt opens its Settings).
/// A screen's own toolbar buttons go in `leading` and sit to the gear's left, so the gear is always the rightmost item in the same spot.
private struct SettingsGear<Leading: View>: ViewModifier {
    @State private var showing = false
    let leading: Leading

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    leading
                    Button("Settings", systemImage: "gearshape") { showing = true }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("settings-gear")
                }
            }
            .sheet(isPresented: $showing) { SettingsView() }
    }
}

extension View {
    func settingsGear() -> some View { modifier(SettingsGear(leading: EmptyView())) }

    func settingsGear<Leading: View>(@ViewBuilder leading: () -> Leading) -> some View {
        modifier(SettingsGear(leading: leading()))
    }
}
