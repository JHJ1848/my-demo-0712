# 道路系统：窗口流量、成熟度与移动加成

## 功能与场景索引

<!-- project-memory:features:start -->
- [存档持久化](../rule/save-persistence.md) - 注册表、稳定 ID、读档、恢复与原子写入
- [居民自主行为](../rule/emergent-town-simulation.md) - 放置、采集、调度与生产
- [任务调度](task-scheduler.md) - 资源占地、采空、工人导航与道路权重
<!-- project-memory:features:end -->

## 专题边界

- `game-道路` 负责主场景道路流量、未成熟道路视觉、成熟占格及移动加成。实际抵达由 `WorkerManager` 提交，`RoadTrafficTracker` 维护流量，`RoadNetwork` 管理道路状态，`main.gd` 管理世界元素登记和保存。
- 玩家通过放置建筑影响路线，工人自主踏出道路。拖拽、预览、出生和存档恢复仅改变位置或显示，不能产生踏步流量。见 [自主小镇模拟](../rule/emergent-town-simulation.md)。

## 已实施行为（更新至 2026-12-12）

- `RoadTrafficTracker` 保留 60 秒滚动窗口和 10 次成熟阈值。只有自主踏入空格才加入该格的流量样本。真实踏步仍计入 `total_steps`，包括走过成熟道路。恰好 60 秒的样本仍有效。
- 左键拖路（2026-12-12 修复）
  - 原先实体路的网格占用被识别为建筑，按下先进入建筑分支。未成熟路只画透明层，按下和寻路又都要求 `has_road()`。旧冒烟直接调用 `_begin_road_build_press()`，跳过了这两个故障点。
  - 建筑拾取排除 `kind == "road"`。浏览模式下保留角色、建筑与装饰拾取，随后统一检查 `can_start_extension(press_cell)`。成熟度大于零且可铺路即接管手势并锁住相机，普通空地留给相机。短按不铺路。右键删除只接收实体路，保留取消与确认。
  - `find_build_route(start_cell, end_cell)` 使用独立的 `AStarGrid2D`，四邻曼哈顿距离，旧路和空地每步均为 1。允许穿过旧路，交叉格保留原路。桥可供工人通行，桥下水面仍禁铺路。工人继续使用原有的加权导航。对应本机引擎文档为 `classes/class_astargrid2d.rst`。
  - 悬停格或导航版本改变才重新求路。松键按终点提交同一路线，整条检查可占格及连续性。新增实体路清除临时踩踏样本和透明层，沿用登记与保存流程。
  - `BuildGrid.resource_cells` 提供存活资源的完整占地。导航版本变化时将这些格与水面、非道路占地一并设为障碍。起终点、单格铺路、踩踏层和整条提交按 `is_resource_cell()` 判断，提交前任一格被占就整条拒绝。建筑先落位再清场的规则不变。
  - 同格、越界、失去起点、不可达、移至 UI 松键及取消均不铺路。`_input` 在 GUI 消费事件前处理越界、UI 松键与右键取消，世界按下走 `_unhandled_input`。本机 Godot 文档见 `tutorials/inputs/inputevent.rst`、`classes/class_inputevent.rst`、`classes/class_node.rst`、`classes/class_astargrid2d.rst`。
  - `find_delete_route(start_cell, end_cell)`：起点必须为已有道路；若终点非道路则先调用 `nearest_road_cell(end_cell, 4)` 自动吸附；仅在实体道路图上做四邻 BFS 最短路径搜索。
  - `nearest_road_cell(target_cell, max_radius = 4)`：返回曼哈顿距离最近（<=max_radius）的已有道路，未命中返回 null。
  - `show_route_preview(cells, mode, valid)` 与 `clear_route_preview()`：使用独立预览层 `RoutePreviewLayer`（z_index=10）与对象池复用，修建有效显青绿/已有道路淡青提示/无效红显，删除模式红显高亮；`clear_route_preview()` 隐藏精灵并脱挂图层，确保不干扰 `_road_layer.get_child_count()` 统计。
  - `build_route(cells)` 与 `remove_route(cells)`：提供批量修建与删除接口，自动跳过已有道路，保持原有单格 API 兼容。
