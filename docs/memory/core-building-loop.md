# Core Building Loop

## Owner

`game-核心流程` owns the player-facing build loop and its state transitions. It coordinates
with `game-游戏数值机制` for rules and `game-界面交互` for requests, but does not own either
implementation.

## Stable Direction

1. Select a building type from an available catalog.
2. Preview a snapped footprint with valid or invalid feedback.
3. Confirm placement; state service validates and applies the cost atomically.
4. The placed object contributes capacity, production, or connectivity during simulation.
5. Player observes the result, adjusts or removes the object, and continues planning.

The first vertical slice contains one map, one resource, one placeable building, one
production effect, and one removal path. Save/load, pathfinding, workers, and complex
construction queues are later milestones.

## Verified Visual Slice (LOOP-002-C, 2026-07-12)

- `src/main.tscn` now mounts a 1280 x 720 scene with a 48px, 28 x 18 planning map.
  `Camera2D` remains the existing controller and receives its bounds from `BuildGrid`
  in `Main._ready()`.
- `TerrainBackdrop` owns the opaque grass/dirt tile pass, service lanes, a small
  reclaimed-water patch, and the cliff/rim boundary. `BuildGrid` owns only the readable
  grid lines, major lines, corner marks, and construction-zone outline.
- `BuildObjects` owns the visual projection only: the three visible building classes are
  `building_command_hub`, `building_extractor_production`, and
  `building_blueprint_generic`; the scene also shows a construction-frame placeholder,
  a waypoint flag, a worker, a crate, and water ripple decor. Shared ellipse pads and
  shadows provide one grounding treatment across object sizes.
- `BuildSelection` owns the small display catalog and snapped hover preview. It consumes
  `Camera2D.screen_to_cell()` and switches between valid/invalid placement overlays; it
  does not charge resources, mutate world occupancy, or own economy rules. HUD controls
  select the three display entries and keys `1`-`3` mirror that selection.
- The replacement art contract is `assets/processed/manifest.json`. Runtime scenes use
  its scenario/category `item-*.png` outputs and background records; the deleted
  placeholder animation library is no longer part of the active scene contract.

## Evidence And Handoff

- Godot 4.7 headless startup passed with exit code 0:
  `Godot_v4.7-stable_win64_console.exe --headless --path <project> --quit`.
  Runtime output included `building_extractor_production loop verified=true`.
- The earlier dark `artifacts/screenshots/core-scene-1280x720.png` capture is superseded
  by the final convergence revalidation below and must not be treated as evidence.
- Referenced runtime asset paths were checked against the workspace and `git diff --check`
  passed. Generated `.godot` and temporary capture files were removed after verification.

## Repair Revalidation (LOOP-002-C-R1, 2026-07-12)

- A clean copy outside the workspace was imported first with Godot 4.7 editor headless,
  then run headless. Both stages exited `0`; Texture, AtlasTexture, SpriteFrames,
  parse-error, and missing-resource counts were all `0` in both stages.
- The isolated copy and its generated cache were removed. The workspace remains free of
  `.import`, `.godot`, `__pycache__`, and `*.pyc` files (`0` each); no business files
  changed during revalidation.
- Windowed capture remains blocked on this Windows GL environment: `PrintWindow` returned
  a uniform dark 1280 x 720 client image with zero frame difference, while the direct
  `CopyFromScreen` path timed out. The target PNG is therefore still the prior 5356-byte
  dark placeholder, not proof of terrain, buildings, shadows, or animation.
- The two-stage editor-import/runtime pass is now a required prerequisite before any
  future visual capture attempt. Camera2D compatibility and the minimal selection-preview
  contract were read-only verified; no UI or economy logic was added.

## Final Convergence Revalidation (LOOP-002-C-R2, 2026-07-12)

- `tools/validate-core-scene.ps1` completed the Godot 4.7 editor-import, headless-runtime,
  and windowed `--write-movie` stages with exit code `0` and three rendered frames.
