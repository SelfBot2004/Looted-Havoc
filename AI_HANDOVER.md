# Handover — 2026-12-14

## Latest art and gameplay checkpoint — 14 December, evening

Current target: complete the integrated, illustrated campaign through World 25, then stop. Five workers each own a different world through asset generation, runtime integration and QA; the sixth owns reusable UI and other shared assets. Do not regenerate already approved art. Record canonical IDs, asset hashes, mergeable manifest/layout data and on-screen evidence. Release and physical-device verification are separate.

Worlds 1–25 now have reviewed art in the QA branch chain. World 5 includes the Ancient Emperor fight and handoff to World 6; World 6 includes all five buildings and associated art. A funded desktop regression passed 500 upgrades across Worlds 1–20 and four bosses; this does not establish art completeness beyond World 25, balance, or handset behavior. Do not start another artwork lane; the requested artwork cap is World 25. Earlier first-pass records below are historical.


## Current checkpoint: I4 first six-lane pass finished; device and balance gates still open

- Main remains design-only at the starting snapshot `cf43026436cb50dc190058613c282597fca0773d`. Work happens on `development` and the six branches from [the lane plan](CODA_SIX_AGENT_PLAN.md). Do not write to `main` or publish a release.
- All six implementation lanes were activated. [Implementation status](IMPLEMENTATION_STATUS.md) assigns the 114 approved IDs and records evidence as it lands. See [development log](DEVELOPMENT_LOG.md) for commits and blockers.
- The entire scope remains 40 worlds, five buildings per world, five purchased stages per building, eight chapter bosses and 500 fictional AI bots. The first connected slice is a checkpoint, not the finish.
- Use readable in-engine visuals and stable content IDs. No bespoke art, art generation or separate art model is needed to unblock the playable candidate. This supersedes previous art-production gating for this candidate.
- QA, simulations, performance checks and playtests: **NOT_RUN**. No APK or verified gameplay claim. Only essential syntax/compile checks may be made while coding.

## Frozen contract used by consumers

A1 owns `src/core/game_store.gd`. GameStore exposes `snapshot()`, `submit(command)`, `register_handler(type, callback)`, `register_offline(name, callback)`, and a committed-state signal. Domain callback shape: `(state: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary`. The candidate state is detached and can be mutated by the callback; it is persisted before publication. Context includes `tick`, `command_id`, and injected `rng.range_int(min,max,stream)` / `rng.weighted_index(weights,stream)`. Use [DATA_CONTRACTS.md](DATA_CONTRACTS.md) for keys and command IDs. UI sends commands only and a failed command must not mutate the saved snapshot.

- A2 registers through `src/domain/economy/slot_commands.gd`.
- A3 damage interface is `apply_damage(world, building_id, amount)` in `src/domain/world/world_progression.gd`; updates damage independently from purchased stage. A4 consumes it.
- A6 owns the portrait entry scene `src/ui/main.tscn`.

## Next integration work

1. Land the shared store and decide exact preload and register order. Preserve single file ownership.
2. Wire every domain through the store and its real app entry point. Resolve reward claims, collection awards, world/AI bridge and offline processing before marking individual paths integrated. Keep progress, tuneables and unverified values explicit.
3. Remove stubs as actual implementations land. Keep docs/status and original domain histories in Git. Once every approved path is integrated, finish the I3 implementation review before running I4.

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
- No implementation commit was written to main. Parallel, art-planning-only updates on main were observed separately at `d713f7ccd166225e8c6b78fa2ec50940ad2caa60`; no art execution or integration from those notes. Do not publish. Programmatic art/feedback only; no generated final assets or new dependencies.
- Next: run the I4 checks in the QA plan once proceeding with verification. Fixtures and simulations are authored but unexecuted. Begin with save/command/Android basics and the isolated funded 40-world fixture, then natural economy balance and platform checks. Capture actual evidence, fix defects, and only then assess release readiness.

### I4 combined fixes and first regressions
Placeholder-only tests started from 79e1e15. Integrated the Android export setting, quiet corruption recovery, event reward/RNG/batching fixes, world boundaries, headless audio fix and six lane QA fixtures. Ten short scripts, three recovery processes and the packaged UI and collections reruns passed. See [QA evidence](docs/qa/I4_2026-12-14.md). Full combined campaign and large simulations still running at this checkpoint; no Android install/device performance verified.

### I4 first six-lane QA pass finished
All combined short regressions, actual funded campaign and four-million seeded virtual spins finished. Signed ARM64 debug package and extracted-resource smoke verified. [QA report](docs/qa/I4_2026-12-14.md) lists fixes, actual evidence and open gates: progression balance, host turn/save latency, physical Android and per-feature visual/device acceptance. No final art generated; no release.

### Havoc improvement Batch 04
Continue approved stabilisation from `qa/havoc-improvement-batch-04` after checking its exact [verification receipt](docs/qa/IMPROVEMENT_BATCH_04.md). The [78-item programme](docs/qa/IMPROVEMENT_PROGRAMME.md) is not complete. Keep authored artwork capped at World 25, existing save compatibility, no release, and physical Android and organic balance gates separate. Prioritise verified existing mechanics and documented defects rather than new features.

### Havoc audit and Batch 05
Use the [Batch 05 receipt](docs/qa/IMPROVEMENT_BATCH_05.md). Prioritise reset interruption recovery and separating verified-save work from presentation in a dedicated performance prototype; do not weaken save durability or retune the economy. Desktop profiling confirms real input hitches. Android emulator acceptance and Galaxy A15 performance are separate, still open gates.
