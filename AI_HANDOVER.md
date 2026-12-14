# Handover — 2026-12-14

## Current checkpoint: I0/I1, implementation in progress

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
