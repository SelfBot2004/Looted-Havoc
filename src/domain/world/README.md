# A3 world/progression handoff
Status: IMPLEMENTED_UNVERIFIED. Do not execute the authored regression fixture until I4; no QA, scenarios, simulations, or tests executed by A3.
 
## Runtime wiring
Instantiate `res://src/domain/world/world_progression.gd` with `.new()` and call `register(store)` once before new-game initialization. It registers initializer `campaign`, which stages World 1's five empty buildings. Core owns persistence, reward application, revision and incoming command ID deduplication.

| Command | Payload |
| --- | --- |
| UpgradeBuilding, RepairBuilding | `{world_id, building_id}` |
| UnlockWorld, ClaimWorldCompletion | `{world_id}`; an unlocked valid secret ID chooses a cosmetic variant sharing its original settlement |
| SelectResearch, CompleteResearch | `{node_id}`; first sets priority; optional cancel:true removes from queue at no cost; second buys instantly |
| ConfigureAutomation | Partial `{repairs, collection, research, gold_floor, materials_floor}` |
| Prestige | `{confirmed:true}` after the final boss |
| EquipPrestigeAppearance | `{appearance_id}`; cosmetic-only, rank-gated keys for placeholder presentation |
| ClaimProgressMilestone | `{level}`; first at 5 and every 5 levels thereafter, no expiry |

Use `world_view(state, id)`, `progression_view(state)`, `modifiers(state)` for app/other lane reads. UI may show the completion event and the attached stage placeholder keys without art generation. The automation orchestrator calls `next_automation_command(state, collection_action)` and dispatches one suggestion with an ordinary revision-checked command ID; it must not loop during event consumption. A5 supplies a deterministic eligible ClaimCollection action if one exists. Shield and expedition modifier consumers are owned by the relevant combat/action lanes.

A4 calls static `apply_damage(world, building_id, amount)`; commit the returned cloned world and emit A4's event only on success. A4 marks `worlds[world_id].boss_state.cleared` after boss victory; chapter transitions depend on that field plus irrevocable completion of the prior settlement.

## Data and tuning
`data/worlds/campaign.json`: one explicit record per approved world, ordered chapter/prerequisite, five stable building IDs, boss, enemy, symbols and a finite reward. `data/buildings/campaign.json`: 200 definitions with five prices, materials and unique placeholder keys each. Stage weights follow 1/2/3/4/6; per-world total starts at 25,000 gold and grows 40% with explicit rounding. Two damage units max; repairs charge no more than 10% of the purchased stage price even at maximum damage. Damage never drops a purchased stage or re-locks a completed world. Prestige reset retains durable progression, including XP, research, gems and achievements, with capped discounts and a visibility-only variant unlock. No simulated or approved balancing results are implied.

Optional composition: `register_modifier_source(Callable)` accepts a source `(state)->Dictionary` for additive companion `repair_discount_bp`, `construction_discount_bp`, and `research_discount_bp`; world caps apply. The source must be pure, with no calls back into the world modifier hook.

## Seasonal routing (56)
The root injects A5's pure `seasonal_world_access(state,tick)` via `register_seasonal_source`. `UnlockWorld {world_id:event_world_*}` creates/selects an independently saved optional five-building settlement when offered or archived; existing UpgradeBuilding/RepairBuilding/ClaimWorldCompletion use the event world ID. It borrows thematic building templates, its own placeholder backdrop and completion grant, and emits separate seasonal selection/completion events. The canonical main map stays forty nodes; seasonal completion neither changes chapter progression nor triggers a main world completion/card reward. Seasonal settlements and claim flags survive prestige. Selected seasonal ID lives in progression.seasonal_world_id; progression.world_id stays canonical for slots and bot systems. A6 reads progression_view.seasonal_worlds rows.

Seasonal upgrades share an entry-level provisional cost ladder regardless of template campaign index. This is implementation tuning only, not economy verification.
