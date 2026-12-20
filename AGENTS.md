# DEADZONE: Final Descent

This guide applies to the entire repository. Write Luau in VS Code on macOS, sync with Roblox Studio through Rojo 7.8.0, and use Git with GitHub for version control.

## Game vision

Build **DEADZONE: Final Descent** as an original first-person battle royale. Launch with casual Solos. Each entrant is a team of one. The last survivor wins, subject to approved redemption rules. Never respawn players automatically during active play. Self-revive while downed and an earned return after a redemption duel are separate mechanics. Reserve squad victories and teammate buy-backs for future team modes, starting with Duos before Trios and Quads.

Use [GAME_DESIGN.md](GAME_DESIGN.md) for all 34 decisions, detailed rules and balance tables. Use [ROADMAP.md](ROADMAP.md) for build order, acceptance tests and release gates. Check the code before planning. Treat trial values as configurable experiments and resolve open questions with the developer before shipping affected features. Roadmap examples and role assignments do not authorize delegation, edits or Git actions.

### Design decision index

Check the relevant numbered decisions before changing a system. The design document holds the full requirements.

- **Match flow** — 1. Solos first. 2. 30 entrants. 3. Short matches. 4. Helicopter deployment. 5. Compact mixed island. 6. Realistic, cinematic environments. 7. First-person combat. 8. Balanced movement with slide canceling.
- **Combat and inventory** — 9. Health and armor. 10. Hybrid inventory. 11. Rarity controls attachments. 12. Hybrid loadouts. 13. Player and weapon progression. 14. Exclusive premium gear with trade-offs. 15. Self-revive and redemption.
- **Island economy** — 16. Unlimited buy-station stock. 17. Three contracts. 18. Single-use loot chests. 19. Five gas phases and two moving circles. 20. ATVs and motorcycles. 21. Killstreak acquisition. 22. Three selected perks plus one rare find.
- **Presentation and content** — 23. Interactive 3D lobby. 24. Personal avatars. 25. R15 art direction. 26. Modern military HUD. 27. Weather selected once per match. 28. 15 launch weapons. 29. Hybrid ballistics.
- **Population and release** — 30. Automatic bot fill. 31. Casual first. 32. Seasons depend on demand. 33. DEADZONE: Final Descent.
- **Platform support** — 34. Cross-platform launch target.

## Development milestones

- **Phase 1 proposal** — Agree on names, states and event data before coding. Demonstrate two consecutive Solo rounds on the baseplate without restarting Studio. Use a separate test configuration with two players, a five-second countdown and five seconds of results. Cancel below two during countdown. Lock the active roster, count each elimination or disconnect once, issue one result and clear round data and listeners. One survivor wins, zero draw. Never award an empty server a win. Follow the roadmap checklist for late joins, deadlines and repeated events.
- **Phases 2–8** — Measure one dock lane before expanding. Then build controls, combat, the island and gas, second chances and bot fill in order. Resolve duel ties, downed-player eligibility and pending returns before finalizing victory checks.
- **Launch rules** — One human starts a 30-second lobby countdown. Prioritize humans and fill to a configurable 30 entrants with bots at deployment. Lock the roster. Target 8–12 minutes of play and enforce a 15-minute ceiling from deployment, excluding matchmaking. Keep the trial helicopter route separate from the lobby timer.
- **Phases 9–11** — Add content incrementally, verify account progression and store behavior, then run closed playtests. Apply the roadmap release gates. Defer ranked and seasons until their audience and balance conditions are met.

## Platform, art and performance

Design for all six platform groups from day one. Test Windows and macOS during prototype, PlayStation and Xbox during alpha, and Android and iPhone/iPad during beta. Bind shared actions to keyboard and mouse, gamepad and touch. Update prompts on input changes, support menus without a mouse and adapt the HUD to screen cutouts and TV viewing distances. Keep server rules identical. Verify cross-play where allowed, aim balance and account persistence across devices. Record each platform as untested until verified on real hardware for release. VR is outside launch scope.

Aim for realistic cinematic lighting, materials and animation while preserving recognizable R15 avatars. Compare the approved Breakwater Docks view across the baseplate, blockout and finished lane. Repeat a 60-second walk after loading. Log hardware, resolution, graphics settings, client count, frame rate and memory. Treat 60 FPS at medium on the developer’s MacBook as a trial goal. Scale shadows, particles, reflections and distant detail individually while preserving silhouettes, cover, hitboxes and gas visibility. Measure server cost separately with one human and 0, 5, 15 and 29 bots.

## Architecture

Follow the mappings in `default.project.json`. Keep each responsibility in its own layer.

