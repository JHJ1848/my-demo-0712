# Core Building Loop

## 功能与场景索引

<!-- project-memory:features:start -->
- [存档持久化](../rule/save-persistence.md) - 注册表、稳定 ID、读档、恢复与原子写入
- [居民自主行为](../rule/emergent-town-simulation.md) - 放置、采集、调度与生产
<!-- project-memory:features:end -->

## 专题变更索引

<!-- project-memory:changes:start -->
- [收支、物流与派工](../change/core-building-loop/2026-12-02_资源物流与调度约定.md)
- [小镇自动化与 HUD 验收](../change/town-automation-hud-acceptance-2026-11-12.md)
<!-- project-memory:changes:end -->

## 主责

03 负责建造与生产的状态流转。[05 数值](game-numbers.md)裁定费用、产出与解锁，[07 交互](ui-interaction.md)提交玩家意图。水利设施的自动选址、引渠和过桥见[23 水网](water-network.md#水车引渠与过桥)。

## 当前正式开局 · 木材与石材（2026-11-29）

- 新城使用独立活动档 `user://foundation-town.json`。开局有任务广场和 10 名工人。玩家可双击树木或石堆标记采集，也可在资源点详情点击「采集」。工人自动往返，实际到达广场入口的货物才进入可用库存。保存时已经背在身上的木石，读档后继续运输。
- 放置居民房、木材加工厂或矿井会登记工地。工人从广场领取和交付建材，收齐后施工。首次完工开放下一类建筑，拆除前置建筑后保留已获得的建造资格。加工厂用原木生产木板，矿井的矿种由玩家在建筑详情选择。阶段价格和资源点容量见[开发计划](development-plan.md)。
- 经济规则、工人行为和主场景存档的专门验证分别见[游戏数值](game-numbers.md)、[派工调度](task-scheduler.md)和[主场景](main-scenario.md)。
- 正式入口 `src/main.tscn` 已用隔离存档走通从零库存到三种矿井配方的全过程。1980 × 1080 窗口核对了[树木标记与剩余木材](../../artifacts/screenshots/foundation-gathering.png)、[矿井的石材与木板成本](../../artifacts/screenshots/foundation-plank-cost.png)和[三种矿石的选择菜单](../../artifacts/screenshots/foundation-mine-recipes.png)。在 [1000 × 720 窗口](../../artifacts/screenshots/foundation-mine-narrow.png)用鼠标切换矿种，铁矿库存随生产时钟从 2 增至 4。广场库存与加工厂配方均已核对木板图标。

## 生产岗位与开工条件（2026-12-13 · ROSTER-1213-3）

- [头顶状态牌](../../src/world/worksite_status_plate.gd)的人数与刷新缓存使用 `assigned_workers / worker_capacity`。升级增岗时即使分配人数未变，分母也会刷新。招工仍比较 `present_workers` 和 `required_workers`。
- [经济模块](../../src/economy/economy.gd)的静态方法 `worker_capacity(definition_index, level)` 返回完工岗位上限。生产建筑 1～4 级各开放 1～4 岗，含厨房、市场和旧档生产建筑。住宅、仓库、水塔、任务广场无岗位。建筑快照 `worker_capacity` 在施工中为 0，升级交齐材料、等级改变后才增岗。该值按需推导，不写入存档。
- `required_workers` 仍是最低到岗人数，现有生产建筑均为 1。派工用 `set_assigned_workers` 分开上报已分配和实际在岗人数。留岗取料期间保留分配，返回工位才计到岗。暂停、原料不足、独立货仓无空间时停产，岗位上限不变。产量按原等级和配方结算。
- RC1 独立经济检查通过。覆盖 18 个目录项各 4 级、工地、旧档、提货交付、暂停与满仓。四级木材加工厂分配 4 人，无人到岗不扣木，1 人或 4 人在岗每周期均消耗 8 木产 4 板。工人往返、列表拖拽与画面待集成后由用户确认。

## 市场升级建材的调度权重（2026-12-13 · LEVEL-1213-3）

- 小镇 4 级才能申请市场 3→4。申请后保留 3 级，材料送齐才一次结算。此前生产建筑的升级运单沿用成品作为调度目标，导致市场的建材按金币偏好和紧缺度派送。现在 `get_logistics_jobs()` 在合入配方和存仓需求前记录未齐的升级材料。广场和分仓的升级运单按对应建材计权，市场待售运单仍按金币计权。
- RC1 独立逻辑复现中，铁锭压力为 1、金币为 0，其他权重条件相同。两处来源的铁锭运单权重均从 2.5 恢复到 10，售货仍为 2.5。此偏差会降低紧缺材料的派送机会，未复现材料齐备仍不升级。按运单分五趟送达 25 木板、30 石材、10 铁锭，途中导出再恢复，末趟升至 4 级、开放 4 岗、发一次完成信号并增加 40 经验。

## 建筑产出通知（2026-12-13 · YIELD-1213-3）

- `run_production_tick()` 将本轮产物写入建筑库存和收支账本后，每栋成功生产的建筑发一次 `production_output(placement_id, output)`。传递该建筑本次全部产物及实际数量。全镇汇总仍用 `production_ticked`。水渠直接送到广场的水不属于单栋建筑产出。
- RC1 独立检查中，二级牧场一次通知含肉类、羊毛、皮革各 2 件，市场成交和加工厂各通知一次。缺料、暂停、满仓、施工、无人到岗均无通知。回调清空产出字典不改变库存与收支。引擎参考见 `classes/class_signal.rst`。

## 分阶段施工工时与收料帧（2026-12-12 · BUILD-IMPL-1212-03）

- [工期和帧表](../../src/world/construction_stages.gd)按建筑目录编号定义工秒。居民房 0 需要 24 工秒，木材加工厂 13 需要 36 工秒，连续两人到岗分别需 12、18 个模拟秒。其他普通工地仍为 4 工秒。水利和升级各走原流程。
- [施工精灵](../../src/world/animated_building_sprite.gd)在 `setup_alignment()` 前调用 `setup_construction(index)`。试点使用对应朝向的 5×5 图集，行优先。住宅签收 0、1～4、5～9、10～14、15～19、20 木分别显示帧 0～5。加工厂依次区分空场、少木、齐木、仅石、两料未齐、两料齐备，允许先到石。以实际交付数量调用 `set_material_status()`，重复查询保留累计工时。
- 材料齐备后，工人每次到岗贡献模拟时间增量。装配从第 5 帧起按 `5 + floor(19 × progress)` 选帧，未完工上限 23，完工 24。进度条按整数百分比刷新，帧切换与工时保留完整精度。换向复用同布局图集与帧边界缓存，固定基点和缩放由主场景提供。引擎参考见本机 Godot_Docs 的 `classes/class_sprite2d.rst` 和 `classes/class_float.rst`。
- 存档沿用 `construction_progress`。恢复只设置进度和画面。已齐料、进度 100% 但仍在建的记录，首次正工时才返回完成并发出一次信号。第二名工人重复推进不会再次结算。
- 悬浮进度条用固定尺寸 `Panel`，所有控件忽略鼠标输入。`PanelContainer` 会在排版时把填充拉满，同百分比缓存会保留错误宽度。隔离测试中收料和搭建各测 0%、50%、99%，排版三帧后重复查询，再过三帧仍分别为 0、63、124.74 像素，文字中心和建筑锚点保持不变。
- 施工条与详情共用 `ConstructionStages.display_percent(ratio)`。住宅先后推进 50% 和 49% 时，累计工时除以 24 得到略低于 0.99 的值。仅显示时在百分数上补偿 1e-12 再向下取整，未达到 1.0 最多显示 99%。工时、帧号、填充宽度和完工逻辑仍使用原始进度。
- Godot 4.7.1 RC1 独立工程运行 [施工时钟烟测](../../tools/smoke_construction_clock.gd)，145 项通过，退出码 0。使用内存测试图集，覆盖收料、装配边界、工时、百分比尾差、恢复、换向、描边和旧工地。正式图集、主场景接线和前台效果由集成验收核对。

## Historical first slice (2026-07)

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

> 2026-12-12 复测时，自动采集常开，自动建造开关和缺粮建议未生效。以下开关、阈值与厨房造价仅留作旧版记录。恢复自动建造须核对[当前前置和实测缺口](development-plan/visual-review.md#已复现的缺口)。

- 正式 `Main` 将同一个 `AutoGatherCoordinator` 绑定给 `WorkerManager`，恢复注册表、账本、工人和开关后立即提交首份库存。两个开关存于 `main.system.game_state`，缺字段的旧档和新开局默认开启自动采集、关闭自动建造。关闭自动采集撤销系统标记，保留手动标记，已经取到的货物沿原运输链入库。
- 食物低于 30 时评估唯一厨房建议。现有厨房（包括暂停）阻止重复建造，在建厨房显示「已有工地」。点击建议进入正常放置预览。自动建造启用且缺料时向采集协调器提交目录成本，当前为 140 木材。满足成本后在广场 24 格曼哈顿范围内按固定顺序找工地，检查占地、施工和生产入口，避开道路、已标记资源及正在查看的资源点。自动放置复用玩家的工地登记与存档事务，工人领料时扣库存，交付时将超出剩余用量的货物退回账本。厨房决策在资源与建筑事务结束后合并执行。
- 新地图固定生成 480 个资源点，保留原 25×25 基地清空区。4 个近簇和 84 个远簇各含 3–7 点，单簇落在 7×7 范围内。近区单位面积密度更低，近簇保留木材和果树来源。相同 `generation_seed` 重现分布。已有存档按原坐标、贴图和明确记录的剩余量恢复，旧档只补齐缺失容量。
- HUD 读取 `Main.get_town_automation_state()` 的两项开关和建议行。建议字段为 `id`、`definition_index`、`title`、`reason`、`status`，厨房建议 ID 为 `build_kitchen`。操作为 `toggle_auto_gather`、`toggle_auto_build`（载荷 `enabled`）和 `build_suggestion`（载荷 `definition_index`）。`Main.get_worker_monitor_rows()` 按工人 ID 输出 `id`、`display_name`、`avatar_index`、`task`，角色索引从 0 开始并随名字保存，任务读取实际状态和目标，轮询不复制路线。仓库建筑及单体库存继续由既有服务提供，主场景仓库汇总入口已移除。新 HUD 和头像素材留给后续专题。
- Godot 4.7.1 RC1 在隔离 `APPDATA` 下通过脚本解析和 11 个正式场景及目标烟测。`tools/smoke_town_automation.gd` 的 44 项断言通过。生成、采集、任务优先级、工位、建筑交互、存档和放置回归均通过。旧施工锚点脚本已改用首帧 Alpha 边界，进度条、状态图标和资源牌的底边断言通过。部分无头用例退出时仍报告背景音乐对象清理警告。

## 装饰拾取烟测（2026-11-12）

- 新资源分布下，旧烟测把装饰精灵位于菱形最低顶点的原点换算成登记格，查到了相邻格。烟测改用精灵 `grid_cell` 与注册表 `cell` 核对登记，再验证采样不透明像素所在格直接包含该精灵候选。种子 9173 的登记格为 `(16, -7)`，采样格为 `(11, -11)`，两格检查及实际屏幕拾取均通过。
- Godot 4.7.1 RC1 在隔离 `APPDATA` 下复跑 `smoke_hover_pick`、`smoke_building_interaction`、`smoke_town_automation`，分别通过 12、49、44 项断言。角色、建筑和纹理回读检查继续通过。

## 自动派工与格位冲突修复（2026-11-26）

- `WorkerManager` 的岗位保留现在以实际可达性为前提：仍在赶路的已分配工人继续占用岗位，避免周期派工洗牌；入口虽可走但从该工人当前位置无路径时，立即释放该名义岗位，让可达的空闲工人补员。该规则同时覆盖新工厂 `add_worksite` 与读档 `import_state` 后的统一刷新，存档格式不增加瞬态站位数据。
- 同一工位先使用入口格，再在四邻可走格中为额外工人分配不同的运行时站位；实际到岗统计和监视快照以各自站位判定。若没有足够空格，才回退到原入口，因此不会为避免重叠而让已满足的生产岗位永久空缺。
- 移动在进入“下一格”前检查角色预留：竞争同一下一格时按稳定工人 ID 让一人等待；目标格上的角色若下一步会离开，则允许临时交错通过，避免单格窄道互相等待。长期站位由上述分散选择避免。
- `tools/smoke_worksite_saturation.gd` 覆盖新工位双空岗补员、不同站位与到岗、读档重派、不可达保留岗位让渡、下一格竞争释放，以及既有库存饱和离岗回填；Godot 4.7.1 RC1 headless 全部通过。

## 静态原画施工态等比缩放与伐木场三态尺寸对齐（2026-11-29）

1) 静态单帧原画施工态 1:1 等比修复：
   - 基础链建筑（居民房 0、木材加工厂/伐木场 13、石/铁/煤矿 10）施工态采用各建筑专属的单帧静态原画（`hframes == 1 and vframes == 1`），此前在 `_anim_building_scale()` 中无条件乘以 `anim_y_stretch = 0.8` 导致施工中被纵向压缩 20%，与 1:1 等比的放置预览态及完工态严重撕裂跳变；
   - 重构 `_anim_building_scale()` 判定：仅当图集为多帧通用施工图（`hframes > 1 or vframes > 1`）时保留 `anim_y_stretch = 0.8`；单帧静态施工原画强制保持 `display_scale.y = display_scale.x` 严格 1:1 等比，彻底消除纵向压扁。

2) 伐木场 SAWMILL_SCALE_MULTIPLIER 等比补偿：
   - 配合 static-assets 紧凑裁切原画白边（320x232），在 `src/main.gd` 中定义常量 `const SAWMILL_SCALE_MULTIPLIER := Vector2(1.05, 1.05)` 与识别工具函数 `_is_sawmill_texture()`；
   - 统一接入建造预览态（`_select_building()` 与 `_process()` 预览更新）、施工态（`_anim_building_scale()` 与 `_add_building()` 工地挂载）、完工态（`_complete_building_construction()` 与直接落成分支），保证放置预览、施工中及落成后三态精灵尺寸与位置 100% 像素级重合，零跳变无缝衔接。

