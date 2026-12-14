# First art batch: game QA and bulk gate

**Decision:** Pass the art-loading and gameplay checks. Hold the full 40-world bulk run until an integrated portrait render can be reviewed. Use this isolated QA branch to check the anchor; not a production art merge.

- Game base: `b102f2d31c94732b75e709e2ba7dd3d5ccbcec84` (the post-I4 development candidate).
- Art: `680d1de7b925d0f140a729f367bbff1090ab9afe`, the 20 baseline runtime PNG/WebP files only, 2,086,363 encoded bytes. No masters, 1080p copies, UI concept images or new image generation.
- All 20 files decoded; dimensions, file sizes and SHA-256 match the manifest. Every declared alpha asset has transparent outer edges. All five 384×384 hut stages land on the same opaque footline (379 at alpha ≥ 128), and horizontal silhouette centers stay within 0.5px. Stage 5 comes within 4px of the canvas side; preserve gutters when packing an atlas.
- Real Godot 4.7.2 main scene with temporary asset bindings, isolated saves, `--headless --resolution 360x780 --path . --script res://tests/calibration/art_ui_smoke.gd`: **27/27**. Includes Pip portrait and emblem on onboarding, committed reel result selecting matching role texture with labels, World 1 backdrop and terrain resolving, a vacant lot showing no hut, normal purchase commands switching all five hut stages, navigation, save preview and failed import not mutating. Headless verifies the live scene tree and control actions; it does not render pixels.
- Temporarily removing `calibration/runtime` and running `tests/integration/a6_ui_smoke.gd` under the same settings in another clean save: **17/17**. Fallback remains playable. The calibration only displays Pip art; no starter-pet gameplay, grant, equipment, effects, or migrations were added or reverified.
- Reviewed the art's existing static contact sheet on cream and petrol. Pip, the nine base roles and the five evolving hut silhouettes are coherent. Concept dashboards are references only. The preview World board is not final positioning, and the 1080p variant was not exercised.

## What clears bulk production

1. Capture the actual Welcome, post-spin result and World 1 settlement at phone size on a graphical renderer, ideally the target Android. Check three- and five-reel label fit, backdrop contrast, clipping and the Stage 5 hut relative to the neighbouring plots.
2. Lock the runtime icon aperture and plot pivot/scale. Confirm the starter-pet implementation on current development before calling mascot onboarding complete.
3. Approve one additional building or a small batch using those measurements, then use that accepted layout throughout. Do not pay to generate the full catalogue until these are settled. Budget/generation reserve rules from the asset plan still apply.

No APK was built from this QA-only overlay; current main and development are not changed by it.

A separate debug Web export of the QA scene also succeeded, but the browser could not reach the local test server. No in-game portrait screenshot or device acceptance was obtained from that export.


## Narrow portrait follow-up: reel labels

The five-reel grid at 360×780 had 6/15 multiline tile captions at normal text size and 12/15 at 180%. The tile put the full functional name and an extra themed caption in the same narrow cell.

The QA branch now uses a one-line name alongside the art, such as Coin, Silver, or Attack. At larger text settings it selects a shorter caption only when the cell needs it, without reducing the font setting. The theme remains in the machine header, and full functional roles remain in the full-width results and tooltip. No reel probabilities, odds, committed outcomes, or generated assets changed.

Executed `godot --headless --path . --script res://tests/calibration/reel_label_layout.gd -- WIDTH HEIGHT` at 320×568, 360×780 and 412×915 for both three and five reels, each at 100% and 180% font scaling. All **12 layout cases passed**: zero wrapped or over-width tile captions, equal-width columns within layout rounding, stable semantic role metadata and the full-width readout. Baseline QA smoke reruns also passed: 27/27 with art; 17/17 with runtime art removed.

This clears the label-width check by measuring the live Godot Control layout and font metrics. It is not a real-handset screenshot; the hut placement and broader portrait visual gate are unchanged. Development and main are untouched.
