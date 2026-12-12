import SwiftUI
import SwiftData
import CaffeineKit

/// An overview like the web's Home: the machine, profile and shot counts, the latest shots and quick actions.
struct HomeView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(MachineConnection.self) private var machine
    @Environment(Notifications.self) private var notifications
    @Environment(\.modelContext) private var context
    @State private var syncing = false
    @Query(sort: \ShotRecord.startedAt, order: .reverse) private var shots: [ShotRecord]
    @State private var profileCount: Int?
    @State private var message: String?

    /// Switches to the Brew tab.
    var openBrew: () -> Void = {}

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Profiles", value: profileCount.map(String.init) ?? "–")
                    LabeledContent("Shots on this phone", value: "\(shots.count)")
                    LabeledContent("Last sync") {
                        if let d = settings.lastHistorySync { Text(d, style: .relative).foregroundStyle(Theme.textSecondary) + Text(" ago").foregroundStyle(Theme.textSecondary) } else { Text("Never").foregroundStyle(Theme.textSecondary) }
                    }
                    Button { Task { await syncNow() } } label: {
                        if syncing { ProgressView() } else { Label("Sync shots from the machine", systemImage: "arrow.triangle.2.circlepath") }
                    }
                    .disabled(syncing || settings.machineClient == nil || machine.state != .connected)
                } footer: {
                    if let m = settings.historySyncMessage { Text(m) }
                }.listRowBackground(Theme.card.opacity(0.5))
                if let s = machine.status, machine.state == .connected {
                    Section("Right now") {
                        if let w = s.sensors.w { LabeledContent("Weight", value: String(format: "%.1f g", w)) }
                        if let p = s.loadedProfile, !p.isEmpty { LabeledContent("Profile", value: p) }
                        if PreheatState.isPreheating(lastSent: settings.lastPreheatSent, temperature: s.sensors.t) {
                            Label("Preheating", systemImage: "flame.fill").foregroundStyle(Theme.estimate)
                        }
                        LabeledContent("Next preheat reminder") {
                            if let d = notifications.nextPreheat() { Text(d, format: .dateTime.weekday(.abbreviated).hour().minute()).foregroundStyle(Theme.textSecondary) } else { Text("None").foregroundStyle(Theme.textSecondary) }
                        }
                        HStack {
                            quick("Preheat", "preheat", "flame")
                            quick("Tare", "tare", "scalemass")
                        }
                        if let message { Text(message).font(.footnote).foregroundStyle(Theme.textSecondary) }
                    }.listRowBackground(Theme.card.opacity(0.5))
                }
                Section("Recent shots") {
                    if shots.isEmpty {
                        Text("No shots yet.").foregroundStyle(Theme.textSecondary)
                    }
                    ForEach(shots.prefix(3)) { shot in
                        NavigationLink(value: shot) { ShotRow(shot: shot) }
                    }
                }.listRowBackground(Theme.card.opacity(0.5))
            }.themeList()
            .navigationTitle("Home")
            .safeAreaInset(edge: .top, spacing: 0) {
                statusStrip.padding(.horizontal, 4 * Theme.unit).padding(.bottom, 2 * Theme.unit)
            }
            .settingsGear()
            .navigationDestination(for: ShotRecord.self) { ShotDetailView(shot: $0) }
            .task(id: machine.state == .connected) {
                guard machine.state == .connected, let c = settings.machineClient else { return }
                profileCount = (try? await c.profiles())?.count
            }
        }
    }

    private func syncNow() async {
        guard let client = settings.machineClient else { return }
        syncing = true
        defer { syncing = false }
        await ShotSaver(context: context, settings: settings).syncHistory(from: client)
    }

    private var statusStrip: some View {
        var parts: [String] = []
        let online = machine.state == .connected
        if online, let s = machine.status {
            parts.append(PreheatState.isPreheating(lastSent: settings.lastPreheatSent, temperature: s.sensors.t)
                         ? "Preheating" : MachinePhase.label(for: s.state ?? "idle"))
            if let t = s.sensors.t { parts.append(String(format: "%.0f °C", t)) }
        } else {
            parts.append(machineText)
        }
        return HomeStatusStrip(name: settings.machineName ?? "Meticulous", online: online, detail: parts.joined(separator: " · "), action: openBrew)
    }

    private var machineText: String {
        switch machine.state {
        case .connected: return "Online"
        case .connecting: return "Connecting"
        case .failed: return "Unreachable"
        case .idle: return "Not connected"
        }
    }

    private func quick(_ title: String, _ action: String, _ icon: String) -> some View {
        Button {
            Task {
                do { try await settings.send(action); message = nil } catch { message = "The machine didn't take that." }
            }
        } label: {
            Label(title, systemImage: icon).frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
    }
}

/// Home's machine status on one line: a dot, the machine's name, its state and temperature. Tapping opens Brew.
struct HomeStatusStrip: View {
    let name: String
    let online: Bool
    let detail: String
    var action: () -> Void = {}

    var body: some View {
        let shape = Capsule()
        Button(action: action) {
            HStack(spacing: 2 * Theme.unit) {
                Circle().fill(online ? Theme.accent : Theme.textTertiary).frame(width: 2 * Theme.unit, height: 2 * Theme.unit)
                Text(name).themeText(.value, color: Theme.textPrimary).lineLimit(1).layoutPriority(-1)
                Text(detail).themeText(.value).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").themeText(.caption)
            }
            .padding(.horizontal, 3 * Theme.unit)
            .frame(minHeight: 10 * Theme.unit)
            .background(Theme.card.opacity(0.5), in: shape)
            .overlay(shape.strokeBorder(Theme.border, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Machine, \(name), \(detail). Open Brew")
    }
}
