# Caffeine UI/UX Revamp — Implementation Plan (iOS + Web, in parity)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give Caffeine a warm, coffee-forward “Crema / Espresso” identity with a shot-graph hero, across both clients — the SwiftUI iPhone app (full IA rework) and the React/Tailwind web app (visual + graph parity).

**Architecture:** One coffee palette defined once, applied to iOS via `ios/Design/tokens.json` → `generate_theme.py` → `ThemeTokens.swift`, and to web via a Tailwind colour override + the hardcoded chart colours. Pure logic (ghost selection, downsampling, stage bands, derived facts, appearance) is extracted and unit-tested first; SwiftUI screens are then assembled and checked with the existing `LayoutRenderTests` ImageRenderer pattern; web screens gate on typecheck/lint/build.

**Tech Stack:** SwiftUI + SwiftData + CaffeineKit (XCTest + swift-testing), Python token generator; React 18 + TS + Vite 5 + Tailwind v3 + uPlot.

**Spec:** `docs/superpowers/specs/2026-12-13-caffeine-ui-revamp-design.md` (read it alongside this plan; §5 is the per-screen spec, §7 pins the palette hexes and builder-call resolutions).

## Global Constraints

- Palette hexes are the contract — copy verbatim from spec §7 (accent dark `#F6A04A` / light `#C8742A`; page dark `#100C0A` / light `#F6EFE4`; card dark `#19120F` / light `#FFFFFF`; borders, text, chart series, stop/live-pill, radii card 16 / inner 12 — all in §7).
- Keep Geist / Geist Mono; keep the existing `tokens.json` structure (`roles / literals / scalars / icons`) so `generate_theme.py` and `ThemeTokensTests` keep working.
- No feature/behaviour/data-model changes (`internal/`, `cmd/`, `ScaleManager`, `MachineConnection`, `CoachModel`, `ShotSaver`, `ProStore`, `@Model ShotRecord` untouched except colours/strings they surface). No new Pro gating; StoreKit stays dorment/hidden.
- Accessibility: AA contrast in both modes; Dynamic Type must not clip tiles/legend; VoiceOver labels preserved and added to the scrub control; Reduce Motion suppresses graph glow/pulse animation (haptics are independent).
- Dependencies, if any added, ≥3 days old; prefer adding none.
- Commits in this repo carry **no Claude trailers** (repo rule); sign with `--no-gpg-sign`.
- Ships as a single version **v1.4.0 / ios-v1.4.0**; both the `caffeine` and `caffeine-coach` images publish on that tag (coach unchanged here). Subject to the iOS QA gate: every changed screen verified in a signed-in simulator (single- and multi-day) before any tag; a “Not verified” changed screen blocks the tag.
- The build must match the approved mockups; visible differences are defects.

## Review Focus

Spec-implied conditions no single task’s happy-path test exercises — each pinned to the owning task below:

- **Light mode (“Crema”) legibility.** The mockups were mostly dark; every chart line, the muted-Stop text, and secondary text must stay AA-legible on the pale surfaces. → pinned in Task 1 (palette contrast test) and Task 8 (chart in light).
- **Shot with no / partial samples.** Machine-synced history rows may lack a full trace; the row sparkline and detail graph must show a placeholder, not an empty/garbled box. → Task 5.
- **Free-form / missing profile stages.** Real profiles don’t map cleanly to pre-inf/ramp/hold and `profileJSON` may be absent; stage bands must degrade (approximate-or-omit), never draw precise-looking wrong bands. → Task 6.
- **Reduce Motion.** Live-draw glow/pulse must be fully static when Reduce Motion is on, while Start/Stop haptics still fire. → Task 8.
- **Existing stored appearance.** A user with `appearance` = `system`/`light`/`dark` must keep their setting after “System” is relabelled “Auto” (raw values unchanged). → Task 3.

---

## Phase A — Shared palette foundation

### Task 1: Coffee palette → iOS tokens + generated Swift

**Files:**
- Modify: `ios/Design/tokens.json` (replace EV roles/literals with coffee roles; fix the false `generatedFrom` header to name `tokens.json` itself)
- Modify (generated): `ios/Caffeine/Theme/ThemeTokens.swift` (via the script — never by hand)
- Modify: `ios/CaffeineTests/ThemeTokensTests.swift` (role-set expectations; drop EV-role assumptions)
- Test: `ios/CaffeineTests/ThemeTokensTests.swift`

