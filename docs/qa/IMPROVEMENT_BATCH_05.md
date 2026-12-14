# Improvement Batch 05 candidate

Parent: `3901bfc893333c8230fc6ecde573397b7a9b4922` (Batch 04). No art, balance, release APK or save format change.

- Back doesn't reopen onboarding after skipping or finishing. Before completion and in Settings, Back still follows normal history. Native desktop: 9/9 Skip and 15/15 Finish at 320×780 and 180% text.
- A successful World completion claim acknowledges the reward. Repeating the claim doesn't change the wallet or leave a success message. Native desktop: 38/38 at each of 360×780 and 320×780, including 180% text.
- Companion upgrades show the level, resource requirement or cap, and disable ineligible actions using the same conditions as the transaction. Collection scene: 11/11; existing progression and save/replay regression: 31/31.
- After the last raid dig, Rivals replaces dead buttons with the saved vault result. The active raid remains usable, and loading a completed raid still shows the result. No reward or attack rule change.
- Paid-spin results distinguish arithmetic net from actual wallet credit when the cap applies. Native desktop: 44/44 at both portrait sizes. Odds and payout rules remain fixed. Bonus mode is separate.

## Open defects and measurements

- [Reset interruption](RESET_INTERRUPTION_AUDIT.md): exact simulated on-disk interruption point leaves an intact backup that the normal loader doesn't discover. Recovery protocol needs a separate fault-tested patch.
- [Frame pacing](FRAME_PROFILE_BATCH04.md): all 24 measured paid spins and 24 measured upgrades hitched on the cloud desktop despite generally smooth idle frames. Input, verified save and UI rebuild happen on the same path. No physical Android measurement.

Combined candidate: the 180-second native desktop preset passed 36 selected steps plus preflight in 84 seconds. This includes the new onboarding, World claim, Collection quote and paid-spin-cap checks. No Android run or APK release came from this checkpoint.