3) 验证与工程验收：
   - 编写无头专项断言测试，完整验证多帧通用施工图纵向 0.8 拉伸、居民房等单帧原画严格 1:1 等比、以及伐木场在预览/施工/完工三态下的 1.05 等比乘数一致性，10/10 断言全部通过；
   - 执行 Godot 4.7.1 RC1 mono `--headless --quit` 验证语法解析与资源依赖无报错。

## 木石开局、实体物流与资源收支（2026-12-02）

- 新镇只有任务广场，资源期初为零。玩家依次放置居民房（20 木）、木材加工厂（20 木、10 石）、矿井（20 石、10 板），前一类建筑首次完工即解锁下一类。工人自行选择可达的木石点、采集、送货和建造，双击资源点只是可选标记。读入曾关闭自动采集的旧镇后也会自主采集。一级加工厂每次将 2 木变成 1 板，矿井可选石、铁、煤，每周期产 2 件。木石阶段只开放基础、生产两个建造分类。
- 广场、仓库、工地、厂内输入与产出、工人背包、地面散料各自持有实物。工厂工人到岗且本地齐料才消耗配方和产生成品。工地及升级在当地材料到齐、完成动作时记消耗。旧仓库可以在广场缺货时直接供厂，仓库调拨也经工人取送。建筑拆除把当地存货与折旧回收的建材放在原址，只有折旧回收部分计入收入。覆盖自然点产生的可拾取物在现场登记，放置写档失败会撤销这次清场和入账。
- 所有消费者共用每种资源的累计收入和累计消耗，每游戏秒采样两者各自的差。工人搬运仅改变持有位置。同秒收支相等时两侧都保留。稀缺度取最近 5、10、30 秒消耗均速的加权值（默认 20%、50%、30%）乘 10 秒，与已承诺的缺料取大值。资源栏每个模拟秒显示新样本，派工可设置为每 1 或 5 个模拟秒采用该样本。其中 `town_stock` 包含在途，`square_stock` 表示广场可取数。内部稀缺等级严格向下取整。无需求为 1 档、压力 0，有需求且无货为 5 档。资源栏按充足度点亮 6 − 等级个格子。[计算公式与跨专题接口](../change/core-building-loop/2026-12-02_资源物流与调度约定.md)
- 正式世界存档保存仓内、厂内、工地、散料与在途物资、个人运单、收支秒桶及刷新相位。散料在运行时使用负整数 ID，写入注册表时使用字符串键；旧整数键仍可读。旧档期初库存与背包只恢复持有位置，免费广场从首建经验和玩家完工里程碑中排除。只建住宅的存档往返后，完工记录仍为 `[residence]`。
- 生产建筑详情的 `rows` 从 `input_inventory` 和 `output_inventory` 分别生成「厂内原料」「待运成品」。当前配方数量为零也显示，换矿种后的旧矿石保留到工人取走。运行状态读取经济快照的 `operation_reason`，依次判定暂停、等料、缺工、工人在途、运行。独立主场景用例保持详情打开，厂内 10 木、4 板，普通仓储 0/20，广场 75 板。工人提取 4 板时待运成品立即归零，送达后广场升至 79 板。
- Godot 4.7.1 RC1 隔离无窗口回归通过。`smoke_physical_production` 363 项覆盖全部配方、旧仓供厂、厂内库存详情和两堆散料读档后只交付一次。`smoke_town_resource_pressure` 136 项覆盖双向收支、窗口移出、暂停、读档、1/5 秒刷新，以及 `4.999999999999639` 严格取内部 4 档。`smoke_foundation_economy` 92 项，`smoke_game_save_slots` 59 项，`smoke_placement` 26 项，放置回滚、逐件采集运输和加权派工回归也已通过。两个加载完整场景的脚本退出时仍有已知背景音乐资源释放提示。

