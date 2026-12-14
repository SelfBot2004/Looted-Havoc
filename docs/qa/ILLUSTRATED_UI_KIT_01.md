# Illustrated portrait UI kit · 2026-12-14

Based on verified World 4 art `b233fa4fc27495f455924f3f6daf44c3ef403768`. The owner-provided mockup guided the gold rims, illustrated compact resource chips, green primary action, rounded navy/indigo panels, and card detail. All vector art is original, no text baked into the imagery, no extra game mechanics, real purchases or fictional wallet entries carried over from the reference.

## Ready now
The 102 SVGs under assets/ui are about 92 KB of source. The integrated preview uses primary Spin/Continue, selected utility and upgrade buttons, six illustrated nav icons at default text, adaptive real-wallet chips, illustrated main panels, gold reel trims, and the card rarity frames. Additional settings/status/slot/map/modal pieces are a reusable asset library; this commit does not claim they’re wired everywhere. See UI_KIT_INVENTORY.json for exact hashes. Existing scene still works without the art files where an old fallback existed.

## Fixes and evidence
- Default Collection no longer hides all rows when no search is entered. Compact Previous/Next retain named controls and full target size. Popup category/sort filters, clear, no-results and individual art fallback tested.
- Nonessential Home decoration drops out above 155% text, preserving Spin above the fold at 320×568/180%. Nav fits caption/icon room separately at default text, and hides decoration as text grows. Real simulated pointer presses tested nav and selection on three portrait profiles; no device claim.
- Godot 4.7.2 X11 / 360×780: 365/365 integrated chapter assertions, including 100 actual advances, a real spin with unchanged rules, loaded HUD/nav art, and true reel cell textures. Actual screenshot shows Home, real settled turn and the 180% Collection detail separately. Root combined candidate also passed 27/27 basic smoke checks, 12/12 caption modes, 18 nav layouts. Dedicated Collection tests passed 102 checks over three portrait sizes plus a 35-assertion rendered regression. Existing two-object shutdown warnings have been seen on prior baseline runs.
- Native Android install, UI rendering, accessibility service and real performance are not yet verified. This is a QA branch, not a release APK.

## Parked and ready
World 5 was checkpointed separately: all 25 staged Aztec building sprites and its backdrop are done; terrain, collection cards, composite QA and handset verification remain. Later texture compression should preserve art masters and distinguish download size from decoded memory. No compression changes in this commit.
