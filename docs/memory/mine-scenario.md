# 矿区场景

## 功能与场景索引

<!-- project-memory:features:start -->
- [存档持久化](../rule/save-persistence.md) - 注册表、稳定 ID、读档、恢复与原子写入
- [场景边界](../rule/scenario-boundaries.md) - 主镇、矿区、港口、输入归属
<!-- project-memory:features:end -->

## 2026-07-15 最小可运行切片

- 新增 `src/scenarios/mine/mine_scenario.tscn` 与 `mine_scenario.gd`，直接使用已更新的 `assets/mine_scenario/base_map.png`，不改 `main` 或 `project.godot`；可由主会话以临时副本指定该场景运行。
- 新增 `assets/processed/mine/` 的矿石分选机、道路、矿工、岩石 PNG；处理脚本采用近白转透明与 alpha bbox 紧裁剪，非纯白接地阴影保留。
- 静态 alpha 抽查：4 个产物均为 RGBA，`mine_road` / `mine_rock` / `mine_sorter` / `mine_worker` 的 alpha bbox 均非空且紧贴画布边缘；场景与脚本引用均指向这 4 个产物，未发现额外的文本资源引用错误。
- 交互：1/2/3 选择建筑、矿工、岩石，鼠标菱形网格预览；矿洞/悬崖对应禁放格拒放，右侧空地单击落格；预览常态低透明，禁放红色，使用脚点 Y 值作为层级。
- 风险：禁放区当前为场景脚本中的稳定格坐标，后续若底图缩放或相机接入须同步换算；已完成一次临时副本 headless 场景启动，退出码 0，但 PNG 未经 Godot 导入导致 `Texture2D` / GDScript `preload` 解析失败，临时目录已清理。`godot-mcp SKILL.md` 缺失；`godotMCP.get_godot_version` 探活返回 Godot 4.7。

## 2026-07-20 LOOP-013 矿区元素持久化

- `mine_scenario.gd` 以 `WorldElementRegistry` 保存到 `user://mine-scenario-elements.json`；无存档时只注册并原子保存五个稳定预置元素，有有效存档时只按 `scenario=mine` 记录重建视觉和占格。`get_preset_element_count()` 仅报告首次注册数，`get_restored_element_count()` 仅报告存档恢复数。
- 预置记录覆盖 `building`、`road`、`role`、`decoration`、`resource`；资源复用 `mine.decoration.012`，metadata 固定声明 `resource_type=ore` 与 `resource_state=available`。动态放置仍保留 1 建筑、2 矿工、3 岩石资源，ID 为重启后续接的 `mine.dynamic.000001` 序列。
- 运行时 sprite 从 `assets/processed/manifest.json` 的逻辑 `asset_id` 解析，不再在场景中直写四个预置 Sprite2D；所有预置的 `world_position` 都等于其 `cell` 的菱形投影，脚点 Y-sort、禁放区和右侧六乘六作业面保持不变。
- Smoke 入口：`res://src/scenarios/mine/mine_persistence_smoke.gd`，验证首次预置注册和保存后，新 registry 加载的快照字段完全相等，并清理自己的 `user://` 测试文件。

## 2026-07-19 运行时验收

- 通过 Godot-MCP 运行 `src/scenarios/mine/mine_scenario.tscn` 1 次；`game_eval` 返回 `scene=MineScenario`、`preset=5`、`restored=0`、`count=5`，确认首次初始化分支注册并加载五个预置元素。
- `game_eval` 快照包含稳定 ID `mine.preset.*`、`scenario=mine`、五类 `kind`、逻辑 `asset_id`、格坐标、菱形投影坐标、单格占用和必要 metadata；`game_get_scene_tree` 确认五个预置 Sprite2D 均挂在 `Objects` 下并带 hover feedback 子节点。
- `game_get_ui` 返回 `矿区作业面` 与 `已选择矿区工坊：右侧空地可放置`，控件未溢出；`game_screenshot` 返回非空 1980x1080 PNG，底图、左侧矿洞/悬崖、右侧空地和预置元素均可见。
- 运行指标为 `fps=32`、`render_total_draw_calls=84`、`object_orphan_node_count=0`；日志无资源解析错误。错误队列仅包含无音频设备回退、vendored MCP 脚本警告和矿区脚本的 `position` 参数 shadowing 警告。
- `mine_persistence_smoke.gd` 已完成一次保存/重载烟测并报告 `MINE_PERSISTENCE_SMOKE_OK count=5`；测试文件在结束时清理。

## 专题范围

负责矿区场景的空间表达与专题内容边界：矿区底图、采矿区边界，以及矿区独占建筑与资源布置。
本专题只建立稳定职责和跨专题交接约定，不承载通用资源管理、建造流程、经济规则或界面交互实现。

## 输入目录

`assets/mine_scenario/`

## 稳定职责

- 维护矿区底图及其场景使用边界。
- 维护采矿区边界、可读性和与通用网格/地图边界的空间关系。
- 维护矿区独占建筑与资源的场景布置、归属和挂载约定。
- 为其他专题提供稳定的场景节点、空间边界和逻辑资源标识交接信息。

