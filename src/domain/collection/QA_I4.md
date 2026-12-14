# A5 I4 QA, 2026-12-14
Base: `79e1e15c5c72ce6416a54fc7ee26dd94a8e2d283`. Godot `4.7.2.stable.official.ed1daf0bf`; isolated temporary project and data; no assets, Android build, emulator or device testing.

Baseline: focused fixture 14/14. Real composed GameStore fixture 4/8; treasury vault changed the AI random stream, a 130-item reward rejected with OVERFLOW against the core 128-entry limit, and JSON-converted mission and card-set numerics failed strict integer wallet credit with OVERFLOW.

Candidate fixes: normalize exactly representable integral catalogue numbers at load, pass the shared treasure vault an adapter backed by the events stream, and bound the stable inbox selection to the core limit, preserving later entries. GameStore executes all commands and applies reward receipts; the test funding handler only seeds fixtures.

Candidate: focused 14/14, real-store 8/8, both exit 0. Covers card catalogue, equipment, virtual marketplace, duplicate handling, transfers, exact UTC cycle boundaries and prior-season claims, persisted reopen, guaranteed positive vault reward, and second-attempt rejection. Source and checks applied to the exact base; no release or performance verification inferred.

Reproduce with a fresh isolated data directory:
```sh
godot --headless --path . --script tests/unit/test_a5_content.gd
godot --headless --path . --script tests/integration/test_a5_content_store.gd
```
