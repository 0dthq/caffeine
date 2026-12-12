import SwiftUI
import UIKit

extension Appearance {
    /// The window override for this choice: System is `.unspecified`, so the window follows the phone.
    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Applies the chosen appearance through the windows' own override (`overrideUserInterfaceStyle`), which the root and every sheet inherit.
/// Not `preferredColorScheme`: a sheet that once had Light or Dark forced through it keeps that scheme when the value goes back to nil, so
/// the open Settings sheet stayed light or dark after System was picked (the same bug Rivolt hit and fixed this way). `.unspecified` hands
/// the phone's own appearance back to everything under the window, open sheets included.
@MainActor
enum AppearanceWindows {
    static func apply(_ choice: Appearance) {
        apply(choice, to: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows))
    }

    static func apply(_ choice: Appearance, to windows: [UIWindow]) {
        for window in windows where window.overrideUserInterfaceStyle != choice.interfaceStyle {
            window.overrideUserInterfaceStyle = choice.interfaceStyle
        }
    }
}

private struct FollowsAppearance: ViewModifier {
    let settings: AppSettings

    func body(content: Content) -> some View {
        content
            .onAppear { AppearanceWindows.apply(settings.appearance) }
            .onChange(of: settings.appearance) { _, choice in AppearanceWindows.apply(choice) }
    }
}

extension View {
    /// Keeps the app's windows on the chosen appearance (Dark by default). Apply on the root, and on `.sheet` contents it is inherited.
    func followsAppearance(_ settings: AppSettings) -> some View { modifier(FollowsAppearance(settings: settings)) }
}