## 广场按需合批与取料声（2026-12-02）

- 工厂原料缓冲为 10 个生产周期，剩余 5 个周期时申请补至目标。厂内已缺下一次配方、工地或升级缺材、显式存取仓时可发小单。正常成品凑到 10 件出厂，若广场可取量尚不足以补齐一个下游工地或启动一次生产，足以补上该缺口的尾批也可出厂。仓储明确取出的货即使与工厂成品同种，也保留提货优先权直到实际取走，优先数量单独随建筑保存。
- 经济运单的 `amount / available / needed` 始终为真实数量。`batch_ready`（缺省 true）用于新派，预约复核与实际取送均可查询尚未凑批的运单。`batch_min_amount`（缺省 1）是扣除已有认领后的常规起运量。可运数量连续 8 个模拟秒不变时，调度允许小单出发。实测仅余 1 张木板时，第 8 秒认领，第 9 秒运抵广场。
- 货物实际离开广场时，Main 将 `plaza_material_picked(at, amount, capacity)` 接到 Workers 总线，在原地播放一声 0.22 秒的木箱擦碰声。1 至 20 件的声源增益从 −25 dB 递增至 −11 dB，沿用 490 世界像素的距离和 1.5 衰减。原始单声道 WAV 为 32 kHz，使用 `python tools/make-worker-sounds.py --material-pickup` 可单独重建。监控从当前预约读取资源与数量，显示「广场装料 · 木材 ×20」。
- 同一组连续生产输入下，厨房 5 秒内的常规补料从 5 单各 1 份变为 1 单 5 份，锯木厂 10 秒内的常规出货从 10 单各 1 板变为 1 单 10 板。Godot 4.7.1 RC1 无窗口 `smoke_plaza_haul` 78 项通过，覆盖真实提货前后的监控、声源、库存及显式取仓存档。工人运输联测中 1、10、20 件装料分别耗时 0.05、0.50、1.00 模拟秒，每次成功提取各发声一次。

