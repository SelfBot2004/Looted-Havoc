# I4 A2 outcome receipt

Exact development base: `79e1e15c5c72ce6416a54fc7ee26dd94a8e2d283`. Godot 4.7.2 stable headless, Linux cloud, isolated XDG per run. No shipped asset/UI/Android/device verification from this work. No tuning changes to development.

## Exact baseline

- Editor import produced no errors. `tools/economy_sim/a2_quick.gd` (e92cc45): 10/10 direct A2 checks, payout splits, ordinary/special wilds, rollback candidate isolation, sigil progress, skip/collect equivalent, no double settlement, gold/material no-cost recovery, locked machine rejection.
- `tools/economy_sim/a2_persist.gd` (f3fe5cc): 5/5 actual registered GameStore checks, including cold reload of committed progress and receipt-idempotent settlement.
- `tools/economy_sim/a2_bonus.gd` (a5a7b91): 4/4 seeded checks, including three-scatter trigger, 20-spin/retrigger cap, material deferral and five-cascade cap. First fixture attempt had a wrong fixture RNG cursor after the opening spin's extra draws; stopped and corrected fixture then passed without product changes.
- [80,000 paid spins](79e1e15-seeded20k.jsonl): `godot --headless --path . --script tools/economy_sim/simulate.gd -- 20000 10`. All four reports, 38.613 s, 20,000 per machine. 2,000-per-machine preliminary smoke also passed. An unoptimized million batch was cancelled before any machine completed as the projected cost was roughly 32 minutes.

## Equivalent larger harness

The QA comparison source f07cbbb uses the same immutable config for each reducer call instead of reading it every time, with no change to normal game callers, paytables, engine, RNG policy or seeds. At the exact 20,000-per-machine run, the 7.913 s output was byte-for-byte identical to the 38.613 s baseline. SHA-256 (complete captured output including Godot banner) d1e859c608ab7464c109f9b9acdaff8481c94bb2e02e246a591f8d3bd15cffb7.

`godot --headless --path . --script tools/economy_sim/simulate.gd -- 1000000 10 machine_<name>`. Each of the four filtered processes exited zero, produced ten checkpoints and its own report. [Raw four-million JSONL](79e1e15-four-million.jsonl) contains all histograms, tier hits, fixed analytical probabilities and Wilson intervals.

| Machine | Paid spins | Gold returned / staked* | Bonus frequency | Net gold emitted (negative = sink) | Peak single-round gold payout observed |
| --- | ---: | ---: | ---: | ---: | ---: |
| classic | 1,000,000 | 58.478% | 0.4678% | -41,521,898 | 315,802 |
| treasure | 1,000,000 | 84.133% | 3.5761% | -31,734,978 | 674,002 |
| cascade | 1,000,000 | 97.666% | 3.5628% | -7,003,083 | 951,228 |
| royale | 1,000,000 | 139.632% | 13.7742% | 198,158,050 | 1,501,900 |

*Virtual gold only, including simulated bonus and jackpot settlement; excludes utility value of shields/tokens/materials. Peak payout is observed, not a hard maximum. Larger jackpots are rare; use the recorded fixed probabilities, not a small pilot's hit rate. Royale shows substantial positive gold creation and Classic a substantial sink in this configuration. Validate the player-facing progression, disclosure and reserve paths and review balance before a release; these values are not balance approval.

## Ledger-only campaign forecast

[Raw three-seed pilot](campaign-ledger-pilot-3x3k.jsonl), QA source 44491de. `godot --headless --path . --script tools/economy_sim/campaign_forecast.gd -- 3 3000`, 2.401 s. Per policy seeds 43021–43023 and 3,000 earning decisions per world. Budget-funded worlds before censor: no-spin 13/13/13, low-spin 8/8/8, high-spin 8/1/3. All nine runs censored before world 40. Do not infer actual campaign completion or softlock. The study uses exact A3 costs/rewards and actual A2 reducers but hypothetical work grants, lumped stage costs and no bosses, real upgrade/claim commands, prestige, actual wall-clock time or persistence.
