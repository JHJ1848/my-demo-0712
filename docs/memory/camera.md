# Camera

## Owner

`game-视角相机` owns `Camera2D` behavior only: following the active map, zoom limits,
world bounds, and conversion from pointer position to grid cells. It does not own
placement rules or HUD controls.

## Stable Direction

- Use a top-down orthographic 2D world with a `Camera2D` under the active world scene.
- Clamp camera limits to authored map bounds so viewport edges never reveal empty space.
- Use discrete zoom steps with a configured minimum and maximum; zoom anchors around the
  pointer when possible and must preserve a valid camera position.
- Convert pointer coordinates through the active canvas transform, then snap to the
  configured cell size. Placement code receives a cell coordinate, not screen pixels.

## Verified Implementation

- `src/camera/camera_controller.gd` is mounted on the main `Camera2D`. `Main._ready()`
  injects the grid origin, cell size, column count, and row count from `BuildGrid`.
- Middle-button drag pans the camera. Wheel input changes zoom by the configured
  `zoom_step`; `min_zoom`, `max_zoom`, and `drag_speed` are exported on the controller.
- Keyboard panning is WASD-only; screen-edge mouse scrolling and arrow keys were removed.
  Holding a direction ramps speed linearly from 1x to `keyboard_pan_max_multiplier` (1.5)
  over `keyboard_pan_accel_time` (2s), and the hold timer resets when all pan keys release
  or input is blocked. `keyboard_pan_speed` is screen pixels/sec: world velocity divides
  by current zoom, so on-screen pan speed is identical at every zoom level.
- Wheel zoom anchors on the pointer while stationary. While WASD is held, zoom anchors on
  the viewport center instead and never writes `global_position`, so panning and zooming
  run independently; releasing the keys mid-zoom re-anchors to the current pointer without
  a position jump.
- The controller exposes `screen_to_world()`, `world_to_screen()`, `screen_to_cell()`,
  `world_to_cell()`, `cell_to_world_center()`, and `is_cell_in_bounds()` for placement and
  later UI code. Conversion uses the viewport center, camera `global_position`, and zoom
  directly, so it remains stable when a zoom or clamp is applied in the same frame.
- `set_input_blocked()` / `is_input_blocked()` are the explicit handoff for modal GUI
  ownership. Camera gestures are handled in `_unhandled_input`, and consumed events are
  marked handled so GUI input does not leak into camera motion.

## Boundaries And Risks

- The authored grid is `CELL_SIZE=48`, `28 x 18`, origin `(32, 72)`, giving map bounds
  `Rect2(32, 72, 1344, 864)`. Camera limits are derived from this rectangle and the
  current viewport/zoom; if the map is smaller than the visible area, the center is pinned
  to the map midpoint instead of oscillating between invalid limits.
- `src/camera/camera_smoke.gd` verifies initial clamp, coordinate round trips, drag,
  discrete zoom with pointer anchoring, extreme zoom, small-map clamp, and blocked input.
  Godot 4.7 headless startup and the smoke script both exit with code 0; `git diff --check`
  passes and no generated cache is part of the change set.
- Conversion currently assumes an unrotated `Camera2D` with no additional canvas transform.
  If camera rotation or another viewport transform is introduced, replace the direct
  formula with the corresponding inverse transform and extend the smoke coverage.

## Handoff

- Placement systems should consume `screen_to_cell()` and keep camera-specific math out of
  build rules. HUD/modal code should call `set_input_blocked(true)` while it owns pointer
  gestures, then release it when the modal interaction ends.

## Acceptance

At each supported resolution, pan and zoom at all map edges, then verify that the same
world cell is selected before and after camera motion. Add a headless coordinate test
when the conversion helper is introduced.
