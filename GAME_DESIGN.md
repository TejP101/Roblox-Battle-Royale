# DEADZONE: Final Descent
## Game design document · v1.1 · December 17, 2026

**Pitch** — Drop from a helicopter onto a compact island, fight for equipment and cash, and survive the closing gas. One player wins within 15 minutes. The player should recognize their Roblox avatar and feel the weight of their gear.

**Scope** — These are design decisions, not implemented features. Solos comes first. The squad victory and buy-back rules in the current AGENTS.md belong to future team modes. See [the development roadmap](ROADMAP.md) for build order.

**How to read this document** — The numbered entries capture the 34 decisions. Values labeled *trial* are balance proposals. Test them before treating them as final. The initial prototype deliberately covers only the round lifecycle.

## Match flow

1. **Solos first.** Count each solo entrant as a team of one. The last surviving entrant wins. Future Duos, Trios and Quads can share that logic. Reserve teammate buy-backs for team modes.
2. **30 entrants.** Make capacity configurable. Count real players and bots toward the same limit.
3. **Short matches.** Target 8–12 minutes of play with a hard 15-minute ceiling from deployment. A winner can end the match earlier. Keep matchmaking time separate.
4. **Helicopter deployment.** Players choose when to jump and deploy their parachute. Trial a randomized 30-second route, forced exit at the end and automatic low-altitude opening. Test cutting and redeploying before adding it.
5. **Compact mixed island.** Trial a 1,500 × 1,500 stud footprint. Start at the shipping docks. Downtown offers rooftops, the military base has open hangars, residential streets favor close fights, prison has enclosed courtyards and the hilltop observatory provides long sightlines. Give every elevated position an alternate approach.
6. **Realistic, cinematic environments.** Prioritize convincing materials, lighting, readable silhouettes and smooth animation. Prototype one dock lane before building all six locations. Trial low, medium and high visual settings. Keep cover, gas boundaries and player visibility consistent across them.
7. **First-person combat.** Keep the gameplay camera in first person. Show equipped gloves and skin tone. Use separate lobby and spectator cameras. Trial adjustable field of view and reduced camera motion.
8. **Balanced movement with slide canceling.** Include walking, sprinting, tactical sprint, sliding, diving, crouching, prone, jumping, mantling and parachuting. Trial retaining some momentum on a cancel without refilling sprint stamina. No omnidirectional sprint at launch.

## Combat and inventory

9. **Health and armor.** Players have 100 health and three 50-point armor plates for 250 effective HP at full strength. Health regeneration begins after five damage-free seconds. Reapply plates manually while walking. Carry six spares. Signal armor break through sound and visuals.
10. **Hybrid inventory.** Equip any two weapons, up to two lethal and two tactical items, one field upgrade, one killstreak and one self-revive. Provide four backpack slots and ammunition limits by category. Collect cash automatically. Backpack storage must respect equipment caps.
11. **Rarity controls attachments.** Common, Uncommon, Rare, Epic, Legendary and Mythic carry 0, 1, 2, 3, 4 and 5 attachments respectively. Use gray, green, blue, purple, orange and red with text labels. Keep base damage identical across rarities of a weapon. Attachment categories include optics, muzzle, barrel, underbarrel, magazine, rear grip, stock and laser.
12. **Hybrid loadouts.** Start with a pistol. Find weapons in the world or claim one of five saved loadouts with up to five attachments per weapon, equipment and perks. Offer purchased loadouts and a publicly marked free drop around mid-match. Gunsmith shows a rotating 3D preview and stat changes before saving.
13. **Player and weapon progression.** Account XP unlocks weapons, perks and equipment. Damage and eliminations advance individual weapons toward attachments and mastery cosmetics. Allow Robux shortcuts for earnable unlocks, level skips and XP boosts. Keep persistent unlocks separate from match cash.
14. **Exclusive premium gear with trade-offs.** Offer rare Robux-only weapons, attachments and cosmetic bundles. A stronger attribute must carry a meaningful drawback. Compare time to eliminate, recoil, handling and win rates against free alternatives before release. No blanket paid damage bonus. Prices remain open.
15. **Self-revive and redemption.** A kit allows a downed solo to attempt recovery. After elimination, offer one 1v1 arena chance per match while open. Both entrants get the same randomized weapon. Cap the fight at 30 seconds. The winner returns by parachute with a pistol. The loser spectates or leaves. Close the arena before the final circles. No automatic respawns during active play.

