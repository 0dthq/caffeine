# Preheat via the server, defined from the phone — Design (Approach A)

**Date:** 2026-12-16
**Status:** Approved approach (owner chose "A"); building without a per-step gate
(owner Dec 16: "go ahead and do not ask anymore").

## Intent / the why

The owner's correction: **preheat must autonomously launch the machine on a
schedule we define — not remind the user to tap a button.** A phone cannot wake
itself to warm the machine before the owner is up; a box that is always on can.

The good news found during recon: **that engine already exists and runs.** The
`caffeine` Go binary in the lab k3s cluster runs a `preheat.Scheduler` that ticks
every minute and fires `GET ${MACHINE_URL}/api/v1/action/preheat` whenever an
enabled schedule's `HH:MM` + weekday matches the current time in `America/Chicago`.
It is deployed today (`ghcr.io/0dthq/caffeine:1.0.1`, `MACHINE_URL=192.168.1.178`,
`TZ=America/Chicago`, replicas 1).

Two gaps remain, and this is the whole project:

1. **Schedules are defined in the wrong place.** The only way to create server
   schedules today is the caffeine **web UI**, which the owner is retiring. The
   iPhone app has its own `PreheatSchedule`, but it is *local-notification only*
   ("the phone cannot wake itself... each one is a notification the user taps") and
   never reaches the server's engine. So the autonomous engine runs against an
   empty (or stale) schedule table.
2. **The web app should retire.** The owner wants the hosted coach + the iPhone app
   to be the product; the self-hosted web UI is redundant with the iPhone app.

## Goals

- Preheat schedules the owner sets **on the iPhone** drive the **server's**
  autonomous engine, so the machine warms on schedule with the phone asleep,
  away, or off.
- Retire the caffeine **web UI** without losing the preheat engine or machine
  proxy (keep the binary headless).
- Keep the security posture the owner set on Oct 26: **caffeine is LAN-only and
  has no login.** Introduce **no new internet exposure** of machine control.

## Non-goals / anti-goals

- **No public exposure of the caffeine API.** It has no auth; a public route would
  let anyone warm (or, via the proxy, command) the machine. It stays on the `lan`
  entrypoint (`:9443`, `192.168.1.0/24` only). This is a hard line — building a
  public tunnel/Ingress for it would be a failure even if "it works."
- No multi-user / multi-machine model. Single owner, single machine.
- No change to the coach (hosted AI) — it is already deployed and healthy.
- Not deleting the `caffeine` Argo app or its PVC — it is the preheat engine's home.

## Current architecture (verified Dec 16, origin/main)

- **caffeine binary** (`cmd/caffeine`): HTTP server on `:8080` serving (a) a JSON
  API under `/api/v1/...`, (b) an embedded React SPA, (c) a machine proxy, (d) the
  live WS hub, plus background workers: shot syncer, live recorder, and the
  **preheat scheduler**. One SQLite DB under `/data` (NFS PVC).
- **preheat API** (already present): `GET/POST /api/v1/preheat/schedules`,
  `PUT/DELETE /api/v1/preheat/schedules/{id}`, `GET /api/v1/preheat/status`,
  `POST /api/v1/preheat/now`. Schedule model:
  `{id, name, enabled, time_of_day:"HH:MM", weekday_mask: 7-bit Sun=bit0, ...}`.
- **infra** (`rivolt-infra` `apps/platform/caffeine`): Deployment (replicas 1,
  Recreate), ClusterIP Service, **LAN-only Ingress** `caffeine.rivolt.dev` on the
  `lan` entrypoint. DNS is grey-clouded → LAN resolution only.
- **iPhone app**: talks **directly to the machine** on the LAN (`MachineClient`,
  `GET machine/api/v1/action/preheat`) and to the **coach** (public). It does
  **not** talk to the caffeine server for anything today. Preheat = local
  `UNUserNotification` reminders (`PreheatSchedule`, `Notifications`,
  `PreheatRemindersView`).

## Approaches considered