- `RoadNetwork.get_road_maturity(cell)` 是 0–1 成熟度入口。空地、建筑及存活资源占用格返回 0，未成熟道路按有效流量除以阈值计算，成熟道路返回 1。工人按空地代价 8 经过未成熟道路，经过成熟道路的代价为 1。
- 原移动倍率为平地和未成熟道路 1.0×、成熟道路 1.2×。现按工人当前出发格计算 `1.0 + maturity`，基础 80 px/s。成熟度为 0%、50%、100% 时分别是 80、120、160 px/s。行走动画按相同倍率累计帧时间，成熟度变化时保留动画相位。
- 未成熟道路用现有 `road_tile.png`，透明度等于成熟度。前 50% 用泥色，之后逐步接近原石路颜色。两阶段当前共用一张贴图，所以在同一个精灵上混合颜色即可。对应 Godot 文档为 `classes/class_canvasitem.rst` 的 `modulate`。
- 抵达时即时刷新当前格。即使无人继续抵达，工人管理器仍每 0.5 秒复用现有更新节拍，只检查有样本的格子。样本过期时透明度和移动加成同步降低，最后一个样本失效时移除视觉。建筑覆盖立即屏蔽加成，并在下一次更新清理该格流量和视觉。
- 第 10 次有效抵达尝试形成实体道路。占格成功后清除未成熟视觉和样本，只发出一次 `road_built`，由主场景登记为 `main.road.<x>_<y>` 并保存。成熟道路在之后的流量更新中持续保留。窗口样本和未成熟视觉是临时状态。见 [存档边界](../rule/save-persistence.md)。

## 维护注意点

- 旧档可能同时登记小树和道路。恢复时先还原道路，再同步资源占地，保留被覆盖的原路记录。存活资源会阻断通行、扩路和加速，采空后原路重新生效。若调整初始化顺序，需复跑重合档用例。
- 旧专题曾提出使用固定 60 秒区间统一清除未成熟道路。当前已按原有滚动窗口实施，后续如果改变窗口规则，需要重新核对流量、透明度及速度三处行为。
- `_candidate_cells` 和 `_claimed_cells` 为现存快照及存档字段。道路形成由有效抵达直接触发。
- `get_road_count()` 当前返回道路图层子节点数，其中包括未成熟视觉。需要实体道路判定时使用 `has_road(cell)`。
- `resolve()` 和 `resolve_mud()` 仍使用同一张 `road_tile.png`。五片 autotile 常量与位掩码表保留在源码中，当前解析路径未使用它们。

## 验证记录

Godot `4.7.1.rc1.mono.official.17e2686e0`。以下命令从项目根目录执行。

```powershell
$godot = 'C:/Dev/etc/Godot_v4.7.1-rc1_mono_win64/Godot_v4.7.1-rc1_mono_win64_console.exe'
& $godot --headless --path (Get-Location).Path --script res://src/main.gd --check-only
& $godot --headless --path (Get-Location).Path --script res://tools/smoke_worker_speed.gd --check-only
& $godot --headless --path (Get-Location).Path --script res://tools/smoke_worker_speed.gd --quit-after 120
```

- 两个解析检查退出码为 0。速度脚本退出码为 0，25 个检查通过，覆盖 0%、50%、100% 的位移与动画、透明度、过期回落、成熟后保持占格、覆盖、出生和拖拽。
- 执行速度脚本时已有进程监听 9090，脚本的 MCP 自动加载报端口占用。上述断言在独立场景树中执行。正式入口的前台视觉和存档重启由主会话验收。
- 2026-12-10 路由引擎验证：通过 `--headless --check-only` 与 `smoke_worker_speed.gd`（0 failures），并通过独立单元测试验证了 A* 路由、BFS 拆除路由、曼哈顿吸附、预览对象池脱挂及批量修建与删除。
- 2026-12-12 在工程副本、独立 APPDATA 和 LOCALAPPDATA 中移除副本的 MCP 自动加载，运行 `tools/smoke_road_extension.gd`。通过 `Viewport.push_input()` 复现旧版误拾取，修复后 39 项检查全部通过，覆盖未成熟与实体起点、空地、动态绕障、水面、不可达、预览、取消、删除确认和重载。视口测试接口见 `classes/class_viewport.rst`。`src/main.gd` 解析通过，`smoke_worker_speed.gd` 与 `smoke_emerging_road_gait.gd` 均为零失败。实际前台与相机联调由主会话验收。
- ROAD-1212-BUILD 同一隔离用例改前 47 项中失败 3 项，改后全过。U 形旧路两端，扩路由绕行 14 步改为直走 8 步，只补 6 格，工人仍走 14 步。300×300 空图加 260 格长墙，连续 100 次跨图变更终点，单次查询 p50 / p95 由 68.998 / 81.548 毫秒降至 0.077 / 0.092 毫秒。仅统计查询，不含渲染和提交。
- TOWN-1212-8 在隔离副本运行 `smoke_road_extension.gd`，72 项全过，含 1×1、2×2、4×4 占地、旧预览失效、采空恢复、真实小树十次抵达和旧档重合。同步复跑资源碰撞 29 项、速度 29 项、步态 7 项、存档 135 项，全部通过。前台交互和画面由 09 验收。
