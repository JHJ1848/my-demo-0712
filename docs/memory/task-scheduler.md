# 任务队列与工人自动分配

## Owner

`game-任务队列` owns 工人任务队列（TaskScheduler）、派遣节流、自动分配闸门条件的决策与变更记录。
边界交接：工位注册与生产结算归 `game-核心流程`（core-building-loop.md）；道路涌现归 `game-道路`（road-system.md）；自动采集标记的库存滞回参数归 `game-游戏数值机制`（game-numbers.md）。

## 架构总览（2026-08-02 核实）

工人任务系统是**字典队列 + 脏标记节流轮询**，不是纯信号驱动，main.gd 不持有任何任务队列：

- `src/world/task_scheduler.gd`（`class_name TaskScheduler`，RefCounted）
  - `_tasks: Dictionary`，task_id → `{id, type, target_id, max_workers, assigned_workers[], extra, queued_at}`（task_scheduler.gd:12、:29-39）。
  - task_id 语义化且**天然去重**：`supply_<kitchen>`、`gather_<node>`、`construct_<placement>`，同 id 重复 `queue_task` 不入队（:30）。
  - `assign_tasks(idle_workers)`：过滤 `assigned < max_workers` 的任务 → 策略排序 → 一工人领一任务双重循环（:70-101）。
  - 策略可插拔：`STRATEGY_PRIORITY`（默认）/ `STRATEGY_RANDOM`（:4-26）。
- `src/world/task_strategy_priority.gd`：优先级 supply=1 > construct_build=2 > construct_haul=3 > gather=4，同级按 `queued_at` FIFO（:4-19）。
- `src/world/worker_manager.gd`：
  - 派遣泵：外部只调 `mark_dispatch_pending()` 置脏（:262-264）；`_process` 每 `DISPATCH_INTERVAL = 0.5s` 且脏位置位才跑 `_run_task_scheduler()`（:277-284），每轮结束再置脏形成连续泵送（:1154）。
  - 动态调速：每轮按建造状态改写任务 `type`/`max_workers`——材料齐转 `construct_build`、无材料需求 `max_workers=0` 暂停派人（:1128-1140）；清理标记已消失的 gather 任务（:1104-1107）。
  - 认领登记簿：`_kitchen_tasks` / `_claimed_fruit_trees` / `_claimed_resource_nodes` / `_claimed_construction_sites` / `_claimed_material_haulers`（:25-30），释放与认领对称。
  - 工位补位**不走任务队列**：`_refresh_assignments()`（:636-684）独立即时补位，每帧 `_sync_all_worksite_presence()` 扫描回写 `assigned_workers`（:386-398）。
- `src/world/auto_gather_coordinator.gd`：纯决策器，只管按库存滞回（低 30 / 高 120）标记/取消资源点，不碰工人；限流在 WorkerManager 侧（每标记节点 `gather` 任务 max_workers=3，worker_manager.gd:1110）。
- 修路**无任务**：踩踏流量涌现，`RoadTrafficTracker` 60s 窗口 ≥10 次成路（road-system.md 为准）。

## 限制自动分配的闸门条件（2026-08-02 核实）

改任务分配行为前先核对这份清单（全部位于 worker_manager.gd，除注明外）：

1. 派遣节流：脏标记 + 0.5s 轮询（:281-284）。
2. 空闲判定（候选池）：`worksite_id == -1` ∧ 非拖拽 ∧ `task_state == "worksite"` ∧ 无 cargo（:1142-1146）。
3. 岗位上限：补位不超过 `required_workers`（:670-672）；手动指派同限（:1074-1075）。
4. 岗位冷却：停产建筑白站 10s 自行离岗，该工位 15s 自动分配冷却（:294-303、:673-674）。
5. 入口可达性：入口格不可走则零分配，不绕路（:659-661，规则见 emergent-town-simulation.md）。
6. 任务并发上限：supply=1、construct=2、gather=3；断料时 `max_workers=0` 暂停（:255、:273、:1110、:1135-1140）。
7. 材料冷却：取料失败 3s `_construction_material_cooldowns`（:886、:1195-1197）。
8. 厨房去重：`_kitchen_tasks` 占位锁，一厨房一条供给任务（:253-256）。
9. 距离过滤：仅厨房果树有 `FRUIT_SEARCH_RANGE_CELLS = 48` 半径（:9、:1161），找不到即取消防死循环；标记资源走最近可用节点，无硬上限。
10. 任务存活校验：标记消失/provider 失效/建造停止的任务每轮清理或取消（:1104-1126）。
11. 产出饱和滞回（2026-08-02 新增）：任一产出资源库存 >= `PRODUCTION_SATURATION_HIGH`(120) 即饱和——工位停止自动补员、在岗工人白站 10s 自行离岗；库存 < `PRODUCTION_SATURATION_LOW`(30) 才恢复（`_update_resource_saturation` / `_is_output_saturated`）。补员顺序按"最稀缺产出库存"升序（`_scarcest_output_stock`），同级按 placement_id。手动派遣（preferred_worksite_id）不受饱和闸门限制。