- `artifacts/screenshots/core-scene-1280x720.png` is now a real runtime capture at
  1280 x 720, 67801 bytes, `unique=2327`, brightness range `19-255`, and
  non-background ratio `0.820615` (SHA-256
  `3EF649CF5E3D1A06B43AF5D9CE284647C59C132101D6345FA82E3B58CCE8D02E`). Independent
  visual review confirmed the grass terrain, grid/road boundary, three building classes,
  flag/crate decor, grounding shadows, and the stable 3/4 composition.
- `assets/processed/manifest.json` is now the read-only asset contract. It records every
  source sheet, deterministic crop, output hash, anchor recommendation, and scenario
  background. Camera2D compatibility, minimal selection preview, and absence of
  UI/economy logic in world nodes remain the scene-level contract.
- The editor-owned workspace retains `.godot` and 115 `.import` files. This is an expected
  cache ownership state for the active editor, not a validation failure; PID 29448 was not
  terminated because ownership could not be established, and PID 23040 belongs to another
  project's MCP process and was left untouched.

## Economic Closure (LOOP-008, 2026-07-18)

- `src/economy/economy.gd` is now the mutable economic source of truth for building level,
  upgrade cost, scaled production, move registration, and deletion refund. Its
  `place_building`, `upgrade_building`, `move_building`, `remove_building`, and
  `get_building_snapshot` APIs keep resource and building-state mutations atomic; level
  production is `base * 2^(level - 1)`, and deletion refunds floor(50%) of base cost per
  resource.
- `src/main.gd` keeps grid, sprite, and selection projection only. Failed economy removal
  leaves world state untouched; successful removal clears grid, producer state, sprite,
  selection, and inspection. Move/restore failure rolls back the new placement, while a
  successful move preserves the economy level and production multiplier.
- `src/ui/hud_controller.gd` renders only the real wood/coal resource subscription, the
  read-only building detail snapshot, and operation log. The interrupted demo experience,
  task, chat, and fake resource-node construction paths were removed; HUD does not own
  economy state.
- `tools/smoke_economy.gd` and `tools/smoke_placement.gd` now use the economy snapshot
  contract. The deterministic checks covered upgrade success/refusal, multiplier ticks,
  move level preservation, 50% refund, post-delete stop-production, and grid/selection/
  inspection cleanup; both exited `0`. Godot 4.7 headless parse/run also exited `0` with no
  SCRIPT ERROR. No screenshot or import pass was repeated because the prior visual evidence
  is unchanged.

## Persistence Contract (LOOP-011, 2026-07-18)

- `src/world/world_element_registry.gd` adds the shared, scene-agnostic
  `WorldElementRegistry` contract. The versioned document is
  `{ "version": 1, "elements": [...] }`; each element has a stable non-empty `id`,
  `scenario`, and `kind`, with optional `cell`, `world_position`, `footprint`, `asset_id`,
  and JSON-safe `metadata`. No Node, Sprite, or scene reference is serialized.
- The service exposes `register`, `update`, `remove`, `snapshot`, `clear`, `save`,
  `load`, `is_dirty`, and `save_if_dirty`. It normalizes Vector2/Vector2i to arrays,
  returns deep-copy snapshots, rejects duplicate/unknown/invalid fields, and does not
  write per frame. Saves go through a temporary `user://` file and replacement; a failed
  write leaves the previous target intact. Missing files load as an explicit empty success;
  malformed JSON, unsupported versions, and invalid elements fail without replacing the
  in-memory snapshot.
- `tools/smoke_world_state.gd` passed with exit `0`, covering CRUD, deep-copy snapshots,
  save/clear/load, version field, atomic overwrite, corrupted JSON, and unknown-version
  retention. Project Godot 4.7 headless startup passed with exit `0` and no SCRIPT ERROR;
  an existing MCP 9090 port warning was observed but no process was changed.