- **A — keep caffeine headless as the schedule store + engine; iPhone is its
  client (CHOSEN).** Smallest change that delivers the intent: the engine already
  works; we only need to (1) point the phone's schedules at its API and (2) stop
  serving the web UI. LAN-only posture is preserved. iPhone edits schedules when
  home; the server fires them anywhere.
- **B — move the scheduler into the coach (public, authenticated).** Lets the
  phone edit schedules from anywhere, but the coach would need a LAN path to the
  machine (it has none — it is a public AI proxy), plus a new auth model and a new
  way to reach `192.168.1.178` from outside the LAN. Large, and it re-introduces
  the "command the machine from the internet" surface we want to avoid.
- **C — on-phone scheduling only (local notifications, status quo).** Rejected by
  the owner's correction: the phone cannot fire preheat while asleep/away.

## The design (Approach A)

### 1. iPhone: schedules live on the server

- Add a small `CaffeineServerClient` in `CaffeineKit` that speaks the preheat API
  (`GET/POST/PUT/DELETE /api/v1/preheat/schedules`, `GET /preheat/status`,
  `POST /preheat/now`). Base URL is the caffeine server on the LAN.
- **Reaching the server (my call):** reuse the machine-discovery/connection the app
  already has. The caffeine server is on the same LAN; the app gets a
  `caffeineServerURL` setting (default: derive from the configured machine host, or
  a manual field in Settings beside the machine IP). When unreachable (phone away),
  schedule editing is read-only/offline with a clear "connect on home Wi-Fi to
  change schedules" state — the **server keeps firing** the last-saved schedules
  regardless.
- **Map the models (my call):** iPhone `weekdays: Set<Int>` (1=Sun…7=Sat) ↔ server
  `weekday_mask` (Sun=bit0…Sat=bit6): `mask = Σ 1<<(wd-1)`. iPhone `hour`+`minute`
  ↔ server `time_of_day "HH:MM"`. `name`/`enabled` map directly. A tiny pure
  mapper, unit-tested both directions, is the risk-bearing piece.
- **Local notifications become a labeled fallback (my call), not the mechanism.**
  Keep the ability to also get a phone reminder, but the copy changes from "tap to
  preheat" to "your machine will preheat at 7:00" because the server now does it.
  Rationale: deleting the notification code is out of scope and a reminder is still
  nice; but the primary promise is now server-driven. The Brew pre-warm card shows
  the server's `/preheat/status` (`next_scheduled`, `last_triggered`, timezone)
  when connected.

### 2. caffeine server: go headless

- Add a `--headless` flag (env `HEADLESS=1`). When set, the binary mounts the JSON
  API, the machine proxy, the preheat scheduler, and `/api/health` — but **not** the
  SPA routes. Everything the iPhone needs stays; the browsable web app is gone.
- Behaviour unchanged when the flag is off, so existing/dev use is unaffected.
- (The embedded SPA assets can stay in the binary for now; removing the `web/`
  build from the image is a later cleanup, not required to retire the UI.)

### 3. infra: minimal, LAN-only

- Bump the image to the new tag; add `--headless` (or `HEADLESS=1`).
- **Keep** the Deployment, Service, and the **LAN** Ingress — the Ingress is now
  the iPhone's path to the API, not a web UI. Rename intent in comments; no new
  entrypoint, no tunnel, no auth. Still `:9443`, `192.168.1.0/24` only.
- No PVC change; schedules persist in the same SQLite DB.

## What's left to the builder

- The iPhone server-URL discovery detail (derive-from-machine vs manual field):
  implement the manual field in Settings first (certain to work), wire
  derive-from-machine only if the machine host trivially yields the server host.
- Exact Brew card copy for the server-driven state.
- Whether to keep writing local notifications by default or make them opt-in
  (default: keep on, relabeled).

## Security note (the one hard constraint)

caffeine has no authentication by design and must stay LAN-only. Every step is
checked against: *does this make machine control reachable from the internet?* If
yes, it does not ship. The iPhone edits schedules only on the home LAN; that is an
acceptable limitation, not a bug — the autonomy lives in the always-on server, not
the phone.
