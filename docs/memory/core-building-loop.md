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

## 建筑移动延迟确认、采集标记浮动与存档重新开始闭环（2026-11-08）

1) 移动建筑延迟确认与右键取消（任务 2）：
- 移除 `_begin_selected_building_move` 瞬间提前执行的工位移除、网格拆除与建筑擦除。原建筑在移动选址预览期保持在网格中正常占位与生产运转，仅以透明度 0.5 作为待迁出提示；
- `BuildGrid.can_place` 与 `set_preview` 支持 `ignored_placement_id` 参数，允许玩家向与原占地重叠的相邻网格微移；
- 移动预览期间按下鼠标右键、Q 或 ESC 触发 `_cancel_moving_building()`，仅恢复精灵透明度 1.0 并退出预览，零副作用无损还原，杜绝预览期右键误删其他建筑；
- 在新位置左键确认移动时，采用 `grid.remove_at` 与 `grid.place_with_id` 实现原子网格迁移，保持稳定 `placement_id`，同步调用 `WorkerManager.relocate_worksite` 迁移工位入口并清理目标网格的覆盖道路与装饰。

2) 资源采集标记视觉修正（任务 5）：
- `GatherMarkStatusIcon` 移除旋转逻辑（`_rotation` / `ROTATION_SPEED`），配合正朝下的金边红箭头素材改为正弦上下往复浮动（`BOB_SPEED = 4.2`、`BOB_AMPLITUDE = 4.5`）；
- 双击资源点修正为玩家手动切换采集标记（未标记时标记并提示，已标记时取消标记并提示），杜绝被自动采集协调器在高库存下秒撤。

3) 重新开始清档与在建状态持久化（任务 6）：
- `src/main.gd` 引入 `_is_restarting` 标志并在 `_exit_tree()`、`_save_world_if_dirty()`、`_save_world_async_if_dirty()`、`_flush_pending_resource_stock()` 入口建立守卫，彻底消除调用 `reload_current_scene()` 退出场景树时将旧内存世界写回磁盘导致的旧档复活缺陷；
- 重新开始时排空异步写盘，使用 `ProjectSettings.globalize_path` 彻底删除磁盘存档文件及临时文件；
- 施工在建状态（`is_constructing`、`delivered_materials`、`materials_complete`、`construction_progress`）在建材投递与保存导出时统一同步至注册表建筑元素元数据；
- 工人持久化中补充在途 `cargo` 存储，读档时若包含在途货物安全归还全局经济仓库，并将工人归属 `plaza_cell` 与实时站位 `initial_cell` 分离传递至 `register_worker`，彻底解决读档后工人归宿点漂移。

## 移动建筑延迟确认、红箭头动画与存档重置治理（2026-11-08）

1) 移动建筑延迟确认机制：
   - 点击移动按钮进入移动模式：`_begin_selected_building_move` 绝不提前拆除建筑或工位，原建筑保持在网格与经济系统中正常运作，仅将原建筑精灵置为半透明 `modulate.a = 0.5` 作为待搬迁提示；
   - 预览网格传入 `ignored_placement_id`：`grid.set_preview(_moving_origin, _moving_size, true, _moving_placement_id)`，即使光标微移或移回原位也能正确显示合法绿色预览；
   - 鼠标右键拦截取消：在 `_unhandled_input` 中检测到 `_moving_placement_id > 0` 且按下右键时，立即调用 `_cancel_moving_building` 并消费事件，彻底避免误删鼠标下方其他建筑；
   - 零副作用取消恢复：`_cancel_moving_building` 仅需恢复精灵不透明度 `modulate.a = 1.0` 并重置移动状态，原位占位与工位完好无损；
   - 左键确认原子迁移：`_complete_building_move` 校验目标合法性，若放回原位直接视为取消恢复；放至新位时原子移除旧占位、写入新占位（保持稳定 placement_id）、迁移工位入口、迁移精灵世界坐标、更新静态深度并异步落盘。

2) 资源采集标记红箭头动画：
   - `src/world/gather_mark_status_icon.gd` 彻底取消绕中心旋转（`rotation = 0.0`），保持正朝下金边红箭头形态；
   - 垂直正弦轻盈浮动：`_elapsed` 累加时间，通过 `sin(_elapsed * 4.2) * 4.5` 驱动垂直 Y 轴小幅度平滑上下往复浮动。

3) 重新开始失效修复与存档完整性：
   - 引入 `_is_restarting` 全局守卫：在 `_exit_tree`、`_save_world_if_dirty`、`_save_world_async_if_dirty`、`_flush_pending_resource_stock` 等所有保存入口严密拦截，防止场景销毁时将旧内存世界写回磁盘覆盖新游戏；
   - 重新开始彻底清档：收到 `restart` 动作时先排空异步队列，使用 `ProjectSettings.globalize_path` 彻底删除 `user://main-scenario-world.json` 及其 `.tmp` 临时文件，清空注册表后重新加载场景；
   - 在建建筑进度与建材持久化：`_register_building_element` 与 `_sync_building_element_construction_meta` 将 `delivered_materials` 与 `construction_progress` 写入注册表，读档恢复准确施工进度与动画帧；
   - 工人货物与坐标分离：保存工人实时 `cargo`，读档若处于空闲状态安全将货物折算归还至全局库存；分离工人开局广场锚点 `plaza_cell` 与实时世界格点 `cell`，避免读档后工人坐标漂移；
   - 双击资源点手动标记：双击树木/矿石/草丛改为切换手动采集标记，并提供对应日志提示。

