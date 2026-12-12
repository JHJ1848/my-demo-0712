# 港口场景专题记忆

## 功能与场景索引

<!-- project-memory:features:start -->
- [存档持久化](../rule/save-persistence.md) - 注册表、稳定 ID、读档、恢复与原子写入
- [场景边界](../rule/scenario-boundaries.md) - 主镇、矿区、港口、输入归属
<!-- project-memory:features:end -->

## 专题范围

- module_key：`port-scenario`
- 项目：`my-demo-0712`
- 负责港口场景的底图、码头可用区、港口独占建筑与装饰布置。

## 输入目录

- `assets/port_scenario`
- 复用输入：`assets/building/`、`assets/decoration/`、`assets/road/`、`assets/role/`

## 稳定职责

- 维护港口场景底图与整体空间边界。
- 维护码头可用区及其场景内布置关系。
- 维护港口独占建筑、装饰及其布置信息。
- 维护港口元素的稳定 `port.*` 标识、场景归属和首次初始化/存档恢复分支；不改变共享注册表契约。
- 为下游交接提供稳定的资源归属、命名和布置说明。
- 已确认运行时资源位于 `assets/processed/port/`，按 `background/building/decoration/road/role` 分类。

## 2026-07-20 LOOP-014 港口元素持久化

- `src/scenarios/port/port_scene.gd` 使用 `WorldElementRegistry`，存档路径为 `user://port-scenario-elements.json`；无存档时只注册并保存 8 个稳定预置元素，有效存档时只按 `scenario=port` 重建视觉与占用，不重复生成预置物。
- 预置记录覆盖 `building`、`road`、`role`、`decoration`、`resource`；稳定 ID 为 `port.preset.*`，动态放置使用递增的 `port.dynamic.000001` 序列。记录包含 `cell`、脚点 `world_position`、单格 `footprint`、逻辑 `asset_id` 和状态 metadata。
- `cell_to_world()` 将 3/4 斜俯视菱形格底点作为记录位置，`WorldItems.y_sort_enabled` 以该脚点排序；`BUILD_CELLS` 仍只覆盖陆地/码头，水面格拒绝放置。
- 新增 `src/scenarios/port/port_persistence_smoke.gd`，验证首次注册/保存、全量重载、快照相等、五类元素和格点投影，并清理 `user://port-persistence-smoke.json`。

## 与 static-assets/core-building-loop 的交接边界

- `static-assets`：负责通用静态资源的整理、命名、格式和可复用资源约定；港口专属资源由本专题维护，通用资源依赖其约定接入。
- `core-building-loop`：负责建筑放置、建造流程及运行时业务接入；本专题只提供港口场景中的可用区、建筑与装饰布置数据，不修改建造规则和核心业务逻辑。
- 交接输入：经确认的港口资源清单、场景布置信息和必要的占位说明。
- 交接输出：可供静态资源整理和核心建造流程消费的稳定路径、命名与边界记录。

## 待办

- [x] 补充港口场景资源清单：底图、建筑、道路/码头、角色、装饰均已有处理资源。
- [x] 确认码头可用区边界与命名：由港口场景自身维护陆地/码头可建区。
- [x] 确认港口独占建筑和装饰的布置清单：仓库、鱼铺、渔夫、搬运工、树与港口灯具。
- [x] 完成独立港口场景的一次 Godot 运行验证；最终几何坐标在运行后按像素抽查完成静态修正。
- [x] 接入港口预置/动态元素的统一注册、保存、恢复和单次烟测入口。

## 风险

- 港口专属资源与通用静态资源的归属边界可能发生重叠。
- 码头可用区边界变更可能影响建造流程的放置校验。
- 建筑或装饰命名、路径变更可能导致下游引用失效。
- 单次运行后追加的格点修正未二次启动，最终视觉截图仍是修正前证据；这是本轮“一次启动”约束下的已知限制。
- 项目当前运行视口为 `1980x1080`，港口底图仍按 `1280` 宽缩放；独立场景截图右侧/底部存在黑色留白，接入主场景相机或视口时需重新校准水面中心与底图覆盖。

## 验证证据占位

- 资源清单证据：`assets/processed/port/` 下各分类 PNG；RGBA alpha 范围已检查为 `0:255`。
- 场景布置证据：28 个菱形可建格，像素抽查 `water_like=[]`；默认物件坐标全部属于可建格。
- 交接记录证据：`src/scenarios/port/port_scene.tscn` 与 `port_scene.gd`，仅使用港口专题目录和已处理资源。
- 持久化证据：`port_persistence_smoke.gd` 输出 `PORT_PERSISTENCE_SMOKE_OK count=8`，覆盖首次注册、保存、全量重载、五类元素和投影字段一致性；烟测文件已清理。
- 运行验证证据：最终一次干净 Godot-MCP 港口场景运行截图为 `1980x1080`，scene tree 包含 8 个 `port.preset.*` 元素；`game_eval` 为 `count=8`、`occupied=8`、`build_cells=28`、`water_forbidden=true`。同次运行放置后生成 `port.dynamic.000001`，数量为 9；水面格放置后数量不变并显示“水面不可放置”。`game_performance` 为 `33 FPS`、`150 draw calls`、`0 orphan nodes`。
- 运行日志证据：无港口资源解析或脚本错误；仅有无音频设备回退和 vendored MCP 脚本既有警告。MCP 运行实例已通过 `stop_project` 收尾。
