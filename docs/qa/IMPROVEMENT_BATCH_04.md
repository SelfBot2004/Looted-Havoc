# Improvement Batch 04 candidate

Parent: `3c51130494a5b78455acb518cf94c05f8f2f5fa4` (Batch 03). This is a QA checkpoint, not a release or replacement APK.

| Lane | Change and evidence |
| --- | --- |
| Core saves | Validate supported save values as they are encoded, instead of walking the same payload once before encoding. Public command-payload validation, save format, checksum, full temporary-file read-back and atomic publication are unchanged. Independent alternating cloud benchmark: 48 matched full writes, byte-identical output each time, median 91.3 → 81.5 ms and p95 134.3 → 109.6 ms. Differential fixture 67/67; repeatable golden file and failure checks 18/18. Timings are host-only. |
| Machines | Gold reserve receipts and emitted reward events show exactly how many materials fit in the wallet. Existing eligibility, grant, cap and old persisted receipts are unchanged. Actual store suite: 34/34 on fix versus 28/34 on prior code, including amount credited, restart and replay. Existing eligibility suite: 15/15. |
| World presentation | Home’s world motifs use existing full names, including Steam Whistle and Film Reel, in the caption and art labels. No art or rules changed. Native desktop: 20/20 each at 320×780 and 360×780, both with normal and 180% type. Prior code failed six name checks. |
| Fictional rivals | Added a repeatable offline persistence audit across all 500 rivals and seven archetypes. Identical seeded 21-day schedules cap processing at 72 hours total, preserve building purchases and can reopen without replaying old attacks. Two 1,182-check replicas produced byte-identical save files; separate reopening passed 1,011 checks. Test-only. See [the longer QA command](RIVAL_OFFLINE_PERSISTENCE.md). |
| Collections | Added 31 passing production Store checks for companion XP/cap, last-copy card protection, save reopen and no repeat credit. Test-only. |
| Shared UI | Home confirms actual jackpot gold credited, including partial or zero amount at the cap. Underlying payouts and save logic are unchanged. Native desktop, 320×780 with 180% type: 8/8 each across ordinary collection, puzzle skip with partial credit and full-cap collection. Prior code lacked the receipt text. |

Combined 180-second preset on the integrated production changes: 31 selected steps plus preflight passed in 71 seconds, including native jackpot and motif checks. The extended 30-second save preset passed six selected steps plus preflight in three seconds.

Android hardware, natural campaign balance, and the wider checklist remain open. World artwork remains capped at World 25.
