# World 1 · Fire pit and hut placement · 14 December 2026

Reviewed by Codex against the frozen brief and the six original calibration masters. Art branch only. Base QA commit 92e41a77b768042421c60c1c50918c4413e18773. Original art commit 680d1de7b925d0f140a729f367bbff1090ab9afe.

## Rendered placement

Godot 4.7.2 X11 OpenGL Compatibility, Mesa llvmpipe. Real main scene, fresh isolated saves, viewport readback after frame_post_draw. before.png shows the original stage five at 360×780. The square was centred about 19 screen pixels left of the rear clearing centre. Its annex overlapped ferns. No clipped tusk. Preserved all hut pixels. The QA-only placement.patch against the pinned scene positions the two sprites using the aspect-fitted terrain rectangle. Shared bottom midpoint, x fractions .321 and .660, y .355, width .259 of terrain. The same anchor and size apply at all levels. No reel or label changes. Coda should apply the patch to the QA overlay only, with the new textures. The production branch contains no live game changes.

stage1.png through stage5.png show the corrected hut after actual upgrade commands. The front step, annex and tusks sit within the plot without clipping or covering other clearings. hut1080.png shows the baseline art at 1080×1920. fire1.png through fire5.png show the second clearing beside the completed hut at 360×780. pair1080.png uses the high-density World 1 files at 1080×1920. progression.png contains native-size crops from that run.

## Checks and limits

Calibration smoke script with capture hooks, 27 original checks passed. For paired runs only, temporarily credited 500 test gold in isolated memory after the fifth hut purchase, then called the UI UpgradeBuilding command for b_01_02 five times. 32/32 checks passed at both resolutions, including each fire texture. Original 20-row manifest used for the smoke harness, updating World 1 expected sizes only for the high-density run. The 25-row art manifest is separate. No test credit or save changes shipped. Two ObjectDB instances reported at shutdown, cause unresolved. No Android, performance, broader UI or bulk clearance.

One B01 generation, no retries. Strong continuity of binding ropes, rounded stones, warm light and painted clay. Stage 1 is small at phone scale but its flame and ring remain visible. Logs, bowl, canopy and carved uprights distinguish later stages. All five fire sprites have a common alpha ≥128 bottom row of 378 at 384px and 504 at 512px. Preserved stage 4 roof across nominal grid boundary. Straight alpha, transparent edges. The contact area stays on its plot, with clear separation from the hut. Scores in manifest cover art review only.

Owner reported 81% before and 66% after generation. No direct meter, separate image-limit reading or model-price selection. Stop here. Next ID b_01_03/stage_1 awaits authorization and fresh allowance check.
