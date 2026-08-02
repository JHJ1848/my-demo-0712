# 道路系统：窗口流量与未成熟道路消散

## Owner 与边界

- `game-道路` 负责主场景道路的流量计数、未成熟视觉层、成熟实体道路和窗口结算规则。
- `RoadTrafficTracker` 只记录自主工人逐格抵达；`WorkerManager` 在工人真正抵达格子时提交一次计数；`RoadNetwork` 负责道路视觉、`BuildGrid` 占用和成熟道路 API；`main.gd` 负责把成熟道路登记进 `WorldElementRegistry`。
- 玩家不直接铺路或拆路。拖拽重定位、预览和 UI 操作不得制造道路流量；该边界来自 [emergent-town-simulation.md](../rule/emergent-town-simulation.md)。

## 当前已验证架构（2026-08-01，按当前工作树源码）

- `RoadNetwork.place_road(cell)` 通过 `BuildGrid.place(cell, Vector2i.ONE, {"kind": "road"})` 占用 1×1 格；`remove_road` 同时清理占用和实体道路容器。`_road_cells` 是已形成道路的唯一运行时集合（`src/world/road_network.gd:49-90`）。
- 未成熟道路不进入 `BuildGrid`：`_overlay_cells` 只保存一个带 mud/stone 两个 Sprite2D 的视觉容器和当前 traffic 数量（`src/world/road_network.gd:93-156`）。因此它不会获得已形成道路的寻路/移动语义。
- 当前透明度由窗口内计数直接映射：1–5 次为泥路 `alpha=count/5`；6–9 次为石路 `stone alpha=(count-5)/5`、泥路补余量；达到 10 次后 `WorkerManager` 调用 `place_road`、移除 overlay 并发出 `road_built`（`src/world/road_network.gd:117-123`、`src/world/worker_manager.gd:383-396`）。源码没有独立的 `formed` 或 `opacity` 字段；100% 形成态由 `_road_cells`/`BuildGrid` 占用表示。
- 当前计数器参数是 `WINDOW_SECONDS=60.0`、`TARGET_TRAFFIC=10`（`src/world/road_traffic_tracker.gd:3-4`）。每次抵达追加时间戳，再在下一次查询时移除早于 `elapsed - WINDOW_SECONDS` 的样本（`src/world/road_traffic_tracker.gd:63-74`）；这是一段滚动窗口，不是离散窗口结算。
- 工人当前只在抵达完成时调用 `record_arrival`；手动拖拽只调用 `set_worker_cell`（`src/world/worker_manager.gd:165-183`、`src/world/worker_manager.gd:383-396`）。已形成道路才降低寻路代价（`ROAD_COST=1`，空地 `OPEN_COST=8`）并提升行走速度；partial overlay 仍按空地处理（`src/world/worker_manager.gd:197-198`、`src/world/worker_manager.gd:741-777`）。
- 成熟道路通过 `road_built` 登记为 `main.road.<x>_<y>` 并即时保存；partial overlay、时间戳样本和透明度不进入注册表。现有统一存档边界见 [save-persistence.md](../rule/save-persistence.md) 和 `src/main.gd:890-903,1067-1070`。
- 当前 `resolve()`/`resolve_mud()` 实际返回 `road_tile.png`；文件仍保留五片 autotile 常量和 mask 表，但当前 resolve 路径没有消费它们（`src/world/road_network.gd:6-11,174-199,237-255`）。这是当前工作树的视觉实现事实，不属于本次消散规则的优化范围；后续任务需重新读取源码，不以旧 `main-scenario.md`/`history/road-autotile.md` 的 autotile 描述覆盖它。

## 不可违背的规则

- 自动消散只处理未成熟的 `_overlay_cells`；一旦道路达到 100%/实体形成态，未来任何窗口结算都不得调用 `remove_road` 或删除其注册表元素。
- 消散直接复用现有 60 秒流量窗口的结算：partial 在该窗口未达到成熟阈值 10 时清除；不得新增第二个 per-cell 闲置计时器，也不得让 partial 跨多个窗口累积成成熟道路。
- 结算应是一次性的状态转移，不按帧逐步降低 alpha。新窗口只有在再次发生自主抵达时才重新创建 partial overlay，以避免闪烁和无行为时的常驻稀疏道路。
- 成熟道路仍走现有 `road_built` → 注册表 → 即时保存链路；partial 清除不产生存档删除事务，因为它从未登记为世界元素。