**Interfaces:**
- Produces: the `ThemeTokens` role names the rest of iOS consumes — `accent`, `accentFill`, `accentButton`, `background`, `card`, `cardSecondary`, `border`, `borderStrong`, `textPrimary`, `textBody`, `textSecondary`, `textTertiary`, `critical`/`criticalBorder` (reused for the muted-brick Stop), chart literals `chartPressure` (= accent), `chartFlow`, `chartWeight`, `chartTemp`, plus `live*` pill literals and `radiusCard`/`radiusInner` scalars. Exact hexes per spec §7.

- [ ] **Step 1: Write the failing test** — in `ThemeTokensTests`, add `testCoffeePaletteAndNoEVRoles`: assert `ThemeTokens.accent.dark.hex == 0xF6A04A` and `.light.hex == 0xC8742A`; assert `allRoles["background"]?.dark.hex == 0x100C0A`; assert the EV role keys are gone (`allRoles["drive"] == nil`, `["gauge..."]`, `["route..."]` absent from `allLiterals`); assert a contrast helper `luminanceRatio(textSecondary.light, background.light) >= 4.5` and same for `chartFlow.light`/`chartWeight.light` on `card.light` (AA — Review Focus: light legibility).
- [ ] **Step 2: Run and verify it fails** — Run: `xcodebuild test -scheme Caffeine -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:CaffeineTests/ThemeTokensTests` → FAIL (old emerald/EV values).
- [ ] **Step 3: Rewrite `ios/Design/tokens.json`** — set every `roles`/`literals` entry to the §7 coffee values (dark+light); remove EV-only literals (gauge*, route*, charge*, drive*, mode*, map*, battery, share-card); add `chartPressure/Flow/Weight/Temp`, `cardSecondary`, and the `live*` pill literals; set `radius.card = 16`, `radius.inner = 12`; correct `generatedFrom` to `ios/Design/tokens.json (hand-authored; Caffeine coffee palette)`.
- [ ] **Step 4: Regenerate Swift** — Run: `python3 ios/Design/generate_theme.py` (writes `ThemeTokens.swift`).
- [ ] **Step 5: Run tests to verify pass** — the drift test and the new test both PASS. Fix any EV-role references that stop compiling by deleting EV-only Swift (see Task 10/8 consumers) — if a view outside this task won’t compile, that role is still referenced; leave a `// TODO(Task N)` only if that task will remove it, else map it to a coffee role now.
- [ ] **Step 6: Commit** — `git add ios/Design/tokens.json ios/Caffeine/Theme/ThemeTokens.swift ios/CaffeineTests/ThemeTokensTests.swift && git commit --no-gpg-sign -m "coffee palette: rewrite tokens.json + regenerate ThemeTokens"`

### Task 2: Same palette → web (Tailwind override + chart colours)

**Files:**
- Modify: `web/tailwind.config.js` (`extend.colors`)
- Modify: `web/src/index.css` (range thumb/track, uPlot select/legend colours)
- Modify: `web/src/components/ShotChart.tsx` and its call sites (per-series strokes, axis/grid/cursor hexes)

**Interfaces:**
- Produces: Tailwind `emerald-*` remapped to the crema-amber scale and `neutral-*` to the warm scale, so existing class names recolour without edits; chart strokes = §7 chart series (pressure `#F6A04A`, flow `#5FB0C9`, weight `#7FBA6B`, temp `#B5563F`/`#D98C7A`).

- [ ] **Step 1: Override colours** in `tailwind.config.js` `extend.colors`: map `emerald` (50–950) to a crema-amber ramp whose 300/500/600 equal the §7 accent values, and `neutral` to a warm-grey ramp whose 950/900/800 equal the §7 page/card/border darks. (No component class churn — this recolours all ~136 accent refs + neutrals.)
- [ ] **Step 2: Replace hardcoded chart hexes** in `index.css` (`#262626` grid, `#737373` axis, uPlot `.u-select` sky `rgba(56,189,248,…)`) and `ShotChart.tsx` (`#fafafa` cursor, `#0a0a0a` fill, per-series strokes at call sites) with the §7 warm/coffee equivalents.
- [ ] **Step 3: Verify** — Run: `cd web && npm run typecheck && npm run lint && npm run build` → all green. (Web has no unit tests; this is the gate.)
- [ ] **Step 4: Commit** — `git add web/tailwind.config.js web/src/index.css web/src/components/ShotChart.tsx && git commit --no-gpg-sign -m "web: coffee palette via tailwind override + chart colours"`

## Phase B — iOS logic (unit-tested helpers)

### Task 3: Appearance relabel “System” → “Auto” (no behaviour change)

