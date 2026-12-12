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
    @State private var importing = false
    @State private var loadingID: String?

    var body: some View {
        NavigationStack {
            List {
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.estimate) }.listRowBackground(Theme.card.opacity(0.5))
                }
                ForEach(profiles) { p in
                    NavigationLink(value: p) { ProfileRow(profile: p, client: settings.machineClient, isLoaded: isLoaded(p)) }
                        .swipeActions(edge: .leading) {
                            Button("Load") { Task { await load(p) } }.tint(Theme.accentFill)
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
            .settingsGear()
            .navigationDestination(for: ProfileSummary.self) { ProfileDetailView(summary: $0) { Task { await refresh() } } }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Import", systemImage: "plus") { importing = true }.disabled(settings.machineURL == nil)
                }
            }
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
        guard let client = settings.machineClient else { profiles = []; return }
        loading = true
        defer { loading = false }
        do {
            profiles = try await client.profiles().sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            error = nil
        } catch {
            self.error = "Couldn't reach the machine. Check it's on and on this Wi-Fi."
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

struct ProfileRow: View {
    let profile: ProfileSummary
    let client: MachineClient?
    let isLoaded: Bool

    var body: some View {
        HStack(spacing: 12) {
            ProfileArt(profileID: profile.id, imagePath: profile.image, client: client).frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.name).font(.headline)
                HStack(spacing: 8) {
                    if let a = profile.author, !a.isEmpty { Text(a) }
                    if let t = profile.temperature { Text(String(format: "%.0f °C", t)) }
                    if let w = profile.finalWeight { Text(String(format: "%.0f g", w)) }
                }
                .font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            if isLoaded { Label("Loaded", systemImage: "checkmark.circle.fill").labelStyle(.iconOnly).foregroundStyle(Theme.accent) }
        }
    }
}

/// A profile's picture: the user's own, else the machine's.
struct ProfileArt: View {
    let profileID: String
    let imagePath: String?
    let client: MachineClient?
    var version = 0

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

    private var placeholder: some View {
        ZStack {
            Theme.border
            Image(systemName: "cup.and.saucer").foregroundStyle(Theme.textSecondary)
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