## Island economy

16. **Unlimited buy-station stock.** Use match cash only. Enforce funds, proximity, inventory limits and eligibility on the server. Show stations on the minimap. Trial 6–8 stations. A second purchase remains possible whenever the buyer can afford and carry it.

| Trial supply | Cash | Trial killstreak | Cash |
|---|---:|---|---:|
| Armor plate | 250 | Counter UAV | 3,000 |
| Ammunition refill | 500 | UAV | 4,000 |
| Armor box or munitions box | 1,500 each | Precision airstrike | 4,500 |
| Gas mask | 2,000 | Cluster strike | 4,500 |
| Self-revive | 3,000 | Bomb drone | 5,000 |
| Custom loadout | 10,000 | Advanced UAV | 8,000 |

17. **Three contracts.** Bounty targets a player. Most Wanted marks the contractor for everyone. Scavenger requires opening three sequentially marked chests that dispense usable loot. Trial rewards of 3,000, 5,000 and 2,500 cash with 2, 2 and 3 minute limits respectively. Trial one active contract per player. If another player opens a marked chest, redirect to an unopened one or cancel without penalty.
18. **Single-use loot chests.** Each opened chest stays visibly empty for the rest of the match. Trial Common 45%, Military 30%, Advanced 15%, Elite 8% and Legendary 2%. Give crates distinct seams, audio and opening animations. Resolve simultaneous opens exactly once on the server.
19. **Five gas phases and two moving circles.** Gas bypasses armor. Masks temporarily protect health. Show current and next boundaries and warn before movement. Move the final two circles across reachable terrain, then close completely.

### Trial clock from deployment

| Stage | Wait | Movement | Gas HP/sec | Ends at |
|---|---:|---:|---:|---:|
| Helicopter | 30 s | — | 0 | 0:30 |
| Phase 1 | 90 s | 90 s | 5 | 3:30 |
| Phase 2 | 75 s | 60 s | 8 | 5:45 |
| Phase 3 | 60 s | 45 s | 12 | 7:30 |
| Phase 4 | 45 s | 45 s | 18 | 9:00 |
| Phase 5 | 30 s | 30 s | 25 | 10:00 |
| Moving circle 1 | — | 40 s | 25 | 10:40 |
| Moving circle 2 | — | 40 s | 25 | 11:20 |
| Full closure | — | 40 s | 25 | 12:00 |

This proposal shortens the early waits to fit both moving circles. At 15:00 the server must end the round even if survivors still have protection. Trial a draw for simultaneous final deaths or multiple survivors at the deadline.

20. **ATVs and motorcycles.** Sustained damage triggers a vehicle explosion. Trial visible smoke at half health and a three-second fire warning at zero health so riders can escape. Reduce damage with distance and leave a wreck for cover. Test chain reactions under load.
21. **Killstreak acquisition.** Buy, loot or earn through contracts. Carry one. UAVs reveal positions, advanced UAVs add facing direction, counter UAVs disrupt radar, airstrikes hit a line, cluster strikes cover an area and a bomb drone provides remote control.
22. **Three selected perks plus one rare find.** Choose one perk from each of three categories through a loadout. A fourth, distinct perk can drop without a loadout. Trial 2% per Elite chest, 8% per Legendary chest and 1% per contract, zero elsewhere. No store purchase. Measure how many players actually obtain one per match. Lose active perks on elimination.