- This iteration intentionally does not modify `main`, `mine`, or `port` scene behavior.
  Future integration order is: load records, rebuild `BuildGrid`, restore Economy
  placement/level state, restore RoadNetwork records, then create visual nodes. Existing
  scene services currently lack complete enumeration/restore APIs, so no unstable IDs are
  invented here for mine or port elements.

## Map Item Click Feedback (2026-07-18)

- `src/world/map_item_click_feedback.gd` provides `prepare(sprite)`, `play(sprite)`, and
  `pick_sprite(layers, screen_position)`. Each `Sprite2D` keeps its immutable display
  baseline in `map_item_click_base_scale` metadata and its active Tween in
  `map_item_click_tween`; a new click kills the prior Tween, restores the baseline, then
  runs 94% for 0.04s (quad out), 113% for 0.08s (back out), and baseline for 0.25s
  (elastic out). Only the Sprite2D changes scale.
- The feedback covers map buildings, roles, decorations, resource/prop items, and roads
  in `src/main.gd`, `src/scenarios/main/main_scenario.gd`,
  `src/scenarios/mine/mine_scenario.gd`, and `src/scenarios/port/port_scene.gd`.
  Backgrounds, grids, placement previews, and HUD are deliberately excluded. Road
  refreshes call `prepare` after their dynamic scale is resolved.
- Mine and port first test visible map sprites on left click: a hit plays feedback and
  prevents placement; an empty buildable cell still follows the prior placement path.
  Overlap picking uses the effective CanvasItem Z (including relative ancestors), then
  screen Y within the same final Z, rather than layer argument order.
- `tools/smoke_map_item_click.gd` passed once for item/empty hit tests, non-unit baseline
  recovery after repeated clicks, and parent-layer Z overlap. One default-scene Godot
  headless startup also exited `0`. The existing `McpInteractionServer` port `9090`
  `error:22` warning remains an environment risk and was not changed.

## HUD Resource Contract (2026-07-18)

- `src/economy/economy.gd` exposes `gold`, `wood`, and `coal` from the same read-only
  resource snapshot. Gold starts at `0`: the current building catalog defines no gold
  cost or production, so this adds no invented economy value or gameplay rule.
- `src/ui/hud_controller.gd` creates resource cards in the stable `gold`, `wood`, `coal`
  order and maps keys directly to `icon_resource.png`, `icon_resource_02.png`, and
  `icon_resource_03.png`. It no longer derives asset selection from Dictionary iteration.
- `tools/smoke_hud_resources.gd` validates the gold snapshot entry, stable order, each
  key-to-icon mapping, and resource paths. Visual screenshot confirmation remains a
  separate acceptance step because this focused fix does not alter scene behavior.

## Active Risks

- Autonomous worker/character behavior and pathfinding remain future work; production is
  currently fixed-tick and player actions remain placement, upgrade, move, and removal.
- ~~The shared registry contract exists, but scene integration still needs a single restore
  boundary across BuildGrid, Economy, RoadNetwork, and visual projection~~ **已解决
  （2026-07-27，见下节）**；mine/port stable instance IDs are not yet defined.
- Current sprites are deterministic outputs of the image-library splitter. Future art
  replacement must preserve the IDs, output paths, anchors, and hashes documented in
  `assets/processed/manifest.json`.
- Headless parsing, three-frame rendering, and visual checks now pass through the official
  `--write-movie` path. Future work should preserve the logical asset contracts and avoid
  treating editor-owned `.godot`/`.import` cache residue as a scene failure.

## Acceptance

A new session can complete the five steps without editing data files or restarting the
scene. Failed placement must leave the world and resources unchanged.

## Decoration Clear Transaction (2026-07-19)

- A new building clears registered decorations only within its half-open footprint after
  grid placement and the economy placement transaction succeed. Preview-mode clicks on a
  decoration still reach this placement path; rejected placement and building movement do
  not clear or harvest decorations.
- Registry removal must save before commit: on save failure, registry entries and sprites
  remain, and the just-placed grid entry, building sprite, economy registration, and full
  placement cost are rolled back. Successful clears persist and therefore remain absent
  after restart.
