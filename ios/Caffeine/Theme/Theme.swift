import CoreText
import SwiftUI
import UIKit

/// The iPhone app's look: the Caffeine coffee palette, from `ios/Design/tokens.json` through the generated
/// `ThemeTokens`. Colours follow the system appearance; nothing outside this folder types a colour or a size.
enum Theme {
    // MARK: Colour

    private static func ui(_ c: ThemeTokens.Rgba) -> UIColor {
        UIColor(red: CGFloat((c.hex >> 16) & 0xFF) / 255, green: CGFloat((c.hex >> 8) & 0xFF) / 255,
                blue: CGFloat(c.hex & 0xFF) / 255, alpha: CGFloat(c.alpha))
    }

    /// A colour that is the dark or the light value as the appearance changes.
    static func color(_ p: ThemeTokens.Pair) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? ui(p.dark) : ui(p.light) })
    }

    // Roles
    static let background = color(ThemeTokens.background)
    static let card = color(ThemeTokens.card)
    static let cardSecondary = color(ThemeTokens.cardSecondary)
    static let border = color(ThemeTokens.border)
    static let borderStrong = color(ThemeTokens.borderStrong)
    static let textTitle = color(ThemeTokens.textTitle)
    static let textPrimary = color(ThemeTokens.textPrimary)
    static let textBody = color(ThemeTokens.textBody)
    static let textSecondary = color(ThemeTokens.textSecondary)
    static let textTertiary = color(ThemeTokens.textTertiary)
    static let accent = color(ThemeTokens.accent)
    /// Text on a filled amber accent pill: dark coffee ink, about 8.8:1 on the dark accent and 5:1 on the light one.
    static let onAccentPill = color(ThemeTokens.Pair(dark: ThemeTokens.Rgba(0x1A0F08, 1), light: ThemeTokens.Rgba(0x1A0F08, 1)))
    static let accentFill = color(ThemeTokens.accentFill)
    static let accentButton = color(ThemeTokens.accentButton)
    static let estimate = color(ThemeTokens.estimate)
    static let estimateFill = color(ThemeTokens.estimateFill)
    static let critical = color(ThemeTokens.critical)
    static let criticalBorder = color(ThemeTokens.criticalBorder)
    static let criticalFill = color(ThemeTokens.criticalFill)
    static let edge = color(ThemeTokens.edge)

    // Literals
    static let heroTint = color(ThemeTokens.heroTint)
    static let cardSheen = color(ThemeTokens.cardSheen)
    static let cardShadowNear = color(ThemeTokens.cardShadowNear)
    static let cardShadowFar = color(ThemeTokens.cardShadowFar)
    static let glowChargingBorder = color(ThemeTokens.glowChargingBorder)
    static let glowChargingRing = color(ThemeTokens.glowChargingRing)
    static let glowChargingHalo = color(ThemeTokens.glowChargingHalo)
    static let glowDrivingBorder = color(ThemeTokens.glowDrivingBorder)
    static let glowDrivingRing = color(ThemeTokens.glowDrivingRing)
    static let glowDrivingHalo = color(ThemeTokens.glowDrivingHalo)
    static let heroTintDriving = color(ThemeTokens.heroTintDriving)
    static let pageGlow = color(ThemeTokens.pageGlow)
    static let chartPressure = color(ThemeTokens.chartPressure)
    static let chartFlow = color(ThemeTokens.chartFlow)
    static let chartWeight = color(ThemeTokens.chartWeight)
    static let chartTemp = color(ThemeTokens.chartTemp)
    static let liveFill = color(ThemeTokens.liveFill)
    static let liveBorder = color(ThemeTokens.liveBorder)
    static let liveText = color(ThemeTokens.liveText)

    // MARK: Scalars

    static let radiusCard = CGFloat(ThemeTokens.radiusCard)
    static let radiusInner = CGFloat(ThemeTokens.radiusInner)
    static let unit = CGFloat(ThemeTokens.spaceUnit)
    static let motion = ThemeTokens.motionMs / 1000

    // MARK: Fonts

    enum Weight { case regular, medium, semibold }

    /// Geist, or the system font where it is not registered. Scales with Dynamic Type relative to `style`.
    static func sans(_ size: Double, _ weight: Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        let name: String
        switch weight {
        case .regular: name = "Geist-Regular"
        case .medium: name = "Geist-Medium"
        case .semibold: name = "Geist-SemiBold"
        }
        return .custom(name, size: size, relativeTo: style)
    }

    /// Geist Mono: the hero readouts only (time left, the kW value).
    static func mono(_ size: Double, _ weight: Weight = .medium, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(weight == .semibold ? "GeistMono-SemiBold" : "GeistMono-Medium", size: size, relativeTo: style)
    }

    private static let registered: Void = {
        for name in ["Geist-Regular", "Geist-Medium", "Geist-SemiBold", "GeistMono-Medium", "GeistMono-SemiBold"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf")
                ?? Bundle(for: BundleToken.self).url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()

    /// Registers the bundled fonts once; safe to call again.
    static func registerFonts() { _ = registered }

    private final class BundleToken {}
}

// MARK: Text styles

/// The type scale: caption 11, sub-line 12, value 14, title 24, hero 36, with the web's tracking on numbers.
enum ThemeText {
    case label, caption, subline, value, title, hero

    var font: Font {
        switch self {
        case .label: return Theme.sans(ThemeTokens.typeLabelSize, .medium, relativeTo: .caption)
        case .caption: return Theme.sans(ThemeTokens.typeCaption, .regular, relativeTo: .caption)
        case .subline: return Theme.sans(ThemeTokens.typeSubline, .regular, relativeTo: .footnote)
        case .value: return Theme.sans(ThemeTokens.typeValue, .regular, relativeTo: .body)
        case .title: return Theme.sans(ThemeTokens.typeTitle, .semibold, relativeTo: .title)
        case .hero: return Theme.sans(ThemeTokens.typeHero, .semibold, relativeTo: .largeTitle)
        }
    }

    var size: Double {
        switch self {
        case .label: return ThemeTokens.typeLabelSize
        case .caption: return ThemeTokens.typeCaption
        case .subline: return ThemeTokens.typeSubline
        case .value: return ThemeTokens.typeValue
        case .title: return ThemeTokens.typeTitle
        case .hero: return ThemeTokens.typeHero
        }
    }

    var color: Color {
        switch self {
        case .label: return Theme.textTertiary
        case .caption, .subline: return Theme.textSecondary
        case .value: return Theme.textBody
        case .title, .hero: return Theme.textPrimary
        }
    }
}

extension View {
    /// A style from the type scale. Small-caps labels are uppercase with the web's tracking; numbers are tabular.
    @ViewBuilder
    func themeText(_ style: ThemeText, color: Color? = nil) -> some View {
        switch style {
        case .label:
            self.font(style.font).textCase(.uppercase).tracking(ThemeTokens.typeLabelTracking * style.size)
                .foregroundStyle(color ?? style.color)
        case .hero, .title:
            self.font(style.font).monospacedDigit().tracking(ThemeTokens.typeNumberTracking * style.size)
                .foregroundStyle(color ?? style.color)
        default:
            self.font(style.font).monospacedDigit().foregroundStyle(color ?? style.color)
        }
    }
}

/// The user's choice in Settings. Dark is the default, whatever the system setting.
enum Appearance: String, CaseIterable, Identifiable {
    case dark, light, system
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dark: return "Dark"
        case .light: return "Light"
        case .system: return "Auto"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
    /// The SF Symbol for the quick toggle beside the gear.
    var symbol: String {
        switch self {
        case .dark: return "moon.stars.fill"
        case .light: return "sun.max.fill"
        case .system: return "circle.lefthalf.filled"
        }
    }
    /// The next mode the quick toggle cycles to: Dark → Light → Auto → Dark, so Auto stays reachable from the one button.
    var next: Appearance {
        switch self {
        case .dark: return .light
        case .light: return .system
        case .system: return .dark
        }
    }
}

extension View {
    /// A List or Form in the app's look: the page colour with its glow with border-coloured hairlines. Rows get `.listRowBackground(Theme.card.opacity(0.5))` where they are declared, because it does not apply from the List.
    func themeList() -> some View {
        scrollContentBackground(.hidden)
            .themePage()
            .listRowSeparatorTint(Theme.border)
    }
}
