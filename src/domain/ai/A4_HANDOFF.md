# A4 Bots, combat and vaults

Implementation checkpoint: **IMPLEMENTED_UNVERIFIED**, not I3/I4 clearance. No simulation, tests, editor parsing, performance work, per-device testing or final assets executed in this lane.

| Feature IDs | Source |
| --- | --- |
| 21, 22, 26, 27, 28, 72 | `src/domain/combat/rival_combat.gd`: banked actions with target validation, defence/sabotage, revenge and confirmed three-attack chain. |
| 23, 24, 54 | `src/domain/combat/vault.gd` + `RaidDig`: persisted six spots/three digs; A5 can reuse pure helper. The player sees reward and picked spots, full reveal only after the third. |
| 29, 57, 135 | `data/enemies/encounters.json` + boss commands: eight three-phase bosses and 40 enemy profiles. |
| 31–35, 121–124, 126 | `src/domain/ai/bot_world.gd` + `data/bots/rivals.json`: 500 explicitly labelled fictional profiles, weighted personality and paid bot actions, bounded history, deterministic time-ordered queue. Player-facing offline threat at most one, up to two actual units across all chunks of the same `interval_end_tick`, no currency theft. |
| 37–39, 79, 128, 129; supports 55, 63 | A4 clan/allies, faction territorial catalogue, sorted leaderboard and offers; A5 owns settlement of trades and tournaments. `BotObjectiveBatch` exposes aggregate completed objectives. |
| 144 | I4-only test source `tests/unit/test_a4_rivals.gd` (not run; add full cross-lane tests after integration). |

## Integration

- Bootstrap: `preload("res://src/domain/combat/rival_combat.gd").register_with(core)`. Registers a profile initializer and offline handler `bots` as well as command handlers. Optionally register A5 provider through static `register_modifier_source(provider)` for capacity and honest vault clues. The initializer is idempotent on a populated roster and reads `clock_watermarks.last_tick`. No external services.
- State uses `bot_world.profiles`, `trade_offers`, `alliances`, `clans`, `factions`, `player_clan_id`, `shields`, `vault`, `boss_ready`, `chain`, `revenge`, `player_history`, `last_action_tick`. Never directly bind raw `vault.cells` before completion; use `vault_view(game)`.
- A1 passes detached candidate, `ctx.rng`, `ctx.tick`, `ctx.command_id`. A2 banked attack/raid use ActionToken; A4 completed raids award sabotage. A3 damage contract `WorldProgression.apply_damage(world, building_id, amount)`; boss clear sets `world.boss_state.cleared`.
- `Attack/Revenge/Sabotage` take `token_id,bot_id,world_id,building_id` (building not needed for sabotage). For confirmed chain continuation, pass prior `chain_id` and `confirm_chain:true`. `RaidDig` first takes `token_id,bot_id,world_id`, then takes only `spot:0..5`.
- `PrepareBoss` takes `world_id`; `ResolveBossPhase` takes `world_id,move` and optionally an earned `token_id`. `JoinClan` takes `clan_id`; `AcceptAlliance` takes `bot_id`; `UpgradeShield/ReplenishShield/RefreshTradeOffers/SimulateBots` take an empty payload.
- Asset identifiers are placeholders. A6 navigation, labels/map/reason copy and command wiring, A5 objective/event integration, and package inclusion of JSON remain cross-lane steps. No release.

## UI query follow-up
- `rival_profiles(game, filters={})` returns stable bot-ID order, maximum 500 lightweight rows. Filters: bot_id, faction_id, clan_id, world_id, min_level, max_level, ally_only, revenge_only; current_world_id controls action eligibility. Optional offset, limit and include_buildings. A specific bot ID includes 15 newest sanitized history entries, and always includes its building rows. No mutable economic or RNG state returned.
- `faction_view(game)` returns factions, clans, player_clan_id, alliances and territory_by_world. Fixed map holders, per-world occupancy, and leading current faction are distinct. Leading faction ties sort by faction ID. No player territory mutation.
- Shared hostility gate keeps UI eligibility and command behavior aligned. Revenge must use the attacked settlement and a valid attack token. Offline selection prefers the earliest eligible nearby paid raider from that slice; still capped across the full return. Attack/raid originate in A2 slot outcomes; sabotage originates in A4 raid completion. No additional verification runs.