- `src/client` → `StarterPlayer.StarterPlayerScripts.Client` handles input, interface, and local effects.
- `src/server` → `ServerScriptService.Server` owns match state and makes all gameplay decisions.
- `src/shared` → `ReplicatedStorage.Shared` holds reusable types, constants, and utilities safe for clients to read.

Keep startup scripts small. Move reusable behavior into focused Luau modules.

Validate every client request on the server. Check inputs, permissions, and current game state before making changes. For example, in a future team mode, when a player requests a buy-back, the server checks squad membership, elimination status, station access, and available funds. The server determines the price and applies the result.

## Agent coordination

- The primary agent acts as project manager and owns the plan, review, and final result.
- Delegate only when the developer explicitly requests it.
- Give each agent a specific responsibility, expected result, and list of files it may edit.
- Give each file one editor at a time. If tasks overlap, finish one assignment before handing the file to another agent.
- Review each agent's changes and test evidence before integrating the work.

## Development workflow

Request a Git preview after review. Obtain fresh explicit approval before staging, committing or pushing.

- Work on one requested feature at a time. Explain the plan and affected files before coding.
- Ask the developer before choosing unspecified names or making major architectural changes.
- Use the simplest approach that meets the request. Preserve existing functionality and avoid unrelated changes.
- Do not commit or push without the developer's permission.

## Testing

- For gameplay features, add or update automated tests for the intended behavior and relevant failure paths. For bug fixes, reproduce the bug with a failing regression test first when practical, then verify the fix. If automation cannot reproduce an engine behavior, explain why and provide a targeted Studio check.
- Follow [tests/README.md](tests/README.md). Run `python3 -B tests/run.py` sequentially after relevant changes. Keep tests outside Rojo's production mappings and exercise the current game source. Never alter expected results or replace a baseline just to make a failure disappear.
- Report the tested source and suite fingerprints, compilation, build, case totals and any blockers. Separate simulated evidence from Studio and device results. Investigate fixture limitations before attributing a failure to gameplay. Running tests gives no permission to edit production, stage, commit or push.
- Provide test instructions for every feature. Include setup, actions, and expected results.
- For multiplayer behavior, run a local server with multiple clients in Roblox Studio when possible. Check what each player sees and what the server records.
- Include failure cases. For example, a rejected buy-back should leave the balance and elimination status unchanged.
- Consider lower-end devices. Check for expensive work on every frame, excessive network traffic, and effects that accumulate over time.
- Report bugs and potential issues. Distinguish tests performed from suggested checks. Claim a pass only after running the test and observing the expected result.

## Communication

- Use beginner-friendly language and explain unfamiliar terms.
- Summarize each file created or modified and explain why important decisions were made.
- Help the developer learn software engineering through concrete examples from the change. When agents collaborate, explain how responsibilities were divided, how handoffs worked, and what the primary agent reviewed.

## Agent Reporting Requirements

Use beginner-friendly language in every report. Explain technical terms and use concrete examples so a Computer Science student can follow the implementation and understand the trade-offs.

### Individual subagent reports

Every subagent must submit a separate report covering all nine items. If an item does not apply, say why. For read-only work, describe the code reviewed and state that no files changed.

1. **Assigned responsibility** — State the task and its scope.
2. **Work completed** — Describe what you accomplished.
3. **Files created or modified** — List each file and explain what changed.
4. **How the code works** — Walk through the main steps and show how data moves through the code.
5. **Why this approach** — Explain the reasoning and important trade-offs.
6. **Problems and resolutions** — Describe what went wrong, how you resolved it, and what remains unresolved.
7. **Tests and results** — List tests actually run and their observed results. Identify any skipped tests and explain why.
8. **Improvements and remaining issues** — Flag known limitations, risks, and possible improvements.
9. **Key programming concepts** — Explain what the developer should learn and connect each concept to the work.

### Primary agent report

The primary agent must review the work and include the following in the final report.

- Present each subagent’s individual report under a separate heading.
- Provide a consolidated project summary covering the overall result and outstanding work.
- Explain how the agents’ contributions fit together, including dependencies and how data passes between components.
- Review the code for bugs, security risks, and performance issues. Report findings and any limits on the review.
- Identify conflicting implementations or assumptions. Explain how each conflict was resolved or what decision is still needed.
- Provide numbered manual testing instructions with setup, actions, and expected results. Include multiplayer and failure cases where relevant.
- Recommend the next development task and explain why it comes next.
- Report completed and remaining tasks as counts and percentages of the agreed checklist. Count each item equally unless weights were agreed in advance. Count partial or blocked items as remaining. For example, 3 of 5 tasks complete means 60% complete and 40% remaining. If no checklist was agreed or it is empty, state that percentages are unavailable.