**Files:** Modify: `ios/Caffeine/Views/SettingsView.swift` (and wherever `Appearance` cases are shown); Test: `ios/CaffeineTests/` new `AppearanceLabelTests.swift`.
**Interfaces:** Consumes existing `Appearance { system, light, dark }` + `AppearanceWindows`. Produces a `displayName` (`.system` → "Auto") and a stable `rawValue` (unchanged).

- [ ] **Step 1: Failing test** — `testSystemKeepsRawValueShowsAuto`: `Appearance(rawValue: "system") == .system` and `Appearance.system.displayName == "Auto"`; `Appearance(rawValue: "light")`/`"dark"` still decode (Review Focus: stored appearance).
- [ ] **Step 2: Run → fail** (no `displayName`).
- [ ] **Step 3: Add `var displayName: String` on `Appearance`** (`.system`→"Auto", else capitalised); keep `rawValue` as-is.
- [ ] **Step 4: Run → pass.**
- [ ] **Step 5: Commit** (`--no-gpg-sign`, message "appearance: relabel System as Auto, keep raw value").

### Task 4: Ghost-shot selection

**Files:** Create: `ios/Caffeine/Views/ShotGhost.swift` (pure fn); Test: `ios/CaffeineTests/ShotGhostTests.swift`.
**Interfaces:** Produces `func ghostShot(for profileName: String, in shots: [ShotRecord], excluding: ShotRecord?) -> ShotRecord?` and `enum GhostKind { case best, last }` with `func ghostKind(...) -> GhostKind`.

- [ ] **Step 1: Failing test** — rated shots on a profile → returns the highest `rating`, ties broken by most recent (`.best`); none rated → most recent (`.last`); no prior shot on that profile → `nil`; the excluded live shot is never returned.
- [ ] **Step 2: Run → fail.**
- [ ] **Step 3: Implement** the selection (filter by `profileName`, exclude, pick by rating then `startedAt`).
- [ ] **Step 4: Run → pass.**
- [ ] **Step 5: Commit.**

### Task 5: Sample downsampling + empty handling

**Files:** Create: `ios/Caffeine/Views/SampleDownsample.swift`; Test: `ios/CaffeineTests/SampleDownsampleTests.swift`.
**Interfaces:** Produces `func downsample(_ samples: [ShotSample], to maxPoints: Int) -> [ShotSample]` (even stride, keeps first+last) and `var hasTrace: Bool` on the result path.

- [ ] **Step 1: Failing test** — 1000 samples → ≤ `maxPoints`, first and last preserved, monotonic time; **empty input → `[]`** and the caller’s `hasTrace == false` (Review Focus: no/partial samples).
- [ ] **Step 2–4:** fail → implement → pass.
- [ ] **Step 5: Commit.**

### Task 6: Stage-band derivation

**Files:** Create: `ios/Caffeine/Views/StageBands.swift`; Test: `ios/CaffeineTests/StageBandsTests.swift`. Read first: whether `ShotSample` (CaffeineKit) carries a stage index/name.
**Interfaces:** Produces `struct StageBand { let label: String; let startFraction, endFraction: Double; let approximate: Bool }` and `func stageBands(profileJSON: String?, samples: [ShotSample]) -> [StageBand]`.

- [ ] **Step 1: Failing test** — if `ShotSample` carries stage markers, bands come from recorded boundaries with `approximate == false`; if `profileJSON` is present but samples carry no markers, bands are derived from the profile’s stages with `approximate == true`; **`profileJSON == nil` → `[]`** (Review Focus: free-form/missing stages). Assert no band is marked exact unless it came from recorded boundaries.
- [ ] **Step 2–4:** fail → implement (decode `profileJSON` via the existing CaffeineKit profile type) → pass.
- [ ] **Step 5: Commit.**

### Task 7: Brew derived facts (dose / ratio / peak)

**Files:** Modify: `ios/Caffeine/Model/ShotRecord.swift` or a new `BrewFacts.swift` (pure, reads `ShotMetrics`); Test: `ios/CaffeineTests/BrewFactsTests.swift`.
**Interfaces:** Produces `struct BrewFacts { let dose: Double?; let ratio: Double?; let peakBar: Double? }` from `(doseGrams, weight, ShotMetrics)`; live overload taking current weight.

- [ ] **Step 1: Failing test** — dose 18, weight 36 → ratio 2.0; dose 0/unknown → `ratio == nil` (UI shows “–”); peak from `ShotMetrics`. Live weight rising updates ratio.
- [ ] **Step 2–4:** fail → implement → pass.
- [ ] **Step 5: Commit.**

## Phase C — iOS screens

