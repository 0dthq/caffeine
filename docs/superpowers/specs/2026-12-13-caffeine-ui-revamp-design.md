# Caffeine iOS — UI/UX revamp (“Crema / Espresso”)

**Date:** 2026-12-13
**Status:** design, awaiting approval
**Scope:** the native iPhone app in `ios/` (SwiftUI) **and** the web UI’s visual
layer (`web/` — the design-token source, CSS, and components), kept in lockstep
through the existing token pipeline (owner decision (b), 2026-12-13). The coach
backend and app logic (`internal/`, `cmd/`, and the behavioural Swift/TS) are
**out of scope** — this is the look, in both clients, not new features.

---

## 1. Intent and why

Caffeine’s iOS look was ported wholesale from Rivolt (the owner’s EV app) on
Dec 12 — same tokens, metric tiles, hero surfaces, pills. It is clean and
internally consistent, but it is a *car-telemetry* design wearing a coffee
app’s content: Home is a stack of `LabeledContent` rows (“Shots on this phone”,
“Last sync”), Brew is a grid of numeric tiles, and the accent/semantic colours
are a battery-and-charging palette.

The owner asked to **step back and build a best-in-class iOS UI/UX for a coffee
app** — judged against the best consumer iOS apps, not against Rivolt. The goal
is an app you *enjoy* using at 7am with a cup: a warm, tactile, coffee-forward
identity, with the **espresso shot graph as the emotional and functional
hero**, and an information architecture built around the one thing people open
the app to do — pull and judge a shot.

Success = the app reads as a purpose-built, delightful espresso companion:
distinctive identity, a graph people want to look at and can actually read, and
a navigation that puts brewing first. Failure = “Rivolt with coffee words”, or a
generic Apple-template app with no character.

## 2. Goals / non-goals / anti-goals

**Goals**
- A coffee-native visual identity in two modes — **Crema** (light) and
  **Espresso** (dark) — toggled from a gear in the top-right of every screen
  (Light / Dark / Auto). Dark stays the default (owner, Dec 12).
- The shot graph redesigned to be **modern and readable** and extended with four
  interactions: scrub-to-read, profile stage shading, best-shot ghost overlay,
  and a live-drawing glowing edge.
- Navigation reduced from **5 tabs to 4**: **Brew · Shots · Beans · Profiles**,
  Brew as the default screen, Home removed, Settings behind the gear.
- Every Shots row is its own shot graph; Beans leads with the active bag;
  Profiles pins the loaded profile.
- Light and dark both first-class (every surface, chart line, and pill legible
  in both — verified, not assumed).

**Non-goals**
- No change to app features, data model, machine/scale/coach behaviour, or the
  coach backend. This is UI/UX only. (`internal/`, `cmd/`, `ScaleManager`,
  `MachineConnection`, `CoachModel`, `ShotSaver`, `ProStore` are untouched
  except for colours/strings they surface.)
- No new paid gating. The app is fully open right now (owner, Dec 12); the
  revamp keeps StoreKit code dormant and hides paywall/Pro affordances, as
  today.
- No web *feature* or layout re-architecture: the web gets the new palette /
  identity at the token source and matching chart/component styling, not a
  ground-up IA change like iOS. (The 4-tab decision is an iOS-navigation call.)

**Anti-goals**
- Don’t ship a generic SF-default app with no identity (the “Daylight”
  direction was explicitly rejected).
- Don’t make the live Stop action a giant bright-red slab (explicit owner
  feedback — it must be calm but unmistakable).
- Don’t let any screen wrap its status strip to two lines (explicit feedback).
- Don’t keep Rivolt’s EV semantics (battery/charge/drive/gauge/route tokens and
  components) anywhere in the shipped app.

## 3. Constraints

- **Platform:** SwiftUI + SwiftData, iPhone, current deployment target. Views
  live in `ios/Caffeine/Views/`, theme in `ios/Caffeine/Theme/`.
