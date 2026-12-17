import SwiftUI
import SwiftData
import CaffeineKit

/// The machine dashboard, laid out like the web's Live page and Rivolt's Now tab: a header with the state and the profile,
/// metric tiles, one primary action and a grid of controls.
struct BrewView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(MachineConnection.self) private var machine
    @Environment(MachineFinder.self) private var finder
    @Environment(ScaleManager.self) private var scale
    @Query(sort: \ShotRecord.startedAt, order: .reverse) private var savedShots: [ShotRecord]
    @Binding var justFinished: ShotRecord?
    @State private var actionMessage: String?
    @State private var actionTone: BrewDashboard.ActionTone = .info
    @State private var busyAction: String?
    @State private var profiles: [ProfileSummary] = []

    init(justFinished: Binding<ShotRecord?>) {
        _justFinished = justFinished
    }

    /// The shot shown under the dashboard: the one that just finished, else the newest saved — so the Brew tab still has your last
    /// shot to look at when the machine is offline (a smart-outlet schedule, say), instead of only a status card.
    private var lastShot: ShotRecord? { justFinished ?? savedShots.first }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 4 * Theme.unit) {
                    machineSection
                    PreheatCard()
                    scaleSection
                    if let shot = lastShot {
                        ThemeSection(title: "Last shot") {
                            NavigationLink(value: shot) { ShotRow(shot: shot) }.buttonStyle(.plain)
                        }
                    }
                }
                .padding(4 * Theme.unit)
            }
            .themePage()
            .navigationTitle("Brew")
            .settingsGear()
            .task(id: machine.state == .connected) {
                if machine.state == .connected, let c = settings.machineClient { profiles = (try? await c.profiles()) ?? [] }
            }
            .navigationDestination(for: ShotRecord.self) { ShotDetailView(shot: $0) }
        }
    }

    /// What the machine card shows: the live status, or before the first one an idle card with its buttons waiting.
    static func card(live: MachineStatus?, actionBusy: Bool) -> (status: MachineStatus, busy: Bool) {
        (live ?? MachineStatus(state: "idle"), actionBusy || live == nil)
    }

    @ViewBuilder private var machineSection: some View {
        switch machine.state {
        case .connected:
            // The machine card shows at once. Until the first live status arrives it is an idle card with nothing read yet,
            // and its buttons wait (busy) so nothing is sent on a guess.
            let shown = Self.card(live: machine.status, actionBusy: busyAction != nil)
            let preheating = PreheatState.isPreheating(lastSent: settings.lastPreheatSent, temperature: machine.status?.sensors.t)
            BrewDashboard(status: shown.status, profiles: profiles, samples: machine.liveSamples,
                          busy: shown.busy, message: actionMessage, messageTone: actionTone, preheating: preheating,
                          dose: settings.defaultDose,
                          lastPeak: (justFinished ?? savedShots.first)?.metrics.peakPressure,
                          onAction: { action in Task { await run(action) } }, onLoad: { id in Task { await load(id) } })
        case .connecting:
            notice("Connecting to \(settings.machineAddress)…", icon: "antenna.radiowaves.left.and.right")
        case let .failed(reason):
            MachineSetupCard(headline: "Can't reach your machine", detail: reason, searching: finder.isSearching) { Task { await finder.search(attempts: 1) } }
        case .idle:
            if settings.machineURL == nil || finder.isSearching {
                MachineSetupCard(headline: "Set up your machine", detail: finder.message, searching: finder.isSearching) { Task { await finder.search(attempts: 1) } }
            } else {
                notice("Machine offline", icon: "powersleep")
            }
        }
    }

    private func notice(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .themeText(.value)
            .themeCard()
    }

    private func run(_ action: String) async {
        busyAction = action
        defer { busyAction = nil }
        do {
            try await settings.send(action)
            // Confirm the actions whose effect the machine answers silently; Start/Stop speak for themselves on screen.
            if let note = Self.confirmation(for: action) {
                withAnimation { actionMessage = note; actionTone = .success }
                clearMessage(after: 8, matching: note)
            } else {
                actionMessage = nil
            }
        } catch {
            withAnimation {
                actionMessage = "Couldn't reach your machine — the \(action) didn't go through."
                actionTone = .error
            }
        }
    }

    /// A short, positive line for an action whose effect the screen can't show. Only preheat qualifies: the group heats
    /// silently over minutes. Tare and Purge are instant and already acked by the haptic, so they get no flame-lit line.
    private static func confirmation(for action: String) -> String? {
        action == "preheat" ? "Preheating — the group warms up over the next few minutes." : nil
    }

    /// Clears a confirmation after a beat, but only if it's still the one we set (a newer action wins).
    private func clearMessage(after seconds: Double, matching note: String) {
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            if actionMessage == note { withAnimation { actionMessage = nil } }
        }
    }

    private func load(_ id: String?) async {
        guard let id, let client = settings.machineClient else { return }
        busyAction = "load"
        defer { busyAction = nil }
        do {
            try await client.load(id: id)
            actionMessage = nil
        } catch {
            withAnimation { actionMessage = "Couldn't load that profile: \(error.localizedDescription)"; actionTone = .error }
        }
    }

    @ViewBuilder private var scaleSection: some View {
        // Only shown on Brew when you have a scale — connected, or paired and currently offline. With none paired the section is
        // hidden (pair one from Settings → Bluetooth scale), so Brew isn't cluttered with a connect prompt you don't need.
        if scale.isConnected || settings.scaleIdentifier != nil {
        ThemeSection(title: "Scale") {
            if scale.isConnected {
                HStack(alignment: .firstTextBaseline) {
                    Text(String(format: "%.1f g", scale.reading?.grams ?? 0))
                        .font(Theme.mono(ThemeTokens.typeHero, .semibold, relativeTo: .largeTitle))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Spacer()
                    Text(String(format: "%.1f g/s", scale.recorder.flow))
                        .themeText(.value)
                }
                if scale.isBrewing {
                    ShotChart(samples: scale.recorder.samples, live: scale.isBrewing)
                    Button { BrewDashboard.haptic(for: "stop"); scale.stopShot() } label: { Label("Stop shot", systemImage: "stop.fill") }
                        .buttonStyle(ThemePrimaryButtonStyle(destructive: true))
                } else {
                    HStack(spacing: 2 * Theme.unit) {
                        Button { scale.tare() } label: { Label("Tare", systemImage: "scalemass") }
                            .buttonStyle(ThemeControlButtonStyle())
                        Button { BrewDashboard.haptic(for: "start"); scale.startShot() } label: { Label("Start shot", systemImage: "play.fill") }
                            .buttonStyle(ThemeControlButtonStyle())
                    }
                    Text("The shot starts by itself when coffee reaches the cup, and stops when it ends.").themeText(.subline)
                }
            } else {
                NavigationLink { ScalePickerView() } label: {
                    HStack {
                        Text("Connect a Decent Scale or Bookoo").themeText(.value, color: Theme.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right").themeText(.caption)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        }
    }
}

/// The pre-warm card on Brew. The phone can't wake the machine, so this surfaces the next scheduled warm-up reminder and, while the
/// group is heating, a live "Preheating" badge — tappable through to the reminder schedule (which otherwise is buried in Settings).
/// The schedule, next-trigger and preheating-badge logic all already existed; this is the home the feature was missing.
struct PreheatCard: View {
    @Environment(Notifications.self) private var notifications
    @Environment(AppSettings.self) private var settings
    @Environment(MachineConnection.self) private var machine

    var body: some View {
        // Re-evaluates every 30 s so the "Preheating" badge clears when the cycle ends and the next time stays current.
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let temp = machine.status?.sensors.t
            let preheating = PreheatState.isPreheating(lastSent: settings.lastPreheatSent, temperature: temp, now: now)
            NavigationLink { PreheatRemindersView() } label: {
                PreheatCardBody(preheating: preheating, temp: temp, next: notifications.nextPreheat(after: now))
            }
            .buttonStyle(.plain)
        }
    }
}

/// The pre-warm card's visual, taking plain values so every state (preheating, scheduled, unscheduled) renders without the environment.
struct PreheatCardBody: View {
    let preheating: Bool
    let temp: Double?
    let next: Date?

    var body: some View {
        ThemeSection(title: "Warm-up") {
            HStack(spacing: 3 * Theme.unit) {
                Image(systemName: "flame.fill")
                    .imageScale(.large)
                    .foregroundStyle(preheating ? Theme.accent : Theme.textSecondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    if preheating {
                        HStack(spacing: 2 * Theme.unit) {
                            Text("Preheating").themeText(.value, color: Theme.textPrimary)
                            ThemePill(text: "Warming", tone: .live, oneLine: true)
                        }
                        Text(temp.map { String(format: "Group %.0f° · ready at %.0f°", $0, PreheatState.readyTemperature) } ?? "Warming the group up")
                            .themeText(.caption)
                    } else if let next {
                        Text("Next warm-up").themeText(.value, color: Theme.textPrimary)
                        Text(next.formatted(.dateTime.weekday(.wide).hour().minute())).themeText(.caption)
                    } else {
                        Text("Schedule a warm-up").themeText(.value, color: Theme.textPrimary)
                        Text("Get a reminder to pre-warm the machine before you brew").themeText(.caption)
                    }
                }
                Spacer(minLength: 2 * Theme.unit)
                Image(systemName: "chevron.right").themeText(.caption)
            }
            .contentShape(Rectangle())
        }
    }
}

struct ScalePickerView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ScaleManager.self) private var scale
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            switch scale.state {
            case .off:
                Text("Turn on Bluetooth to connect a scale.")
            case .unauthorized:
                Text("Caffeine needs Bluetooth permission. You can allow it in the Settings app.")
            case let .connecting(name):
                Label("Connecting to \(name)…", systemImage: "dot.radiowaves.left.and.right")
            case let .connected(name):
                Label("Connected to \(name)", systemImage: "checkmark.circle")
                Button("Disconnect", role: .destructive) {
                    scale.disconnect()
                    settings.scaleIdentifier = nil
                }
            case .idle, .scanning:
                Section {
                    ForEach(scale.found) { item in
                        Button(item.name) {
                            settings.scaleIdentifier = item.id.uuidString
                            scale.connect(item)
                        }
                    }
                    if scale.state == .scanning {
                        Label("Looking for scales…", systemImage: "magnifyingglass")
                    } else {
                        Button("Look for scales") { scale.scan() }
                    }
                } footer: {
                    Text("Wake the scale and keep it close to the phone. Caffeine works with the Decent Scale and Bookoo Themis scales.")
                }
            }
        }
        .navigationTitle("Scale")
        .onAppear {
            scale.activate()
            if !scale.isConnected { scale.scan() }
        }
    }
}

/// The first thing a new user sees: find the machine on this Wi-Fi, or type its address in Settings.
struct MachineSetupCard: View {
    static let findTitle = "Find my machine"
    static let hint = "Or enter its IP address in Settings, from the gear at the top right."
    let headline: String
    var detail: String?
    var searching = false
    var onFind: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 3 * Theme.unit) {
            Label(headline, systemImage: "cup.and.saucer").themeText(.value, color: Theme.textPrimary)
            if let detail, !detail.isEmpty, !searching { Text(detail).themeText(.caption) }
            Button(action: onFind) {
                Text(searching ? "Looking on this Wi-Fi…" : Self.findTitle)
            }
            .buttonStyle(ThemePrimaryButtonStyle())
            .disabled(searching)
            Text(Self.hint).themeText(.caption)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard()
    }
}
