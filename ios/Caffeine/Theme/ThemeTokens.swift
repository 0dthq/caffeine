// Generated from ios/Design/tokens.json by ios/Design/generate_theme.py. Do not edit by hand:
// edit tokens.json, then run the script. ThemeTokensTests checks the two agree.
import Foundation

enum ThemeTokens {
    /// sRGB as hex with an alpha, as tokens.json carries it.
    struct Rgba: Equatable {
        let hex: UInt32
        let alpha: Double
        init(_ hex: UInt32, _ alpha: Double = 1) { self.hex = hex; self.alpha = alpha }
    }

    /// A colour in dark and in light.
    struct Pair: Equatable {
        let dark: Rgba
        let light: Rgba
    }

    // MARK: Roles (semantic colours)
    static let background = Pair(dark: Rgba(0x100C0A, 1), light: Rgba(0xF6EFE4, 1))
    static let card = Pair(dark: Rgba(0x19120F, 1), light: Rgba(0xFFFFFF, 1))
    static let cardSecondary = Pair(dark: Rgba(0x1C1613, 1), light: Rgba(0xEFE5D6, 1))
    static let border = Pair(dark: Rgba(0x2A211C, 1), light: Rgba(0xE3D6C4, 1))
    static let borderStrong = Pair(dark: Rgba(0x2A221D, 1), light: Rgba(0xD9C7B0, 1))
    static let textTitle = Pair(dark: Rgba(0xFFFFFF, 1), light: Rgba(0x2A1F16, 1))
    static let textPrimary = Pair(dark: Rgba(0xF2E9E2, 1), light: Rgba(0x2A1F16, 1))
    static let textBody = Pair(dark: Rgba(0xD9CCC1, 1), light: Rgba(0x4A3B2E, 1))
    static let textSecondary = Pair(dark: Rgba(0x9A8577, 1), light: Rgba(0x6E5A49, 1))
    static let textTertiary = Pair(dark: Rgba(0x8A7566, 1), light: Rgba(0x7D5F47, 1))
    static let accent = Pair(dark: Rgba(0xF6A04A, 1), light: Rgba(0xC8742A, 1))
    static let accentFill = Pair(dark: Rgba(0xF6A04A, 1), light: Rgba(0xC8742A, 1))
    static let accentButton = Pair(dark: Rgba(0xC8742A, 1), light: Rgba(0xC8742A, 1))
    static let estimate = Pair(dark: Rgba(0xF6A04A, 1), light: Rgba(0xC8742A, 1))
    static let estimateFill = Pair(dark: Rgba(0xF6A04A, 1), light: Rgba(0xC8742A, 1))
    static let critical = Pair(dark: Rgba(0xE0785F, 1), light: Rgba(0x9E4234, 1))
    static let criticalBorder = Pair(dark: Rgba(0xBE4632, 0.5), light: Rgba(0xD9B8A8, 1))
    static let edge = Pair(dark: Rgba(0xFFFFFF, 0.07), light: Rgba(0xFFFFFF, 0.9))
    static let criticalFill = Pair(dark: Rgba(0xBE4632, 0.16), light: Rgba(0xEFE5D6, 1))

    /// Every role by its tokens.json name, for the drift test.
    static let allRoles: [String: Pair] = [
        "background": background,
        "card": card,
        "cardSecondary": cardSecondary,
        "border": border,
        "borderStrong": borderStrong,
        "textTitle": textTitle,
        "textPrimary": textPrimary,
        "textBody": textBody,
        "textSecondary": textSecondary,
        "textTertiary": textTertiary,
        "accent": accent,
        "accentFill": accentFill,
        "accentButton": accentButton,
        "estimate": estimate,
        "estimateFill": estimateFill,
        "critical": critical,
        "criticalBorder": criticalBorder,
        "edge": edge,
        "criticalFill": criticalFill,
    ]

