# DEADZONE: Final Descent
## Development roadmap · v1.1 · December 17, 2026

**First milestone** — Run two consecutive Solo rounds on the baseplate. The server starts the countdown, counts survivors, declares the winner once and resets without restarting Studio. Use a temporary two-player setup. Save the 30-player test for later.

[Game design and decision register](GAME_DESIGN.md) · [Repository instructions](AGENTS.md)

### Starting point

The initial commit d21ef2a contains the Rojo starter project and development instructions. The developer confirmed the two-player simulation, client and server startup messages, and shared module execution on both sides. These checks establish the development setup. Gameplay is still to be built.

**Before delegating code**, review this replacement for the squad-first paragraph in AGENTS.md. Preserve its other instructions, including individual reports, naming preferences and Git approval.

> Build an original first-person battle royale. Launch with Solos. Each entrant belongs to a team of one. The last surviving entrant wins, subject to the approved redemption rules. Disable automatic respawns during active matches. A successful redemption is an explicit return. Squad victories and teammate buy-backs apply only to future team modes. Consult GAME_DESIGN.md for decisions and ROADMAP.md for the current milestone.

### Planning estimates

These are rough hours of hands-on work for one developer learning Luau with agent assistance, including integration and basic testing. They assume placeholder assets through the first playable build. Custom modeling, animation, sound production and repeated balance passes can extend the estimates significantly. Re-estimate after each milestone.

| Phase | Hours | Main responsibility | Build and exit test |
|---|---:|---|---|
| 0 · Align instructions | 1–2 | Primary | Review both documents, reconcile AGENTS.md, inspect Rojo mappings and approve proposed names. Confirm code is unchanged. |
| 1 · Solo round | 4–8 | Server and QA | Implement the lifecycle below. Demonstrate two rounds, a canceled countdown and a disconnect. |
| 2 · Docks visual test | 8–20 | Environment and performance | Build one lane with a container, warehouse, cover, R15 avatar and golden-hour lighting. Compare to the approved docks image. Record performance before expanding. |
| 3 · First-person controls | 12–24 | Client and server | Add camera, movement and slide canceling. Verify sprint recovery, movement limits and camera clipping on stairs and walls. |
| 4 · Combat prototype | 18–36 | Combat and QA | Test three weapons, health, plating and elimination. Show identical base damage across rarity, visible long-range drop and rejection of invalid hits. |
| 5 · Playable island | 16–32 | Map and match | Block out the six locations, flight path, parachutes, five shrinks and two moving circles. Verify reachable circles, gas damage and a finish by 15:00. |
| 6 · Loot and economy | 18–36 | Systems and UI | Add chests, inventory, cash, buy stations and three contracts. Two simultaneous opens award one loot bundle. Failed purchases preserve cash. |
| 7 · Second chances | 10–22 | Match and QA | Add self-revive, spectating and redemption. Test a lone entrant, arena timeout, late closure, reconnects and a pending redeployment during victory checks. |
| 8 · Population | 20–50 | Bot behavior and performance | Add bot navigation, loot, combat and gas avoidance. Increase population in steps. Verify fill to 30, no late joins and one winner. |
| 9 · Content and presentation | 40–100+ | Art, UI and gameplay | Expand to 15 weapons, Gunsmith, loadouts, perks, streaks, vehicles, weather, operators and lobby. Test each in separate increments. Verify readable HUD, consistent hitboxes and vehicle warnings. |
| 10 · Progression and store | 20–45+ | Persistence and QA | Separate permanent unlocks from match state. Test save failures, rejoining, duplicate purchase events and premium trade-offs before enabling purchases. |
| 11 · Closed playtest | 12–30+ | Primary and testers | Run repeated full rounds, collect timing and performance data, fix blockers and check onboarding. Keep ranked, squads and seasons off. |

**Winter-break target** — Prioritize phases 0–2 and one movement or weapon experiment. A polished dock lane with a working match loop is a useful portfolio milestone. The full launch scope needs separate estimates after the prototype.

## Platform rollout and release checks

Target all six platform groups at launch. Track each as untested until verified. These checks run alongside the phases above. Plan for roughly 80–160 hours of platform work, some overlapping UI, optimization and testing already listed. Revise after the first device tests.

| Stage | Owner and target | Evidence required |
|---|---|---|
| Prototype · phases 0–4 | Client developer on Windows and macOS | Define shared actions before binding keys. Verify input switching, movement, shooting and readable prompts. Record frame rate and memory on each OS. |
| Alpha · phases 5–8 | Controller developer on PlayStation and Xbox | Complete a round and navigate every available menu using only a controller. Test focus recovery, stick drift, slide canceling and TV readability. Include a PS5 test. |
| Beta · phases 9–11 | Touch developer on Android and iPhone/iPad | Check small phones and tablets. Aim while moving and firing, plate up, loot and buy items. Verify safe areas, adjustable layout and performance through a full match. |
| Launch review | QA and primary agent across all six groups | Verify supported device settings, a mixed-device match where cross-play is allowed, account progression after switching devices, aim balance and stable performance. Record hardware, inputs, observed results and unresolved issues per platform. |