## 建筑详情、施工锚点、拆除确认与缺员徽标（2026-11-12）

- 建筑屋顶的可见像素与占地格共用主动选择入口。再次单击当前建筑会展开详情抽屉。施工、工人和经济状态通过现有信号更新快照，保留手动折叠状态。F10 编辑展开位置，退出编辑与窄屏往返后恢复玩家的展开状态。
- 施工图集为 4 列 × 2 行，每帧 128 × 192。使用 `TextureMetricsCache` 缓存帧的 Alpha 可见边界，底边对齐 `BuildGrid.footprint_anchor`，进度牌按可见顶边定位，悬停描边同步使用当前帧及偏移。括号键的投影微调在该锚点上叠加。读档恢复建材阶段或施工进度及对应帧。
- 地图右键、Delete 和详情拆除按钮共用确认框。对话框打开时锁定 `placement_id`，确认后复用原拆除事务，取消与 Esc 保留建筑、工位、经济和存档。建造及移动预览的右键取消优先，系统广场继续受保护。
- 缺员徽标在生产工位状态牌的既有刷新周期内读取实际到岗数。生产未暂停、存在人员需求且已登记入口通过 `WorkerManager.is_walkable_cell` 时，实际到岗未满显示工人头像和琥珀色加号。已分配且仍在路上的工人仍算缺员，选中建筑时同时保留资源牌。已落成的工位即使入口临时被占也保留登记，入口恢复后可继续自动派工。暂停时同步清除派工及到岗数，恢复和读档按当前状态登记工位。
- Godot 4.7.1 RC1 使用隔离 `APPDATA` 运行 `tools/smoke_building_interaction.gd`，49 项断言通过。详情布局、工人货物详情、存档槽、移动恢复、悬停拾取和放置回滚的目标烟测通过。烟测按 Alpha 边界验证八个施工帧、投影微调、读档帧、进度牌和描边。正式窗口的纸张样式、徽标视觉和音量控件由主会话验收。

## 居民自动化、厨房建议与资源簇（2026-11-12）

- 正式 `Main` 将同一个 `AutoGatherCoordinator` 绑定给 `WorkerManager`，恢复注册表、账本、工人和开关后立即提交首份库存。两个开关存于 `main.system.game_state`，缺字段的旧档和新开局默认开启自动采集、关闭自动建造。关闭自动采集撤销系统标记，保留手动标记，已经取到的货物沿原运输链入库。
- 食物低于 30 时评估唯一厨房建议。现有厨房（包括暂停）阻止重复建造，在建厨房显示「已有工地」。点击建议进入正常放置预览。自动建造启用且缺料时向采集协调器提交目录成本，当前为 140 木材。满足成本后在广场 24 格曼哈顿范围内按固定顺序找工地，检查占地、施工和生产入口，避开道路、已标记资源及正在查看的资源点。自动放置复用玩家的工地登记与存档事务，工人领料时扣库存，交付时将超出剩余用量的货物退回账本。厨房决策在资源与建筑事务结束后合并执行。
- 新地图固定生成 480 个资源点，保留原 25×25 基地清空区。4 个近簇和 84 个远簇各含 3–7 点，单簇落在 7×7 范围内。近区单位面积密度更低，近簇保留木材和果树来源。相同 `generation_seed` 重现分布。已有存档按原坐标、贴图和明确记录的剩余量恢复，旧档只补齐缺失容量。
- HUD 读取 `Main.get_town_automation_state()` 的两项开关和建议行。建议字段为 `id`、`definition_index`、`title`、`reason`、`status`，厨房建议 ID 为 `build_kitchen`。操作为 `toggle_auto_gather`、`toggle_auto_build`（载荷 `enabled`）和 `build_suggestion`（载荷 `definition_index`）。`Main.get_worker_monitor_rows()` 按工人 ID 输出 `id`、`display_name`、`avatar_index`、`task`，角色索引从 0 开始并随名字保存，任务读取实际状态和目标，轮询不复制路线。仓库建筑及单体库存继续由既有服务提供，主场景仓库汇总入口已移除。新 HUD 和头像素材留给后续专题。
- Godot 4.7.1 RC1 在隔离 `APPDATA` 下通过脚本解析和 11 个正式场景及目标烟测。`tools/smoke_town_automation.gd` 的 44 项断言通过。生成、采集、任务优先级、工位、建筑交互、存档和放置回归均通过。旧施工锚点脚本已改用首帧 Alpha 边界，进度条、状态图标和资源牌的底边断言通过。部分无头用例退出时仍报告背景音乐对象清理警告。

## 装饰拾取烟测（2026-11-12）

- 新资源分布下，旧烟测把装饰精灵位于菱形最低顶点的原点换算成登记格，查到了相邻格。烟测改用精灵 `grid_cell` 与注册表 `cell` 核对登记，再验证采样不透明像素所在格直接包含该精灵候选。种子 9173 的登记格为 `(16, -7)`，采样格为 `(11, -11)`，两格检查及实际屏幕拾取均通过。
- Godot 4.7.1 RC1 在隔离 `APPDATA` 下复跑 `smoke_hover_pick`、`smoke_building_interaction`、`smoke_town_automation`，分别通过 12、49、44 项断言。角色、建筑和纹理回读检查继续通过。
