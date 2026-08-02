# 存档机制 + 游戏初始化实施方案（数据驱动视图）

## 现状结论

- 唯一持久化：装饰自然物经 `WorldElementRegistry`(version 1, `{version, elements}`) 落盘 `user://main-scenario-world.json`。
- 建筑/道路/工人只以 `transient` 元素进注册表（不落盘，仅驱动小地图），Economy 资源与建筑状态完全不持久化。
- `BuildGrid._next_id` 每次启动从 1 重新计数 → placement id 不稳定，存档必须使用**稳定 id**。
- 遗留待办（core-building-loop.md）：统一恢复顺序 = 注册表 load → BuildGrid 占格 → Economy 恢复 → RoadNetwork → 视觉节点。本方案即落实该顺序。

## 设计：注册表升级为唯一持久化权威，场景 = 数据投影

### 文档格式 version 2

```json
{ "version": 2, "meta": {"economy": {...}, "worker_manager": {...}}, "elements": [...] }
```

- `meta`：非元素类状态（全局资源、建筑等级/库存、工位、交通候选）。元素仍为 id → 单实体记录。
- version 1 存档兼容：meta 缺失按空处理，建筑无状态 → 按新开局补广场/工人（见下）。
- `element_registered/updated/removed` 信号在数据落地后照常发射，小地图经信号重绘 = 数据驱动视图范式。

### 元素分类（transient 全部转持久）

| kind | 落盘内容 | 关键 metadata |
|---|---|---|
| decoration | 现状不变 | display_kind / crop_remaining / resource_* |
| building | cell, footprint, asset_id(texture 路径) | name, definition_index, save_id |
| road | cell | save_id |
| worker | cell | save_id |
| system | —（元数据槽） | resources, buildings(save_id 索引), worksites(save_id 索引), traffic |

- `save_id`（`b3` / `r12_7` / `w0`）跨会话稳定；运行时 placement id 仍是自增 int，只在 `_placed_buildings` 旁维护双向映射。
- WorkerManager 的 `_workers` 以 `save_id` 为键；sprite meta 同样存 save_id，消除字符串解析。
- worker 任务状态不持久化：恢复时统一归为 `worksite` 空闲态、空货物、回 plaza，由自动派工系统重新分配（涌现式方向下可接受，避免运输中库存/占用的复杂迁移）。

### 服务层新增 API

- **BuildGrid**：`place_with_id(placement_id, origin, footprint, metadata)`（含推进 `_next_id`）、`get_placement_snapshot()`。
- **Economy**：`export_state()` → `{resources, buildings:[{save_id 键由 main 翻译}, ...]}`——Economy 内部仍以 placement_id 为键，export/import 由 main 做 id 翻译，Economy 不感知 save_id；`import_state(data)`（替换 `_resources`、按 catalog 校验后重建 `_buildings`，发 `resources_changed`/`housing_changed`）。
- **WorkerManager**：`export_state()` → worksites(save_id)、traffic 候选；`import_state(data, save_id_to_pid)`；`remove_all_workers()`。`RoadTrafficTracker` 增加 export/import（候选格 + 时间戳重置）。

### main.gd `_ready()` 初始化流程（重排）

1. 资产库、Economy、grid、RoadNetwork（与现状一致）
2. 创建 WorkerManager/RoadTrafficTracker 骨架（不生成工人）
3. `_registry.load(save_path)`
4. **有有效存档**：`_restore_from_registry()` —— 装饰恢复（现有）→ 建筑按 save_id 顺序 `place_with_id` + `import_state` + 建精灵/状态牌 → 道路 `place_road` → 工位 import → 工人按 save_id 重建 → 交通候选 import
5. **无存档/无效**：保持现有新开局（广场 + 5 工人 + 分层采样生成装饰）
6. HUD 绑定、面板搭建（现有尾部逻辑）

### 落盘时机（关键变更点，全部先落盘后生效失败回滚，沿用装饰清理范式）

- 建筑：放置/移动/删除/升级/生产切换/存取库存 → `save_if_dirty`
- 工人：拖拽落定、格变化（`_sync_worker_registry_cells` 后）
- 道路：工人自动修路 `_on_worker_road_built` 后
- 经济：production tick / charge / refund 标记 meta 脏，节流落盘（每 5 秒 dirty 检查一次，避免每秒写盘）

## 实施结果（2026-07-27，与上方方案的差异说明）

已实现并验证（`tools/smoke_game_save.gd` 16/16 PASS），最终形态与方案有以下务实差异：

- **文档格式仍为 version 1**：未加顶层 `meta`，游戏状态改放 `main.system.game_state` 元素（kind="system"）的 metadata 槽，与元素记录同事务落盘，省去文档版本迁移。
- **save_id 带命名空间**：`main.building.town_square`、`main.building.b%03d`、`main.road.%d_%d`；运行时 placement id 经 `metadata.placement_id` 回填，不维护第二份映射表（`_building_save_id` 从注册表反查）。
- **工人不落盘为元素**：工人持久化改走 meta `workers` 表（worker_id → `{plaza_cell, cell}`），恢复步骤 6 读取重建；`_sync_worker_registry_cells` 仍写 transient `role_<index>` 仅供小地图。`cell` 为 5 分钟周期存档时的实时位置，旧档无该字段回退 `plaza_cell`。
- **落盘时机调整为两级**：关键事务（放置/移动/删除/升级/配方切换/修路）即时落盘；高频数据（工人位置、经济 tick）只标脏，由 **5 分钟** Timer 全量落盘。新开局在广场登记完成后立即落盘，杜绝"半份世界"。
- **工位兜底重建**：恢复步骤 4.5 对缺失工位按生产目录 `required_workers` + `origin+size` 入口几何兜底 `add_worksite`。
- **Economy id 翻译在 main 侧**：`_persist_game_meta()` 把 placement_id 键翻译成 save_id 键写入 meta，Economy 内部不感知 save_id（与方案一致）。

### 不改动的部分

- HUD/UI 布局、小地图消费方式（信号契约不变，只是 transient→持久）
- mine/port 场景（注册表按 scenario 筛选天然隔离；其 persistence_smoke 不动）
- 建筑视觉锚点/投影逻辑

### 验证

- `tools/smoke_game_save.gd`（新）：新开局 → 放 2 建筑 + 升级 + 存库存 + 标记采集 + 等一次 tick → 强制落盘 → 销毁场景 → 重实例化 → 断言：建筑数/位置/等级/库存、资源余额、装饰快照 JSON 一致、工人 5 名、道路恢复。
- 兼容：version 1 存档能加载且补全新开局。
- 既有 `smoke_placement` / `smoke_economy` / `main_scenario_smoke` 全绿。
- headless 运行命令：`Godot_v4.7.1-rc1_mono_win64.exe --headless --path . --script res://tools/smoke_game_save.gd`
