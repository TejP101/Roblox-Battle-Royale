# Roblox Battle Royale

This guide applies to the entire repository. Write Luau in VS Code on macOS, sync with Roblox Studio through Rojo 7.8.0, and use Git with GitHub for version control.

## Game vision

Build an original multiplayer battle royale inspired by modern games in the genre. Squads compete as the safe zone shrinks. Players collect loot, manage inventories, and spend in-game currency at buy stations. Eliminated players do not respawn automatically during a match. Teammates can buy them back. The last surviving squad wins.

These are design goals. Confirm what exists in the code before planning a feature.

## Architecture

Follow the mappings in `default.project.json`. Keep each responsibility in its own layer.

- `src/client` → `StarterPlayer.StarterPlayerScripts.Client` handles input, interface, and local effects.
- `src/server` → `ServerScriptService.Server` owns match state and makes all gameplay decisions.
- `src/shared` → `ReplicatedStorage.Shared` holds reusable types, constants, and utilities safe for clients to read.

Keep startup scripts small. Move reusable behavior into focused Luau modules.

Validate every client request on the server. Check inputs, permissions, and current game state before making changes. For example, when a player requests a buy-back, the server checks squad membership, elimination status, station access, and available funds. The server determines the price and applies the result.

## Agent coordination

- The primary agent acts as project manager and owns the plan, review, and final result.
- Delegate only when the developer explicitly requests it.
- Give each agent a specific responsibility, expected result, and list of files it may edit.
- Give each file one editor at a time. If tasks overlap, finish one assignment before handing the file to another agent.
- Review each agent's changes and test evidence before integrating the work.

## Development workflow

- Work on one requested feature at a time. Explain the plan and affected files before coding.
- Ask the developer before choosing unspecified names or making major architectural changes.
- Use the simplest approach that meets the request. Preserve existing functionality and avoid unrelated changes.
- Do not commit or push without the developer's permission.

## Testing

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
