# Camera

## 功能与场景索引

<!-- project-memory:features:start -->
- [实机验收](../rule/runtime-acceptance.md) - 前台窗口、正式入口、截图与错误日志
- [场景边界](../rule/scenario-boundaries.md) - 主镇、矿区、港口、输入归属
<!-- project-memory:features:end -->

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
- `set_input_blocked(true)` stops drag, zoom, WASD and residual motion. Middle drag,
  wheel and Home start in `_unhandled_input`. Only an authorized left drag tracks
  motion and release through `_input` so releasing over the HUD ends the gesture.

## CAM-1212 · 空地拖图与相机选项（2026-12-12）

- Main 在左键按下、清空选择前判定空地。排除已有选择、HUD、工人、建筑、装饰、道路、
  铺路和放置后，才调用 `begin_empty_pan(event.position)`。空格加左键也走同一判定。
  切换工具可调用 `cancel_empty_pan()`。累计位移达到 6 个物理像素才抓图，轻点保留原有处理。
  平滑拖动只补齐指针位移，目标先限制到地图边界，反向拖动无需抵消越界距离。
- 游戏选项中的相机组复用 `town-game-options.cfg`。平滑移动默认开启。平滑速度、鼠标移屏
  和 WASD 灵敏度各为 25%–200%，步长 5%，默认 100%。关闭平滑时保留速度值并禁用该滑块。
  `camera_revision` 独立刷新相机，调整这些值不会触发网格重绘或工人重新派工。
- 小镇模拟暂停和 1、2、3 倍共用相机原始帧时间。设置菜单暂停场景树、失去窗口焦点、
  F10 编辑、独占窗口及文本输入会中止相机移动。Home 保留地图中心定位。
- Godot 4.7.1 RC1 隔离工程与独立用户目录下，`tools/smoke_camera_pan.gd` 通过 20 项，
  `tools/smoke_game_options.gd` 通过 256 项。前者直接模拟 Main 授权，正式入口拾取和前台画面
  另由主场景及主会话验收。引擎依据见本机 Godot_Docs 的 `classes/class_node.rst`、
  `classes/class_viewport.rst`、`classes/class_transform2d.rst` 和 `classes/class_basebutton.rst`。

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
