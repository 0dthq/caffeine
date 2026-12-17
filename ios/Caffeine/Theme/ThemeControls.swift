import SwiftUI

/// A machine control: a small icon beside a one-line label on the card colour. A label never breaks inside a word: it
/// shrinks a little first. `destructive` (Exit, Reset, Stop) uses the critical colour and its border so it reads as different.
struct ThemeControlButtonStyle: ButtonStyle {
    var destructive = false
    /// The control's effect is in progress: tint it accent and give it an accent edge (e.g. Preheat while the group warms).
    var active = false

    func makeBody(configuration: Configuration) -> some View { Inner(configuration: configuration, destructive: destructive, active: active) }

    private struct Inner: View {
        let configuration: ButtonStyleConfiguration
        let destructive: Bool
        let active: Bool
        @Environment(\.isEnabled) private var isEnabled

        private var tint: Color { destructive ? Theme.critical : active ? Theme.accent : Theme.textPrimary }
        private var edge: Color { destructive ? Theme.criticalBorder.opacity(0.5) : active ? Theme.accent.opacity(0.6) : Theme.border }

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Theme.radiusInner, style: .continuous)
            configuration.label
                .labelStyle(ThemeControlLabelStyle())
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity, minHeight: 12 * Theme.unit)
                .padding(.horizontal, Theme.unit)
                .background { ThemeRaisedSurface(shape: shape, pressed: configuration.isPressed, border: edge) }
                .opacity(isEnabled ? 1 : 0.5)
                .contentShape(shape)
        }
    }
}

/// A raised tile surface shared by the controls: the card's depth language — a soft drop shadow, the card fill, a top-down sheen and a
/// 1 px top-edge highlight — that sinks (shadow off, a touch darker) while pressed, so a tap reads as a physical press.
struct ThemeRaisedSurface: View {
    let shape: RoundedRectangle
    let pressed: Bool
    var border: Color = Theme.border

    var body: some View {
        ZStack {
            if !pressed {
                shape.outerShadow(Theme.cardShadowFar, blur: 6, y: 5)
                shape.outerShadow(Theme.cardShadowNear, blur: 1, y: 1)
            }
            shape.fill(pressed ? Theme.cardSecondary : Theme.card)
            shape.fill(LinearGradient(colors: [Theme.cardSheen, .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.6)))
            VStack(spacing: 0) {
                Rectangle().fill(Theme.edge).frame(height: 1)
                Spacer(minLength: 0)
            }
            .clipShape(shape)
            shape.strokeBorder(border, lineWidth: 1)
        }
    }
}

/// A small icon just left of the title, both on one line. The icon is sized to the text so it sits with it rather than
/// dominating; the title shrinks a little before it would ever wrap.
struct ThemeControlLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 1.5 * Theme.unit) {
            configuration.icon
                .font(Theme.sans(ThemeTokens.typeValue, .regular, relativeTo: .body))
                .imageScale(.small)
            configuration.title
                .font(Theme.sans(ThemeTokens.typeValue, .medium, relativeTo: .body))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .allowsTightening(true)
        }
    }
}

/// A big solid action: the accent button, or a calm tonal brick for a stop (smaller, so it never shouts). Full width, one line.
struct ThemePrimaryButtonStyle: ButtonStyle {
    var destructive = false

    func makeBody(configuration: Configuration) -> some View { Inner(configuration: configuration, destructive: destructive) }

    private struct Inner: View {
        let configuration: ButtonStyleConfiguration
        let destructive: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Theme.radiusInner, style: .continuous)
            if destructive {
                configuration.label
                    .font(Theme.sans(ThemeTokens.typeValue, .semibold, relativeTo: .body))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(isEnabled ? Theme.critical : Theme.textTertiary)
                    .frame(maxWidth: .infinity, minHeight: 11 * Theme.unit)
                    .background {
                        ZStack {
                            if isEnabled && !configuration.isPressed { shape.outerShadow(Theme.cardShadowNear, blur: 2, y: 2) }
                            shape.fill(isEnabled ? Theme.criticalFill.opacity(configuration.isPressed ? 0.7 : 1) : Theme.border)
                            shape.fill(LinearGradient(colors: [Theme.cardSheen, .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.6)))
                            shape.strokeBorder(isEnabled ? Theme.criticalBorder : Theme.border, lineWidth: 1)
                        }
                    }
                    .contentShape(shape)
            } else {
                configuration.label
                    .font(Theme.sans(ThemeTokens.typeHeadline, .semibold, relativeTo: .headline))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(isEnabled ? Color.white : Theme.textTertiary)
                    .frame(maxWidth: .infinity, minHeight: 14 * Theme.unit)
                    .background {
                        ZStack {
                            // A soft accent-tinted drop (CSS-like box-shadow) lifts the primary off the page; it drops away on press.
                            if isEnabled && !configuration.isPressed { shape.outerShadow(Theme.accentButton.opacity(0.4), blur: 10, y: 6) }
                            if isEnabled {
                                // Solid accent base (so it reads as the accent button), a white top-sheen and a soft bottom shade give it a
                                // rounded, pressable surface. Both gradients clear well before the vertical middle, so the body stays true accent.
                                shape.fill(Theme.accentButton)
                                shape.fill(LinearGradient(colors: [Color.white.opacity(0.22), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.42)))
                                shape.fill(LinearGradient(colors: [.clear, Color.black.opacity(0.1)], startPoint: UnitPoint(x: 0.5, y: 0.62), endPoint: .bottom))
                            } else {
                                shape.fill(Theme.border)
                            }
                        }
                        .brightness(configuration.isPressed ? -0.05 : 0)
                    }
                    .contentShape(shape)
            }
        }
    }
}

/// A readout: a small-caps label over a monospaced value. One line, shrinking a little for a long value like "-241.1".
struct ThemeMetricTile: View {
    let label: String
    let value: String
    var unit: String?
    var large = false
    /// For four tiles in one row: a smaller value that fits without shrinking, so every value in the row is the same size.
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.unit) {
            Text(label).themeText(.label).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: Theme.unit) {
                Text(value)
                    .font(Theme.mono(large ? ThemeTokens.typeHero : compact ? 16 : ThemeTokens.typeTitle, .semibold, relativeTo: large ? .largeTitle : .title))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if let unit { Text(unit).themeText(.subline).lineLimit(1) }
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .themeCard(padding: 3 * Theme.unit)
        .accessibilityElement(children: .combine)
    }
}
