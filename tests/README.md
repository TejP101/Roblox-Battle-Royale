# DEADZONE testing guide

From the repository root in a terminal, run

```sh
python3 -B tests/run.py
```

No Codex session, running Studio instance, Rojo server, network or Python packages are needed. Use the runner above instead of generic Python test discovery. It registers the Luau cases, checks their inventory and runs the build checks. Exit code 0 means all cases and checks passed. A nonzero exit means the run failed or is incomplete. Run one suite at a time.

## Setup on macOS

Use Python 3.10 or newer, Rojo 7.8.0 on PATH and [official Luau 0.750](https://github.com/luau-lang/luau/releases/tag/0.750). The personal install directory is `~/.local/share/luau/0.750`. The runner uses this directory directly. To use another location, set `LUAU_BIN` to the directory containing both tools.

For a fresh installation, download `luau-macos.zip` from that release and compare `shasum -a 256 luau-macos.zip` to the release digest before extracting. The expected archive digest is `e8f395aa1e9451e1d0fd24d5a4a24be98e54b525e3a38ac10ece717efe028e01`. Extract only `luau` and `luau-compile` there and ensure both are executable. The runner checks their individual hashes on macOS. Review the version, archive and executable hashes together for any upgrade. Rojo and Python are separate prerequisites.

## What runs

1. Compile original Luau files in `src/` and `tests/`. Compilation detects syntax problems. It does not perform full Roblox type analysis.
2. The adapter wraps the current Luau sources in a temporary script and supplies simulated Roblox services. The real server entry point starts each scenario. HUD integration tests also run the real client entry point and inspect the interface it creates.
3. Validate the manifest, then run one fresh Luau process per scenario. All tests use independent event listeners and a controllable clock. Canceled countdown attempts can still wake up, so the game must reject stale work. Explicitly canceled preparation and Active timers leave the queue. Advancing five simulated seconds does not take five real seconds.
4. Build a temporary Rojo place, verify all eight production scripts and modules and their locations, and check that tests stay out of the game. Temporary files are discarded. No project files are rewritten.

| Group | Cases | What to inspect when a check fails |
|---|---|---|
| Waiting | A01–A06 | Minimum players, existing players, duplicate startup and Studio-only guard |
| Countdown | B01–B06 | Five-second deadline, one completion and population changes |
| Edge cases | C01–C07 | Rapid rejoin, stale and duplicate events, both orders at expiry and 100 canceled attempts |
| Match status | D01–D05 | Published fields, revisions, deadline clearing, safe hold and no automatic respawns |
| Spawning | E01–E12 | Protected pads, one load per player, shared timeout, solo and Studio isolation |
| Active | F01–F11 | Roster cutoff, early and delayed timer callbacks, cleanup and protected Waiting |
| Disconnects | G01–G11 | Departures, reconnects, delayed removal events, replacements and accurate counts |
| Arena | H01–H04 | Pad order, bounds, lighting restoration, anchored geometry and part budget |
| HUD | I01–I16 | Formatting, announcements, LocalScript startup, actual label assignments, cleanup and chat clearance |

There are 78 scenarios. Session 1 retains A01–A06, C04–C05 and D01 unchanged. B01–B06 and C01–C03, C06–C07 now check the transition to Active instead of the old readiness log. D02–D05 expect preparation, controlled spawns, an Active deadline and a protected hold after expiry.

The server tests normally force multiplayer to keep their starting conditions stable. Use `newWorld({ solo = true })` for solo, or `newWorld({ useDefaultMode = true })` for the current setting in `DevelopmentConfig.luau`. Set `studio = false` to check published-game isolation.

The runner prints passing, failing, intentionally skipped and blocked case totals. Missing prerequisites block affected checks. Missing files, broken case registration and zero discovery must never give a green run. The timeout is ten real seconds per case. Use `python3 -B tests/run.py --timeout 20` to investigate slow hardware. Investigate a hang before extending this limit. Memory is peak resident memory for Python and the largest completed child separately. Their peaks need not occur at the same time. Neither figure estimates Studio memory or frame rate.

## Add a test

1. Choose a behavior and reproduce it in the closest spec under `tests/session1/` or `tests/session2/`. Use the next unused ID. For instance, append A07 to the returned table in `Waiting.spec.luau` and change Waiting's count from 6 to 7 in `SPECS` in `test_session1.py`. Keep IDs unique and stable.
2. Each entry is a function that receives `newWorld`. Call `w:start()` to run the real startup script. Drive joins, departures and time through the fake world. Assert observable behavior with a useful failure message. Example for a new population check

```luau
A07 = function(newWorld)
    local w = newWorld({ initial = 30 })
    w:start()
    assert(w:latest().connectedCount == 30, "Startup dropped a connection")
    assert(w.clock:pending() == 1, "Only one countdown should start")
end,
```

3. Register a new group in `SPECS` in the corresponding Python adapter. Session 2 HUD cases share `Active.spec.luau` and use `HUD_CASES` in `test_session2.py`. For a client check, call `local gui, client = w:startClient(w.initial[1])` after server startup with at least one initial player. Inspect labels through `gui:FindFirstChild("MatchStatusUI")` and fire `client.Destroying:Fire()` to test teardown. For a new gameplay system, extend the adapter's source bindings and spec discovery, and the build assertions for its real Rojo layout. Unregistered specs are rejected. Extend the fake API only where necessary. Never implement the expected game rule inside the fake.
4. Run the full command. For bug fixes, first confirm that the new test detects the failure, then verify the reviewed fix. Avoid changing existing expectations unless the design changed. An approved deferral can be listed in `SKIPS` with its ID and reason. Skipped tests prevent an overall pass.
5. If a case fails, read its ID, spec and assertion message. A missing simulated API, changed log phrasing or unsupported object type might indicate a fixture problem. Confirm uncertain behavior in Studio before diagnosing a game defect. The simulated encoder checks payload publication, not actual JSON text. HUD checks inspect simulated instances, text, visibility and dimensions. Studio is still needed for Roblox replication, physics, animation timing, pixel rendering and performance.

## Targeted Studio checks

Sync the local baseplate with Rojo. Stop play before changing `SoloTestingEnabled` in `src/server/DevelopmentConfig.luau`. Start a fresh playtest after syncing each change.

1. With the default `true`, use one client. Expect SOLO TEST, a three-second countdown, one controllable avatar, 1 IN ROUND and a 10:00 timer after preparation. Verify movement and jumping. Reset should not automatically spawn another character.
2. With `false`, one player waits without an avatar. In Server & Clients use two clients, then disconnect one during the five-second countdown. Verify Waiting and no spawn at the original deadline. If you add a replacement, expect a fresh five seconds.
3. Start a fresh two-client run. Expect opposite corners, one spawn each and 2 IN ROUND. Compare both timers with the server deadline in `ReplicatedStorage.MatchStatus`. Loading has a shared 15-second limit. The 60-second timer begins when both are ready.
4. Disconnect one during Active. Expect 1 IN ROUND and the same deadline. A reconnecting player waits without a character. At expiry verify MATCH ENDED, character cleanup, zero participants and protected Waiting. Restart play to retry. There is no automatic next round or winner yet.
5. In a short landscape window, open chat and check that the countdown and announcement clear chat and the footer. Close chat and check the layout recovers. Verify the transitions visually.
6. Close test windows and restore your prior toggle value. Run one automated suite at a time. Studio observations are separate from automated totals.

## Regression evidence

The source hash covers the complete src tree and Rojo project file. The suite hash covers the test Python and Luau files. Each reviewed baseline has a machine-readable HTML comment. The runner reads all records and never updates them. Matching test IDs, suite fingerprint and verified macOS tooling permit comparisons across changed game source. Previously passing cases that now fail are candidates for investigation. Changes to tests require a fresh reviewed baseline. No matching baseline means no historical claim.

Before appending a record, independently validate a full clean run, verify failure detection in a disposable copy, review intended changes and preserve earlier records in this guide. Update the source reference, both hashes and exact passed ID list only after review. Run again to confirm comparison. Never include a skipped, blocked or failed case as passed.

### Verified Session 1 baseline

Game source at `a5391be96c3decd5b6e83001f1bd926ff9909b24` with the test suite identified below. The suite was added after this game commit. All 24 scenarios, the inventory, compilation of 11 files and the Rojo build passed on macOS with Luau 0.750 and Rojo 7.8.0. No skipped or blocked cases. The separate fault checks used disposable copies. Unsupported simulated services or classes explicitly flagged by the fixture count as blocked, not as game failures.

- Source SHA-256 `64abf58dc351261af57b4ea67a6b18dafa502ba981fa0ef2444d5c16c8931adf`
- Test suite SHA-256 `191669e2f16623aacdebe6ea7310b5e769ed05d12855e544773b4406fe1117c6`

<!-- verified-baseline: {"gameCommit":"a5391be96c3decd5b6e83001f1bd926ff9909b24","source":"64abf58dc351261af57b4ea67a6b18dafa502ba981fa0ef2444d5c16c8931adf","suite":"191669e2f16623aacdebe6ea7310b5e769ed05d12855e544773b4406fe1117c6","passed":["A01","A02","A03","A04","A05","A06","B01","B02","B03","B04","B05","B06","C01","C02","C03","C04","C05","C06","C07","D01","D02","D03","D04","D05"]} -->

### Verified Session 2 baseline

Phase 1, Session 2, Stage F passed all 78 automated scenarios on macOS with Luau 0.750 and Rojo 7.8.0. No failures, skips or blockers. Compilation of 19 Luau files, the case inventory, the Rojo build and test exclusion all passed. Stage E detected all 14 deliberate faults in disposable copies.

- Source SHA-256 `497c5498965e03820cb9b53c04721e53d9739c40af27d2a9d3a234c691351213`
- Test suite SHA-256 `fc71a82b211eeacb03ac107b7122bfac48769c7bb472cc56ab87bd11615b08fe`

<!-- verified-baseline: {"source":"497c5498965e03820cb9b53c04721e53d9739c40af27d2a9d3a234c691351213","suite":"fc71a82b211eeacb03ac107b7122bfac48769c7bb472cc56ab87bd11615b08fe","passed":["A01","A02","A03","A04","A05","A06","B01","B02","B03","B04","B05","B06","C01","C02","C03","C04","C05","C06","C07","D01","D02","D03","D04","D05","E01","E02","E03","E04","E05","E06","E07","E08","E09","E10","E11","E12","F01","F02","F03","F04","F05","F06","F07","F08","F09","F10","F11","G01","G02","G03","G04","G05","G06","G07","G08","G09","G10","G11","H01","H02","H03","H04","I01","I02","I03","I04","I05","I06","I07","I08","I09","I10","I11","I12","I13","I14","I15","I16"]} -->

Run `python3 -B tests/run.py` after gameplay changes. With the same suite fingerprint and ordered case IDs on macOS, the runner reports any previously passing cases that fail. The source fingerprint identifies the reviewed code and may change between comparisons. If the suite changes, review a fresh run before adding another baseline.

#### Outstanding Session 2 Studio checks

These remain outside the automated pass count.

1. **Late-join spawning — deferred due to Mac performance.** Join an existing Active match. Confirm that the arriving player waits without a character, the connected count increases and the participant count stays unchanged.
2. **Mobile countdown overlap — unverified.** Open chat in a short landscape mobile viewport during the final three seconds. Confirm the numbers and ROUND START banner clear chat and the footer. Close chat and verify the layout recovers.