## 右上角资源栏的模拟秒刷新（2026-12-02）

- 修前在派工间隔设为 5 秒时，广场数量逐笔更新，五格、净速率与图标提示在第 5 秒才更新。现在每模拟秒完成收支采样后只计算一次快照，资源栏同时刷新广场可取量、数量方向、五格、每秒速率及悬浮提示。派工继续按原有 1 或 5 秒设置采用快照。速率保留 10 秒窗口，稀缺度保留 5、10、30 秒加权窗口。
- 新存档分别保留上一秒的资源栏样本、派工缓存与模拟时钟相位。旧档缺少显示样本时，使用已恢复的实物和收支窗口建立基线。暂停期间显示样本不变。主场景实测在两次刷新之间从 5 石支付 4 石并保存，重开时栏上仍是 5 石，下一模拟秒显示 1 石及下降箭头。
- 隔离无窗口验证覆盖旧 5 秒设置下每秒发布、收支对冲、趋势平稳、暂停与读档。资源压力检查 146 项通过，资源栏、主 HUD、设置、正式存档槽与实体生产回归通过。

## 资源充足度与建筑操作耗时（2026-12-02）

- 右上角每模拟秒显示一次广场可取量、趋势和全镇供需。零需求时显示绿色五格，包含库存为零的资源。有需求且库存充足也显示绿色五格。有实际需求且无货显示红色一格。无需求时调度压力为零。读取旧档时立即转换旧的灰色零档，同时保留采样和派工相位。人口沿用人数与上限。
- 在 565 个元素的小镇副本中，旧版仅更新系统记录就花了 43.7 毫秒，其中交通历史含 10,819 对候选坐标。注册表现在复用已编码的持久元素与只读坐标数组。新建、搬迁和清场的变动合在同一份原子存档里，手动取消标记成功返回时已可从磁盘读回。采空后的合并保存仍在后台完成。搬迁复用同一详情控件和选中建筑，覆盖资源点时按占地移除热点。
- 下表为固定种子正式主场景、10 名工人、每个落点含一棵树的 Godot 4.7.1 RC1 无窗口基准。为比较两种建筑，夹具预设首宅已解锁加工厂。每项记录动作回调耗时和回调返回至下一帧信号的间隔，单位均为毫秒。首次和再次操作分开记录。复现脚本为 [profile_building_actions.gd](../../tools/profile_building_actions.gd)。

