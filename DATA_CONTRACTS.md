# Data model and integration interfaces
A1 owns canonical schema; agents propose changes before consumers adopt. Version every config and save. All examples conceptual, implement in typed GDScript.
## State
SaveEnvelope(schema_version, content_version, revision, checksum, payload).
GameState(profile, wallet, progression, worlds, machines, bonus_queue, action_queue, jackpot_pools, bot_world, inventory, collections, companions, research, missions, event_archive, history, clock_watermarks, rng_streams, claim_ledger).
Settings separate(version, audio, haptics, motion, fps, quick_spin, tutorial, accessibility).
Wallet(gold,gems,materials,craft_credit,prestige_points); xp separate cumulative progression. Checked integer units, explicit saturation/overflow policy documented in code. Never store virtual currency as float.
WorldState(world_id, unlocked, completed_once, buildings[5], boss_state, decorations, completion_claimed). BuildingState(id, purchased_stage 0..5, damage 0..2). MachineState(id, unlocked, skin, collection_meter, upgrades). BonusState(id, config_version, source_command_id, stake, remaining, total_granted, retriggers_used, modifiers, pending_result). ActionToken(id, type, source, world_id, claimed). BotState(id, personality, world, level, resources, buildings, shields, next_tick, clan_id, faction_id, inventory, history). MissionState(id, cycle_id, progress, target, claimed). Inventory item stacks use stable ID and bounded amount; equipped pet/hero/cosmetics explicit.
## Commands by ownership
A1: CreateProfile, ImportSave, ExportSave, ApplyOfflineInterval, UpdateSettings, RecoverSave.
A2: Spin, AdvanceBonus, ResolveJackpot, SelectMachine, SelectStake, RedeemRecovery, UpgradeMachine.
A3: UpgradeBuilding, RepairBuilding, UnlockWorld, ClaimWorldCompletion, SelectResearch, CompleteResearch, ConfigureAutomation, Prestige.
A4: Attack, Sabotage, RaidDig, ResolveBossPhase, Revenge, JoinClan, AcceptAlliance, SimulateBots, RefreshTradeOffers.
A5: ClaimMission, ClaimReward, TradeCard, RecycleCard, UpgradePet, EquipPet, UpgradeHero, EquipHero, BuyVirtualItem, EquipCosmetic, ClaimCollection, ClaimTournament.
A6 dispatches commands only, no domain mutations; uses read models WalletView, MachineView, WorldView, RivalView, CollectionView, MissionView, SettingsView.
## Transactions and events
Core verifies command ID and expected revision; domain validates, produces state patch + events + reward bundle; core applies all atomically and persists before publishing. On failure no wallet changes, no RNG advancement committed, no partial rewards. Duplicate command returns previous receipt or safe duplicate error. Claim ledger uses stable source/event key; bounded command receipts with monotonic revision and durable claim records. Events include SpinResolved, BonusStarted/Advanced/Completed, RewardGranted, BuildingUpgraded/Damaged/Repaired, WorldCompleted, BossCleared, BotAction, CardTraded, MissionCompleted, PrestigeCompleted. Mission progress consumes committed events only, avoid recursive reward loops; queue deterministic ordered follow-up events in transaction.
## Content configs
WorldDef(id, chapter, prerequisite, five building IDs, boss_id, themed_symbol_ids, enemy_id, optional_secret_rule).
BuildingDef(id, world_id, stage_costs[5], stage_materials[5], repair_formula, placeholder_keys[5]).
MachineDef(id, unlock_rule, reels, rows, reel_strips, paylines, paytable, bonus_weights, jackpot_config, cascade_cap, stake_config). Define exact ordered arrays and fixed weights before implementation complete; no production config with TODOs.
BonusDef(id, initial_spins, modifier_ids, max_spins, max_retriggers, reward_table); JackpotDef(tier, probability, base_multiplier, pool_contribution, pool_cap, eligible_modes).
ItemDef(id, type, rarity, world_id, stack_cap, effect_id); MissionDef(id, trigger_event, target, reward, rotation_rule); BotPersonalityDef(id, action_weights, cadence, progression_policy); BossDef(id, chapter, phases, requirement, reward).
## Dependency boundaries
A2 owns payout and economic formulas; A3 uses cost/reward interfaces, not slot internals. A4 requests world damage via A3 command; A5 consumes events, no direct core writes. Core serializes changes; no independent agents modifying shared save fields without schema update. A6 read models immutable. Offline simulation sends same legal actions, never bypass transaction rules.
## Completeness before QA
Generate content schemas, references, default configs, fixture adapters, test source and traceability without executing QA. Remove fake domain implementations and TODO paths at I3; actual validation/test runs deferred to I4. No claims of tested behaviour.