- Evidence: `tools/smoke_placement.gd` covers inside/outside cells, exact-once yield,
  rejected/move behavior, forced save failure rollback, and restart; windowed capture
  `artifacts/screenshots/building-decoration-clear-1280x720.png` shows the placed building
  and harvest feedback.

## 存档机制与游戏初始化（2026-07-27）

- `WorldElementRegistry` 升级为唯一持久化权威（文档仍为 version 1，`{version, elements}`）：世界元素（建筑/道路/装饰）以稳定 save_id（`main.building.town_square`、`main.building.b%03d`、`main.road.%d_%d`）登记为持久元素；游戏状态（经济账本/建筑等级库存/工位/交通/工人）统一写入 `main.system.game_state` 元数据槽，与元素记录同事务落盘。运行时 placement id 经 `metadata.placement_id` 回填，`_building_save_id` 从注册表反查，不维护第二份映射表。
- 统一恢复边界落在 `main._restore_from_registry()`：装饰 → 建筑按 save_id 排序 `place_with_id`（BuildGrid 新增，推进 `_next_id`）+ 建精灵 → `Economy.import_state`（整表替换，发 resources/housing 信号）→ 道路逐格 `place_road` 自动 autotile → 工位/交通 import + 缺失工位按目录几何兜底 `add_worksite` → 状态牌 → 工人按 meta `workers` 表重建（任务状态归为空闲，落点取 `cell` 实时位置、旧档回退 `plaza_cell`）。
- 落盘时机两级：关键事务（放置/移动/删除/升级/配方切换/修路）即时 `_mark_game_meta_dirty(); _save_world_if_dirty()`；高频数据（工人实时位置、经济 tick）只标脏，由 5 分钟 Timer 全量落盘。新开局在广场登记完成后立即落盘，杜绝"半份世界"。
- 服务层新增：`BuildGrid.place_with_id/get_placement_snapshot`、`Economy.export_state/import_state`、`WorkerManager.export_state/import_state/remove_all_workers/get_worker_ids`、`RoadTrafficTracker.export_state/import_state`。
- 规范文档：`docs/rule/save-persistence.md`（任一功能开发必须接入统一存档）；方案与实施差异：`history/save-system-plan.md`；验收：`tools/smoke_game_save.gd` 16/16 PASS。

## 开局广场与工人（2026-07-19）

- 正式 `main` 在中心初始化一个不可移动、不可升级、不可删除的系统广场，并注册五名工人；广场和工人均是网格/经济状态的投影，不是预置场景节点。
- 新建筑落成时以占地相邻空格登记工作入口；移动、删除和升级后刷新工位分配。工人优先填充有 `required_workers` 的工位，未分配时回到广场；只有满足工位人数的建筑才可进入生产结算。
- 工人按四邻格逐格平滑移动，寻路优先已有道路、其次空闲可走格。长按角色可拖至道路或空闲格；这只是重定位，不计入道路流量。

## 工人视觉与空闲行为（2026-08-01）

- **已完成/已验证：行走与待机切换。** 工人沿用既有 front/back 行走序列；路由完成后才进入 8 帧、4 FPS 的 idle loop。行走方向使用既有水平翻转约定，单向待机素材在相反朝向复用水平翻转；行走贴图本身未重新做统一高度缩放。
- **已完成/已验证：脚点与检视格位修复。** 每次切换 walk/idle 帧按当前帧的 alpha `used_rect` 重算透明底边 `offset`，不修改 `Sprite2D.scale`、`position` 或逻辑 `cell`。角色高亮/悬停读取 `WorkerManager` 保存的逻辑格位，移动中不会因边界脚点逆投影而跳到相邻格。
- **已完成/已验证：空闲游走范围。** 每 5 秒选取一名无工位、无货物、非拖拽的空闲工人；在主广场中心的曼哈顿距离 `<= 10` 格内用受限 BFS 选取 1–3 格路径，避开不可走格。已在半径外的工人不获得额外游走路径，工作/采集路径不受该 idle 限制。
- **主动诊断/未解决：资源标记后的每秒卡顿。** 标记资源点后仍观察到约每秒一次的卡顿；事件派发、定时器、路径计算和 UI 刷新链路正在排查，根因和修复尚未确认，不得将当前状态记为已解决。

