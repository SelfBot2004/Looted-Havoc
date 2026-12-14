# Illustrated campaign scope: Worlds 1–25

The authored campaign target ends here. World 26 and higher retain their earlier game definitions without new artwork from this pass. Test the final eligibility boundary without entering a later world.

The exact static audit verifies 960 core logical visuals: 951 manifest-verified works and nine exact approved Map fallbacks. The 983 total reviewed asset rows also include shared assets outside that audited world-art count. Scoped native gameplay checks used isolated, fixture-funded saves; World 25's five stages, Industrial Baron and reload results are documented in WORLD_25_ART.md. No physical Android/runtime, real-world money or economy-pacing inference is made.

The only gameplay-adjacent optimization accepted was reuse of stage textures already checked while drawing a board (at most five local references, no lifetime cache and no change to input or fallback). Its isolated world-board resource and missing-art checks passed 184/184. Do not claim Android speed/FPS from timing a headless Linux resource lookup.

For reproducible final gates, use separate isolated data directories. Begin with a Godot project import, then run:
- `python3 tests/calibration/world20_art_audit.py . --through 25 --out <receipt-dir>`
- `godot --headless --script tests/calibration/art_ui_smoke.gd`
- `godot --headless --script tests/integration/campaign_store_deferred.gd -- 25 --no-enter-next`
- Graphical Godot `tests/calibration/campaign_art_runtime.gd`, using `-- play <shots-dir> 25 <inventory.csv>` then `-- restart <shots-dir> 25 <inventory.csv>` against the same isolated test-save directory, not an owner's save.