- **Theme pipeline — the real state in THIS repo** (verified 2026-12-13, not
  what `tokens.json`’s header claims):
  - **iOS:** `ios/Caffeine/Theme/ThemeTokens.swift` is **generated** by
    `ios/Design/generate_theme.py` from `ios/Design/tokens.json`, and
    `ThemeTokensTests` fails if the committed Swift and the JSON disagree.
    `tokens.json` is a **standalone artifact copied from Rivolt** (full of EV
    roles: battery/charge/drive, gauge gradients, map/route, drive-mode bands).
    Its `generatedFrom: web/src/lib/designTokens.ts` header is **false here** —
    that file does not exist in this repo. So for iOS we **hand-edit
    `tokens.json`** to the coffee palette, fix its header, run
    `generate_theme.py`, keep `ThemeTokensTests` green.
  - **Web:** uses the **stock Tailwind palette directly** — `tailwind.config.js`
    has an empty `extend: {}`; components use `emerald-*` (~136 refs) and
    `neutral-*` class names, with chart/uPlot colours hardcoded in
    `web/src/index.css` and `web/src/components/ShotChart.tsx`. There is **no
    design-token module and no generator** linking web to `tokens.json`.
  - **Therefore “lockstep” is maintained by us**, not by a live generator:
    define the coffee palette once (below) and apply it in both places — iOS via
    `tokens.json`, web via a `tailwind.config.js` colour override plus the
    hardcoded chart colours. See §6 for the decided split.
- **Fonts.** Geist / Geist Mono are already bundled and licensed (SIL OFL, see
  `tokens.json → platform.fonts`). The revamp **keeps Geist** (my call — warm,
  neutral, tabular figures; changing the type family is extra scope with its own
  licensing/bundle work). Mono stays for live numeric readouts.
- **Units/tokens** map 1:1 web px → iOS pt; hex is sRGB. Keep the
  `roles / literals / scalars / icons` structure of `tokens.json` so the
  generator and drift test keep working.
- **Accessibility:** Dynamic Type must not break the metric tiles or graph
  legend (today they already use `minimumScaleFactor`); honour Reduce Motion
  (no live-draw animation / glow pulse when it’s on); VoiceOver labels preserved
  and extended to the new scrub control; contrast AA in both modes.
- **N/A to backend scale:** no server concerns.
- **Release mechanics:** ships as the next single version **v1.4.0 /
  ios-v1.4.0** (one number, per the repo’s version-sync rule). Subject to the
  iOS QA gate — signed-in simulator testing of every changed screen, single- and
  multi-day, before any tag; “Not verified” on a changed screen blocks the tag.
- **Fidelity:** approved mockups are the spec; visible differences from them in
  the build are defects, not “preview-time latitude”.

## 4. Approaches considered

Decided interactively with the owner over clickable iPhone mockups (saved in
`.superpowers/brainstorm/`). Two separate decisions:

**4a. Visual identity**
- **A · Crema** (warm light) — cream paper + espresso brown, editorial/calm.
- **B · Espresso** (premium dark) — warm near-black + glowing crema-amber accent,
  big tabular numbers.
- **C · Daylight** (bright Apple-native white, system colours) — safe but
  generic.

**Chosen: A + B as one identity in two modes.** Crema is the light theme,
Espresso the dark theme, of a single warm coffee-forward design; the gear
toggles between them. C was rejected as too generic (an anti-goal). This gives
Caffeine a distinctive identity while satisfying the owner’s light/dark-switch
request directly.

**4b. Tab architecture** (from today’s 5: Home · Brew · Beans · Shots · Profiles)
- **A · 4 tabs** — Brew · Shots · Beans · Profiles, Brew default, no Home,
  Settings in the gear. Conventional, clean.
- **B · 3 tabs** with a raised center Brew button; Profiles under the gear.
- **C · keep a Home** overview tab; Profiles under the gear.

**Chosen: A (4 tabs).** Home today largely duplicates Brew; its unique content
(machine status, counts, next preheat, recent shots) folds into Brew and
Settings. B’s center-button flourish wasn’t worth making Profiles a
second-class citizen; C keeps the redundancy we’re trying to remove.

**Graph enhancements** (multi-select, all adopted): scrub-to-read, profile stage
shading, best-shot ghost overlay, live-drawing glowing edge. Target-weight line
and tap-legend-to-isolate were offered and **deferred** (nice extras, not in
this scope).

## 5. The design

### 5.1 Identity & themes
- **Palette (replaces the EV tokens):**
  - Accent **crema amber** — dark `#F6A04A`, light `#C8742A` (glows in dark,
    solid in light). Replaces emerald everywhere (live pill, active tab,
    pressure line, primary/affirmative).
  - Backgrounds — Espresso (dark): page `#100C0A`, card `#19120F`, border
    `#2A211C`/`#221A16`; Crema (light): page `#F6EFE4`, card `#FFFFFF`,
    secondary surface `#EFE5D6`, border warm sand.
  - Text — dark: primary `#FFFFFF`/`#F2E9E2`, secondary `#9A8577`, tertiary
    `#8A7566`; light: primary `#2A1F16`, secondary `#8A7260`.
  - Chart series — pressure = accent amber (hero), flow = `#5FB0C9` (teal),
    weight = `#7FBA6B` (green), temperature = a muted warm line. Chosen for
    colour-blind-safe separation and legibility in both modes.
  - **Stop / destructive** — a *muted brick*, never a bright slab: dark = tonal
    fill `rgba(190,70,50,.16)` + border `rgba(190,70,50,.5)` + text `#E0785F`;
    light = `#EFE5D6` fill + `#9E4234` text + sand border. Smaller than a
    primary button.
