import SwiftUI
import UniformTypeIdentifiers
import CaffeineKit

/// The machine's profiles: pick one to load, open one to edit, import one from JSON.
struct ProfilesView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(MachineConnection.self) private var machine
    @State private var profiles: [ProfileSummary] = []
    @State private var loading = false
    @State private var error: String?
    @State private var offline = false
    @State private var importing = false
    @State private var loadingID: String?

    var body: some View {
        NavigationStack {
            List {
                if offline && !profiles.isEmpty {
                    Section { Label("Machine offline — showing your last synced profiles.", systemImage: "wifi.slash").foregroundStyle(Theme.textSecondary) }
                        .listRowBackground(Theme.card.opacity(0.5))
                } else if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.estimate) }.listRowBackground(Theme.card.opacity(0.5))
                }
                ForEach(ProfileOrder.sorted(profiles, loadedName: machine.status?.loadedProfile)) { p in
                    NavigationLink(value: p) { ProfileRow(profile: p, client: settings.machineClient, isLoaded: isLoaded(p)) }
                        .swipeActions(edge: .leading) {
                            Button("Load") { Task { await load(p) } }.tint(Theme.accentFill).disabled(offline)
                        }
                }.listRowBackground(Theme.card.opacity(0.5))
                if profiles.isEmpty && !loading && error == nil {
                    ContentUnavailableView("No profiles", systemImage: "slider.horizontal.3",
                                           description: Text(settings.machineURL == nil ? "Find your machine in Settings first." : "The machine has no profiles yet. Import one with the plus button."))
                        .listRowBackground(Color.clear)
                }
            }.themeList()
            .overlay { if loading && profiles.isEmpty { ProgressView() } }
            .navigationTitle("Profiles")
            .settingsGear {
                Button("Import", systemImage: "plus") { importing = true }.disabled(settings.machineURL == nil)
            }
            .navigationDestination(for: ProfileSummary.self) { ProfileDetailView(summary: $0) { Task { await refresh() } } }
            .refreshable { await refresh() }
            .task(id: settings.machineAddress) { await refresh() }
            .sheet(isPresented: $importing) { ProfileImportView { Task { await refresh() } } }
        }
    }

    private func isLoaded(_ p: ProfileSummary) -> Bool {
        guard let name = machine.status?.loadedProfile, !name.isEmpty else { return false }
        return name == p.name
    }

    private func refresh() async {
        if profiles.isEmpty { profiles = settings.cachedProfiles }   // show the last synced list at once, before the network
        guard let client = settings.machineClient else { offline = true; return }
        loading = true
        defer { loading = false }
        do {
            let fetched = try await client.profiles()
            profiles = fetched
            settings.cachedProfiles = fetched
            offline = false
            error = nil
        } catch {
            offline = true
            // Keep showing the cached list; only surface the hard error when there is nothing cached to show.
            self.error = profiles.isEmpty ? "Couldn't reach the machine. Check it's on and on this Wi-Fi." : nil
        }
    }

    private func load(_ p: ProfileSummary) async {
        guard let client = settings.machineClient else { return }
        do {
            try await client.load(id: p.id)
            error = nil
        } catch {
            self.error = "The machine wouldn't load \(p.name). Stop any shot in progress and try again."
        }
    }
}

/// Loaded profile first, then the rest by name.
enum ProfileOrder {
    static func sorted(_ profiles: [ProfileSummary], loadedName: String?) -> [ProfileSummary] {
        let byName = profiles.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        guard let loadedName, !loadedName.isEmpty, let i = byName.firstIndex(where: { $0.name == loadedName }) else { return byName }
        var out = byName
        out.insert(out.remove(at: i), at: 0)
        return out
    }
}

struct ProfileRow: View {
    let profile: ProfileSummary
    let client: MachineClient?
    let isLoaded: Bool