| 操作 | 首次，修前 → 修后（回调 / 下一帧） | 再次，修前 → 修后（回调 / 下一帧） |
| --- | --- | --- |
| 选住宅预览 | 0.08 / 6.01 → 0.08 / 5.71 | 0.12 / 4.72 → 0.12 / 2.38 |
| 放置住宅 | 34.69 / 12.51 → 11.81 / 8.14 | 25.93 / 12.07 → 9.44 / 6.97 |
| 拿起住宅 | 0.68 / 7.53 → 0.45 / 4.88 | 2.14 / 14.21 → 0.42 / 3.67 |
| 搬迁住宅落位 | 24.95 / 12.64 → 6.69 / 7.31 | 44.06 / 22.74 → 6.64 / 6.83 |
| 选加工厂预览 | 0.20 / 12.05 → 0.12 / 5.36 | 0.18 / 15.58 → 0.11 / 5.02 |
| 放置加工厂 | 54.12 / 24.94 → 9.83 / 8.24 | 51.01 / 27.10 → 9.19 / 8.18 |
| 拿起加工厂 | 1.50 / 16.02 → 0.43 / 3.71 | 1.15 / 15.44 → 0.42 / 3.68 |
| 搬迁加工厂落位 | 57.89 / 24.05 → 6.45 / 6.13 | 48.22 / 24.71 → 7.09 / 9.03 |
| 取消采集标记 | 20.30 / 3.98 → 4.19 / 2.10 | 20.67 / 3.70 → 4.07 / 2.14 |

- 同一份约 261 KB 的小镇副本，四轮放住宅从 58–129 毫秒降至 6.8–16.3 毫秒，搬迁落位从 65–135 降至 7.5–7.9 毫秒，取消标记从 66–141 降至 5.0–5.7 毫秒。固定种子基准额外记录了后续两个帧间隔，两次修后复跑中各自的最大值为 3.40 和 6.07 毫秒。旧版曾在第三帧碰上另一个工人派工耗时尖峰，由调度专题单独处理。
- 主会话前台复验了搬迁前、中、后共 18 个渲染帧，详情标题像素一致。把点击与派工安排在同帧时，首次放宅操作 15.7 毫秒、整帧 33 毫秒，再次放宅操作 9.9 毫秒、整帧 22 毫秒。
- 两份旧夹具改为按正式顺序投料完成首宅、解锁加工厂，并使用实际在途货物。建筑交互 45 项、恢复与搬迁 9 项、放置含故障回滚 33 项、卡顿回归 31 项、正式存档槽 59 项均通过。资源压力 148 项、资源格 62 项、主 HUD 61 项通过。

## 2026-12-05 建筑入口、机械帧与烟囱

### 屋顶配色设想

日常生活、居民和工人服务设施优先考虑红瓦，例如住宅、厨房。实际生产设施优先考虑蓝瓦，例如矿井、伐木厂、木材加工厂和炼铁厂。用户将其作为后续统一美术的设想。本次只用于新加工厂和矿井选型，保留其余屋顶和现有目录。当前玩家称作伐木场的可建资产是索引 13 木材加工厂，原木仍由工人直接采集。

### 当前 14 类建筑的表现

| 建筑 | 机械 | 烟囱 |
| --- | --- | --- |
| 矿井 | 两端轮、卷扬、绳索、矿斗联动，16 帧、2 秒一周。矿斗和地面矿堆区分石、铁、煤，完全遮挡的 180° 共用背面 | 无 |
| 木材加工厂 | 新蓝瓦母模，锯片、原木送料架、前后传动轮，8 帧、1 秒一周。已替换四向、施工底图和两档建造卡 | 开工冒烟 |
| 居民房 | 保留静帧 | 完工后持续炊烟 |
| 厨房、铁匠铺、炼铁厂、化工厂、炼铜厂 | 当前保留静帧。后续若增加可见锻锤、炉门或泵，再做对应机构 | 运行时冒烟，炼铁厂双烟口。最后三类在运行时合成一次去除旧固定烟团的轮廓，保留原始文件 |
| 农场、仓库、零售铺、供水塔、工具店、任务广场 | 暂无必须表现的外露机械，保留静帧 | 无 |