- **Themes are one system.** Keep the `Pair(dark:light:)` token structure.
  Appearance is **already implemented** — `Appearance { system, light, dark }`
  in `AppSettings` (UserDefaults key `appearance`, default `.dark`), applied via
  `AppearanceWindows` (`overrideUserInterfaceStyle`, *not* `preferredColorScheme`
  — deliberate, so an open sheet doesn’t keep a forced scheme). The revamp
  **reuses this unchanged**: it only relabels `.system` as **“Auto”** in the UI
  and presents the three as a segmented control. Keep the stored raw values so
  existing users don’t lose their setting; dark stays the fresh-install default.
- Warm card treatment: soft shadow + 1px warm border (no cold neutral borders);
  radius 14–18. Keep the faint top-edge sheen concept from the current theme.

### 5.2 Navigation & chrome
- `RootView` `TabView`: **Brew (default) · Shots · Beans · Profiles**. Remove the
  `.home` case and `HomeView` from the tab set. Tab icons: Brew = cup, Shots =
  shot-graph line (not a generic chart), Beans = bean/leaf, Profiles = sliders.
  Active tab tinted crema amber; tab bar solid, safe-area padded.
- **Gear, top-right** on every tab’s nav bar (`SettingsGear` → `.settingsGear()`
  already exists; reposition/ensure it’s trailing). Opens Settings as a sheet.
- Home’s former content is rehomed: machine status → Brew header/strip (already
  there); counts + last-sync → Settings (or a small Brew footer); next-preheat +
  manual preheat → Brew controls / Settings; recent shots → the Shots tab is one
  tap away.

### 5.3 Brew (the hero) — `BrewView` / `BrewDashboard`
- Title “Brew”, gear top-right.
- **One-line status strip**, phase-first: `● Extracting · 93°` with a `LIVE · 0:28`
  pill on the right. No machine name in the strip (it’s implied); never wraps
  (`lineLimit(1)`, `nowrap`). When disconnected, the strip shows connection
  state and the discovery affordance.
- **Shot graph card** as the hero (see 5.6).
- Below the graph: **derived shot facts** — Dose · Ratio · Peak — replacing the
  raw four-tile grid as the primary read, with the big live **Weight** retained
  as the single large number. (Raw bar/ml·s/g·s remain available in the graph
  legend live-values.)
- **Primary action**: Start (accent) / Stop (muted brick, see 5.1). While
  extracting, Stop sits directly under the header so it never scrolls away
  (preserve current behaviour).
- Profile chooser (menu), Tare/Preheat/Purge/Raise/Reset/Exit controls — keep
  current logic (`BrewDashboard.controls(for:)`), restyled; destructive controls
  use the muted-brick tone, not bright red. **Fix the button-label wrapping bug**
  (Pur/ge, Rais/e) noted on iPhone 17 Pro: size to fit, no mid-word breaks.

### 5.4 Shots — `HistoryView`
- Title “Shots”, gear top-right.
- A list of **shot cards**, each leading with a **mini shot graph** (sparkline of
  pressure + flow), then bean · profile name, time-ago, star rating, and
  `ratio · time`. The graph is the identity of the row (owner: “shot graph is
  the main thing … bigger, tappable”). Tapping opens the full shot detail with
  the full interactive graph.
- Search/filter preserved.

### 5.5 Beans — `BeansView`
- Title “Beans”, **`+`** to add (top-right; gear still reachable — `+` is the
  primary action on this tab, gear via nav or an overflow; builder picks the
  cleaner of: `+` leading-of-trailing pair, or `+` as the trailing primary with
  gear moved into Settings-only reach on this one tab — see §6 minor).
- **Active bag** as a highlighted card at the top (roaster, origin/process/roast
  level, roasted-ago, grind, RPM, an ACTIVE pill in green). Other bags as a list
  below. Scan/QR add-flow preserved (`BeanScanView`).

### 5.6 The shot graph — `ShotChart` (the centrepiece)
Modernised rendering:
- Smooth (monotone/curved) lines, not jagged segments; 2.4–2.6pt, round caps.
- Three soft horizontal gridlines + a **time axis** (0:00 → elapsed).
- A **legend with live values** — `8.9 bar · 2.1 ml/s · 36.4 g` — colour-dotted.
- Glowing endpoint dots at the live edge (glow suppressed under Reduce Motion).
- Pressure gets a soft gradient area fill in the accent colour.

