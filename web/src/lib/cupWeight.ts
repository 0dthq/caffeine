import type { ShotSample } from "./api";

// Largest change in grams between two consecutive samples that can still be
// coffee; anything above it is the cup being touched, placed or lifted.
const MAX_STEP = 3;

// finalCupWeight mirrors internal/cupweight, so the shot page agrees with the
// history list and the analysis. See there for why the last reading is wrong.
export function finalCupWeight(samples: ShotSample[]): number {
  let prev: number | undefined;
  let offset = 0;
  let best = 0;
  let retracting = false;
  for (const s of samples) {
    const w = s.shot?.weight;
    if (typeof w !== "number" || !Number.isFinite(w)) continue;
    if (s.status?.trim().toLowerCase() === "retracting") retracting = true;
    if (prev === undefined) {
      if (Math.abs(w) > MAX_STEP) offset = w;
    } else if (Math.abs(w - prev) > MAX_STEP) {
      if (retracting) break;
      offset += w - prev;
    }
    prev = w;
    best = Math.max(best, w - offset);
  }
  return best;
}