正式表现由 `src/world/building_activity.gd` 负责。生产类沿用工位牌已有的经济快照，随到岗、原料、暂停状态启停，正常同步间隔 0.1～0.25 模拟秒。停工回到首帧并停止新烟，余烟自然散去。烟雾用独立 CPUParticles2D，按每向烟口坐标定位并随镜像翻转。工地和部署预览不播放生产动作。机械层只替换可见帧，底图继续提供布局和存档身份，拾取与描边同步使用当前帧。Godot 本地参考见 `classes/class_cpuparticles2d.rst`、`classes/class_sprite2d.rst`、`classes/class_canvasitem.rst`。

### 朝向与存档

- 当前可建三类的自然入口依次是住宅拱门、加工厂出板端和矿井轨道。默认地图 +X，投影右下。新建或搬迁时绿色立体箭头指向门外，R 按地面顺时针转 90°，H 水平镜像，镜像后 R 仍顺时针。输入框、布局编辑、组合键和自动重复不触发。取消或落位收起箭头。
- 建筑元素保留规范 0° 资产 ID，另存 `quarter_turns` 与 `mirrored`。老档缺字段按 0° 未镜像恢复。四向真实贴图覆盖当前可建三类。已隐藏的旧建筑仍用单面直立图和水平翻面，入口及矩形占地按地面方向计算。
- 工地、升级、搬运、工位和到岗后的视觉驻留使用实际入口或分配的相邻站位。门口被占用时切到最近可走外围格，腾空后恢复。相邻工位和原地改向一起纳入落位保存，成功后才重算工人路径。失败恢复原占地和交接格。施工中改向、拖动期间完工、换矿和重载均保留方向。

### 固定制作与验证流程

1. 先核对项目原画、现成母模和共享美术工具库。加工厂由已有动画专题用 Forma 分件、GLB 装配、Blender 固定正交相机及光照渲染，见 [加工厂制作说明](../../assets/building/sawmill/README.md)。矿井复用已有蓝灰瓦升降母模，加同轴回轮和矿堆。[完整矿井装配](../../assets/source/blender/underground-mine-demo/production-mine.blend) 保留编辑时间轴。住宅旧正面原尺寸备份在 `assets/source/main/building/orientations/residence-front.png`，新方向来自同目录 `residence.png`，四向运行图宽 256。
2. 用 Blender 后台离线渲染命令 `blender -b --factory-startup assets/source/blender/underground-mine-demo/mine-motion.blend --python-exit-code 1 -P tools/render-mine-directions.py -- STAGE`，再运行 `python tools/pack-mine-directions.py STAGE`。STAGE 使用本次独立目录。母模变更后同步留存其中的 production-mine.blend。旧红瓦复刻工具的输出已隔离到源目录。
3. 保持静帧与工作帧相同画布、基准点及首帧。预乘透明缩放或做透明边缘扩展。运行 `python tools/register-building-views.py`、`python tools/import-foundation-mine-textures.py --building-views`、`python tools/verify-building-views.py` 和 `python tools/audit_image_scale.py --json`。世界图开启 mipmaps，建造卡关闭。导入旁文件沿用仓库忽略规则，可用上述命令复建。
4. 本次 36 个运行资源全部通过缩放、哈希和导入检查，14 套循环共 192 帧，逐套验证首帧、画布、轮廓外接框及动作变化。全仓另有 134 项缩放违规，本次未处理。参见 [离线机械循环](../../artifacts/screenshots/building-activity/mechanisms.webp) 和 [主会话前台朝向截图](../../artifacts/screenshots/building-orientation-20261205/orientations.png)。前台已核对门向和镜像。最终 16 帧、烟雾观感及旧厂烟口仍需前台观察，离线动图仅展示机械。
5. RC1 隔离无窗口回归通过。朝向专项 61 项，含读老档、保存失败回滚、镜像第二行命中、停工与暂停。另通过建筑交互、放置、放置回滚、正式存档槽、恢复与搬迁、预览快捷键、基础链、实体生产、详情布局、工位与工位饱和。放置故障注入有预期的 open_temp_failed。搬迁夹具复用工位测试的静音处理，verbose 复测无 OGG 泄漏。

## 2026-12-06 六座建筑、四级升级与窗口适配

本节更新此前仅开放房、厂、矿的阶段约定。目录、首次完工前置、基础收支和升级参数在 `src/economy/economy.gd`。首座仍为居民房，完工开放木材加工厂，加工厂完工开放矿井、农场和市场。市场在贸易页（F4），厨房在基础页，其余新增建筑在生产页。建造、投料和运输沿用自动工人任务。

|目录编号与建筑|首次完工前置|建造材料|一级每模拟秒，工人到岗且当地原料齐全|
|---|---|---|---|
|1 农场|木材加工厂|木15、板5|产农作物2|
|17 牧场|农场|木20、板10|同一周期产肉类、羊毛、皮革各1|
|2 厨房|牧场|木15、石10、板5|农作物1、肉类1制食物2|
|14 炼钢厂|矿井|石25、板15|铁矿2、煤1制铁锭1|
|16 工作坊|炼钢厂、牧场|石20、板15、铁锭5|羊毛、皮革、木板、铁锭各1制手工品1|
|15 市场|木材加工厂|木15、板10|最多成交1件，金币进入本地待运成品|

### 实物、升级和兼容