Use Studio emulation for early checks and actual devices for release decisions. If a platform fails, document the defect and agree on a fix or release delay before enabling it. One agent owns shared input files at a time.

## First coding session

**Suggested 90-minute timebox** — Spend 10 minutes reconciling instructions, 15 defining the round rules, 40 on a minimal server implementation and 25 testing. Continue phase 1 next session if needed.

### Prototype rules for review

| State | Server behavior | Transition |
|---|---|---|
| Waiting | Clear prior round data. Track connected players. | Two test players start countdown. |
| Countdown | Use a five-second test timer. | Cancel below two. Otherwise lock roster and spawn each entrant once. |
| Active | Track living entrants by round. Elimination or leaving removes an entrant once. Late joiners wait. | One survivor wins. Zero survivors draw. Apply a configurable deadline. |
| Results | Publish one outcome and detach round-specific listeners. | After five seconds reset to Waiting. |

Use a separate development configuration. The launch target remains one real player, a 30-second lobby countdown and bot fill to 30. Keep the prototype on a baseplate. Add the helicopter, gas and redemption states in their scheduled phases. Never grant a win to an empty server.

### Delegation plan

| Owner | Allowed scope | Handoff |
|---|---|---|
| Primary | Plan, review and integrate. Own shared definitions and Rojo configuration. | Agree on names, round states and event data before parallel edits. |
| Server agent | Server code only | Report round ID, state, deadline, survivor count and outcome. Explain how duplicate events are handled. |
| Client agent | Client code only after the data format is agreed | Display state, countdown and outcome. Never decide who wins. |
| QA agent | Read-only review and test design | Compare observed results with the acceptance cases. Flag every unrun test. |

Start with the server and read-only QA agent. Add the client agent once the server data format is stable. Each agent reports its own work, files, reasons, tests, risks and learning points. The primary agent reconciles disagreements and summarizes remaining work. One editor per file.

### First prompt for local Codex

> Read AGENTS.md, GAME_DESIGN.md, ROADMAP.md and default.project.json. Plan phase 1 only. Explicitly flag any unresolved conflict between Solo and squad rules. Spawn two read-only agents in parallel, one to propose the server lifecycle and one to design failure tests. Propose the smallest file list and names for my review. Give individual reports and a short combined recommendation. Do not edit files, stage, commit or push.

### Manual acceptance checklist

Keep Rojo running. Use one Studio client for waiting-state checks. For multiplayer checks, use Server & Clients with two clients and end the session afterward to reduce load on the MacBook.

- [ ] One player stays in Waiting without receiving a win.
- [ ] A second player starts one countdown. Disconnecting before it ends cancels it.
- [ ] Both players enter Active once. Both see the same round ID and remaining count.
- [ ] Reset one character during Active. Confirm no automatic return, one survivor and exactly one result.
- [ ] Repeat with a disconnect. A repeated removal event must leave the count unchanged.
- [ ] Confirm a second round starts with clean state and no duplicate messages.
- [ ] Simulate a simultaneous elimination, a late join and an expired timer in controlled tests. Record anything that still requires a test harness.

Capture server and client output, actual versus expected results, and unresolved errors. Count only observed passes. Request a Git preview after review. Require explicit approval before staging, committing or pushing.

## Visual quality and performance

Use the approved Breakwater Docks image as an art target. Compare the same camera angle on the empty baseplate, gray dock geometry and finished lane. Record graphics setting, resolution, test duration, client count, frame rate and memory. Repeat a fixed walk through the lane for 60 seconds after loading. Trial 60 FPS at medium on the developer's MacBook. Treat it as a goal until measured.

If performance drops, toggle shadows, particles, reflections and distant detail individually. Keep weapon silhouettes, cover geometry and hazard indicators intact. Test bot counts of 0, 5, 15 and 29 with one human. Record server simulation cost separately from client rendering. Avoid using multiple local Studio windows as the sole prediction of live performance.

## Release gates

- **Prototype** — Two clean rounds, reliable outcome and a measured visual sample.
- **Playable alpha** — A complete drop-to-victory loop, a readable HUD and a match timer that cannot exceed 15 minutes.
- **Closed beta** — Full population tests, reconnect handling, repeatable economy tests and stable progression. Record match length, time to first fight and human versus bot counts.
- **Public launch** — Resolve critical defects, check original asset rights and title distinctiveness, review store behavior and verify rollback. Keep a known working Git revision.
- **Later** — Add Duos before larger squads. Consider ranked when separate queues remain healthy. Consider a seasonal pass only after sustained participation and a realistic content schedule.
