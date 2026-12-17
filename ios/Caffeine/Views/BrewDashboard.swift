import SwiftUI
import CaffeineKit
import UIKit

/// The connected Brew screen: a header with the state and the profile, metric tiles, one primary action and a grid of controls.
/// It takes plain values so a test can render it at any width.
struct BrewDashboard: View {
    let status: MachineStatus
    let profiles: [ProfileSummary]
    let samples: [ShotSample]
    let busy: Bool
    let message: String?
    var messageTone: ActionTone = .info
    /// The group is warming after a Preheat: lights the Preheat control so the slow, invisible action reads as working.
    var preheating = false
    var dose: Double = 0
    /// Peak pressure of the last finished shot, shown while the machine is idle (the machine's own weight reading is shown as sent).
    var lastPeak: Double? = nil
    let onAction: (String) -> Void
    let onLoad: (String) -> Void

    /// What the main button does: Start, or Stop (in the critical colour) while the machine is extracting.
    struct Primary: Equatable {
        let title: String, action: String, icon: String, destructive: Bool
    }

    struct Control: Equatable {
        let title: String, action: String, icon: String, destructive: Bool
        /// Lit in the accent colour because its effect is in progress (e.g. the group is warming after Preheat).
        var active = false
    }

    /// How the action line under the controls reads: a neutral note, a green-lit success, or a critical error.
    enum ActionTone { case info, success, error }

    static func primary(for s: MachineStatus) -> Primary {
        s.extracting ? Primary(title: "Stop", action: "stop", icon: "stop.fill", destructive: true)
                     : Primary(title: "Start", action: "start", icon: "play.fill", destructive: false)
    }

    /// The grid under the main button. Reset and Exit are destructive; the web gates on the machine's own `extracting` flag.
    /// `preheating` lights the Preheat control (and fills its flame) while the group is warming, so a tap that can't otherwise
    /// be seen — the machine heats silently over minutes — shows right where the finger landed.
    static func controls(for s: MachineStatus, preheating: Bool = false) -> [Control] {
        if s.extracting { return [Control(title: "Continue", action: "continue", icon: "forward.fill", destructive: false)] }
        return [
            Control(title: "Tare", action: "tare", icon: "scalemass.fill", destructive: false),
            Control(title: "Preheat", action: "preheat", icon: preheating ? "flame.fill" : "flame", destructive: false, active: preheating),
            Control(title: "Purge", action: "purge", icon: "drop.fill", destructive: false),
            Control(title: "Raise", action: "home", icon: "arrow.up.to.line", destructive: false),
            Control(title: "Reset", action: "reset", icon: "arrow.counterclockwise", destructive: true),
            Control(title: "Exit", action: "abort", icon: "xmark", destructive: true),
        ]
    }

    var body: some View {
        VStack(spacing: 4 * Theme.unit) {
            header
            // While brewing, Stop sits right under the header so it never scrolls away below the graph.
            if status.extracting { primaryButton }
            if !samples.isEmpty { ShotChart(samples: samples, height: status.extracting ? 260 : 300, stages: [], ghost: [], live: status.extracting).themeCard() }
            metrics
            if !status.extracting { primaryButton }
            controlsView
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 3 * Theme.unit) {
            BrewStatusStrip(phase: MachinePhase.label(for: status.state ?? "idle"), temp: status.sensors.t, live: true)
            profileRow
        }
        .themeHero(live: status.extracting ? .charging : .none)
    }

    /// Dose, ratio and peak pressure for the shot in progress; "–" where unknown.
    /// When no shot is being drawn, the last shot's peak stands in, as the weight does.
    static func facts(dose: Double, weight: Double, samples: [ShotSample], lastPeak: Double? = nil) -> BrewFacts {
        BrewFacts(doseGrams: dose, weight: weight, peakBar: samples.compactMap(\.p).max() ?? lastPeak)
    }

