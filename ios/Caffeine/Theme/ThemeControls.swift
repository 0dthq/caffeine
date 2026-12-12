import SwiftUI

/// A machine control: an icon over a one-line label on the card colour. A label never breaks inside a word: it shrinks a
/// little first. `destructive` (Exit, Reset, Stop) uses the critical colour and its border so it reads as different.
struct ThemeControlButtonStyle: ButtonStyle {
    var destructive = false

    func makeBody(configuration: Configuration) -> some View { Inner(configuration: configuration, destructive: destructive) }

    private struct Inner: View {
        let configuration: ButtonStyleConfiguration
        let destructive: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Theme.radiusInner, style: .continuous)
            configuration.label
                .labelStyle(ThemeStackedLabelStyle())
                .foregroundStyle(destructive ? Theme.critical : Theme.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 14 * Theme.unit)
                .padding(.horizontal, Theme.unit)
                .background(configuration.isPressed ? Theme.border : Theme.card, in: shape)
                .overlay(shape.strokeBorder(destructive ? Theme.criticalBorder.opacity(0.5) : Theme.borderStrong, lineWidth: 1))
                .opacity(isEnabled ? 1 : 0.5)
                .contentShape(shape)
        }
    }
}

/// Icon above the title, the title on one line.
struct ThemeStackedLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: Theme.unit) {
            configuration.icon.font(Theme.sans(ThemeTokens.typeHeadline, .regular, relativeTo: .headline))
            configuration.title
                .font(Theme.sans(ThemeTokens.typeValue, .medium, relativeTo: .body))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .allowsTightening(true)
        }
    }
}

/// A big solid action: the accent button, or the critical colour for a stop. Full width, one line.
struct ThemePrimaryButtonStyle: ButtonStyle {
    var destructive = false

    func makeBody(configuration: Configuration) -> some View { Inner(configuration: configuration, destructive: destructive) }

    private struct Inner: View {
        let configuration: ButtonStyleConfiguration
        let destructive: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(Theme.sans(ThemeTokens.typeHeadline, .semibold, relativeTo: .headline))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(isEnabled ? (destructive ? Theme.onAccentPill : Color.white) : Theme.textTertiary)
                .frame(maxWidth: .infinity, minHeight: 14 * Theme.unit)
                .background(
                    isEnabled ? (destructive ? Theme.critical : Theme.accentButton).opacity(configuration.isPressed ? 0.85 : 1) : Theme.border,
                    in: RoundedRectangle(cornerRadius: Theme.radiusInner, style: .continuous)
                )
        }
    }
}

/// A readout: a small-caps label over a monospaced value. One line, shrinking a little for a long value like "-241.1".
struct ThemeMetricTile: View {
    let label: String
    let value: String
    var unit: String?
    var large = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.unit) {
            Text(label).themeText(.label).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: Theme.unit) {
                Text(value)
                    .font(Theme.mono(large ? ThemeTokens.typeHero : ThemeTokens.typeTitle, .semibold, relativeTo: large ? .largeTitle : .title))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if let unit { Text(unit).themeText(.subline).lineLimit(1) }
            }
        }
        .themeCard(padding: 3 * Theme.unit)
        .accessibilityElement(children: .combine)
    }
}
