# I4 economy study entry points

These files are source only during I0–I3. Do not run until the integration gate opens. No results have been recorded.

- `godot --headless --path . --script tools/economy_sim/simulate.gd -- 1000000 10`: fixed paid-spin count per machine split across at least ten seeds; direct A2 reducers, bonuses and jackpot settlement. Preserve raw JSON, commit, engine version, config version, and invocation.
- `godot --headless --path . --script tools/economy_sim/campaign_forecast.gd -- 20`: seed 43021–43040 for each no-spin, low-spin, and high-spin policy. Includes exact A3 stage costs and completion reward data, plus real A2 commands. Reports per-world actions P10/P50/P90 for completed seeds and explicit censored counts, sources/sinks and peak balances.

## Interpretation

The campaign forecast uses a hypothetical repeatable study-only work grant (2 base stakes and 3 materials) where real A4/A5 routing is not represented; this is not an available in-game command or evidence of a viable no-spin campaign. Forecast build costs are settled as a lumped ledger spend. Report chapter bosses as excluded, not defeated. The action metric counts earning-policy decisions, not elapsed time or individual upgrade, bonus or settlement steps. A censored run means it did not reach that world under the declared forecast budget, not proven deadlock.

A later end-to-end adapter must use the real registered GameStore, A3 UpgradeBuilding/UnlockWorld/ClaimWorldCompletion, A4 boss/raid completions, A5 mission payouts, and A3 Prestige. Use legitimate initial state, no hidden credits, exact command receipts, a closed set of supported actions and a bound where each strategy stops. Track reproducible command count and modeled time separately. Never declare balance, campaign completion, or recovery unblocked from the forecast alone.