- `can_staff_production` 检查整份当地配方，`target_resources` 发布全部产物。各项收支按实际数量入账，提货和送达只转运。建造预览和详情都传入配方字典，详情另传等级、上限、升级账单、已送数量和订单状态。矿井仍可选择石、铁、煤，切换保留旧成品。旧厨房收果路径只在缺农作物时请求补充。
- 以下是首版平衡参数。所有可升级建筑按等级线性扩展收支和本地普通仓容量，住宅每级增加5个床位，市场每级增加每秒1件交易额度。广场不升级。升至2、3、4级分别需小镇1、3、4级。材料依次为木20板5、板15石20、板25石30铁锭10。申请时冻结 `upgrade_bill`，最后一车落地才扣料、升一级并发40经验。建造账单 `construction_cost` 用于工地和拆除返还。旧待升级单按原价结清。旧农场和厨房沿用原120木、140木账单，已有显式记录优先。旧资源缓存缺品种时从已恢复实物和流量补齐。
- 市场运单 `market_sale` 只从广场开出。提货传入目的建筑，再核当时可卖余量。先保护未送齐的建造、升级、存仓和在产工厂十轮缺料，再保留木20、石20、板10、铁锭5、其他各5。金币不能出售。在途和撤回待运量只参与核对是否仍需退货。新需求造成缺口时，成交前把相应货移到市场待运区，由工人运回。轮换出售当地品种，单价为手工品12、铁锭及铜锭5、食物4、板3、肉类羊毛皮革2、其他1。最近成交随存档保留。普通仓容量与工厂缓冲分别计算。
- 旧农场按旧图 ID 一次性顺转一档，保留原来的 +Y 入口。旧厨房保留4×4，搬迁和手动槽校验也沿用原占地。新六座统一5×5、默认 +X。四向静图及工作图集由美术专题交付，复用本项目 Godot 精灵和粒子流程。以320方图的 (160, 202.16) 对准地块中心，底座宽284对齐地块投影宽。施工、完工、搬迁和旋转共用此定位。工作图集6列4行，每秒10帧。厨房和炼钢厂按四向烟口定位，镜像同步，停工停止发烟。
- 正式窗口沿用1980×1080设计基准，`canvas_items` 配合 `expand`，移除主场景2560×1440上限。相机和放置入口使用逻辑视口坐标。引擎参考为本机 Godot_Docs 的 `tutorials/rendering/multiple_resolutions.rst`、`classes/class_sprite2d.rst` 和 `classes/class_cpuparticles2d.rst`。

### 复验

Godot 4.7.1 RC1 在隔离项目、独立用户目录运行有界 `--headless --script res://tools/smoke_<名称>.gd`。隔离项目保留正式画布设置，移除 MCP 自动加载。测试通过须同时检查结束标志、退出码及日志中的脚本错误。

- `town_industry` 255 项。正式场景放置、施工、四向镜像、烟口与工作图集，经济运单逐件交付，市场抢货和撤回，四级升级、经验与多产物，旧图和占地重复读档，成交及部分升级跨档。该脚本手动推进模拟并调用运输接口。自主搬运另由 `foundation_loop`、`game_save`、`game_save_slots`、`worker_worksites`、`kitchen_fruit_flow` 验证。
- `building_viewport` 46 项，1280×720、1600×1200、3440×1440、3840×2160 的物理像素、逻辑坐标、场景投影和地块选择一致，扩展轴允许引擎整数视口取整。未用后台游戏窗口做视觉判断。
- `foundation_economy` 97 项、`physical_production` 452 项、`town_resource_pressure` 148 项、`building_facing` 59 项通过。朝向用例主动制造一次 `open_temp_failed` 验证回滚。另通过 `production_selector`、`town_goods_ui`、`building_interaction`、`restore_move_contract`、`placement_rollback`。
- 手动槽原断言只减去一趟提走的10石。新厨房拆除后另有5石从散料回到广场，实测广场11变6，现同时核对散料减少、背包和目的地。旧工地测试显式使用原农场图和120木账单，再按新升级订单送木和板。注册表补丁的字段键必须是 String，动态添加时用方括号，避免点号新增 StringName 被拒绝。
- 联调另通过 `production_dispatch` 和 `upgrade_locked_free`，包括工人实际送齐四级升级物资。2026-12-06 本专题额外运行 `inspection_layout` 时，两项旧断言要求操作按钮和配方选择框均无描边，当前并行界面主题使用描边。此处保留原断言，由界面专题核对。

### 零库存连续建镇回归

在已导入资源、移除 MCP 自动加载的隔离项目中，将 APPDATA、LOCALAPPDATA 指向测试目录，用注册的 Godot 控制台执行 `--headless --path <隔离项目> --fixed-fps 60 --quit-after 3000 --script res://tools/smoke_town_industry_progression.gd`。脚本直接实例化正式主场景，无需额外测试基类。每次使用独立存档。通过后清理本次存档，失败时输出路径、工位、建筑、运单、库存及工人状态。

1. 地图种子23、派工种子37。入口检查全镇实物为零，场上只有启动广场。玩家动作仅包括依次放置住宅、加工厂、两座矿井、农场、牧场、炼钢厂、厨房、工作坊、市场，指定铁矿和煤矿，以及逐级申请炼钢厂升级。全程不注入物资、经验或工人任务。
2. 暂停实时计时，按每秒8个工人步、1次生产结算推进。1800模拟秒超时失败，每60秒打印进度。每个工人步观察广场，防止漏掉当秒已被下游取走的货。验收要求11种产物均实际获得且到过广场、市场有成交、工人背包出现从市场运往广场的金币、炼钢厂逐级升到4级。
3. RC1 实测住宅第27秒、市场第228秒完工，金币第244秒首产、第286.5秒入广场，炼钢厂在第251、351、429秒分别升到2、3、4级。这些时间仅为实测记录。自动验收同时检查进程退出码、日志无脚本或引擎错误，并出现 `smoke_town_industry_progression: PASS`。