Four interactions (all adopted):
1. **Scrub to read** — drag anywhere on the graph; a vertical guide + a readout
   bubble shows time + bar/flow/weight (and temp) at that x. VoiceOver:
   adjustable value. The current detail-view already has some scrub plumbing;
   extend it and bring it to the live Brew graph.
2. **Profile stage shading** — faint vertical colour bands behind the curve for
   the loaded profile’s stages (pre-infusion / ramp / hold / decline) with tiny
   labels, derived from the profile definition already fetched for Brew.
3. **Best-shot ghost overlay** — overlay the best (or last) pull on the same
   profile as a faint dashed line, so drift is visible live while brewing and on
   the detail view. Toggleable.
4. **Live-drawing glowing edge** — on the live Brew graph the curve extends in
   real time with a soft glow and a pulsing head; a subtle haptic tick on shot
   start and stop. Entirely static (no glow/pulse/haptic) under Reduce Motion.

### 5.7 Profiles — `ProfilesView` / `ProfileDetailView`
- Title “Profiles”, gear top-right. List of profile cards: a coloured
  rounded-rect thumbnail (or the machine’s profile image when present), name,
  stage-count · temperature, and a **LOADED** pill (crema) on the currently
  loaded one, pinned to the top. Detail/edit flow and “apply AI recipe”
  preserved, restyled.

### 5.8 Settings — `SettingsView` (sheet from the gear)
- Sheet, title “Settings”, close `✕`.
- **Appearance** section first: a Light / Dark / Auto segmented control (the
  owner’s requested switch), bound to the new `AppSettings` appearance pref.
- Machine (connection, scale), Coach & alerts (AI provider, notifications
  toggle, preheat schedule), plus the former Home facts (counts, last sync,
  manual sync). Existing settings logic preserved.

### 5.9 Motion & haptics
- 200ms ease-out state transitions (existing `motion.ms` scalar); none under
  Reduce Motion.
- Haptics: light impact on Start, a distinct one on Stop, selection tick on tab
  change and scrub detents. Haptics are independent of Reduce Motion (iOS has no
  app-level haptics-disable beyond the system switch, which `UIFeedbackGenerator`
  already respects); the live-draw **glow/pulse animation** is what Reduce Motion
  suppresses.

### 5.10 Components touched
Restyle, don’t re-architect: `Theme/*` (Theme, ThemeTokens[generated],
ThemeSurfaces, ThemeControls, ThemeSegmented, ThemeSection, AppearanceWindows),
and Views listed above. Add: an `Appearance` enum + storage in
`App/AppSettings.swift`; scrub/ghost/stage additions in `Views/ShotChart.swift`.
Remove EV-only tokens/components from `tokens.json` and any Swift that only
served them.

## 6. What’s left to the builder

**Token source of truth / web — DECIDED (b), 2026-12-13: restyle both clients.**
No live generator links them in this repo (see §3), so the one coffee palette is
applied in two places and kept consistent by review:
- **iOS:** hand-edit `ios/Design/tokens.json` to the coffee roles/literals (drop
  the EV ones), fix its `generatedFrom` header to name `tokens.json` itself as
  the source, run `ios/Design/generate_theme.py`, keep `ThemeTokensTests` green.
- **Web:** override Tailwind’s `emerald` scale → crema-amber and `neutral` →
  warm in `web/src/tailwind.config.js` `extend.colors` (recolours all ~136
  accent refs + neutrals at once), then fix the hardcoded chart/uPlot colours in
  `web/src/index.css` and `web/src/components/ShotChart.tsx`. Palette and
  component colours only — not a web layout/IA re-architecture.
(Rejected: (a) iOS-only — would let the two clients drift.)

**Minor calls left to the builder (settle and note in the PR):**
- Beans-tab gear vs `+` placement (both must be reachable).
- Exact derived-facts chosen for the Brew sub-row if a profile lacks dose data
  (fall back gracefully).
- Icon path details for the new tab glyphs (keep the `icons` block in
  `tokens.json`).
- Whether the best-shot ghost defaults on or off on first use.

**Then:** build via the normal plan → implement → review flow, match the
approved mockups, satisfy the iOS QA gate, ship as v1.4.0 / ios-v1.4.0.

---

## 7. Builder-check resolutions (2026-12-13)

A fresh iOS engineer reviewed this doc against the code. Corrections folded into
the body above (appearance mechanism §5.1, haptics §5.9). Remaining points
settled as builder calls — recorded here so they can be checked:

