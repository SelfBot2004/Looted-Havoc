# Chapter 1 art integration QA · 2026-12-14

QA branch only, based on the label-fix commit `92e41a77b768042421c60c1c50918c4413e18773`.
Art pinned to `482b206bc76037e13ddc161b742b4f07de129b1e` on art/production-calibration-01.
21 earlier files (including the manifest) stay in place; the art payload is 121 total runtime images, 101 beyond the original calibration. The game does not ship the masters, duplicated 1080p variants or review evidence. Source trial cards made separately are not included.

- Welcome emblem and Pip portrait, plus Pip full body in tutorial. No pet grant/equip or save migration change.
- World 1 uses the reviewed terrain-relative rear and front anchors, with no duplicate placeholder board when the art set is present. Gameplay actions and stage/damage text stay in the cards. World 2 uses purchased-stage illustrations in its existing cards; its distinct terrain/background are not available. Worlds 1–5 use exact world map tokens, enemy portraits and decorative motifs. Motifs do not replace functional reel symbols.
- Collection and Market resolve reviewed art by exact item ID; missing entries stay readable as text. No invented badge substitutions or changes to game rules, rewards or probabilities.

## Verified
- Decoded every runtime image and matched byte length, SHA-256, dimensions, unique path and ID: 121/121; source textures total 12,618,170 bytes.
- Godot 4.7.2 X11 Compatibility, Mesa llvmpipe at 360×780: chapter test 185/185. Real game scene, isolated fresh save, test-only funds, 50 successful purchases over Worlds 1 and 2. Every purchase showed the exact new sprite, never the next stage early. Tested all five map and rival IDs, title screen, tutorial, assortment of collection items, backdrop isolation, and five completed World 1 sprite bounds. Captured and inspected actual viewport output. All five completed buildings fit; hut and fire sit on separate clearings.
- Existing art smoke 27/27, and independently imported art-free fallback 17/17. Reel captions still passed all 12 checks (3 and 5 reels, 100% and 180%, across 320×568, 360×780 and 412×915).
- Exported the Android preset as a Godot resource pack (not an APK). Mounted in a clean project; manifest and all 121 imported textures loaded with exact dimensions.

## Remaining
Android APK/handset, memory and performance, and full-campaign art are not verified. World 2 needs dedicated background and terrain. Two ObjectDB instances were reported at graphical process shutdown, also seen on the earlier rendered calibration pass; no cause established. Collection filters still take substantial vertical space before the art. UI polish and trial card acceptance are separate.