### 2026-12-06 公开建筑目录等效整理（GD-NORM-008）

- `src/economy/economy.gd` 的 `BUILDING_CATALOG` 仍是按原索引排列的18项公共常量。同一建筑的 `cost` 与 `build_cost`、`production` 与 `output_per_second` 分别指向同一份只读数值。7种有可选配方的建筑也让首项默认配方引用本建筑的默认产出。69处非空字典归为17份费用、14份产出。空字典无数值，保持原写法。
- 即使数值相同，不同建筑和不同备选配方仍可独立调平衡。配方投入、市场实际成交、历史价格、已冻结工程账单及升级解锁均沿用原逻辑。`get_catalog()` 和 `get_catalog_entry()` 继续深复制，可独立修改返回值中的兼容字段和嵌套配方。Godot 参考见本机 Godot_Docs 的 `classes/class_dictionary.rst`、`classes/class_array.rst`。
- RC1 隔离脚本前后各1123项检查通过。完整目录 JSON 与 Variant 二进制逐字节一致。各等级、配方、旧账单和全部512种完工组合对应的9352份快照完全一致。产业、自动派送、实体生产、选矿、基础经济、资源压力、基础流程及存档等10组回归前后均通过，零库存建镇均在第429模拟秒完成四级炼钢厂。
- 另跑旧 `smoke_economy.gd`，改动前后日志相同。该夹具仍要求广场8床、即时存取与扣费升级，9项通过、19项失败，第75行读取不存在的等级后中止。进程退出码为0，不能据此判为通过。本次未改旧夹具。

## 2026-12-10 静态建筑状态牌与招工徽标顶边锚点修复

- **根因**：完工后的静态建筑是普通 `Sprite2D`，未实现施工精灵 `AnimatedBuildingSprite.get_frame_visible_top()`。此前 `AnimatedBuildingSprite.visible_top_local_y(sprite)` 对普通 `Sprite2D` 直接返回未扣除顶部透明留白的 `sprite.get_rect().position.y`，导致 320x320 静态贴图（顶部存在 48~104px 透明留白，如 `ranch.png` 76px、`ranch-r270.png` 104px、`farm-r180.png` 97px、`workshop.png` 62px）头顶的 `WorksiteStatusPlate` 状态图标与缺员招工徽标整体飘高。
- **修复**：在 `src/world/animated_building_sprite.gd` 的 `visible_top_local_y(sprite: Sprite2D) -> float` 中，保持施工精灵 `has_method("get_frame_visible_top")` 既有分支不变；对普通静态 `Sprite2D`（`sprite.texture != null`），复用 `TextureMetricsCache.get_frame_used_rects(sprite.texture, maxi(sprite.hframes, 1), maxi(sprite.vframes, 1))` 静态帧缓存，取 `rects[clampi(sprite.frame, 0, rects.size() - 1)]`，当 `used_rect.size.y > 0` 时按 `sprite.flip_v` 分别扣除 `frame_height - float(used_rect.end.y)` 或 `float(used_rect.position.y)`。`src/world/worksite_status_plate.gd` 无需修改即自动受益，且帧循环零 `get_image()` GPU-CPU 回读。Godot 引擎参考见本机 `Godot_Docs` 的 `classes/class_sprite2d.rst`。
- **验证**：Godot 4.7.1 RC1 mono 隔离 `APPDATA` 下通过 `--headless --script res://src/world/animated_building_sprite.gd --check-only`（退出码 0）；定向无头验证脚本覆盖 `ranch.png`、`ranch-r270.png`、`farm.png`、`farm-r180.png`、`workshop.png`、`market.png`、`kitchen.png` 共 7 张静态贴图的常规态、`flip_v` 态、10 次重复调用缓存命中（`TextureMetricsCache.get_image_calls` 零增长）、`WorksiteStatusPlate` 未选中/选中底边对齐及施工 `AnimatedBuildingSprite` 零回归，全部通过；既有 `tools/smoke_building_interaction.gd` 通过（0 failures）。`tools/smoke_status_overlay_anchor.gd` 第 64 行旧静态断言写死了未扣除顶部透明留白的旧行为，交由 `validation-tools` 专题统一适配。

## 2026-12-11 读取存档时恢复工人撤离路线

- 工人生产与施工使用建筑开口朝内第一格。建筑重叠搬迁时，仍在撤离的工人可保存 `workers[id].work_door`，其中记录建筑编号和原门外坐标。
- `Main._restore_from_registry()` 生成工人后、恢复在途运单前，调用 `restore_worker_door()`。缺字段的旧档按空状态恢复。这样运单重建路线时，工人可先经新门离开，再继续送货。
- Godot 4.7.1 RC1 隔离无窗口复验中，将已到岗的木材加工厂平移一格，保存并重载带一件货物的原工人。修复前路线停在 `(-16, 2)`，货物无法交付，7/9 项通过，退出码 1。修复后路线经 `(-15, 2)` 到 `(-14, 2)`，货物只交付一次，9/9 项通过，退出码 0。正式存档槽、工位饱和专项及 `main.gd --check-only` 同样通过。
