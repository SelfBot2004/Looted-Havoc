# Looted: Havoc

> Build your village. Bother the neighbours.

An offline, play-money Android village game. A quick spin gives you resources or a chance to pull a prank on an AI rival. What you do with the result matters more than the spin itself.

**Status:** design handoff only. There is no implementation, test result, APK or release yet.

## Decisions to carry forward

- Use **Looted: Havoc** as the exact display name. The tagline above is a working tagline.
- Single-player and offline. Populate the world with clearly labelled computer-controlled rivals. Do not imitate real players, require a login or add multiplayer infrastructure.
- Use in-game coins only; no buying spins, cash prizes, wagering, premium currency or paid progression in the prototype.
- Give the game its own art, UI, symbols, names, audio and progression. The identity is a cheeky village feud, not casino imagery or a reskin of another game.
- Keep the first playable build small. The numbers and character names below are starting proposals, not locked requirements.

## First playable slice

**One village, five upgradable buildings, six AI rivals, and a complete loop that saves offline.** Show a finished-village celebration and an unlocked-next-village card; a second fully built village is a follow-up, not a dependency.

| Screen | What the player does |
| --- | --- |
| Village | Read coin/shield totals, pick a building, preview the cost and buy an upgrade. |
| Spin | Take a play-money turn, see the result once, then return to the village or pick a rival. |
| Rivals | See each rival's temperament and recent activity; pick a target for a raid. |
| Village noticeboard | Read short reports of pranks, shields used and repairs. Keep the important actions reachable without opening this screen. |

Proposed five buildings: **shed, bakery, market stall, watchpost and village hall**. Start with two upgrade levels each. Make changes obvious in the art: a patched shed roof becomes a solid roof, the bakery gains a sign, and the market stall gains an awning. Reveal building costs and progress before spending. Keep portrait controls readable, and place primary buttons above the Android navigation area.

### Proposed turn rules

1. Tap **Spin**. A turn awards coins, a shield, or a raid token. A suggested first-pass outcome mix is 60% coins / 20% shield / 20% raid token; keep values in one data file. Use a scripted first turn or starter coins to guarantee the first upgrade. Do not make a useful action depend on a rare result.
2. Spend coins on a building, or save them. Simple village chores can serve as a deterministic recovery route if playtesting finds players can run dry.
3. Spend a raid token to choose one of two visible rival targets. Preview the reward and whether the target is guarded. A raid should read as village mischief: nicking turnips or pinching a shed sign, not destroying a player's work.
4. Shields absorb a prank. If not shielded, a prank can temporarily disrupt a building or take a small, bounded amount from loose coins, never delete a purchased upgrade or make the balance negative. The next action should always be clear.
5. Finish all five buildings to unlock the next village. Keep progress and history after quitting.

### Proposed rival cast

| Rival | Bias |
| --- | --- |
| Mags | Builds steadily; raids rarely. |
| Alf | Pranks often, with modest rewards at stake. |
| Bev | Hoards shields. |
| Sid | Saves coins, then upgrades in bursts. |
| Dotty | Repairs quickly and occasionally retaliates. |
| Len | Trades off between building and defending. |

Use deterministic rules and a seeded random generator, not a model or network service. Store a rival's building progress, shields and recent move. Give the player a readable reason for major events. Avoid targeting the player every time a bot acts. For the MVP, process at most one player-facing prank on resume, even after a long absence. Start a new player under protection until they've made their first upgrade. Tune extra personality depth only after the loop works.

## Build order and checkpoints

1. **Logic first:** Define save schema, turn outcomes, coins, inventory, upgrade prerequisites and rival decisions as pure testable logic. Pin the engine/toolchain once chosen; avoid changing stack mid-prototype. Use available offline assets or original placeholders.
2. **Play one loop:** Wire the four screens, with a clear result animation and immediate access to upgrades. Make a rapid double tap commit only one spend or turn. Resolve the result before showing its animation so abandoning or skipping the animation can't reroll or duplicate a reward.
3. **Persist and recover:** Version the save; write atomically and keep a fallback copy. Test backgrounding, restarting mid-animation, corrupt and older saves, offline time limits and backwards device-clock changes. Don't silently erase a damaged save. Never use network time as an offline dependency.
4. **Polish then package:** Improve visual feedback, sound toggle, reduced motion, and clarity of bot actions. Run the checklist below. Record exact revision, test environment, results and what remains untested. Produce a debug APK only once the build actually succeeds. Treat publishing and naming clearance as later decisions.

## Acceptance checklist

- [ ] Fresh install launches and completes a turn, first upgrade and first rival encounter with airplane mode on.
- [ ] A fixed seed reproduces outcome and rival sequences in tests; all outcome branches and boundary values are exercised.
- [ ] Rapid taps, rotation/background/resume and interrupted animations cannot award twice or charge twice.
- [ ] Guarded, shielded and unguarded prank paths are distinguishable. Currency never goes negative and paid-for upgrades never disappear.
- [ ] Reopening after a long absence or clock rollback does not pile on raids, award resources twice or lose progress.
- [ ] Six distinct AI rivals are visible, no backend is needed, and the first village reaches a clear completion state.
- [ ] Portrait UI remains readable and tappable on a small Android viewport with a notch and three-button navigation; emulator and phone results are reported separately.
- [ ] Tested APK, if one exists, matches the documented revision and has a recorded install/launch result.

**Do next:** implement and test step 1, then wire a grey-box village that can earn, upgrade, quit and resume. Defer more villages, social systems and content polish until that loop works. Update this file with actual decisions and test evidence rather than re-planning from scratch.