## main.gd 接口面（2026-08-02 核实）

main.gd 只做事件入口与服务回调，无队列数据结构：

- 事件驱动（main.gd 主动调 WorkerManager）：`mark_dispatch_pending()`、`add_construction_task`（放置 :2056 / 读档 :1043）、`cancel_marked_resource_task`、`assign_worker_to_worksite`（拖放 :562）、`refresh_assignments`、`request_kitchen_supply`（:756）。
- 拉取式服务（WorkerManager 调 main.gd）：`find_nearest_marked_resource`、`harvest_marked_resource`、`find_nearest_fruit_tree`、`get_construction_status`（:2224）、`pickup_construction_material`（:2269）、`deliver_construction_material`、`refund_construction_material`、`advance_building_construction`。
- 手动标记不受库存滞回影响：只有 `gather_mark_auto=true` 的标记会被自动取消（main.gd:1726）。
- 持久化约定：任务/运输状态**不持久化**，读档统一归为空闲（main.gd:996 注释）；存档恢复时对 `is_constructing` 建筑重新 `add_construction_task`。

## 优化 / 改动记录

按时间倒序追加，每条记：改动点、文件:行号、验证证据（smoke 脚本 / 截图 / 退出码）。

- （2026-08-02）建立本专题文档。基线核实：TaskScheduler 队列机制、十大闸门、main.gd 接口面如上三节；同期完成信息层状态框锚点统一（animated_building_sprite.gd / worksite_status_plate.gd，烟测 `tools/smoke_status_overlay_anchor.gd` PASS）。
- （2026-08-02）修复"工人不采集已标记资源点"：`_fruit_tree_provider` 注入的是 main.gd（main.gd:755），而调度器在 worker_manager.gd:1115 要求 provider 有 `marked_ids()`、:1192 要求 `get_node()`，main.gd 两者都缺 → `has_method` 静默为 false，gather 任务从未入队。修复：main.gd 新增 `marked_ids()` / `get_resource_node()` 两个委托方法（find_nearest_marked_resource 旁，转发 `_resource_nodes`）。教训：①`has_method` 防御式检查会把接口缺失变成静默故障，provider 接口变更必须同步全实现；②委托方法命名不得遮蔽 Node 原生方法（首版 `get_node` 直接导致脚本解析失败）。同时重写过时烟测 `tools/smoke_marked_resource_collection.gd`（旧版调用已删除的 `assign_marked_resource_tasks`，失效后未能拦截本次回归）。
- （2026-08-02）新增"产出饱和闸门 + 稀缺优先补员"（worker_manager.gd）：`PRODUCTION_SATURATION_LOW=30 / HIGH=120` 滞回（与 AUTO_GATHER 同数值语言）；`_update_resource_saturation()` 随 `_refresh_assignments()` 和 0.5s 派遣泵重估；`_refresh_assignments()` 补员按 `_scarcest_output_stock()` 升序、跳过饱和工位；在岗工人对饱和产出视同停产，白站 10s 自行离岗（气泡"产出堆满了，先回广场咯。"）。手动派遣（preferred_worksite_id）不受闸门限制。验证：`tools/smoke_worksite_saturation.gd` 全新烟测 10 项全过（稀缺排序/滞回带/饱和停派/在岗离岗回填）；`tools/smoke_marked_resource_collection.gd` 全过。烟测 fixture 注意事项：①开局工人数随版本变化（当时已 10 人），排除干扰须动态遍历 `_workers`；②AutoGatherCoordinator 的滞回状态会在夹具清空注册表后重标记夹具资源点，须 `set_enabled(false)`；③多工人会堆满单节点上限（gather max=3），"认领清空"不等于"全部采完"，完成条件须判节点余量+工人空手；④从 `_workers` 抹人时必须一并释放精灵，否则 main.gd:3232 悬停拾取对孤儿精灵取快照报 `cell` 键错误。

## Active Risks

- 标记资源点后每秒一次的卡顿，根因未确认（2026-08-01 记于 core-building-loop.md「工人视觉与空闲行为」节）。排查方向：0.5s 派遣泵 × `find_nearest_marked_resource` 全表扫描 × 每帧 `_sync_all_worksite_presence` 的叠加。
- `_sync_all_worksite_presence()` 每帧全量扫描 `_workers`（worker_manager.gd:386-398），工人数增长后是已知潜在热点。
- 任务队列不持久化是刻意约定；若未来需要在途任务存档恢复，需同步改 main.gd:996 约定与本篇记录。
- 悬停拾取启动竞态（2026-08-02 观察）：场景首帧若鼠标悬停在角色精灵上，main.gd:3232 可能对尚未注册进 `_workers` 的精灵取快照报 `cell` 键错误。真实游戏中仅开局瞬间可能触发，尚未修复。
- `assign_tasks` 的"一工人领一任务"会让空闲工人先堆满排序最前任务的 `max_workers`（如 3 人全堆一个采集点），其余任务等下一轮；多标记点同时采集的启动延迟由此产生，如需更均匀的铺人策略可调整 TaskScheduler 分配顺序。
