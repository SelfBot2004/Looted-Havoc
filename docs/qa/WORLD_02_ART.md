# Ancient Egypt: World 2 illustration

Work on top of portrait polish `88a8557490fb6ee82afd2ccfe474c16c9359a7c4`. Existing 25 stage sprites plus six cards, three motifs, map and rival art stayed byte-identical. This adds just two original art images. The World 2 set now has 38 runtime art records; the project has 123.

- Backdrop: 941×1672 native source; 720×1280 runtime. The optional 1080×1920 version is a resize, not a native-resolution claim. Bright Nile valley, no structures competing with the settlement.
- Terrain: 1661×947 RGBA master; approved 720×416 runtime and 1080×621 alternate. Six clear-alpha pixels along the runtime edge. Five distinct empty plots.
- Godot renders real purchased-stage sprites on the corresponding plots: pyramid and sphinx at the back; harbour on the water, palace centred, temple right. Placement is terrain-relative, not tied to phone dimensions. Every stage retains its original silhouette and art frame; only illustration is added. Missing files fall back to existing schematic and accessible control cards.
- Second visual review measured 1,000 two-building combinations at four board apertures, with no opaque pixels overlapping or outside the board at alpha ≥128. Exact game entry point rendered at 360×780: 192/192 QA assertions, including all 25 Egypt purchases, both scenery layers, all five final-stage bounds and correct World 1 selection. No new parse/import errors. Two known ObjectDB shutdown warnings remain. No physical device, Android APK or FPS claim.
- Continue with World 3’s five staged buildings, matching scenery, and its remaining collection art. Keep its trial cards separate until accepted on a QA branch. No need to regenerate existing World 2 art.
