# Looted: Havoc — development contract
Date: 2026-12-14. Planning handover, not implemented software.

## Start here
Read GAME_DESIGN.md, FEATURE_REGISTER.md, WORLD_CATALOGUE.md, SLOT_AND_ECONOMY.md, AI_AND_CONTENT.md, TECHNICAL_AND_UI.md, DEVELOPMENT_AND_QA.md and AI_HANDOVER.md. Treat the explicitly selected feature IDs and 40 worlds as locked scope; the other design decisions are delegated defaults, changeable with evidence. Do not implement rejected features accidentally. Proposed companion/combat features 151–190 were not explicitly selected; only implement minimal compatible supporting details as specified in AI_AND_CONTENT.md. No need to ask the owner about routine reversible decisions.

## Non-negotiables
Original fictional IP, Android portrait, offline single-player, clearly identified simulated opponents, no accounts, ads, purchases, real-money wagering, cash-out, difficulty selector or mandatory waits. Fixed per-machine probability models, no personalised odds, disguised losses, artificial near misses, pressure to keep playing or paid advantage. Never present bots as people. Respect user control of auto-spin and animation speed. Preserve saves and all approved features.
Target Samsung Galaxy A15 5G (4 GB RAM): 60 FPS at approximately 720p internal rendering, fallback 30 FPS, provisional install budget 500 MB. Test on device where possible; do not claim physical-device verification without evidence.

## Working protocol
1. Inspect actual repository, tools and existing commits; do not assume code exists. Create development branch if appropriate; preserve main. Use stable Godot 4.x + typed GDScript and Android export unless evidence justifies an alternative; pin actual versions and document them. Never install arbitrary unverified plugins or copy protected assets.
2. Implement in dependency order from DEVELOPMENT_AND_QA.md. Build one complete vertical slice before expanding. Data-driven configs, stable IDs, modular systems, automated validation and reusable visual assets.
3. At every milestone run focused tests, record commands, outcomes, commit SHA, open issues and next action in DEVELOPMENT_LOG.md and AI_HANDOVER.md. Never claim a build or test passed unless it actually ran. Use bounded retries (two per same failure, then isolate/log and move to independent tasks). Do not repeat completed discovery.
4. Batch related edits; use headless tests before costly Android builds. Keep small commits, avoid unrelated rewrites. Do not merge or publish releases without passing gates; no signing secrets in repo.
5. If blocked, record the smallest actionable blocker and continue independent work. Ask only for irreversible decisions, credentials or hardware access genuinely required. Do not wait for answers to routine design questions.
6. The eventual delivery is an installable Android APK plus source, build instructions, test evidence, content audit, and known limitations. No fabricated completion percentages.
