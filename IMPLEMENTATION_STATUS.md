# Implementation status

Development started from `cf43026436cb50dc190058613c282597fca0773d`. This register records the single accountable lane for each of the 114 approved feature IDs. Other lanes may implement supporting UI, storage or content. Do not treat a lane marked ACTIVE as proof that its features work.

| Lane | Working branch | Status | Feature IDs owned |
| --- | --- | --- | ---: |
| A1 | `agent/01-core` | IMPLEMENTED_UNVERIFIED | 9 |
| A2 | `agent/02-slots` | IMPLEMENTED_UNVERIFIED | 26 |
| A3 | `agent/03-world` | IMPLEMENTED_UNVERIFIED | 22 |
| A4 | `agent/04-ai-combat` | IMPLEMENTED_UNVERIFIED | 25 |
| A5 | `agent/05-content` | IMPLEMENTED_UNVERIFIED | 22 |
| A6 | `agent/06-ui-app` | IMPLEMENTED_UNVERIFIED | 10 |

Feature statuses: READY, ACTIVE, BLOCKED, IMPLEMENTED_UNVERIFIED, VERIFIED. A feature only moves to IMPLEMENTED_UNVERIFIED when its actual path is present and the evidence column names a commit and relevant source/API. Integrated I3 requires a real app or tool entry point for each feature, not merely a config or a button. VERIFIED requires executed I4 evidence.

