# Illustrated UI details pass

Starts from the verified illustrated UI kit `1a0d098b16891e064cd03c903d47fea812ed9731`. 28 new original text-free SVGs, with the previous 102 left byte-identical: six Settings selections, five Map details, four mission cues, five stat cues, five help details and three save-recovery graphics. Artwork remains independent of game logic. The device owns the accessible labels and state text; avoid using decoration as the only signal.

## Wired and checked

- Map uses existing status pins for current, completed, unlocked or locked destinations with live labels. Boot Map still offers the same Inspect behavior and artwork, plus the new status cues.
- Settings has artwork and live On/Off text; reduced-motion uses the same saved command. The recovery screen is illustrated, and the native confirmation has readable buttons, Cancel focus for safety and the same single-use callback. No charge, reward, RNG, game state or save schema was changed.
- SVG XML/decoded dimensions/hashes checked for all 130 originals; exported Godot resource pack loaded all 130 from a fresh project. No phone performance inference.
- Headless Godot: 14/14 scene checks at each of 320×568, 360×780 and 412×915; existing art smoke 27/27. Final graphical 360×780: 17/17 checks with viewport captures. The earlier preview surfaced tiny confirmation labels; the final version explicitly sizes accessible actions and restores clear text. Known shutdown leak warning remains. Android package/physical device testing remains open.
- Mission, stats and help art is packaged library material, not a claim that every marker is now wired. Aztec art and compression are separate and were not changed.

Inventory: UI_KIT_INVENTORY.json.
