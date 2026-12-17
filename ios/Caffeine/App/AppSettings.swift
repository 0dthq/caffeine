import Foundation
import Observation
import CaffeineKit

/// The user's settings, kept in UserDefaults.
@Observable
final class AppSettings {
    private let defaults: UserDefaults

    var machineAddress: String { didSet { defaults.set(machineAddress, forKey: "machineAddress") } }
    /// The serial of the machine the app found by itself, so a later search picks the same one. Nil when the address was typed.
    var machineSerial: String? { didSet { defaults.set(machineSerial, forKey: "machineSerial") } }
    /// The found machine's name, shown in Settings.
    var machineName: String? { didSet { defaults.set(machineName, forKey: "machineName") } }
    /// The caffeine server on the home network — the always-on box that fires preheat on schedule. A different host from the
    /// machine itself (the server talks to the machine). Empty until the owner enters it in Settings; blank means preheat stays
    /// phone-only (local reminders). LAN-only by design, same as the machine.
    var caffeineServerAddress: String { didSet { defaults.set(caffeineServerAddress, forKey: "caffeineServerAddress") } }
    /// The scale the app reconnects to, by its Bluetooth identifier.
    var scaleIdentifier: String? { didSet { defaults.set(scaleIdentifier, forKey: "scaleIdentifier") } }
    /// Dose put on a new scale shot when no other is known.
    var defaultDose: Double { didSet { defaults.set(defaultDose, forKey: "defaultDose") } }
    /// Dark by default on a fresh install, whatever the system setting.
    var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } }
    /// Ask the coach about every new shot automatically (uses the free allowance).
    var autoAnalyze: Bool { didSet { defaults.set(autoAnalyze, forKey: "autoAnalyze") } }

    /// When the app last read the machine's history, and what that did. The message is for the screen only.
    var lastHistorySync: Date? { didSet { defaults.set(lastHistorySync, forKey: "lastHistorySync") } }
    var historySyncMessage: String?
    /// When the app last sent "preheat" (the machine itself does not say), for the Preheating badge.
    var lastPreheatSent: Date? { didSet { defaults.set(lastPreheatSent, forKey: "lastPreheatSent") } }

    /// The profiles last fetched from the machine, so the Profiles tab still lists them when the machine is off (a smart outlet
    /// on a schedule, say) instead of falling empty.
    var cachedProfiles: [ProfileSummary] {
        didSet { defaults.set(try? JSONEncoder().encode(cachedProfiles.map(CachedProfile.init)), forKey: "cachedProfiles") }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Empty: not set up yet, so the app searches the Wi-Fi for the machine (see MachineFinder).
        machineAddress = defaults.string(forKey: "machineAddress") ?? ""
        machineSerial = defaults.string(forKey: "machineSerial")
        machineName = defaults.string(forKey: "machineName")
        caffeineServerAddress = defaults.string(forKey: "caffeineServerAddress") ?? ""
        scaleIdentifier = defaults.string(forKey: "scaleIdentifier")
        let dose = defaults.double(forKey: "defaultDose")
        defaultDose = dose > 0 ? dose : 18
        autoAnalyze = defaults.bool(forKey: "autoAnalyze")
        appearance = defaults.string(forKey: "appearance").flatMap(Appearance.init(rawValue:)) ?? .dark
        lastHistorySync = defaults.object(forKey: "lastHistorySync") as? Date
        lastPreheatSent = defaults.object(forKey: "lastPreheatSent") as? Date
        if let data = defaults.data(forKey: "cachedProfiles"), let arr = try? JSONDecoder().decode([CachedProfile].self, from: data) {
            cachedProfiles = arr.map(\.summary)
        } else {
            cachedProfiles = []
        }
    }

    /// Whether the app may look for the machine by itself and replace the address: nothing set, the old default "meticulous.local"
    /// (which many networks don't have), or an address an earlier search found. A typed address is left alone.
    var mayDiscoverMachine: Bool {
        let raw = machineAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return raw.isEmpty || raw == "meticulous.local" || machineSerial != nil
    }

    /// Uses a machine the search found.
    func use(_ machine: DiscoveredMachine) {
        machineAddress = machine.host
        machineSerial = machine.info.serial
        machineName = machine.info.name
    }

    /// The machine's base address: "192.168.1.20", "meticulous.local" or a full URL.
    var machineURL: URL? {
        let raw = machineAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        return URL(string: raw.contains("://") ? raw : "http://\(raw)")
    }

    /// Sends a machine command and remembers a preheat for the badge.
    @MainActor func send(_ action: String) async throws {
        guard let client = machineClient else { return }
        try await client.action(action)
        if action == "preheat" { lastPreheatSent = Date() }
    }

    /// The machine's HTTP API, when an address is set.
    var machineClient: MachineClient? { machineURL.map { MachineClient(baseURL: $0) } }

    /// The caffeine server's base address, parsed the same way as the machine's.
    var caffeineServerURL: URL? {
        let raw = caffeineServerAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        return URL(string: raw.contains("://") ? raw : "http://\(raw)")
    }

    /// The caffeine server's preheat API, when its address is set. Nil means preheat stays phone-only.
    var caffeineServerClient: CaffeineServerClient? { caffeineServerURL.map { CaffeineServerClient(baseURL: $0) } }

    /// The coach service's address, from the build (COACH_URL). Empty in builds made without one.
    static var coachURL: URL? {
        guard let s = Bundle.main.object(forInfoDictionaryKey: "CaffeineCoachURL") as? String,
              !s.isEmpty, let url = URL(string: s), url.scheme == "https" else { return nil }
        return url
    }
}

/// A profile summary flattened for on-disk caching. `ProfileSummary` decodes the machine's own JSON shape, so it is not round-trippable;
/// this stores just the fields the list needs and rebuilds a summary from them.
private struct CachedProfile: Codable {
    var id: String, name: String
    var author: String?
    var temperature: Double?, finalWeight: Double?
    var image: String?
    var stageCount: Int?

    init(_ p: ProfileSummary) {
        id = p.id; name = p.name; author = p.author; temperature = p.temperature
        finalWeight = p.finalWeight; image = p.image; stageCount = p.stageCount
    }

    var summary: ProfileSummary {
        var p = ProfileSummary(id: id, name: name, author: author, temperature: temperature, finalWeight: finalWeight, image: image)
        p.stageCount = stageCount
        return p
    }
}
