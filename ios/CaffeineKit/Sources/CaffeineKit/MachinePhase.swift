import Foundation

/// What the machine is doing, collapsed the way the web's Live page shows it.
public enum MachinePhase: Equatable, Sendable {
    case idle, extracting, post

    private static let postStates: Set<String> = ["purge", "end", "ended", "finished", "done", "retract", "retracting"]

    public init(state: String?) {
        let s = (state ?? "").lowercased()
        if s.isEmpty || s == "idle" { self = .idle } else if Self.postStates.contains(s) { self = .post } else { self = .extracting }
    }

    /// A friendly name for a raw firmware state ("retracting" reads as Purging).
    public static func label(for raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "–" }
        switch raw.lowercased() {
        case "retracting", "retract", "purge": return "Purging"
        case "idle": return "Idle"
        case "brewing", "extracting": return "Brewing"
        case "heating", "preheating", "preheat": return "Heating"
        case "end", "ended", "finished", "done": return "Done"
        default:
            // A one-word lowercase firmware state reads as a word ("click" becomes "Click"); names with capitals stay as sent.
            return raw == raw.lowercased() ? raw.prefix(1).uppercased() + raw.dropFirst() : raw
        }
    }
}