> Screens are assembled from the Task-B helpers and the Task-1 theme. Each uses the existing `LayoutRenderTests` ImageRenderer pattern as its automated check (renders at iPhone SE + Pro Max widths, asserts non-nil image and no clipping), then builds. Deep behaviour is already covered in Phase B. Match spec §5 and the mockups.

### Task 8: ShotChart redesign + scrub + stages + ghost + live-draw

**Files:** Modify: `ios/Caffeine/Views/ShotChart.swift`; add haptics helper; Test: extend `LayoutRenderTests` with chart cases (light + dark, with/without ghost, Reduce-Motion static).
**Interfaces:** Consumes `downsample`, `stageBands`, `ghostShot`, `BrewFacts`. Produces an updated `ShotChart(samples:height:ghost:stages:live:)`.

- [ ] **Step 1: Failing render test** — `testShotChartRendersLightAndDark` and `testShotChartReduceMotionIsStatic`: render with `accessibilityReduceMotion` on → the view exposes `isAnimating == false` (no glow/pulse) while a `hapticsEnabled` flag stays true (Review Focus: Reduce Motion); render in light scheme → non-nil, no clip (Review Focus: light legibility).
- [ ] **Step 2: Run → fail.**
- [ ] **Step 3: Implement** — smooth curves (monotone path), 3 gridlines + time axis, live-value legend, gradient fill, glowing endpoints (glow gated on `!reduceMotion`); drag `DragGesture` → scrub guide + readout bubble (VoiceOver `.accessibilityAdjustableAction`); optional dashed ghost line (time-aligned when `live`); stage bands behind the curve; `UIImpactFeedbackGenerator` tick on start/stop.
- [ ] **Step 4: Run → pass; `xcodebuild build`.**
- [ ] **Step 5: Commit.**

### Task 9: 4-tab IA + top-right gear

**Files:** Modify: `ios/Caffeine/Views/RootView.swift` (remove `.home`/`HomeView` from the `TabView`, default to `.brew`, new tab glyphs), `ios/Caffeine/Views/SettingsGear.swift` (`.topBarLeading` → `.topBarTrailing`); Test: extend `LayoutRenderTests` to render `RootView` and assert 4 tabs.
- [ ] **Step 1: Failing test** — `testRootHasFourTabsBrewDefault`: the `AppTab.allCases` (after removing `.home`) == `[.brew, .shots, .beans, .profiles]`; default selection `.brew`.
- [ ] **Step 2: Run → fail.**
- [ ] **Step 3: Implement** — drop `.home`; reorder; set gear trailing; update `AppTab.icon` glyphs (cup, shot-graph, bean, sliders).
- [ ] **Step 4: Run → pass; build.**
- [ ] **Step 5: Commit.**

### Task 10: Brew screen restyle

**Files:** Modify: `ios/Caffeine/Views/BrewView.swift`, `ios/Caffeine/Views/BrewDashboard.swift`; Test: `LayoutRenderTests` Brew cases (SE width, extracting + idle).
**Interfaces:** Consumes `BrewFacts`, the new `ShotChart`, Task-1 theme. Keep `BrewDashboard.primary(for:)`/`controls(for:)` logic.
- [ ] **Step 1: Failing test** — `testBrewStripOneLineAtSEWidth` (status strip renders on one line at 320pt, phase-first) and `testBrewControlsNoMidWordWrap` (control labels render without truncation — fixes the Pur/ge bug).
- [ ] **Step 2: Run → fail.**
- [ ] **Step 3: Implement** — one-line phase-first strip + LIVE pill; hero `ShotChart`; dose/ratio/peak row + big Weight; muted-brick Stop (critical role, tonal, smaller) directly under header while extracting; control grid sized-to-fit; destructive controls muted, not bright.
- [ ] **Step 4: Run → pass; build.**
- [ ] **Step 5: Commit.**

### Task 11: Shots (History) rows as graphs

**Files:** Modify: `ios/Caffeine/Views/HistoryView.swift` (and its `ShotRow`); keep `.searchable`. Test: `LayoutRenderTests` row with trace + row with empty trace.
- [ ] **Step 1: Failing test** — `testShotRowSparklineAndPlaceholder`: a row with samples renders a sparkline; a row with empty `samples` renders the flat placeholder, not a blank/crash (Review Focus).
- [ ] **Step 2–4:** fail → implement (row = mini `ShotChart`/sparkline via `downsample`, bean·profile, time-ago, stars, ratio·time; tap → detail) → pass; build.
- [ ] **Step 5: Commit.**

