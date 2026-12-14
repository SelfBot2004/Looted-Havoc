# Looted: Havoc native cloud frame profile

Tested tracked source: QA Batch 04 commit 3901bfc893333c8230fc6ecde573397b7a9b4922.
Godot 4.7.2 GL Compatibility, Xorg dummy display, Mesa llvmpipe CPU software renderer, 360×780 window (720×1560 logical canvas), 60fps app cap, VSync unsupported by driver.
Fresh isolated saves each run; QA-only wallet funding and fixed slot seed; app otherwise uses stock UI and transactions. Real pointer actions verify one paid spin or one purchased stage per tap. Bonus cleanup occurs outside sampled windows.
Each run: 120 settled frame-post-draw intervals per page, eight actions per page, and 11 post-trigger intervals per action. Trigger window starts at the end of a rendered frame immediately before injecting pointer down/up. Pointer dispatch is timed separately and does not identify the cost of individual internals. No handset, physical display or Android performance claim.

Completed runs: 3/3.

| Phase | n | Median ms | p95 ms | p99 ms | Max ms | >33.33ms | >100ms |
|---|---:|---:|---:|---:|---:|---:|---:|
| idle_home | 360 | 16.61 | 20.86 | 30.80 | 61.05 | 3 | 0 |
| idle_world | 360 | 16.68 | 21.07 | 26.84 | 33.79 | 2 | 0 |
| spin_first | 24 | 186.04 | 231.67 | 252.25 | 252.25 | 24 | 24 |
| spin_pointer_ms | 24 | 160.30 | 205.56 | 225.41 | 225.41 | 24 | 24 |
| spin_tail | 264 | 16.31 | 19.63 | 28.48 | 36.59 | 1 | 0 |
| upgrade_first | 24 | 201.99 | 265.31 | 278.60 | 278.60 | 24 | 24 |
| upgrade_pointer_ms | 24 | 175.60 | 225.23 | 242.60 | 242.60 | 24 | 24 |
| upgrade_tail | 264 | 16.41 | 18.70 | 23.85 | 49.64 | 2 | 0 |

Persistence and page rebuild are both inside the synchronous input path. No save or app source changes were made. Verify any prospective change on the same fixture and protect persistence/rollback before device measurement.

Reproduce from an imported checkout in a graphical Linux session with isolated save directories:

```sh
qa=$(mktemp -d)
mkdir -p "$qa"/{data,config,cache}
XDG_DATA_HOME="$qa/data" XDG_CONFIG_HOME="$qa/config" XDG_CACHE_HOME="$qa/cache" \
  godot --path . --audio-driver Dummy --script res://tests/performance/native_frame_profile.gd
```

Use a new directory for each run. Do not run this fixture against a player's saved game. Compare like-for-like desktop environments only; this is not an Android timing gate.