    private var detail: String {
        var parts: [String] = []
        if let n = profile.stageCount { parts.append("\(n) stage\(n == 1 ? "" : "s")") }
        if let t = profile.temperature { parts.append(String(format: "%.0f°C", t)) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 3 * Theme.unit) {
            ProfileArt(profileID: profile.id, imagePath: profile.image, client: client, tintSeed: profile.name).frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(profile.name).themeText(.value, color: Theme.textPrimary)
                    Spacer(minLength: 8)
                    if isLoaded { ThemePill(text: "LOADED", tone: .live) }
                }
                if !detail.isEmpty { Text(detail).themeText(.caption) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A profile's picture: the user's own, else the machine's.
struct ProfileArt: View {
    let profileID: String
    let imagePath: String?
    let client: MachineClient?
    var version = 0
    var tintSeed = ""

    var body: some View {
        Group {
            if let data = ProfileImageStore.load(profileID), let ui = UIImage(data: data) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else if let url = client?.imageURL(imagePath) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { placeholder }
                }
            } else {
                placeholder
            }
        }
        .id(version)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    /// A stable coffee-toned colour per profile name.
    static func tint(_ seed: String) -> Color {
        guard !seed.isEmpty else { return Theme.border }
        let h = seed.unicodeScalars.reduce(UInt32(7)) { ($0 &* 31) &+ $1.value }
        return Color(hue: 0.04 + Double(h % 12) / 12 * 0.10, saturation: 0.55, brightness: 0.55)
    }

    private var placeholder: some View {
        ZStack {
            ProfileArt.tint(tintSeed)
            Image(systemName: "cup.and.saucer").foregroundStyle(.white.opacity(0.85))
        }
    }
}

/// Paste or open a profile's JSON and save it on the machine as a new profile.
struct ProfileImportView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var error: String?
    @State private var saving = false
    @State private var pickFile = false
    @State private var suggestion: CoachAPI.ProfileName?
    @State private var suggesting = false
    @Environment(CoachModel.self) private var coach
    var onSaved: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .font(.system(.footnote, design: .monospaced))
                        .frame(minHeight: 220)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Paste from clipboard", systemImage: "doc.on.clipboard") { text = UIPasteboard.general.string ?? text }
                    Button("Open a file", systemImage: "folder") { pickFile = true }
                } footer: {
                    Text("Paste a Meticulous profile (exported from the machine or shared by someone). It's saved as a new profile; anything already on the machine stays.")
                }.listRowBackground(Theme.card.opacity(0.5))
                if coach.isAvailable {
                    Section {
                        if let suggestion {
                            Text(suggestion.name).font(.headline)
                            Text(suggestion.reason).font(.footnote).foregroundStyle(Theme.textSecondary)
                        } else if suggesting {
                            HStack { ProgressView(); Text("Asking the coach…") }
                        } else {
                            Button("Suggest a name", systemImage: "sparkles") { Task { await suggest() } }
                                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    } footer: {
                        Text("The coach reads the profile and proposes a short name.\(ProStore.proLabel) The profile is sent to Caffeine's coach service and its AI provider.")
                    }.listRowBackground(Theme.card.opacity(0.5))
                }
                if let error { Section { Text(error).foregroundStyle(Theme.critical) }.listRowBackground(Theme.card.opacity(0.5)) }
            }.themeList()
            .navigationTitle("Import profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saving…" : "Import") { Task { await save() } }
                        .disabled(saving || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .fileImporter(isPresented: $pickFile, allowedContentTypes: [.json, .plainText]) { result in
                guard case let .success(url) = result else { return }
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                if let s = try? String(contentsOf: url, encoding: .utf8) { text = s }
            }
        }
    }

    private func suggest() async {
        guard let profile = try? MachineProfile.imported(from: text) else { error = "That isn't a profile yet."; return }
        suggesting = true
        defer { suggesting = false }
        suggestion = await coach.suggestName(profileJSON: Data(profile.json.jsonString().utf8), currentName: profile.name)
    }

    private func save() async {
        error = nil
        guard let client = settings.machineClient else { error = "Set up your machine first."; return }
        let profile: MachineProfile
        do {
            profile = try MachineProfile.imported(from: text)
        } catch ProfileError.missingName {
            error = "That profile has no name."; return
        } catch ProfileError.notAnObject {
            error = "Expected one profile (a JSON object)."; return
        } catch {
            self.error = "That isn't valid JSON."; return
        }
        saving = true
        defer { saving = false }
        do {
            try await client.save(suggestion.map { profile.renamed($0.name) } ?? profile)
            onSaved()
            dismiss()
        } catch {
            self.error = "The machine didn't accept the profile."
        }
    }
}