## Presentation and content

23. **Interactive 3D lobby.** Frame the equipped avatar in a military operations base with background activity and smooth camera transitions. Prioritize Play, Weapons, Operators and Settings. Add Challenges, Career and Store as their systems ship. Keep the pass tab hidden until seasons launch.
24. **Personal avatars.** Preserve faces, hair, skin tones and compatible accessories. Equip helmets, masks, goggles, vests, uniforms, gloves, backpacks and boots. Hide obstructive accessories. Standardize hitboxes.
25. **R15 art direction.** Use the middle concept B from the avatar comparison. Retain recognizable segmented proportions and detailed tactical gear. Check gear clipping during slides, reloading and mantling.
26. **Modern military HUD.** Follow the approved docks concept. Put minimap and gas timer top left, compass and location top center, survivors and eliminations top right, health, blue armor and cash bottom left, weapons and equipment bottom right. Keep the crosshair clear and prompts low. Use white type, translucent charcoal and orange accents.
27. **Weather selected once per match.** Trial sunny afternoon 35%, golden hour 30%, overcast 15%, light rain 10%, morning fog 5% and night 5%. Test enemy readability at equal distances in every preset.
28. **15 launch weapons.** Three assault rifles, three SMGs, two sniper rifles, one marksman rifle, two shotguns, one LMG, two pistols and one melee weapon. Prototype the pistol, one rifle and one sniper first. Decide whether premium weapons count toward 15 before production.
29. **Hybrid ballistics.** Fast projectiles keep close-range combat responsive. Long shots require lead and drop compensation. Tune velocity, headshots, falloff and penetration by material. Provide tracers, impact effects, casings and damage direction cues. The server validates hits and applies damage.

## Population and release

30. **Automatic bot fill.** Start a 30-second countdown with one real player. Prioritize humans until deployment, then fill remaining slots to 30 with varied bots. Lock the roster during play. Benchmark one human plus 29 bots before enabling full matches.
31. **Casual first.** Consider ranked after balance stabilizes and queues can support a separate playlist. Aim for human-only ranked matches.
32. **Seasons depend on demand.** Defer the battle pass until a sustained active audience justifies it. A 50-tier free and premium pass is a future candidate. No launch pass or promised season date.
33. **DEADZONE: Final Descent.** Use the chosen top logo with distressed silver lettering, a fiery orange segmented O, twin downward chevrons, a black background and restrained smoke. Use the emblem alone at small sizes. Review name distinctiveness before public release.

## Platform support

34. **Cross-platform launch target.** Design for Windows, macOS, PlayStation, Xbox, Android and iPhone/iPad from day one. Aim for shared casual matches wherever player settings allow. Each platform must pass its own launch checks. VR is outside the initial scope.

- Bind actions once and map them to keyboard and mouse, gamepad and touch. Update prompts when players switch input devices. Preserve the same server rules for every input.
- Make the lobby, Gunsmith, inventory, buy stations and spectating usable without a mouse. Offer remapping, adjustable sensitivity and movable touch controls. Test aim assist for controllers and touch against unaided play.
- Adapt the HUD to phone cutouts, tablet screens and TV viewing distances. Scale effects before reducing gameplay clarity. Keep hitboxes, cover and gas visibility consistent.
- Keep progression tied to the Roblox account. Verify that unlocks and saved loadouts persist across devices without duplicate rewards.

## Rules to resolve before their features ship

- **Redemption and victory.** Trial pausing victory only for an active duel or pending redeployment. Cancel unmatched queues when the field reaches one. Decide how to resolve a tied duel and whether a downed player still counts.
- **Health and gas.** Choose starting plates, mask duration and regeneration rate. Test that repeated gas damage prevents regeneration.
- **Balance and content.** Decide cash drops, attachment trade-offs, perk categories, contract reward odds and premium prices using playtest results. Keep these values configurable.
