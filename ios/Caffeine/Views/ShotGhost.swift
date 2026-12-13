import Foundation

/// Why a ghost shot was chosen: the best-rated shot on the profile, or (when none is rated) the latest.
public enum GhostKind { case best, last }

/// The shot to overlay as a ghost: the highest-rated earlier shot on this profile (ties: most recent), else the most recent one.
func ghostPick(for profileName: String, in shots: [ShotRecord], excluding: ShotRecord?) -> (shot: ShotRecord, kind: GhostKind)? {
    let pool = shots.filter { $0.profileName == profileName && $0.id != excluding?.id }
    let rated = pool.filter { $0.rating != nil }
    if let best = rated.max(by: { ($0.rating!, $0.startedAt) < ($1.rating!, $1.startedAt) }) {
        return (best, .best)
    }
    if let last = pool.max(by: { $0.startedAt < $1.startedAt }) {
        return (last, .last)
    }
    return nil
}

func ghostShot(for profileName: String, in shots: [ShotRecord], excluding: ShotRecord?) -> ShotRecord? {
    ghostPick(for: profileName, in: shots, excluding: excluding)?.shot
}

func ghostKind(for profileName: String, in shots: [ShotRecord], excluding: ShotRecord?) -> GhostKind? {
    ghostPick(for: profileName, in: shots, excluding: excluding)?.kind
}