## 已验证风险

- 当前滚动窗口没有结算回调或周期检查。一个 1–9 次的 partial 在没有下一次抵达时不会触发 `remove_road_overlay`，可能无限残留；若很久后再次抵达，滚动样本还会让透明度突然回退。
- 成熟阈值在 tracker 中定义为 `TARGET_TRAFFIC`，但 `WorkerManager` 又硬编码 `traffic >= 10`；后续修改数值可能造成计数、透明度和形成判定分叉。
- `_candidate_cells`/`_claimed_cells` 仍被 tracker 快照和存档使用，但当前 `WorkerManager` 已直接按返回计数形成道路，源码检索未发现当前消费队列的调用；不要把旧候选队列当作窗口结算机制。
- `RoadNetwork.has_any_stone_road` 目前没有调用方；寻路和速度只认 `has_road`。`main.gd.get_road_count()` 以 `road_layer.get_child_count()` 计数，partial overlay 也会被统计为道路节点（`src/main.gd:2989-2991`）。
- 当前工作树另有显式建筑放置覆盖道路的路径（`src/main.gd:1798-1804`）；这是玩家建筑事务，不属于窗口自动消散，但后续验收需与“成熟道路不因窗口结算消失”区分。

## 下一步实现提案（未实施，P0）

1. 在 `RoadTrafficTracker` 内以现有 `WINDOW_SECONDS` 推导一个全局 `window_index` 和当前窗口计数；由 `WorkerManager._process` 在同一窗口边界调用一次 `settle_if_due`。这只是现有流量窗口的结算点，不增加第二个 Timer 或每格闲置时钟；窗口采用半开区间 `[n×60,(n+1)×60)`。
2. 让结算返回上一窗口的 per-cell 使用量，并由 `WorkerManager`/`RoadNetwork` 只遍历 partial overlay：`count < TARGET_TRAFFIC` → 一次 `remove_road_overlay`；`count >= TARGET_TRAFFIC` → 走现有形成路径。遍历 `_road_cells` 时直接跳过，确保 100% 道路永不自动消散。
3. 保留当前“第 10 次抵达立即形成”行为；结算只负责清理未达 10 的 partial，避免把成熟道路降级或在边界帧重复创建/删除。透明度只在抵达时更新，结算时整块移除，不做逐帧淡出。
4. 把成熟阈值从 tracker 暴露给 WorkerManager，移除形成路径中的重复字面量 `10`；不复活旧 candidate/claim 队列，也不引入跨窗口累计字段。partial 继续保持运行时临时状态，成熟道路继续按现有注册表规范保存。

## 后续验收标准

- 同一窗口 1–9 次抵达：partial alpha 与计数一致；窗口结算后 overlay、partial 视觉节点和其可走空地状态一次性清除。
- 无新抵达跨过一个或多个窗口：已有 partial 必须清除；不依赖下一次抵达才清除，也不出现每帧透明度抖动。
- 同一窗口第 10 次抵达：只形成一次实体道路，overlay 消失并登记保存；之后连续多个零流量窗口仍保留实体道路和 `BuildGrid` 占用。
- 两个格子分别验证，确认一个格子的失败窗口不会清除另一个格子；拖拽重定位仍不增加计数。
- 边界测试固定 `[n×60,(n+1)×60)` 归属，避免 60 秒边界重复计数或漏计；headless smoke 应覆盖 partial 清除、formed 永存和重启后实体道路恢复。

## 直接证据

- `DIRECT`: `src/world/road_network.gd`、`src/world/road_traffic_tracker.gd`、`src/world/worker_manager.gd`、`src/main.gd`、`src/world/build_grid.gd`。
- `DIRECT`: `docs/rule/emergent-town-simulation.md`、`docs/rule/save-persistence.md`、`docs/memory/main-scenario.md`、`docs/memory/core-building-loop.md`、`history/road-autotile.md`。
- Godot 版本检查：`4.7.1.rc1.mono.official.17e2686e0`；本次未执行代码修改或提交。
