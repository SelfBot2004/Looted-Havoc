# A5 collections, events and market
Status: IMPLEMENTED_UNVERIFIED on the lane branch. No QA, simulations, compilation, performance run, asset generation or playtest in this change.
- Register ContentCommands via register_with(command_bus). It registers all A5 commands and one event consumer receiving {events:Array}; the bus atomically persists the command plus derived mission/collection progress.
- Query collection_view(state, filter) with query/type/sort/owned_only; mission_view(state, effective_unix_seconds) covers current and archived missions, inbox, season attempts, treasure runs and tournament board.
- A2 uses inventory.pet_xp and inventory.hero_shards. A3/A4 may query companion_effects(state), which returns capped integer basis-point modifiers or small integer capacities. Pair those hooks with affected commands before declaring 65/66/67 integrated. Companions do not touch slots odds.
- A3 BuildingUpgraded.payload.world_id emits six fixed card grants per world after cumulative building upgrades. BuildingRepaired and WorldCompleted feed mission/tournament paths. A4 hooks RaidCompleted, BossCleared, and BotObjectiveBatch. TradeCard settles A4 trade offers at equal positive value, atomically with both inventories.
- Treasure commands reuse A4's six-spot Vault.begin/dig. Seasonal challenges keep a selected themed world key and replay after rotation. Rendering those themed worlds depends on the A3/A6 view and routing, not these handlers.
- New files are JSON and GDScript; Android export must include data/**/*.json through the root export preset.
- Feature mapping: 49 marketplace; 51/52 daily/weekly; 53/56 seasonal rotation/themes; 54 vault hunt; 55 objective tournament; 61/62 sets/rarities; 63/128 trade settlement/offer view; 64 recycling/crafting; 65/66/67 companions; 68/69/70 cosmetics/trophy inventory; 75 random world events; 112 milestone inbox; 113 titles; 116 set claims; 118 persistent milestones. UI, cross-lane integration and verification still pending.

## Integration notes
- A6 calls next_deterministic_collection_action(state) only while opt-in collection automation is enabled. It returns at most one complete, still-unclaimed ClaimCollection proposal and never submits or modifies state.
- UTC epoch day/Monday boundaries use the monotonic effective device timestamp, not locale or network time; changing timezone cannot change a cycle ID. The mission view exposes UTC reset timestamps so the UI can format them locally without advertising a local-midnight reset.
- Earned inbox, mission and season claims have stable ledger keys and need not be claimed within the originating rotation. Archived tours and treasure runs remain selectable by cycle. Timed themes expose seasonal_world_access for A3 to render a separately keyed variant without mutating the base world.
- Source review only: no odds changes, network calls or QA. Asset generation not requested. Event loot tables are fixed and independent of wager or loss history.

- Mission view exposes inbox_bulk {ids,count,claimable,reward}; it uses the same deterministic, item-cap-aware selection as ClaimReward {all:true}. Individual claims use {id}. Season rows expose can_start; attempt/tournament/hunt rows expose claimable and claimed. Historic hunt claims require their exact cycle_id.
- Market and AI trade views include readable labels, fixed prices/exchange, and affordability hints. Command handlers still revalidate on submit.