| ID | Feature | Owner | Status | Implementation evidence | QA |
| ---: | --- | --- | --- | --- | --- |
| 1 | three reels | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 2 | five reels | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 3 | themed machines | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 4 | virtual stake multipliers | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 5 | auto-spin with stop | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 6 | free spins/bonuses | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 7 | wilds | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 8 | scatters | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 9 | jackpot mini-games | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 10 | machine upgrades | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 11 | personal settlements | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 14 | themed worlds | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 18 | repairable damage | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 20 | permanent world map | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 21 | settlement attacks | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 22 | building targeting | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 23 | vault raids | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 24 | digging | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 26 | revenge | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 27 | chain attacks | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 28 | sabotage | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 29 | boss raids | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 31 | hundreds of AI players | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 32 | names/avatars | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 33 | personalities | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 34 | independent upgrades | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 35 | offline attacks | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 37 | friendly allies | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 38 | clans/alliances | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 39 | offline leaderboards | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 41 | gold | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 42 | gems | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 43 | materials | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 44 | offline income | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 45 | XP/levels | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 46 | permanent skills | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 47 | prestige | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 49 | marketplace | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/collection/content_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 50 | post-campaign progression | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 51 | daily missions | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/events/event_domain.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 52 | weekly challenges | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/events/event_domain.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 53 | seasonal campaigns | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/events/event_domain.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 54 | treasure hunts | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/combat/vault.gd; src/domain/events/event_domain.gd` | NOT_RUN |
| 55 | bot tournaments | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/events/event_domain.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 56 | limited-time themed worlds | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 57 | world bosses | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 61 | card sets | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/collection/content_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 62 | rarity | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/collection/content_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 63 | bot trading | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/collection/collection_domain.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 64 | duplicate recycling | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/collection/content_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 65 | upgradeable pets | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/collection/content_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 66 | pet abilities | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/collection/content_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 67 | heroes | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/collection/content_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 68 | avatars | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/collection/content_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 69 | decorations | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/collection/content_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 70 | trophy cabinet | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/collection/content_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 72 | upgradeable shields/defence | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 75 | random events | A5 | IMPLEMENTED_UNVERIFIED | `data/events/catalogue.json; src/domain/events/event_domain.gd` | NOT_RUN |
| 76 | technology tree | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 78 | settlement automation | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 79 | rival factions | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/combat/rival_combat.gd; src/presentation/faction_map.gd` | NOT_RUN |
| 81 | colourful cartoon visuals | A6 | IMPLEMENTED_UNVERIFIED | `src/presentation/settlement_board.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 83 | destruction animation | A6 | IMPLEMENTED_UNVERIFIED | `src/presentation/settlement_board.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 85 | smooth reels | A6 | IMPLEMENTED_UNVERIFIED | `src/presentation/settlement_board.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 88 | machine skins | A6 | IMPLEMENTED_UNVERIFIED | `src/presentation/settlement_board.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 89 | world music | A6 | IMPLEMENTED_UNVERIFIED | `src/ui/world_motif.gd; src/ui/main.gd` | NOT_RUN |
| 90 | audio/vibration settings | A6 | IMPLEMENTED_UNVERIFIED | `src/presentation/settlement_board.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 91 | offline | A1 | IMPLEMENTED_UNVERIFIED | `project.godot; src/core/INTEGRATION.md` | NOT_RUN |
| 92 | no mandatory account | A1 | IMPLEMENTED_UNVERIFIED | `project.godot; src/core/INTEGRATION.md` | NOT_RUN |
| 93 | no ads | A1 | IMPLEMENTED_UNVERIFIED | `project.godot; src/core/INTEGRATION.md` | NOT_RUN |
| 94 | no real purchases | A1 | IMPLEMENTED_UNVERIFIED | `project.godot; src/core/INTEGRATION.md` | NOT_RUN |
| 95 | no mandatory waits | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 97 | performance modes | A6 | IMPLEMENTED_UNVERIFIED | `src/presentation/settlement_board.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 98 | backups/recovery | A1 | IMPLEMENTED_UNVERIFIED | `project.godot; src/core/INTEGRATION.md` | NOT_RUN |
| 99 | stats/history | A6 | IMPLEMENTED_UNVERIFIED | `src/core/lifetime_stats.gd; src/ui/domain_bindings.gd; src/ui/main.gd` | NOT_RUN |
| 100 | diagnostics/QA | A6 | IMPLEMENTED_UNVERIFIED | `src/core/INTEGRATION.md; docs/qa/A6_UI_ACCEPTANCE.md` | NOT_RUN |
| 101 | sticky wilds | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 102 | expanding wilds | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 103 | walking wilds | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 104 | cascades | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 105 | paylines | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 106 | collection meters | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 107 | retriggers | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 109 | four jackpot tiers | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 110 | progressive virtual jackpots | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 111 | unlimited levels | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 112 | milestone chests | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/domain/events/event_domain.gd` | NOT_RUN |
| 113 | titles | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/collection/content_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 114 | world completion rewards | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 115 | branching paths | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 116 | collection rewards | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/collection/content_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 117 | permanent prestige bonuses | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 118 | non-expiring achievements | A5 | IMPLEMENTED_UNVERIFIED | `src/domain/events/event_domain.gd; src/domain/world/world_progression.gd` | NOT_RUN |
| 119 | research priorities | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 121 | persistent AI profiles | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 122 | AI histories | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 123 | generated settlement names | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 124 | varied AI progression speed | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 126 | bot vs bot attacks | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 128 | trading offers | A4 | IMPLEMENTED_UNVERIFIED | `src/domain/combat/rival_combat.gd; src/domain/collection/collection_domain.gd` | NOT_RUN |
| 129 | faction territory maps | A4 | IMPLEMENTED_UNVERIFIED | `src/presentation/faction_map.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 131 | five buildings per settlement | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 133 | visual upgrade stages | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 134 | completion animation | A6 | IMPLEMENTED_UNVERIFIED | `src/presentation/settlement_board.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 135 | world-specific enemies | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/ai/A4_HANDOFF.md; src/ui/domain_bindings.gd` | NOT_RUN |
| 136 | world-specific symbols | A3 | IMPLEMENTED_UNVERIFIED | `data/worlds/campaign.json; src/ui/domain_bindings.gd` | NOT_RUN |
| 137 | secret worlds | A3 | IMPLEMENTED_UNVERIFIED | `src/domain/world/world_progression.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 141 | save each completed action | A1 | IMPLEMENTED_UNVERIFIED | `project.godot; src/core/INTEGRATION.md` | NOT_RUN |
| 142 | deterministic QA | A1 | IMPLEMENTED_UNVERIFIED | `tests/unit/core_deferred.gd; tests/integration/campaign_store_deferred.gd (authored)` | NOT_RUN |
| 143 | million-spin simulator | A2 | IMPLEMENTED_UNVERIFIED | `tools/economy_sim/simulate.gd; tools/economy_sim/campaign_forecast.gd (authored)` | NOT_RUN |
| 144 | AI QA | A4 | IMPLEMENTED_UNVERIFIED | `tests/unit/test_a4_rivals.gd (authored)` | NOT_RUN |
| 147 | quick spins | A2 | IMPLEMENTED_UNVERIFIED | `src/domain/economy/slot_commands.gd; src/ui/domain_bindings.gd` | NOT_RUN |
| 149 | corruption recovery | A1 | IMPLEMENTED_UNVERIFIED | `project.godot; src/core/INTEGRATION.md` | NOT_RUN |
| 150 | export progress/stats | A1 | IMPLEMENTED_UNVERIFIED | `project.godot; src/core/INTEGRATION.md` | NOT_RUN |

## Visual scope

Use the in-app shapes, labels, contrast, animations and procedural presentation needed to make game state readable. Bespoke final artwork and a separate art pass are not prerequisites for this playable candidate. Do not generate final assets. Keep world/symbol/upgrade IDs stable so replacements can be added later.

## I1 integration snapshot

| Lane | Source commit | Evidence |
| --- | --- | --- |
| A1 | [686cf5e](https://github.com/SelfBot2004/Looted-Havoc/commit/686cf5e7d54038f7445edcd2cb8f275e028394a1) | [Source notes](src/core/INTEGRATION.md) |
| A2 | [d512239](https://github.com/SelfBot2004/Looted-Havoc/commit/d5122397188dd68849ede43a20e744ba5aa73169) | [Source notes](src/domain/economy/slot_commands.gd) |
| A3 | [fc69933](https://github.com/SelfBot2004/Looted-Havoc/commit/fc699331cc6d980e538d07cdf79de7f7b05bf654) | [Source notes](src/domain/world/README.md) |
| A4 | [595dff4](https://github.com/SelfBot2004/Looted-Havoc/commit/595dff4649a78d6be629ec6dc7b5e652cbecec94) | [Source notes](src/domain/ai/A4_HANDOFF.md) |
| A5 | [2ab6e2f](https://github.com/SelfBot2004/Looted-Havoc/commit/2ab6e2fafd33050dfd20d688fa1f59d3caab35ee) | [Source notes](src/domain/collection/HANDOFF.md) |
| A6 | [a8f7d51](https://github.com/SelfBot2004/Looted-Havoc/commit/a8f7d519c6ced7a5ad02a27b5e632fe35ea4f6c7) | [Source notes](docs/qa/A6_UI_ACCEPTANCE.md) |

Integrated the six source branches through `src/game_bootstrap.gd` and a shared GameStore. Godot 4.7.2 essential compiler-only pass for that composition produced no diagnostics after A2 renamed the native-class collision; this is not QA or a launch check. Formal tests, economy sims, performance checks and playtests: NOT_RUN. Individual paths remain unverified; do not infer complete scope from landed branches.

Open at this snapshot: actual seasonal settlement route (56), safe automation scheduling and more UI wiring, full campaign QA driver vs ledger-only forecast, and the approved-ID implementation audit. Do not start I4 yet.

## I2 checkpoint: seasonal worlds, settlement visuals and cross-lane wiring

- A3 [07b7897](https://github.com/SelfBot2004/Looted-Havoc/commit/07b789770853b53404e1d0b0315c595d6fab766f): actual separate seasonal settlement command, stock map preserved at 40 worlds; research cancellation and prestige preview.
- A4 [683c652](https://github.com/SelfBot2004/Looted-Havoc/commit/683c65267be83e79f1fc9b392f305baa9ca29bfb): once-per-return damage cap across offline chunks; normalized rival config integers before RNG and wallet use.
- A5 [e3da18b](https://github.com/SelfBot2004/Looted-Havoc/commit/e3da18bd3c40df25691911ed7ee71551f68134ab): season manifest/archive access, deterministic collection automation proposals and UTC reset markers.
- A6 [976ece7](https://github.com/SelfBot2004/Looted-Havoc/commit/976ece7b1e35f472bd2bdf7dd4483e7408039161): native backup picker, accessible settings, reel display, collection equipment, raid/boss and profile affordances, foreground automation. 
- Coordinator connected companion and seasonal providers to the campaign, and added a programmatic five-plot settlement board. No art assets added.
- Evidence table distinguishes a present source path from verification. 95 feature IDs have provisional implementation evidence recorded in this snapshot; remaining IDs are not represented as complete. No functional testing, economy simulation, profiling, app launch, APK export or playtest. Only essential bootstrap and UI script compilation (Godot 4.7.2) was checked while connecting modules.

### Outstanding before I3 can close

- Complete event/archive, inbox and tournament screens, history/statistics, faction browsing, trade and lifecycle paths; confirm every route is an actual command with serverless local state rather than a UI label.
- Add asset-free world audio/themed symbol presentation if still missing, and carry settings/foreground pause into these paths.
- Finish the deferred full-command campaign runner and missing fixture coverage. Current ledger forecast deliberately bypasses bosses and full transactions. Do not execute any fixtures or simulation before the integration gate.
- Independently inspect app-to-domain payloads and handle remaining open IDs. I4 remains locked until all planned paths have landed.

## I2 checkpoint: interaction and content closure

Source branches included: [9e07963](https://github.com/SelfBot2004/Looted-Havoc/commit/9e07963e67f4789ef0c0986de2429464bd975c63), [c204fca](https://github.com/SelfBot2004/Looted-Havoc/commit/c204fcaf93b563ef045d3e13a95ab5beebbd2136), [b65a743](https://github.com/SelfBot2004/Looted-Havoc/commit/b65a7437c3037fc41fea59d3ec19a68bda2c8fbb), [937a464](https://github.com/SelfBot2004/Looted-Havoc/commit/937a464575db08abeacff1ed324928b6c3f96e84).

- Paid spins still use only in-game currency. Virtual jackpot tickets now support a no-cost, skippable sigil puzzle; the existing pre-sampled award is unchanged whether the puzzle is skipped or played. Gold/material recovery routes are deterministic and immediate.
- Added faction territory diagram and accessible list, filtered AI rival details, procedural music and feedback, themed symbol labels, replayable tutorial, persistent settings, native backup/recovery flow, and exact inbox/mission/tournament/treasure actions.
- Added `tests/integration/campaign_store_deferred.gd` source only. It exercises actual store commands across all 40 worlds, eight bosses and prestige using isolated fixture funds; it does not demonstrate organic economy pacing. The separate economy forecast and all other fixtures also remain unexecuted.
- Latest source composition, main UI, read binding, motif and map passed the minimum Godot parser/compile invocation with no diagnostics. It launches no screens. No QA, sims, playtests, performance checks, APK export or handset testing.

Open before I3 at this checkpoint: lifetime statistics and export/display coverage, actual offline receipt summary, equipped cosmetics presentation and the final cross-lane path audit. Do not treat this commit as a release or clear the I4 gate yet.

## Latest: I3 candidate assembled, verification pending

Source branches updated: [1574518](https://github.com/SelfBot2004/Looted-Havoc/commit/1574518745e3a0f8a898e9370a5bd63eadd49aef), [5c6e7e4](https://github.com/SelfBot2004/Looted-Havoc/commit/5c6e7e406525e247b022480cbee8f7c7cea3a457), [42d9ef3](https://github.com/SelfBot2004/Looted-Havoc/commit/42d9ef30405cfe3989d4379b22cc662f69aab1cb).

- Lifetime statistics now update only with the committed transaction. The app can show history, statistics, and redacted export; release-path QA is still deferred. The offline screen reads actual balance deltas and combat results. Settings, equipped appearance and Android document pickers are connected. Inbox rewards stay listed when an item stack cannot fit them.
- All 114 approved IDs now have source evidence in the implementation register. This is code-level coverage only, not proof that every branch of gameplay works. No live gameplay, economy simulations, QA tests, performance profiling, APK export, emulator or handset runs occurred. Minimal Godot 4.7.2 compiler-only checks on core/store composition and UI produced no diagnostics; do not count this as I4.
- Main was not changed. Do not publish. Programmatic art/feedback only; no generated final assets or new dependencies.
- Next: run the I4 checks in the QA plan once proceeding with verification. Fixtures and simulations are authored but unexecuted. Begin with save/command/Android basics and the isolated funded 40-world fixture, then natural economy balance and platform checks. Capture actual evidence, fix defects, and only then assess release readiness.

## I4 first pass complete; not a release
The I3 table is the source baseline; do not promote individual features based on aggregate suites. See [actual I4 test results and open gates](docs/qa/I4_2026-12-14.md).

Funded campaign and simulation retests completed. Device, normal economy, and individual acceptance remain open; the feature table remains a source baseline.
