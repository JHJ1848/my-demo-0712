# Topbar UI Audit — 2026-07-19

Scope: `src/main.tscn` and `src/ui/hud_controller.gd` only. This audit covers the title plaque; resource values and gameplay are out of scope.

## Iteration 1 — plaque and content safe area

- Replaced the full-width wood texture with a neutral top-level carrier and an independent `TitlePlaque`.
- `panel_status.png` is used at its measured native `326 x 65` size (aspect `5.015`), so the wood art is not non-uniformly scaled.
- The `MarginContainer` has `18/8/18/8` padding; the title's nominal horizontal content width is `290px` before the StyleBox inset, which is ample for `开拓者小镇` at 21px.
- Removed the `Subtitle` scene node and its previous `主场景 · 300 × 300 等距菱形网格` runtime assignment.

## Iteration 2 — 1280 x 720 geometry

- The left plaque occupies `(24, 3)..(350, 68)`.
- The three 98px cards plus two 5px gaps form a 304px centered strip, `(488, 10)..(792, 52)` at 1280px wide.
- Their horizontal gap is 138px and their vertical ranges overlap only within the transparent top carrier; no HUD control or title text intersects.
- `godotMCP validate_script src/ui/hud_controller.gd` reported `valid: true`, `errorCount: 0`.

## Iteration 3 — narrow boundary

- At widths `<= 900px`, the resource strip stays centered at `(width / 2 - 152, 10)..(width / 2 + 152, 52)` and the fixed-size plaque is stacked at `(width / 2 - 163, 69)..(width / 2 + 163, 134)`.
- At the boundary width of 900px these rectangles are `(298, 10)..(602, 52)` and `(287, 69)..(613, 134)`: they are vertically separated by 17px. The threshold was deliberately made inclusive after detecting the exact-900 overlap risk.
- Godot 4.7 stable headless startup completed with exit code 0. It retains unrelated existing diagnostics: the occupied port 9090 and missing `town-square.png` loader record.

## Screenshot status and residual risk

No screenshot is accepted for this audit. Port 9090 is held by an already-running `Godot_v4.7.1-rc1_mono_win64` process (PID 34908, not this task); it was left untouched as required. A later MCP session that owns 9090 should capture 1280x720 and 900px-wide images to visually confirm texture slicing and font rasterization. The static scene/script boundary audit above confirms the intended control rectangles but cannot substitute for that visual capture.
