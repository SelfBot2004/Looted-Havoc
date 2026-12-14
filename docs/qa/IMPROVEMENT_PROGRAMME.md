# Looted: Havoc improvement programme

Owner's six-lane [78-item checklist](https://chatgpt.com/s/t_6b2059e1c51881918dc77b64ad004e61), approved to work on 14 December. Stable art and gameplay base: `qa/world-25-art` at `a77f9d60e9ec497337c335d615b69822e686ec22`. World art stops at 25; retain all 40 existing campaign definitions. Mechanics beyond the existing 114 approved features are proposals, not permission to code new systems. Do not change save compatibility, introduce real money, mandatory waits, advertising, deceptive pressure or publish from QA branches. Each lane keeps independently reviewable fixes and tests. A timed test that did not finish is incomplete, not a pass.

## 1. Core, performance and stability (10)
1. Shared progression interface linking spins, buildings, missions, rivals and collections.
2. Consolidate transaction receipts so related rewards appear together.
3. Investigate synchronous save latency, with a fresh baseline against reported 129 ms median and 177 ms p95.
4. Optimize save size, transaction processing and memory without losing durability.
5. Improve offline calculations and return summaries.
6. Verify interruptions, background, force-close and restart during major actions.
7. Load and cache existing world assets lazily.
8. Improve local diagnostics and automated regression, including budgeted QA runs.
9. Test Android packaging, migration and backup recovery.
10. Measure Galaxy A15 performance; no desktop-to-phone FPS inference.

## 2. Machines, virtual economy and outcomes (12)
1. Compare and balance Classic, Treasure, Cascade and Royale against organic progression.
2. Audit costs, payouts, free spins, bonuses and jackpots.
3. Give each existing machine an understandable distinct role.
4. Verify immediate deterministic recovery when resources run out.
5. Connect ordinary spins to eligible missions, collections and world progression.
6. Improve approved bonus variety.
7. Make cost, gross reward and net result independently legible.
8. Keep animation faithful to committed results and skippable.
9. Compare deterministic seeded economy scenarios.
10. Test natural progression without fixture wallets.
11. Audit infinite virtual-currency loops and dominant strategies.
12. Propose disclosed world-specific modifiers only after baseline balance passes.

## 3. Worlds, buildings and campaign (12)
1. Audit 40 worlds, 200 buildings and 1,000 stages for consistency.
2. Distinguish building stages visually and functionally.
3. Preserve and clarify each world's existing identity and theme.
4. Design Clear/Master/Archive categories without replacing progression requirements.
5. Improve unlock pacing and introductions.
6. Review revisits and existing optional objectives.
7. Introduce chapter bosses naturally.
8. Review existing mechanical combinations in later worlds.
9. Improve descriptions, upgrade previews and requirement clarity.
10. Improve meaningful research, skill and automation choices.
11. Improve prestige replay value without invalidating achievements.
12. Audit art bindings and test ordinary-funds progression.

## 4. Fictional AI, raids and combat (12)
1. Audit 500 profiles and persistent state.
2. Distinguish archetypes with existing AI parameters.
3. Improve personality, history and relationships with player.
4. Make existing rival development visible.
5. Improve attack, defence, sabotage and shield feedback.
6. Review tactical choices in supported raids.
7. Improve persistent rivalries and supported rematches.
8. Distinguish allowed AI faction behaviours and relationships.
9. Improve local fictional leaderboards and activity feeds.
10. Explain mechanics and counters of all eight bosses.
11. Keep offline attacks bounded and preserve purchased stages.
12. Test determinism, resource abuse, replay protection and persisted simulation.

## 5. Collections, pets, missions and replay (14)
1. Audit collection flow.
2. Improve earned set cosmetics, optional rewards and lore.
3. Improve duplicate recycling and deterministic collection routes.
4. Improve Pip's development and interactions; require scope confirmation for novel effects.
5. Review optional pet skills without mandatory income advantages.
6. Review mission variety in existing systems.
7. Verify multiple legitimate objectives advance from normal play.
8. Improve existing treasure hunts and discovery.
9. Verify archive replay of previously unlocked seasonal challenges.
10. Improve existing offline tournaments and faction objectives.
11. Design a non-resetting adventure journal.
12. Improve earned trophies, titles and cosmetics.
13. Check inflation and reward sources with Lane 2.
14. Test reward duplication and dead ends across collection, pet and mission paths.

## 6. HUD, UX and presentation (18)
1. Compare each existing screen with the research.
2. Reuse and integrate vetted assets; stop artwork at 25.
3. Keep a bright, uncluttered 2.5D identity.
4. Unify typography, buttons, panels, shading and icons.
5. Keep one dominant accessible action per context.
6. Improve the four machines' presentation and result feedback.
7. Review direct plot interactions and upgrade panels under approved scope.
8. Improve chapter-based Map navigation.
9. Improve rival, attack target and result screens.
10. Improve collection, pets, missions and event navigation.
11. Show Pip where supported in onboarding, discoveries and completions.
12. Unify reward messages and keep decoration skippable.
13. Improve existing audio, haptics and transitions.
14. Verify Android safe areas, cutouts and three-button nav.
15. Verify tap targets, text scaling, contrast and reduced motion.
16. Review atlas/animation and active asset performance.
17. Capture and inspect major screens.
18. Run Android and accessibility QA before a device-readiness claim.

## Batch 01 (in verification)
Candidate slices: guard catch-up against synchronous re-entry; present machine disclosures as readable structured data without changing odds; clarify plot cost/maxed state; keep eligible rival tokens visible and boss counters explicit; preserve overflow rewards and surface outstanding claims; align trade preview with the real eligibility check; keep Home's action before verbatim reel rows. These are partial improvements, not completed acceptance for their parent tasks. Organic economy, Android physical-device UX and any broader systemic changes remain separately tracked.

## Checkpoint history

- [Batch 02](IMPROVEMENT_BATCH_02.md): reserve eligibility copy and Prestige preparation reset; verified targeted and 90-second QA.
- [Batch 03](IMPROVEMENT_BATCH_03.md): real odds and Rival filter taps, seasonal selection, and truthful companion copy.
- [Batch 04](IMPROVEMENT_BATCH_04.md): save encoding, actual reward credits, complete motif names, and additional persistence tests. These are slices across the checklist, not sign-off on all 78 tasks.
- [Batch 05](IMPROVEMENT_BATCH_05.md): fixes for onboarding Back, world claims, companion requirements, raids and wallet caps. Includes reproducible frame pacing and reset interruption findings.
