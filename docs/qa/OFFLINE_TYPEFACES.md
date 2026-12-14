# Offline typeface choices

Settings → Typeface now offers Game default, Playful (Nunito), Clean (Figtree) and High readability (Atkinson Hyperlegible Next). Selection is local, independent of text size and game data. The selected font is applied immediately with separate body/heading weights and the Godot fallback. Invalid or missing selections restore the built-in font. Old preferences default to the existing style. This is a readability option, not a clinical accessibility claim.

The 454,196-byte font binaries are unmodified copies of the official Google Fonts distribution at commit 99c71a05dd6b9e1224bd42d3ecef52ad91f72f65. Each includes its exact SIL Open Font License notice. See assets/fonts/UPSTREAM.json for upstream paths, name/version, axes and SHA-256. Bundled only; no network dependency during install/use.

QA: actual Godot selector, weight/rendered label, saved preference, invalid settings fallback and no effect on wallet; 63/63 on each 320×568, 360×780, 412×915 with normal and 180% text fit; 66/66 in actual rendered 360×780 with the three font previews. All three fonts and notices verified in the imported resource pack. UK £ and accent support checked. Some decorative glyphs rely on the default engine fallback; exact per-font gaps in manifest. No Android handset or release build claim.
