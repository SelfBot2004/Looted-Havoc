# Interrupted reset can start at Welcome with an intact backup

Confirmed on checkpoint 04 using new, isolated fixture data only. The same reset path is unchanged in the next gameplay fixes. No personal save was inspected.

1. The existing separate-process recovery fixture creates a valid save group at revision 2.
2. The normal loader reads that group as `READY`. Rename only that disposable group to a nonce-named sibling to model the disk state after the first directory rename and before the fresh-save write. This is a precise interruption-point simulation, not a hardware power-loss test.
3. Restart the loader in a new Godot process. It sees the expected live path as `NEW`; the sibling backup independently still reads as `READY` at revision 2. The game doesn't offer the backup at this point.

The gap applies to a confirmed reset during the two-step replacement, not to ordinary spin/build save writes. The similar branch for importing over a corrupt save deserves separate verification. No files were lost in this fixture.

## Follow-up, not implemented here

Stage and verify the replacement data first. Record a narrow transaction marker before moving the live save, and reconcile only the marker's exact validated paths at startup. Keep any already committed valid live save authoritative. An interruption that leaves only the marker's previous save should recover that save or offer explicit recovery, not create a new profile. Do not scan arbitrary historical backups or silently undo a completed reset. Verify before/after each rename, failed write/restore, repeated restart and settings retention in separate process tests. Android process kill and power-loss durability are separate gates.
