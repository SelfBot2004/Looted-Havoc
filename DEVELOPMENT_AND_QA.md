# Implementation-first release workflow
Owner instruction 2026-12-14: NO QA execution until all planned systems are implemented. Supersedes earlier per-milestone testing instructions. Write test code, fixtures and acceptance criteria during implementation but do not execute automated tests, gameplay simulations, playtests, QA builds, regression runs or performance profiling until I4. Essential editor parsing/compilation required to continue coding may occur, but not formal QA; do not count it as verified. No testing executed during this documentation pass.
## I0 foundation
Pin toolchain, initialize project, shared contracts and content schemas; create six lane branches from development. Establish placeholders and command stubs. No QA run.
## I1 integrated skeleton
World 1, classic slots, attack/raid, profile, navigation, save, inventory/missions, small bot fixture. Wire interfaces and placeholder screens. No QA run.
## I2 full systems
All four machine types, bonus modes, jackpots, 500 bots, clans, combat, progression, cards, companions, market, events, settings, save/export/diagnostics. All 114 approved features implemented as executable paths, not TODOs/stubs. No QA run.
## I3 full content and implementation audit
40 world configs, five buildings each with 5 stages, eight bosses, secret variants, prestige, all screens connected, all feature IDs mapped to files and intended checks. Code-level completeness review only. Placeholder visuals acceptable for this systems phase. Coordinator declares IMPLEMENTATION_COMPLETE_UNVERIFIED when no known missing feature path remains. Do not equate implemented with tested.
## I4 deferred QA (only after I3)
Run unit/integration, deterministic seeds, million-spin economy sims per machine, AI/offline tests, corruption tests, complete campaign/QA scenarios, Android export and physical-device tests if available. Fix failures and rerun relevant checks. Do not release with known critical/high defects. Art generation separate; final visual and release gates wait for actual assets.
## Test register template
T01 deterministic RNG/unbiased sampling; T02 payouts/wilds/cascades/overflow; T03 retriggers/resume; T04 jackpot math; T05 million-spin simulations; T06 economy recovery; T07 40 worlds/prestige; T08 500 bots; T09 offline clock changes; T10 damage cap; T11 idempotence; T12 save/recovery/migration; T13 navigation/stop/background; T14 safe area/accessibility; T15 asset references/licences (deferred); T16 device performance; T17 offline Android install; T18 every approved feature. Record feature IDs, owner, command, seed, expected/actual, status, commit, logs, blockers. All initial NOT_RUN. Two identical failed attempts then isolate and continue independent work. No fake results.
## Release
Final art and actual QA required before production release. APK, source, build instructions, test evidence and known limitations. No merge/publish release without authorisation.