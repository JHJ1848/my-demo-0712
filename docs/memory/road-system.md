# 道路系统：窗口流量、成熟度与移动加成

## 专题边界

- `game-道路` 负责主场景道路流量、未成熟道路视觉、成熟占格及移动加成。实际抵达由 `WorkerManager` 提交，`RoadTrafficTracker` 维护流量，`RoadNetwork` 管理道路状态，`main.gd` 管理世界元素登记和保存。
- 玩家通过放置建筑影响路线，工人自主踏出道路。拖拽、预览、出生和存档恢复仅改变位置或显示，不能产生踏步流量。见 [自主小镇模拟](../rule/emergent-town-simulation.md)。

## 已实施行为（2026-11-12）

- `RoadTrafficTracker` 保留 60 秒滚动窗口和 10 次成熟阈值。只有自主踏入空格才加入该格的流量样本。真实踏步仍计入 `total_steps`，包括走过成熟道路。恰好 60 秒的样本仍有效。
- `RoadNetwork.get_road_maturity(cell)` 是 0–1 成熟度入口。空地和建筑占用格返回 0，未成熟道路按有效流量除以阈值计算，成熟道路返回 1。未成熟道路仍按空地寻路，寻路代价为 8。成熟道路寻路代价为 1。
- 原移动倍率为平地和未成熟道路 1.0×、成熟道路 1.2×。现按工人当前出发格计算 `1.0 + maturity`，基础 80 px/s。成熟度为 0%、50%、100% 时分别是 80、120、160 px/s。行走动画按相同倍率累计帧时间，成熟度变化时保留动画相位。
- 未成熟道路用现有 `road_tile.png`，透明度等于成熟度。前 50% 用泥色，之后逐步接近原石路颜色。两阶段当前共用一张贴图，所以在同一个精灵上混合颜色即可。对应 Godot 文档为 `classes/class_canvasitem.rst` 的 `modulate`。
- 抵达时即时刷新当前格。即使无人继续抵达，工人管理器仍每 0.5 秒复用现有更新节拍，只检查有样本的格子。样本过期时透明度和移动加成同步降低，最后一个样本失效时移除视觉。建筑覆盖立即屏蔽加成，并在下一次更新清理该格流量和视觉。
- 第 10 次有效抵达尝试形成实体道路。占格成功后清除未成熟视觉和样本，只发出一次 `road_built`，由主场景登记为 `main.road.<x>_<y>` 并保存。成熟道路在之后的流量更新中持续保留。窗口样本和未成熟视觉是临时状态。见 [存档边界](../rule/save-persistence.md)。

## 维护注意点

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
