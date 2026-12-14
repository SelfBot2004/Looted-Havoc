# World 5 • Aztec Empire art and integration
World 5 is selected by `world_05` and uses its five canonical building IDs, not filename guesses. The authored assets are game artwork inspired by central Mexican/Mexica forms, not historical reconstructions. Files and receipts live under `calibration/runtime` and `calibration/manifest.json`.

| Family | Runtime files |
|---|---:|
| Aztec board backdrop and transparent terrain | 2 |
| Pyramid temple, floating gardens, marketplace, warrior barracks, royal palace, 5 stages each | 25 |
| authored world badge, Jaguar Guardians rival portrait | 2 |
| Jade, Feathers and Maize themed motifs (art only, no pay table changes) | 3 |
| Full card illustrations for Jade, Maize, Feather, Pyramid Temple, Marketplace and Royal Palace | 6 |
| Ancient Emperor, `boss_01`, transparent portrait and full body | 2 |

The 40 matching manifest rows and their 5,578,152 source/runtime asset bytes were checked against the packaged files' SHA-256 values. This is only asset payload size, not APK install size. Mobile uploads include runtime versions, not art masters or previews. Board registration uses the existing data-driven crop and plot layout for exact W5. The chapter entry shows its portrait and native locked/ready/cleared status, and the existing Boss page shows its full body. It uses the normal chapter selection and no combat or reward commands are changed. Cards retain canonical Collection IDs and game text/state. Similar clothing and gold/jade palette intentionally tie the fictional boss to the Jaguar Guardians; feather band and no jaguar hood distinguish their silhouette.

## Reproduce base chapter and dedicated World 5 release QA
Run from repo root with fresh isolated XDG paths for each test; never use a personal save. First import the art via the Godot editor, then run:
```bash
qa="$(mktemp -d)"
XDG_CACHE_HOME="$qa/cache" XDG_CONFIG_HOME="$qa/config" XDG_DATA_HOME="$qa/data" \
  godot --headless --editor --import --path .
XDG_CACHE_HOME="$qa/cache" XDG_CONFIG_HOME="$qa/config" XDG_DATA_HOME="$qa/world05" \
  godot --headless --script tests/calibration/world05_release_gate.gd
```
With a working display, omit `--headless` for the test invocation and pass `-- <existing-screenshot-directory> 360 780` for actual rendered capture. The fixture adds known funds only; game commands still drive progression/claim and boss moves. Covers all W1–W5 upgrade transactions, exact W5 stage texture at every purchase, occupied terrain bounds, blocked boss/world guards, phase progression through normal preparation/legal action controls, unlock W6 without claiming any W6 asset readiness, and six exact Collection entries. A clear in this fixture is not a natural economy-pacing, install/signing, or physical-device result.

Candidate verification: clean headless gate 196/196; actual rendered Godot Compatibility portrait 360×780 gate 206/206 including ten screenshots. Existing chapter regression is a separate baseline check.
