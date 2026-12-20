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
2. The Python adapter reads today's source, places each unchanged file inside a function in a temporary Luau script and injects the few Roblox services used by Session 1. The actual server entry point loads the actual configuration and service on demand. No snapshot of the game source is stored in the test suite.
3. Validate the manifest, then run one fresh Luau process per scenario. All tests use independent event listeners and a controllable clock. Canceled callbacks still fire, so the game must reject stale work. Advancing five simulated seconds does not take five real seconds.
4. Build a temporary Rojo place, verify the five existing scripts and their locations, and check that tests stay out of the game. Temporary files are discarded. No project files are rewritten.

| Group | Cases | What to inspect when a check fails |
|---|---|---|
| Waiting | A01–A06 | Minimum players, existing players, duplicate startup and Studio-only guard |
| Countdown | B01–B06 | Five-second deadline, one completion and population changes |
| Edge cases | C01–C07 | Rapid rejoin, stale and duplicate events, both orders at expiry and 100 canceled attempts |
| Match status | D01–D05 | Published fields, revisions, deadline clearing, safe hold and no automatic characters |

The runner prints passing, failing, intentionally skipped and blocked case totals. Missing prerequisites block affected checks. Missing files, broken case registration and zero discovery must never give a green run. The timeout is ten real seconds per case. Use `python3 -B tests/run.py --timeout 20` to investigate slow hardware. Investigate a hang before extending this limit. Memory is peak resident memory for Python and the largest completed child separately. Their peaks need not occur at the same time. Neither figure estimates Studio memory or frame rate.

## Add a test

1. Choose a behavior and reproduce it in the closest spec under `tests/session1/`. Use the next unused ID. For instance, append A07 to the returned table in `Waiting.spec.luau` and change Waiting's count from 6 to 7 in `SPECS` in `test_session1.py`. Keep IDs unique and stable.
2. Each entry is a function that receives `newWorld`. Call `w:start()` to run the real startup script. Drive joins, departures and time through the fake world. Assert observable behavior with a useful failure message. Example for a new population check

```luau
A07 = function(newWorld)
    local w = newWorld({ initial = 30 })
    w:start()
    assert(w:latest().connectedCount == 30, "Startup dropped a connection")
    assert(w.clock:pending() == 1, "Only one countdown should start")
end,
```

3. For a new Session 1 group, register its filename stem, unique letter and case count in `SPECS`. For a new gameplay system, extend the adapter's source bindings and spec discovery, and the build assertions for its real Rojo layout. Unregistered specs are rejected. Extend the fake API only where necessary. Never implement the expected game rule inside the fake.
4. Run the full command. For bug fixes, first confirm that the new test detects the failure, then verify the reviewed fix. Avoid changing existing expectations unless the design changed. An approved deferral can be listed in `SKIPS` with its ID and reason. Skipped tests prevent an overall pass.
5. If a case fails, read its ID, spec and assertion message. A missing simulated API, changed log phrasing or unsupported object type might indicate a fixture problem. Confirm uncertain behavior in Studio before diagnosing a game defect. The simulated encoder checks payload publication, not actual JSON text. Tests need no live players and cannot prove real networking, physics or graphical performance.

## Targeted Studio checks

1. Sync a local baseplate through Rojo and open server Output. With one client verify Waiting, no avatar and no timer. Inspect ReplicatedStorage.MatchStatus.
2. With two clients verify one countdown, compare the latest decoded status on both clients with the server and disconnect one before expiry. Expect Waiting and no readiness at the old deadline.
3. Restore the pair and verify one readiness message, Countdown without a deadline and no restart on later joins or leaves. Measure actual elapsed server time separately. Stop all test windows. The previous 5.026-second restart is an observation, not an exact threshold.

Use these checks after changes to engine integration or at milestones. Avoid opening multiple clients for every isolated logic change. Earlier developer-reported Studio passes are historical evidence, not part of a new command's totals.

## Regression evidence

The source hash covers the complete src tree and Rojo project file. The suite hash covers the test Python and Luau files. The reviewed baseline below is a machine-readable HTML comment in this guide. The runner never updates it. Matching test IDs, suite fingerprint and verified macOS tooling permit comparisons across changed game source. Previously passing cases that now fail are candidates for investigation. Changes to tests require a fresh reviewed baseline. No matching baseline means no historical claim.

Before replacing the record, independently validate a full clean run, verify failure detection in a disposable copy, review intended changes and retain the old record in version history. Update the source reference, both hashes and exact passed ID list only after review. Run again to confirm comparison. Never include a skipped, blocked or failed case as passed.

### Verified Session 1 baseline

Game source at `a5391be96c3decd5b6e83001f1bd926ff9909b24` with the test suite identified below. The suite was added after this game commit. All 24 scenarios, the inventory, compilation of 11 files and the Rojo build passed on macOS with Luau 0.750 and Rojo 7.8.0. No skipped or blocked cases. The separate fault checks used disposable copies. Unsupported simulated services or classes explicitly flagged by the fixture count as blocked, not as game failures.

- Source SHA-256 `64abf58dc351261af57b4ea67a6b18dafa502ba981fa0ef2444d5c16c8931adf`
- Test suite SHA-256 `191669e2f16623aacdebe6ea7310b5e769ed05d12855e544773b4406fe1117c6`

<!-- verified-baseline: {"gameCommit":"a5391be96c3decd5b6e83001f1bd926ff9909b24","source":"64abf58dc351261af57b4ea67a6b18dafa502ba981fa0ef2444d5c16c8931adf","suite":"191669e2f16623aacdebe6ea7310b5e769ed05d12855e544773b4406fe1117c6","passed":["A01","A02","A03","A04","A05","A06","B01","B02","B03","B04","B05","B06","C01","C02","C03","C04","C05","C06","C07","D01","D02","D03","D04","D05"]} -->
