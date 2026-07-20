# UI layout editor — R1

- Added `src/ui/ui_layout_editor.gd`, a standalone runtime HUD arranger with root registration, authored-default snapshots, and `user://ui_layout.json` v1 persistence.
- F10 opens named transformed bounds, a full persistence path, and visible Save/Reset controls; it intercepts input before gameplay `_unhandled_input`, supports drag, centered uniform scaling, Ctrl+S save, and `R` reset through the public API.
- Read-only registration and layout snapshots support deterministic smoke checks without injected physical input.
- Root positions are clamped to retain a 24 px visible grab area after drag, scaling, load, or viewport resize.
