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
    @Binding var justFinished: ShotRecord?
    @State private var actionMessage: String?
    @State private var busyAction: String?
    @State private var profiles: [ProfileSummary] = []

    init(justFinished: Binding<ShotRecord?>) {
        _justFinished = justFinished
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 4 * Theme.unit) {
                    machineSection
                    scaleSection
                    if let shot = justFinished {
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

    @ViewBuilder private var machineSection: some View {
        switch machine.state {
        case .connected:
            if let s = machine.status {
                header(for: s)
                metrics(for: s)
                if !machine.liveSamples.isEmpty { ShotChart(samples: machine.liveSamples).themeCard() }
                controls(for: s)
            } else {
                notice("Connected. Waiting for the machine…", icon: "antenna.radiowaves.left.and.right")
            }
        case .connecting:
            notice("Connecting to \(settings.machineAddress)…", icon: "antenna.radiowaves.left.and.right")
        case let .failed(reason):
            notice(reason, icon: "exclamationmark.triangle")
        case .idle:
            if finder.isSearching {
                notice("Looking for your machine on this Wi-Fi…", icon: "magnifyingglass")
            } else if settings.machineURL == nil {
                notice(finder.message ?? "Find your Meticulous machine in Settings.", icon: "magnifyingglass")
            } else {
                notice("Not connected", icon: "bolt.horizontal.circle")
            }
        }
    }

    private func notice(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .themeText(.value)
            .themeCard()
    }

    /// The state and the loaded profile: one profile picker, here at the top.
    private func header(for s: MachineStatus) -> some View {
        VStack(alignment: .leading, spacing: 3 * Theme.unit) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: Theme.unit) {
                    Text("Meticulous").themeText(.label)
                    Text(MachinePhase.label(for: s.state ?? "idle"))
                        .themeText(.title)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 2 * Theme.unit)
                ThemePill(text: s.extracting ? "Brewing" : "Live", tone: .live, oneLine: true)
            }
            profileRow(for: s)
        }
        .themeHero(live: s.extracting ? .charging : .none)
    }

    @ViewBuilder private func profileRow(for s: MachineStatus) -> some View {
        let loaded = s.loadedProfile ?? ""
        if profiles.isEmpty || s.extracting {
            if !loaded.isEmpty {
                Text(loaded).themeText(.value).lineLimit(2)
            }
        } else {
            Menu {
                ForEach(profiles) { p in
                    Button { Task { await load(p.id) } } label: {
                        if p.id == loadedID(s) { Label(p.name, systemImage: "checkmark") } else { Text(p.name) }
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
            .disabled(busyAction != nil)
            .accessibilityLabel("Profile, \(loaded.isEmpty ? "none" : loaded)")
        }
    }

    private func metrics(for s: MachineStatus) -> some View {
        VStack(spacing: 2 * Theme.unit) {
            ThemeMetricTile(label: "Weight", value: format(s.sensors.w), unit: "g", large: true)
            // Four equal tiles: the values are monospaced and shrink a little before they would wrap, so they fit an iPhone SE.
            HStack(spacing: 2 * Theme.unit) {
                ThemeMetricTile(label: "bar", value: format(s.sensors.p))
                ThemeMetricTile(label: "ml/s", value: format(s.sensors.f))
                ThemeMetricTile(label: "g/s", value: format(s.sensors.g))
                ThemeMetricTile(label: "°C", value: format(s.sensors.t))
            }
        }
    }

    private func format(_ value: Double?) -> String { value.map { String(format: "%.1f", $0) } ?? "–" }

    /// Start (or Stop), then a grid of the other buttons the web's Live page has.
    @ViewBuilder private func controls(for s: MachineStatus) -> some View {
        // The web gates on the machine's own flag: right after a profile load the state is "brewing" but nothing is extracting yet.
        VStack(spacing: 3 * Theme.unit) {
            if s.extracting {
                primary("Stop", "stop", "stop.fill", destructive: true)
                controlGrid([("Continue", "continue", "forward.fill", false)])
            } else {
                primary("Start", "start", "play.fill")
                controlGrid([
                    ("Tare", "tare", "scalemass", false),
                    ("Preheat", "preheat", "flame", false),
                    ("Purge", "purge", "drop", false),
                    ("Raise", "home", "arrow.up.to.line", false),
                    ("Reset", "reset", "arrow.counterclockwise", true),
                    ("Exit", "abort", "xmark.circle", true),
                ])
            }
            if let actionMessage { Text(actionMessage).themeText(.subline) }
            Text("Shots are saved on this phone when they finish.").themeText(.subline)
        }
    }

    private func controlGrid(_ items: [(String, String, String, Bool)]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2 * Theme.unit), count: 3), spacing: 2 * Theme.unit) {
            ForEach(items, id: \.1) { title, action, icon, destructive in
                Button { Task { await run(action) } } label: { Label(title, systemImage: icon) }
                    .buttonStyle(ThemeControlButtonStyle(destructive: destructive))
                    .disabled(busyAction != nil)
            }
        }
    }

    private func primary(_ title: String, _ action: String, _ icon: String, destructive: Bool = false) -> some View {
        Button { Task { await run(action) } } label: { Label(title, systemImage: icon) }
            .buttonStyle(ThemePrimaryButtonStyle(destructive: destructive))
            .disabled(busyAction != nil)
    }

    private func loadedID(_ s: MachineStatus) -> String? {
        profiles.first { $0.name.caseInsensitiveCompare(s.loadedProfile ?? "") == .orderedSame }?.id
    }

    private func run(_ action: String) async {
        busyAction = action
        defer { busyAction = nil }
        do {
            try await settings.send(action)
            actionMessage = nil
        } catch {
            actionMessage = "The machine didn't take \"\(action)\": \(error.localizedDescription)"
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
            actionMessage = "Couldn't load that profile: \(error.localizedDescription)"
        }
    }

    @ViewBuilder private var scaleSection: some View {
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
                    ShotChart(samples: scale.recorder.samples)
                    Button { scale.stopShot() } label: { Label("Stop shot", systemImage: "stop.fill") }
                        .buttonStyle(ThemePrimaryButtonStyle(destructive: true))
                } else {
                    HStack(spacing: 2 * Theme.unit) {
                        Button { scale.tare() } label: { Label("Tare", systemImage: "scalemass") }
                            .buttonStyle(ThemeControlButtonStyle())
                        Button { scale.startShot() } label: { Label("Start shot", systemImage: "play.fill") }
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