- **Mockups are ephemeral; this doc is the authority.** The clickable mockups
  live in `.superpowers/brainstorm/` (gitignored, not durable). Where they and
  this text could disagree, **the text wins**, so the token values below are the
  contract, not the mockup pixels. Concrete palette (my call, filling the gaps):
  - accent amber — dark `#F6A04A`, light `#C8742A`
  - page — dark `#100C0A`, light `#F6EFE4`; card — dark `#19120F`, light
    `#FFFFFF`; secondary surface — dark `#1C1613`, light `#EFE5D6`
  - border — dark `#2A211C` (strong `#2A221D`), light `#E3D6C4` (strong `#D9C7B0`)
  - text dark — primary `#F2E9E2` (titles/big numbers `#FFFFFF`), secondary
    `#9A8577`, tertiary `#8A7566`; text light — primary `#2A1F16`, secondary
    `#8A7260`, tertiary `#A0836A`
  - chart — pressure = accent amber, flow `#5FB0C9`, weight `#7FBA6B`,
    temperature dark `#D98C7A` / light `#B5563F`
  - stop/destructive — dark fill `rgba(190,70,50,.16)` / border
    `rgba(190,70,50,.5)` / text `#E0785F`; light fill `#EFE5D6` / text `#9E4234`
    / border `#D9B8A8`
  - live pill — dark fill `rgba(240,138,60,.18)` / border `rgba(240,138,60,.4)`
    / text `#F6A04A`; light fill `#C8742A` / text `#FFFFFF`
  - radii — card 16, inner 12; card shadow — dark `0 2px 10px rgba(0,0,0,.45)`,
    light `0 2px 10px rgba(120,80,40,.07)`. Keep Geist; keep existing type scalars.
  - **AA tuning (ruling, Task 1).** The light hexes above were placeholder
    targets; several failed the ≥4.5:1 AA that the Global Constraints require,
    so they were darkened in light mode to pass: `textSecondary` → `#6E5A49`,
    `textTertiary` → `#7D5F47`, `chartFlow` → `#2C7893`, `chartWeight` →
    `#3F7D2E` (dark-mode values unchanged). The **committed
    `ios/Design/tokens.json` is now the authoritative source for exact hexes**
    (drift-tested against `ThemeTokens.swift`); this list documents intent. The
    web (Task 2) must use these AA-tuned light values, not the originals, for
    text/chart colours.
- **Stage shading data (§5.6-2):** use the per-shot `profileJSON` snapshot that
  `ShotRecord` already stores (so edited/deleted profiles don’t break historical
  shots — no data-model change, non-goal respected). If `ShotSample` carries a
  stage index/marker, draw exact bands from the recorded boundaries; if it does
  not, estimate boundaries from the profile’s stages/triggers and **render the
  bands as explicitly approximate** (or omit them) — never draw precise-looking
  bands that silently drift. Builder to check `ShotSample` during planning.
- **Shots-row mini graph (§5.4):** `ShotRecord.samplesData` holds the full trace
  per shot (machine and scale), so rows have real data; downsample for the list,
  and show a flat placeholder for any row whose `samples` is empty.
- **Ghost overlay “best” (§5.6-3):** best = highest `rating` on the same
  profile, ties broken by most recent; if no shot on that profile is rated, fall
  back to the most recent and label it “last”. If there’s no prior shot, no
  ghost. Toggle persisted in `AppSettings`; default **on** on the detail view,
  **off** on the live Brew graph. The live ghost is time-aligned to elapsed shot
  time.
- **Brew derived facts (§5.3):** Dose from `ShotRecord.doseGrams` (→ live:
  active bean’s dose or `AppSettings.defaultDose`); Ratio = weight ÷ dose,
  updating live; Peak from `ShotMetrics`. Show “–” when a value is unknown rather
  than hiding the tile. Raw bar/ml·s/g·s stay live in the graph legend values.
- **Gear placement (§5.2):** `SettingsGear` moves from `.topBarLeading` to
  `.topBarTrailing` on every tab. Shots keeps a `.searchable` field (not a
  toolbar button); Beans’ `+` takes the trailing primary slot with the gear
  reachable alongside it; Profiles’ gear is trailing.
- **First-run / empty state (§5.2):** with Home gone, **Brew is the first screen
  a new user sees.** Its disconnected state hosts “set up your machine”
  (discovery / enter address) and the notification-permission prompt. No separate
  onboarding tab.
- **EV-token removal (§5.10):** grep every consumer of the gauge/route/drive/
  battery tokens and components before deleting; update `ThemeTokensTests`
  fixtures to the new role set. A miss here is a compile error, caught in build.