## 木石开局矿井贴图

- `src/world/foundation_art.gd` 按 `stone_mining`、`iron_mining`、`coal_mining` 读取 `assets/processed/mine/foundation/` 下的 `stone-mine.png`、`iron-mine.png`、`coal-mine.png`。未指定配方时使用石矿图。
- 三图与基础空车版 `assets/processed/main/building/item-011.png` 均基于全新高清透明母图 `assets/source/main/building/underground-mine.png`（1014 × 938 RGBA，原图归档于 `underground-mine-raw.jpg`，井架内部镂空与白边已彻底清理）合成烘焙；矿料取自 `assets/source/ui/` 下的 `resource-icon-stone.png`、`resource-icon-iron-ore.png`、`resource-icon-coal.png`，在高清母图车斗内完成前框遮挡合成后统一降采样。可用 `python tools/compose-foundation-mine-sprites.py` 重新烘焙。
- 四图均为 320 × 296 px 的 RGBA（2× 清晰度，适配相机 `max_zoom = 2.0`），共享透明轮廓和底部脚点。5 × 5 格在 1 倍镜头下投影宽 160 px。`assets/processed/manifest.json` 已为三矿种图与 `item-011.png` 登记 `display_px: [160, 148]`、实际 PNG 哈希和 Mipmap 要求（缩放审计 `scale = 0.50`，OK）。
- 项目忽略本地 `.import` 和 `.godot/`。在新工作区开发或导出前，从仓库根运行 `python tools/import-foundation-mine-textures.py`。引擎路径不同时可加 `--godot <控制台执行文件>`。命令只导入这三张图；`item-011.png` 与建造栏缩略图随常规无头导入更新。已在 Godot 4.7.1 RC1 完成重导入与无头加载核验。

## 与 static-assets/core-building-loop 的交接边界

- `static-assets` 负责源素材、导入产物、逻辑资源 ID、动画定义和授权元数据；本专题只消费其稳定资源契约，不替代资源清单、导入规则或授权记录。
- 本专题负责矿区内容在场景中的归属、位置、层级和边界表达；新增或替换素材须先满足 `static-assets` 的格式、命名、锚点、透明度和来源契约。
- `core-building-loop` 负责建造选择、预览、确认、占用、费用、生产和移除等流程状态；本专题只提供矿区空间与独占内容，不直接实现建造状态、经济扣除或生产规则。
- 需要改变可建造区域、占用判定或资源产出时，由 `core-building-loop` 明确消费的边界/节点/逻辑 ID，并由本专题提供对应稳定输入；跨专题变更需在双方记忆文档中同步证据。

## 待办

- [x] 明确矿区底图、采矿区边界、独占建筑和资源的资源清单及场景挂载点。
- [ ] 与 `static-assets` 对齐逻辑资源 ID、尺寸、锚点、透明度、动画和来源记录。
- [ ] 与 `core-building-loop` 对齐矿区边界、占用输入、独占建筑入口和资源节点的消费契约。
- [x] 补充可重复执行的场景导入、运行和持久化烟测入口；视觉证据已完成一次 MCP 抽查。

## 风险

- 底图或边界的尺寸、坐标系、层级和锚点若未固定，可能造成相机、网格和建造判定错位。
- 独占建筑与资源若直接写入通用建造或经济逻辑，可能产生专题职责交叉和重复状态。
- 素材替换可能破坏既有逻辑资源 ID、画布尺寸、透明度或动画契约。
- 独立场景在 1980x1080 MCP 捕获中底图未覆盖全部窗口，右侧和底部出现留白；接入主场景相机/视口前需复核显示范围。
- 本次独立运行指标低于项目既有基准，且矿区脚本仍有两个参数 shadowing 警告；后续整合时需单独复核性能和警告收敛，不将本轮结果当作主场景最终验收。

## 验证证据占位

- 资源清单与逻辑 ID：已由 `assets/processed/manifest.json` 和 `mine_scenario.gd` 的 `asset_id` 引用覆盖；处理 PNG 的 RGBA 与紧裁剪检查已通过。
- 场景挂载、边界和层级检查：已通过静态脚本检查与一次 MCP scene tree/快照抽查；边界为 6x6 菱形网格，`BLOCKED_CELLS` 覆盖矿洞/悬崖区域，元素脚点使用 Y-sort。
- Godot 导入与运行检查：前序临时副本 headless 场景启动退出码 0；本轮 Godot-MCP 场景运行返回非空截图、UI 和 scene tree，未见资源解析错误。
- 持久化检查：`mine_persistence_smoke.gd` 报告 `MINE_PERSISTENCE_SMOKE_OK count=5`，覆盖首次注册、保存、重载、五类元素和投影字段一致性。
- MCP 探活与运行证据：`godotMCP.get_godot_version` 返回 Godot 4.7；本轮 `game_eval` 返回 5 条矿区预置记录，`game_performance` 返回 32 FPS/84 draw calls/0 orphan nodes。
- 与 `static-assets` / `core-building-loop` 的交接证据：待补充。
