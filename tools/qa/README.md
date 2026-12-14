# Timed offline QA
From the game checkout: `./tools/qa/run.sh 45` (Linux, Bash, GNU timeout, Python 3, imported Godot project). A different checkout can be supplied as the second argument. Use `QA_GODOT=/path/to/godot` if needed. Native desktop modes need a working DISPLAY or `xvfb-run`; there is no fake headless success for native checks.

| Mode and hard ceiling | What it verifies |
| --- | --- |
| `3` | Static boot scene and JSON/catalogue parse; no Godot gameplay. |
| `15` | Pure progression boundaries, campaign rules, rivals and content rules. |
| `30` | Receipt, save and RNG checks plus seed/resume/recover in separate Godot processes sharing an isolated fixture. Includes offline re-entry regression when present. |
| `45` | Desktop native input flows, portrait navigation, active world completion, and real pointer taps on machine rules and rival filters. |
| `90` | Rules and save modes, then integrated rivals, collections, progression and the first five campaign worlds. Includes the disclosure, archived mission and mission remainder fixtures when available. |
| `180` | Rules, save and cross-domain modes plus native control review at 320/360/412px, 180% text, and synthetic safe update metadata. |
| `full` | Uncapped 180-style regression plus a freshly generated exact art inventory (requires Pillow), cumulative graphical campaign through World 25 and an independent restart from the same saved campaign. Does not open World 26. |

Each unrelated test gets unique XDG data/cache/config/temp; only genuine multi-process test phases share the save. Logs and captures are stored in temporary run directories (override parent using `QA_LOG_DIR`). Exit code 0 means every required selected test passed; 1 means a test failed; 2 means incomplete (missing host capability or hard budget expired). Incomplete output never counts unfinished tests. The budget stops the full subprocess group, not each test separately. This is local/synthetic only, no monetization or economy simulations, network update checks, APK packaging, device tests or performance claims.