## 生产工位自动派工与世界状态牌（2026-07-19）

- 只有经济目录 `category == "生产"` 的建筑会注册工位；基础、存储、贸易和系统建筑不占用角色，也不生成状态牌。工位入口固定为半开占地外的 `origin + footprint`，即建筑右下角之外的第一个网格；没有替代侧入口。
- `WorkerManager` 在派工、道路任务变更和拖放结束时一次性计算并公开完整有序的四邻格路径（含当前位置与终点），而非每帧寻路。路径先扩展现有道路，再扩展空闲可走格；Sprite2D 以每帧 `move_toward` 平滑到下一格中心，抵达后才推进路径游标。
- 每座生产建筑在世界空间显示紧凑状态牌：耗用、产出使用与 HUD 相同的金币/木材/煤炭图标及数量，右侧显示 `工 已分配/需求`。派工、升级、移动与删除会刷新或移除状态牌。
- Evidence: `tools/smoke_worker_worksites.gd` verifies production filtering, exact target, ordered adjacent route, road preference, continuous motion, icon/worker status, economy production tick, plus status updates through upgrade, move, and removal. Windowed `tools/capture_worker_worksites.gd` produced `artifacts/screenshots/worker-production-worksite-1280x720.png` with the worker at `(11,4)`, two resource icons, and `工 1/1`.
- The fixed `origin + footprint` entry must itself be an existing road or an empty grid cell before a worksite can receive staff. If a later placement occupies that exact cell, reassignment gives the worksite zero workers and no route; it never substitutes another side entrance or walks through the occupied construction.

## 厨房果树补给闭环（2026-07-19）

- `Economy` keeps every kitchen's `input_inventory` with the building state. A staffed kitchen with insufficient local crop emits one discrete supply request; a delivered crop never enters the global resource ledger. At level N it consumes the same scaled crop count as its real `food` output, preserving a 1 crop : 1 food conversion.
- Main-world tree decorations persist `metadata.crop_remaining` (20 for a fresh tree). `find_nearest_fruit_tree`, `harvest_fruit_crop`, and `return_fruit_crop` are the only bridge between `WorkerManager` and this registry state; harvesting decrements and saves the source before cargo changes.
- `WorkerManager` reserves one kitchen, worker, and fruit tree per task. Its observable states are `to_resource`, `gathering`, `returning`, and `unloading`; cargo is `{crop: <=20}`. Cargo moves to kitchen input only when the worker reaches the fixed kitchen entry. Removing or moving a kitchen cancels its in-flight task and returns carried crop to the source tree.
- Source selection excludes already claimed or depleted trees before distance ordering, so a second task selects the next nearest available tree rather than failing behind a claimed nearest source. If cancellation finds that its original source was removed after harvest, the carried crop is explicitly recovered to the global `Economy` crop balance; this exceptional recovery is not part of normal transport.
- Kitchen demolition returns its remaining unprocessed `input_inventory.crop` to the global crop balance in the same economy mutation that unregisters the building. Normal gathering still follows tree decrement -> worker cargo -> kitchen delivery -> local processing only.
- `tools/smoke_kitchen_fruit_flow.gd` passed: nearest-tree selection, capacity bound, in-transit conservation, unloading, 1:1 processing, no-tree shortage, and duplicate-tick suppression. The default Godot 4.7.1 RC1 headless entry also exited 0.
- The focused smoke now also covers a claimed-nearest fallback, cargo recovery after source deletion, and kitchen input recovery on demolition.
- Risk: current worksite status art still renders the recipe and worker count but not tree remaining, cargo, or the logistics state labels. Those are exposed in real snapshots and should be added only in a focused UI task.
