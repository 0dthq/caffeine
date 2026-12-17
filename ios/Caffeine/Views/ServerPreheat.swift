import SwiftUI
import CaffeineKit

/// Holds the preheat schedules as the always-on Caffeine server stores them, and talks to its API. Unlike the local
/// reminders (which only fire when the phone is awake), schedules here are run by the server itself — the machine warms up
/// at the set times with the phone away, asleep, or off. The phone only has to be on the home Wi-Fi to *change* them.
@MainActor
@Observable
final class ServerPreheatModel {
    private(set) var schedules: [ServerPreheatSchedule] = []
    private(set) var status: PreheatStatus?
    private(set) var reachable = true
    private(set) var loading = false
    var message: String?

    func load(_ client: CaffeineServerClient) async {
        loading = true
        defer { loading = false }
        do {
            schedules = try await client.schedules().sorted { $0.timeOfDay < $1.timeOfDay }
            status = try? await client.status()
            reachable = true
            message = nil
        } catch {
            reachable = false
            message = "Can't reach your Caffeine server. Join your home Wi-Fi to change the schedule — the server keeps running the last one you saved."
        }
    }

    /// Create (serverId nil) or update (serverId set) a schedule from the phone's local model, then refresh.
    func save(local: PreheatSchedule, serverId: String?, _ client: CaffeineServerClient) async {
        do {
            if let serverId {
                _ = try await client.update(id: serverId, ServerPreheatSchedule(local: local))
            } else {
                _ = try await client.create(ServerPreheatSchedule(local: local))
            }
            await load(client)
        } catch {
            message = "Couldn't save that schedule — \(short(error))"
        }
    }

    func delete(id: String, _ client: CaffeineServerClient) async {
        do {
            try await client.delete(id: id)
            await load(client)
        } catch {
            message = "Couldn't delete that schedule — \(short(error))"
        }
    }

    func triggerNow(_ client: CaffeineServerClient) async {
        do {
            status = try await client.triggerNow()
            message = "Warming the machine now."
        } catch {
            message = "Couldn't start preheat — \(short(error))"
        }
    }

    private func short(_ error: Error) -> String {
        if case let CaffeineServerClient.Failure.badStatus(_, body) = error, !body.isEmpty { return body }
        return error.localizedDescription
    }
}

/// The server-backed preheat schedule: the machine warms itself at these times, run by the always-on server.
struct ServerPreheatView: View {
    let client: CaffeineServerClient
    @State private var model = ServerPreheatModel()
    @State private var editing: EditTarget?

    /// A schedule being edited, carrying the server id so a save updates the right row (a new one has no id yet).
    struct EditTarget: Identifiable {
        let id = UUID()
        var local: PreheatSchedule
        var serverId: String?
    }

    var body: some View {
        List {
            if let s = model.status, model.reachable {
                Section {
                    ServerStatusRow(status: s)
                    Button { Task { await model.triggerNow(client) } } label: {
                        Label("Preheat now", systemImage: "flame.fill")
                    }
                }.listRowBackground(Theme.card.opacity(0.5))
            }
            Section {
                if model.schedules.isEmpty && !model.loading {
                    Text(model.reachable ? "No schedule yet. Add a time and your machine will warm up for it."
                                         : "No saved schedule to show.")
                        .foregroundStyle(Theme.textSecondary)
                }
                ForEach(model.schedules) { s in
                    Button { editing = EditTarget(local: s.asLocal, serverId: s.id) } label: {
                        ScheduleRow(local: s.asLocal, enabled: s.enabled)
                    }
                    .foregroundStyle(.primary)
                }
                .onDelete { idx in
                    for i in idx { let id = model.schedules[i].id; Task { await model.delete(id: id, client) } }
                }
            } footer: {
                Text("Your machine preheats at these times on its own — the Caffeine server runs them, so it works with your phone away or asleep. The times are your machine's local time.")
            }.listRowBackground(Theme.card.opacity(0.5))
            if let message = model.message {
                Section { Text(message).font(.footnote).foregroundStyle(model.reachable ? Theme.textSecondary : Theme.critical) }
                    .listRowBackground(Theme.card.opacity(0.5))
            }
        }.themeList()
        .navigationTitle("Preheat schedule")
        .toolbar { Button("Add", systemImage: "plus") { editing = EditTarget(local: PreheatSchedule(), serverId: nil) } }
        .overlay { if model.loading && model.schedules.isEmpty { ProgressView() } }
        .sheet(item: $editing) { target in
            PreheatEditView(schedule: target.local, requestNotifications: false) { saved in
                Task { await model.save(local: saved, serverId: target.serverId, client) }
            }
        }
        .task { await model.load(client) }
        .refreshable { await model.load(client) }
    }
}

/// One schedule line: the name, the time and days, and an "Off" tag when disabled. Shared shape with the local list.
struct ScheduleRow: View {
    let local: PreheatSchedule
    let enabled: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(local.displayName).font(.headline)
                Text(String(format: "%02d:%02d", local.hour, local.minute) + " · " + local.daysText)
                    .font(.subheadline.monospacedDigit())
            }
            Spacer()
            if !enabled { Text("Off").foregroundStyle(Theme.textSecondary) }
        }
    }
}

/// The server's live preheat state: the next scheduled warm-up and the last one it ran.
struct ServerStatusRow: View {
    let status: PreheatStatus

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.unit) {
            if let next = status.nextScheduled {
                Text("Next warm-up").font(.caption).foregroundStyle(Theme.textSecondary)
                Text(next, format: .dateTime.weekday(.wide).hour().minute()).font(.headline)
            } else {
                Text("No upcoming warm-up").font(.headline)
            }
            if let last = status.lastTriggered {
                (Text("Last run ") + Text(last, style: .relative) + Text(" ago"))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
            if let err = status.lastError, !err.isEmpty {
                Text("Last attempt failed: \(err)").font(.caption).foregroundStyle(Theme.critical)
            }
        }
    }
}
