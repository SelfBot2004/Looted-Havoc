# Existing non-building art polish review

Integration baseline: Looted: Havoc `e937ae94a7681dbbe6fca2f276c1c7ef80bbaf57`; art payload source `482b206bc76037e13ddc161b742b4f07de129b1e`. This review does not include Worlds 1/2 building stages, terrain/background, or the six new trial cards.

All **69** original non-building textures matched the manifest by byte size, SHA-256, and dimensions: 9 functional + 15 decorative motifs, 5 enemies, 5 map tokens, 12 collector cards, 9 trophies, 5 titles, 2 avatars, 2 decorations, 2 upgrade resource badges, the emblem, and two Pip images. All 57 transparent sources have clean outer edges (no nonzero alpha on canvas border). All 12 cards are intentionally painted edge-to-edge. Pip's tutorial full-body art is the tightest transparent framing (3 bottom pixels at alpha ≥128 out of 512); native inspection confirms paws and scarf are intact. No pixel or manifest changes recommended. No new art generated.

`interaction.png` and `collection.png` show a larger crop and 360-pixel physical portrait size side by side, with the game card background. `audit.json` records native dimensions, alpha boxes, and measured visible sizes. The contact sheet simulates the game sizing using a Lanczos downsample; it is not a Godot render. Also compared the existing real 360×780 World, Map, Home and Collection screenshots.

## Best polish opportunities, in the UI

1. The collection cards' full illustrations are preserved but render at 35×52 physical px in the current view. Keep the painted art, improve capacity to view it (relocate/compact filters and, if room remains, make card art 68–76 physical px tall). Prefer a left-aligned thumbnail beside item text over a large anonymous centred gap. Keep action buttons distinct.
2. World motifs and map tokens read as separate shapes now. Give motifs +4–6 physical px only if the Machine summary remains compact. Coin stacks, both chests, crown, mallets, portal, lightning, meter, and shovel/lock read separately at their current effective 16–20 px silhouette width; keep semantic reel labels and avoid changing their icon art.
3. Opponent portraits, badges, decoration and map tokens use shared palette cues consistently. Don't change warm gold or cyan saturation in isolation. If Atlas is later introduced, keep extruded transparent padding, especially for the tight Pip full-body silhouette. Text names still matter for the gold-heavy trophies.