    // MARK: Literals (glows, gauge gradients, shadows, chart colours)
    static let bar = Pair(dark: Rgba(0x100C0A, 1), light: Rgba(0xF6EFE4, 1))
    static let heroTint = Pair(dark: Rgba(0xF08A3C, 0.13), light: Rgba(0xC8742A, 0.12))
    static let heroTintDriving = Pair(dark: Rgba(0xF6A04A, 0.13), light: Rgba(0xC8742A, 0.12))
    static let pageGlow = Pair(dark: Rgba(0x3A2418, 0.35), light: Rgba(0xF2D9B8, 0.5))
    static let cardSheen = Pair(dark: Rgba(0xFFFFFF, 0.03), light: Rgba(0xFFFFFF, 0.7))
    static let cardShadowNear = Pair(dark: Rgba(0x000000, 0.45), light: Rgba(0x785028, 0.07))
    static let cardShadowFar = Pair(dark: Rgba(0x000000, 0.5), light: Rgba(0x785028, 0.22))
    static let glowChargingBorder = Pair(dark: Rgba(0xF08A3C, 0.42), light: Rgba(0xC8742A, 0.5))
    static let glowChargingRing = Pair(dark: Rgba(0xF08A3C, 0.16), light: Rgba(0xC8742A, 0.18))
    static let glowChargingHalo = Pair(dark: Rgba(0xF08A3C, 0.4), light: Rgba(0xC8742A, 0.45))
    static let glowDrivingBorder = Pair(dark: Rgba(0xF6A04A, 0.42), light: Rgba(0xC8742A, 0.5))
    static let glowDrivingRing = Pair(dark: Rgba(0xF6A04A, 0.16), light: Rgba(0xC8742A, 0.18))
    static let glowDrivingHalo = Pair(dark: Rgba(0xF6A04A, 0.4), light: Rgba(0xC8742A, 0.45))
    static let chartPressure = Pair(dark: Rgba(0xF6A04A, 1), light: Rgba(0xC8742A, 1))
    static let chartFlow = Pair(dark: Rgba(0x5FB0C9, 1), light: Rgba(0x2C7893, 1))
    static let chartWeight = Pair(dark: Rgba(0x7FBA6B, 1), light: Rgba(0x3F7D2E, 1))
    static let chartTemp = Pair(dark: Rgba(0xD98C7A, 1), light: Rgba(0xB5563F, 1))
    static let liveFill = Pair(dark: Rgba(0xF08A3C, 0.18), light: Rgba(0xC8742A, 1))
    static let liveBorder = Pair(dark: Rgba(0xF08A3C, 0.4), light: Rgba(0xC8742A, 1))
    static let liveText = Pair(dark: Rgba(0xF6A04A, 1), light: Rgba(0xFFFFFF, 1))

    static let allLiterals: [String: Pair] = [
        "bar": bar,
        "heroTint": heroTint,
        "heroTintDriving": heroTintDriving,
        "pageGlow": pageGlow,
        "cardSheen": cardSheen,
        "cardShadowNear": cardShadowNear,
        "cardShadowFar": cardShadowFar,
        "glowChargingBorder": glowChargingBorder,
        "glowChargingRing": glowChargingRing,
        "glowChargingHalo": glowChargingHalo,
        "glowDrivingBorder": glowDrivingBorder,
        "glowDrivingRing": glowDrivingRing,
        "glowDrivingHalo": glowDrivingHalo,
        "chartPressure": chartPressure,
        "chartFlow": chartFlow,
        "chartWeight": chartWeight,
        "chartTemp": chartTemp,
        "liveFill": liveFill,
        "liveBorder": liveBorder,
        "liveText": liveText,
    ]

    // MARK: Scalars (points; milliseconds for motion; em for tracking)
    static let typeCaption: Double = 11
    static let typeChartAxis: Double = 11
    static let typeSubline: Double = 12
    static let typeValue: Double = 14
    static let typeHeadline: Double = 20
    static let typeTitle: Double = 24
    static let typeHero: Double = 36
    static let typeLabelSize: Double = 11
    static let typeLabelTracking: Double = 0.09
    static let typeLabelWeight: Double = 500
    static let typeNumberTracking: Double = -0.012
    static let spaceUnit: Double = 4
    static let radiusCard: Double = 16
    static let radiusInner: Double = 12
    static let motionMs: Double = 200
    static let tabBarMinHeight: Double = 56
    static let tabBarIcon: Double = 22
    static let tabBarIconStroke: Double = 1.8

    static let allScalars: [String: Double] = [
        "type.caption": typeCaption,
        "type.chartAxis": typeChartAxis,
        "type.subline": typeSubline,
        "type.value": typeValue,
        "type.headline": typeHeadline,
        "type.title": typeTitle,
        "type.hero": typeHero,
        "type.labelSize": typeLabelSize,
        "type.labelTracking": typeLabelTracking,
        "type.labelWeight": typeLabelWeight,
        "type.numberTracking": typeNumberTracking,
        "space.unit": spaceUnit,
        "radius.card": radiusCard,
        "radius.inner": radiusInner,
        "motion.ms": motionMs,
        "tabBar.minHeight": tabBarMinHeight,
        "tabBar.icon": tabBarIcon,
        "tabBar.iconStroke": tabBarIconStroke,
    ]

    // MARK: Tab bar icons (SVG path data in a 24 x 24 box, stroked)
    static let iconStroke: Double = 1.8
    static let iconPaths: [String: [String]] = [
        "now": ["M4 15a8 8 0 1 1 16 0", "M12 15l4-5", "circle 12 15 1"],
        "activity": ["circle 5 6 1.5", "circle 5 12 1.5", "circle 5 18 1.5", "M9 6h11M9 12h11M9 18h11"],
        "money": ["M6 3h12v18l-3-2-3 2-3-2-3 2z", "M9 8h6M9 12h6M9 16h3"],
        "plan": ["M12 21s-6-5.3-6-10a6 6 0 0 1 12 0c0 4.7-6 10-6 10z", "circle 12 11 2"],
        "truck": ["M3 16V8h11v8M14 11h4l3 3v2h-7", "circle 7 17 2", "circle 17 17 2"],
    ]
}
