# Agent 07 — mechanical asset preflight

Independent lane, 14 December 2026. No edits to existing art, gameplay, main or development. This tool accepts the binding manifest from any branch and optionally a runtime export root. Node.js built-in modules only; no package install or network access.

```sh
node tools/asset_qa/audit_manifest.cjs /path/to/BINDINGS_BASELINE.json
node tools/asset_qa/audit_manifest.cjs /path/to/BINDINGS_BASELINE.json /path/to/runtime
node tools/asset_qa/audit_manifest.cjs /path/to/BINDINGS_BASELINE.json /path/to/runtime --require-all
```

Use the first command for manifests alone, the second for partial production batches, and the third only for a complete manifest export (including audio). Exit 1 indicates validation failure; exit 2 indicates input/usage failure. Missing files are counted but not failed in partial mode. Exact-byte duplicates are warnings, not automatic defects. The scanner is read-only. It checks IDs, case-insensitive path collisions, safe paths, normalized pivots, declared dimensions, counts, file existence, empty files, root containment, PNG dimensions, basic PNG/WebP/Ogg signatures and exact byte duplicates. It does not certify decoded integrity, WebP dimensions, SVG safety, alpha quality, artistic consistency, image readability, performance or real engine bindings. It is a preflight, not a release gate by itself.

## Executed evidence
Fetched `asset_planning/BINDINGS_BASELINE.json` from `art/cohesion-integration` (blob `d34c1d74eaf22d2f97fa801d95e5ef3b7b596747`). Executed the exact manifest-validation function before committing the CLI. All 1,749 records matched their declared counts, no duplicate IDs or case-colliding paths, invalid dimensions, paths or pivots. Seven isolated fixtures passed: valid, duplicate ID, case collision, traversal, count mismatch, bad dimensions, bad pivot. Node filesystem wrapper and actual runtime asset files were NOT_RUN in this session. Do not infer artwork completeness or visual quality from these results.

## Coordinator handoff
Cherry-pick the two tool-only commits if useful, or merge the independent lane after review. Use the latest binding manifest, not an old planning copy. Run the filesystem scan on each exported batch and record the resulting report alongside the corresponding art revision. Then apply the independent visual rubric and Godot screen/device acceptance. No asset generation or existing lane files were modified.
