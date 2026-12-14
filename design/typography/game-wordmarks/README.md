# Looted: Havoc typographic assets

Three original title treatments with the exact corresponding text-free decorative backings:
- A, crest: stacked Lilita One 400 with cream and golden ink. Recommended for splash and promotional artwork; tallest of the options.
- B, plaque: one-line Lilita One 400 with a light-depth layer. Recommended for short product title over landscape scene.
- C, parchment: Nunito 900 against a pale parchment ribbon. Recommended for shorter, localized section headers; a Collection example is included.

The text-free backings/ files are intended for asset import. Use native live Labels, not SVG text, for translated or dynamically sized copy. editable/ is source and visual reference (not Godot SVG text runtime input). Keep the actual canonical copy “Looted: Havoc” in the source language string; uppercase/multiline are visual styles only. Prefer a localized shorter heading, wrapping, a wider banner, or a flat native Label when copy cannot fit the safe area. Preserve accessibility names and do not make a decorative backing focusable.

layout-tokens.json records viewBoxes, fallback safe text zones, font weights and exact original-font hashes; matching SIL OFL notices accompany both unmodified reference font files. wordmarks-320-360-proof.png is rendered with isolated fontconfig resolving exact Lilita One Regular and Nunito 900, using Inkscape; qa-ink-bounds.json records visual stroke-inclusive ink bounds against the no-brand backing. May be independently rebuilt with make.py and proof.py. No app, release, repository or device changes.
