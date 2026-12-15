import SwiftUI

/// Settings opens from a gear at the top right of every main screen, as one sheet (as Rivolt opens its Settings).
/// A screen's own toolbar buttons go in `leading` and sit to the gear's left, so the gear is always the rightmost item in the same spot.
private struct SettingsGear<Leading: View>: ViewModifier {
    @Environment(AppSettings.self) private var settings
    @State private var showing = false
    let leading: Leading

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    leading
                    // A quick Light/Dark toggle sits just left of the gear on every main screen; it cycles Dark → Light → Auto.
                    Button { settings.appearance = settings.appearance.next } label: {
                        Image(systemName: settings.appearance.symbol)
                    }
                    .accessibilityLabel("Appearance: \(settings.appearance.title)")
                    .accessibilityIdentifier("appearance-toggle")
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