### Task 12: Beans — active bag first
**Files:** Modify: `ios/Caffeine/Views/BeansView.swift`; `+` trailing primary, gear reachable; Test: `LayoutRenderTests` with an active bag + none.
- [ ] **Step 1: Failing test** — `testBeansActiveBagPinnedFirst`: with an active bag, it is the first/highlighted card; with none, no highlighted card and the list still renders.
- [ ] **Step 2–4:** fail → implement → pass; build.
- [ ] **Step 5: Commit.**

### Task 13: Profiles — loaded pinned
**Files:** Modify: `ios/Caffeine/Views/ProfilesView.swift`; Test: `LayoutRenderTests` loaded + none.
- [ ] **Step 1: Failing test** — `testProfilesLoadedPinned`: the loaded profile carries the LOADED pill and sorts first; none loaded → plain list.
- [ ] **Step 2–4:** fail → implement (coloured thumbnail, name, stages·temp) → pass; build.
- [ ] **Step 5: Commit.**

### Task 14: Settings sheet + rehomed Home facts + first-run
**Files:** Modify: `ios/Caffeine/Views/SettingsView.swift`, `ios/Caffeine/Views/BrewView.swift` (disconnected/empty state = machine setup + notification prompt); Test: `LayoutRenderTests` Settings + Brew-disconnected.
- [ ] **Step 1: Failing test** — `testSettingsAppearanceSegmentedFirst` (Light/Dark/Auto segmented at top, bound to `AppSettings.appearance`) and `testBrewEmptyStateHostsSetup` (disconnected Brew shows machine-setup affordance — the first thing a new user sees).
- [ ] **Step 2–4:** fail → implement — Settings sheet: Appearance (segmented, Task 3 `displayName`), Machine, Coach & alerts, and the former Home facts (counts, last sync, manual sync, next preheat); Brew disconnected = discovery/enter-address + notification permission → pass; build.
- [ ] **Step 5: Commit.**

## Phase D — Web parity

> Recolour landed in Task 2. These bring the web’s graph and screens to visual parity with the app within the web’s existing page layout (non-goal: web IA re-architecture). Gate on `typecheck && lint && build`.

### Task 15: Web shot-graph parity
**Files:** Modify: `web/src/components/ShotChart.tsx` (+ its page call sites `LivePage.tsx`, `ShotDetailPage.tsx`).
- [ ] **Step 1:** Add stage-band shading (uPlot plugin/draw hook using the profile’s stages) and an optional ghost series (best/last shot on the profile, dashed, faint). uPlot already provides scrub/legend/cursor — restyle them to the §7 legend/readout look. Smooth stroke + gradient fill + glow to match the app.
- [ ] **Step 2: Verify** — `cd web && npm run typecheck && npm run lint && npm run build` green.
- [ ] **Step 3: Commit** (`--no-gpg-sign`, "web: shot-graph parity — stage bands, ghost, restyled legend").

### Task 16: Web screens visual parity pass
**Files:** Modify: `web/src/layout/AppLayout.tsx`, `web/src/components/ui.tsx`, pages `LivePage/HistoryPage/BeansPage/ProfilesPage/ShotDetailPage/ProfileDetailPage` and the coach/compare/analysis panels.
- [ ] **Step 1:** Apply the Crema/Espresso treatment to cards, pills, the live/LIVE pill, the muted-brick Stop/destructive buttons, active-bag-first on Beans, loaded-pinned on Profiles, derived-facts on Live — matching the app’s look and wording. Keep web’s header/page structure.
- [ ] **Step 2: Verify** — `cd web && npm run typecheck && npm run lint && npm run build` green; spot-check light + dark in the browser.
- [ ] **Step 3: Commit** ("web: screen visual parity with the app").

## Finish

- [ ] Full iOS test run: `xcodebuild test -scheme Caffeine -destination 'platform=iOS Simulator,name=iPhone 16'` green; `cd web && npm run typecheck && npm run lint && npm run build` green.
- [ ] Request code review of the whole branch (superpowers:requesting-code-review); fix real findings.
- [ ] iOS QA gate: signed-in simulator pass of every changed screen (single- and multi-day) before any tag.
- [ ] Ship as v1.4.0 / ios-v1.4.0 once the owner OKs the tag (tags are owner-gated per repo rules).

## Self-review notes
- Spec coverage: identity/themes (T1,T2), 4-tab IA + gear (T9), graph + 4 interactions (T8,T15), Brew (T10), Shots (T11), Beans (T12), Profiles (T13), Settings + appearance + first-run (T3,T14), web parity (T2,T15,T16). ✓
- Review-Focus items each pinned to a task (T1 light contrast, T5 empty samples, T6 stage degradation, T8 Reduce Motion, T3 stored appearance). ✓
- EV-token removal risk is a compile error caught at T1 Step 5 / builds. ✓