    /// Every control tap gives a tap back, so an action that the machine answers silently (Preheat, Tare, Purge) still feels
    /// like it registered: a firm knock for the heavy ones (Stop, Reset, Exit), a light tap for the rest.
    static func haptic(for action: String) {
        switch action {
        case "stop", "reset", "abort": UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        default: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private var loadedID: String? {
        profiles.first { $0.name.caseInsensitiveCompare(status.loadedProfile ?? "") == .orderedSame }?.id
    }

    @ViewBuilder private var profileRow: some View {
        let loaded = status.loadedProfile ?? ""
        if profiles.isEmpty || status.extracting {
            if !loaded.isEmpty { Text(loaded).themeText(.value).lineLimit(2) }
        } else {
            Menu {
                ForEach(profiles) { p in
                    Button { if p.id != loadedID { onLoad(p.id) } } label: {
                        if p.id == loadedID { Label(p.name, systemImage: "checkmark") } else { Text(p.name) }
                    }
                }
            } label: {
                HStack(spacing: 2 * Theme.unit) {
                    Text(loaded.isEmpty ? "Choose a profile" : loaded)
                        .themeText(.value, color: Theme.textPrimary)
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").themeText(.caption)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 3 * Theme.unit)
                .frame(minHeight: 11 * Theme.unit)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radiusInner, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.radiusInner, style: .continuous).strokeBorder(Theme.borderStrong, lineWidth: 1))
            }
            .disabled(busy)
            .accessibilityLabel("Profile, \(loaded.isEmpty ? "none" : loaded)")
        }
    }

    // MARK: Metrics

    private var metrics: some View {
        let facts = Self.facts(dose: dose, weight: status.sensors.w ?? 0, samples: samples, lastPeak: status.extracting ? nil : lastPeak)
        return VStack(spacing: 2 * Theme.unit) {
            ThemeMetricTile(label: "Weight", value: Self.format(status.sensors.w), unit: "g", large: true)
            HStack(alignment: .top, spacing: 2 * Theme.unit) {
                if status.extracting {
                    // While the shot runs, the live machine numbers are what matters — pressure (to pull to), flow, and group temp.
                    ThemeMetricTile(label: "Pressure", value: Self.format(status.sensors.p), unit: "bar")
                    ThemeMetricTile(label: "Flow", value: Self.format(status.sensors.f), unit: "ml/s")
                    ThemeMetricTile(label: "Temp", value: Self.format(status.sensors.t), unit: "°")
                } else {
                    ThemeMetricTile(label: "Dose", value: Self.format(facts.dose), unit: "g")
                    ThemeMetricTile(label: "Ratio", value: facts.ratio.map { String(format: "1:%.1f", $0) } ?? "–")
                    ThemeMetricTile(label: "Peak", value: Self.format(facts.peakBar), unit: "bar")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    static func format(_ value: Double?) -> String { value.map { String(format: "%.1f", $0) } ?? "–" }

    // MARK: Controls

    private var primaryButton: some View {
        let primary = Self.primary(for: status)
        return Button { Self.haptic(for: primary.action); onAction(primary.action) } label: { Label(primary.title, systemImage: primary.icon) }
            .buttonStyle(ThemePrimaryButtonStyle(destructive: primary.destructive))
            .disabled(busy)
    }

    private var controlsView: some View {
        VStack(spacing: 3 * Theme.unit) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2 * Theme.unit), count: 3), spacing: 2 * Theme.unit) {
                ForEach(Self.controls(for: status, preheating: preheating), id: \.action) { c in
                    Button { Self.haptic(for: c.action); onAction(c.action) } label: { Label(c.title, systemImage: c.icon) }
                        .buttonStyle(ThemeControlButtonStyle(destructive: c.destructive, active: c.active))
                        .disabled(busy)
                }
            }
            if let message {
                Group {
                    switch messageTone {
                    case .error: Label(message, systemImage: "exclamationmark.triangle.fill").themeText(.subline, color: Theme.critical)
                    case .success: Label(message, systemImage: "flame.fill").themeText(.subline, color: Theme.accent)
                    case .info: Text(message).themeText(.subline)
                    }
                }
                .labelStyle(.titleAndIcon)
                .transition(.opacity)
            }
            Text("Shots are saved on this phone when they finish.").themeText(.subline)
        }
    }
}

/// One line: a dot, the phase, `· temp°`, and the Live pill at the trailing edge. It never wraps.
struct BrewStatusStrip: View {
    let phase: String
    let temp: Double?
    var live = true

    var body: some View {
        HStack(spacing: 2 * Theme.unit) {
            Circle().fill(Theme.accent).frame(width: 2 * Theme.unit, height: 2 * Theme.unit).accessibilityHidden(true)
            Text(phase + (temp.map { String(format: " · %.0f°", $0) } ?? ""))
                .themeText(.title)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 2 * Theme.unit)
            if live { ThemePill(text: "Live", tone: .live, oneLine: true) }
        }
        .frame(minHeight: 10 * Theme.unit)
        .accessibilityElement(children: .combine)
    }
}
