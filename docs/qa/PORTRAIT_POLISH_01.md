# Portrait UI and chapter art polish · 2026-12-14

Visual direction: adapt the illustrated island-dashboard concept to portrait, not its landscape layout or fictional account controls. Baseline QA: `e937ae94a7681dbbe6fca2f276c1c7ef80bbaf57`. This branch changes presentation and tests only, not probabilities, gameplay commands, progression, save schema, or bot behaviour.

- Home uses actual approved valley, Pip and emblem imagery, with distinct primary Spin/Continue controls and separate machine settings.
- Dark indigo cards and buttons, gold selected tab, readable 16px default navigation at 360px and at least 48px measured nav height in tested profiles.
- Collection folds away the filters by default, shows the current filter summary, preserves category/sort/query/owned filtering, displays no-results recovery and gives item imagery space.
- World 1 settlement fills more of its frame without shifting normalized anchors; World 2 has more distinct stage thumbnails. All 52 scenery/building images and all 69 other released pilot images were reviewed and left pixel-identical. See QA_NON_BUILDING_ART.md. The five subtle early stage differences are explained by the current visible stage numbers rather than stretching art.

## Tested on the combined UI
Godot 4.7.2 at 360×780 with an actual rendered scene: 185/185 chapter checks after the final banner change; 27/27 art smoke; 12/12 reel caption modes; 18 navigation layouts; seven compact filter assertions at 320×568 / 180%. Before/after screenshots are from isolated QA saves with fixture funds, not a physical handset. Existing two ObjectDB shutdown warnings were observed again.

## Parked, with resume points
- No new Android APK or handset sign-off. Next: exact-commit Android package, fresh and existing saves, cutout and font scaling, visual/performance check on Galaxy A15.
- Five trial card candidates are separate from the production textures (World 3 Owl, retouched Olive and Amphora; World 4 Shield and Coin). Laurel is held for a better source crop; preserve the released source and review candidate crops at actual game scale before accepting. No trial imagery is in this commit.
- World 2 backdrop/terrain were absent at this baseline. Require separately approved images and matched five-plot positions before replacing its procedural board; larger campaign art and machine trim remain scoped separately.
- Production branch and earlier QA commit remain unchanged.
