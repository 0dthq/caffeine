import Foundation

/// One stage of a profile, as a slice of the shot graph's x-axis.
public struct StageBand: Equatable, Sendable {
    /// The profile stage's own name.
    public let label: String
    public let startFraction: Double
    public let endFraction: Double
    /// True when the boundaries are derived from the profile rather than recorded.
    public let approximate: Bool

    public init(label: String, startFraction: Double, endFraction: Double, approximate: Bool) {
        self.label = label; self.startFraction = startFraction; self.endFraction = endFraction; self.approximate = approximate
    }
}

/// Stage bands for a shot's graph. `ShotSample` carries no stage marker, so bands are derived from the profile snapshot and are always
/// approximate. Widths follow each stage's `time` exit trigger when every stage has one, otherwise the stages split the axis evenly.
/// No profile, an undecodable one, or one without stages gives no bands.
public func stageBands(profileJSON: String?, samples: [ShotSample]) -> [StageBand] {
    guard let text = profileJSON, !text.isEmpty,
          let json = try? JSONValue.parse(text), json.objectValue != nil else { return [] }
    let stages = MachineProfile(json: json).stages
    guard !stages.isEmpty else { return [] }

    let times: [Double] = stages.map { stage in
        let t = (stage["exit_triggers"]?.arrayValue ?? [])
            .first { $0["type"]?.stringValue?.lowercased() == "time" }?["value"]?.numberValue
        return t ?? 0
    }
    let weights = times.allSatisfy { $0 > 0 && $0.isFinite } ? times : Array(repeating: 1.0, count: stages.count)
    let total = weights.reduce(0, +)

    var start = 0.0
    return stages.indices.map { i in
        let end = i == stages.count - 1 ? 1.0 : start + weights[i] / total
        defer { start = end }
        return StageBand(label: stages[i]["name"]?.stringValue ?? "Stage \(i + 1)", startFraction: start, endFraction: end, approximate: true)
    }
}

/// The index of the band a given moment falls in, for `seconds` along a shot of length `duration`.
/// The time is clamped to the shot, so the last band owns its own closing edge (and anything past it). No bands, or a
/// non-positive duration, gives nil. Used to light up the current stage as the graph is scrubbed.
public func stageIndex(at seconds: Double, in bands: [StageBand], duration: Double) -> Int? {
    guard !bands.isEmpty, duration > 0 else { return nil }
    let f = min(max(seconds / duration, 0), 1)
    if let i = bands.firstIndex(where: { f >= $0.startFraction && f < $0.endFraction }) { return i }
    return bands.count - 1   // f == 1 (or rounding past the last band's end) belongs to the final stage
}
