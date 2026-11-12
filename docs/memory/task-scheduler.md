# 任务队列与工人自动分配

## Owner

`game-任务队列` owns 工人任务队列（TaskScheduler）、派遣节流、自动分配闸门条件的决策与变更记录。
边界交接：工位注册与生产结算归 `game-核心流程`（core-building-loop.md）；道路涌现归 `game-道路`（road-system.md）；自动采集标记的库存滞回参数归 `game-游戏数值机制`（game-numbers.md）。

## 架构总览（2026-11-12 更新）

工人任务系统是**字典队列 + 脏标记节流轮询**，不是纯信号驱动，main.gd 不持有任何任务队列：

- `src/world/task_scheduler.gd`（`class_name TaskScheduler`，RefCounted）
  - `_tasks: Dictionary`，task_id → `{id, type, target_id, max_workers, assigned_workers[], extra, queued_at}`（task_scheduler.gd:12、:29-39）。
  - task_id 语义化且**天然去重**：`supply_<kitchen>`、`gather_<node>`、`construct_<placement>`，同 id 重复 `queue_task` 不入队（:30）。
  - `assign_tasks` 按策略排队，每个工人接受一项任务。试派失败会释放当前认领，当前轮继续派下一个可用任务。`0` 暂停，只有 `gather` 可以用 `-1` 表示无限名额。
  - 策略可插拔：`STRATEGY_PRIORITY`（默认）/ `STRATEGY_RANDOM`（:4-26）。
- `src/world/task_strategy_priority.gd`：优先级 supply=1 > construct_build=2 > construct_haul=3 > gather=4。采集按实时库存缺口从大到小、现存库存从低到高、到基地的曼哈顿距离从近到远、节点 ID 排序。其他类型同级按 `queued_at` FIFO。
- `src/world/worker_manager.gd`：
  - 派遣泵：外部调用 `mark_dispatch_pending()` 置脏。每 `DISPATCH_INTERVAL = 0.5s` 复评待建工地、队列和缺粮厨房。
  - 动态调速：每轮按建造状态改写任务 `type`/`max_workers`——材料齐转 `construct_build`、无材料需求 `max_workers=0` 暂停派人（:1128-1140）；清理标记已消失的 gather 任务（:1104-1107）。
  - 认领登记簿：`_kitchen_tasks` / `_claimed_fruit_trees` / `_claimed_resource_nodes` / `_claimed_construction_sites` / `_claimed_material_haulers`（:25-30），释放与认领对称。
  - 工位补位**不走任务队列**：`_refresh_assignments()`（:636-684）独立即时补位，每帧 `_sync_all_worksite_presence()` 扫描回写 `assigned_workers`（:386-398）。
- `src/world/auto_gather_coordinator.gd` 通过 `ResourceNodeService` 为每个稀缺种类选择最近有余量的资源点。同距按节点 ID 排序。默认库存 `<30` 开始、`>=120` 停止，手动标记可与自动标记同时存在。两种标记都通过同一条派工流程且每点不限人数。
- 修路**无任务**：踩踏流量涌现，`RoadTrafficTracker` 60s 窗口 ≥10 次成路（road-system.md 为准）。

## 限制自动分配的闸门条件

改任务分配行为前先核对这份清单（全部位于 worker_manager.gd，除注明外）：

1. 派遣节流：脏标记 + 0.5s 轮询（:281-284）。
2. 空闲判定（候选池）：`worksite_id == -1` ∧ 非拖拽 ∧ `task_state == "worksite"` ∧ 无 cargo（:1142-1146）。
3. 岗位上限：补位不超过 `required_workers`（:670-672）；手动指派同限（:1074-1075）。
4. 岗位冷却：停产建筑白站 10s 自行离岗，该工位 15s 自动分配冷却（:294-303、:673-674）。
5. 入口可达性：入口格不可走则零分配，不绕路（:659-661，规则见 emergent-town-simulation.md）。
6. 任务并发上限：每厨房供果 1、每工地施工/运料 2、每个采集点无限名额。断料、不可达冷却等情况仍用 `max_workers=0` 暂停。
7. 材料冷却：取料失败 3s `_construction_material_cooldowns`（:886、:1195-1197）。
8. 厨房去重：`_kitchen_tasks` 占位锁，一厨房一条供给任务（:253-256）。
9. 距离过滤：仅厨房果树有 `FRUIT_SEARCH_RANGE_CELLS = 48` 半径（:9、:1161），找不到即取消防死循环；标记资源走最近可用节点，无硬上限。
10. 任务存活校验：标记消失/provider 失效/建造停止的任务每轮清理或取消（:1104-1126）。
11. 产出饱和滞回（2026-08-02 新增）：任一产出资源库存 >= `PRODUCTION_SATURATION_HIGH`(120) 即饱和——工位停止自动补员、在岗工人白站 10s 自行离岗；库存 < `PRODUCTION_SATURATION_LOW`(30) 才恢复（`_update_resource_saturation` / `_is_output_saturated`）。补员顺序按"最稀缺产出库存"升序（`_scarcest_output_stock`），同级按 placement_id。手动派遣（preferred_worksite_id）不受饱和闸门限制。
12. 缺料停产与防全员洗牌闸门（2026-11-08 新增）：非厨房建筑若缺少运行原料且全局仓库不足以支撑消耗，自动补员跳过该缺料工位；在岗工人站定入口后若遇缺料停产 3.0s 快速离岗回广场（气泡"缺少原料，先去干别的活咯。"），工位冷却 15s；`_refresh_assignments()` 优先保留已在岗且工位正常的工人，杜绝全局重排洗牌震荡；全局资源进账解除缺料时 0.5s 周期自动触发回填。
13. 工地建材短缺与暂停派单闸门（2026-11-08 新增）：工地在材料未齐时，若仓库无任何所需建材或在冷却期，`t["max_workers"] = 0` 暂停派搬运工，把工人槽位让给采集砍树；取货点统一为广场中心，原地取料为空立即设 3s 冷却并退出，杜绝原地刷单；建材入库后 0.5s 周期复评自动恢复搬运派单。
14. 不可达目标冷却：寻路失败立即释放认领，并暂停该任务 5s。同轮其他工人跳过该任务，当前工人继续尝试下一任务，冷却结束后按任务类型恢复名额。
15. 建筑四周外圈完整入口遍历（2026-11-08 新增）：`get_construction_entry_cell` 顺时针遍历四周完整紧邻外圈，优先返回可行走格，杜绝角点不可走导致的假不可达。
16. 食物 `<30` 时，已完工且入口可达的厨房优先填补正常岗位。先用空闲工人，仍有空缺时才从产出库存较高的普通工位借人，跳过拖拽、显式岗位偏好和携货人员。缺果时保留低粮厨房工位。没有空闲工人时，厨房最多派一名本岗厨工取果并返岗，供料沿用厨房输入库存。

## Main 与 HUD 接入

main.gd 只做事件入口与服务回调，无队列数据结构：

- 事件驱动（main.gd 主动调 WorkerManager）：`mark_dispatch_pending()`、`add_construction_task`（放置 :2056 / 读档 :1043）、`cancel_marked_resource_task`、`assign_worker_to_worksite`（拖放 :562）、`refresh_assignments`、`request_kitchen_supply`（:756）。
- 拉取式服务（WorkerManager 调 main.gd）：`find_nearest_marked_resource`、`harvest_marked_resource`、`find_nearest_fruit_tree`、`get_construction_status`（:2224）、`pickup_construction_material`（:2269）、`deliver_construction_material`、`refund_construction_material`、`advance_building_construction`。
- 手动标记不受库存滞回影响：只有 `gather_mark_auto=true` 的标记会被自动取消（main.gd:1726）。
- 持久化约定：任务/运输状态**不持久化**，读档统一归为空闲（main.gd:996 注释）；存档恢复时对 `is_constructing` 建筑重新 `add_construction_task`。
- Main 创建并连接 `AutoGatherCoordinator` 后调用 `WorkerManager.set_auto_gather_coordinator(coordinator: AutoGatherCoordinator)`，派工由此读取 `get_stock_target(resource_key: String) -> int`。没有绑定时按实时库存、距离、ID 排序。
- `AutoGatherCoordinator.is_enabled() -> bool` 读取当前开关。`set_required_stock(goals: Dictionary) -> void` 整体替换现有资源键的建材最低库存目标。触发点为 `max(30, goal)`，停止点为 `max(120, goal)`，传 `{}` 恢复原阈值。相同目标重复设置无需重评。
- 读档先恢复注册表和经济，读取已保存的自动采集开关后调用 `set_enabled(...)`，再对恢复后的经济库存调用首次 `apply_snapshot(snapshot)`。开启时首次快照把已有自动标记纳入滞回，在上限及以上的标记立即撤掉。关闭时首次快照清掉加载后才出现的旧自动标记，已有手动标记继续有效。运行期间关闭或达到上限后，已采出的在途货物照常入库。
- HUD 可以用 `WorkerManager.get_worker_ids() -> Array` 依登记顺序枚举，再用 `get_worker_snapshot(worker_id: String, include_route: bool = true) -> Dictionary`。每次刷新传 `false` 避免复制路线。读取 `task_state`、`target_cell`、`resource_node_id`、`kitchen_id`、`construction_placement_id`、`worksite_id` 和 `at_worksite` 可区分临时任务、前往岗位、实际到岗和闲置。

## 优化 / 改动记录

按时间倒序追加，每条记：改动点、文件:行号、验证证据（smoke 脚本 / 截图 / 退出码）。

- （2026-11-12）修复厨房卸货完成时的认领泄漏。`worker_manager.gd` 的 `_process` 保留路线结束后的 `unloading` 状态，由 `_advance_kitchen_task` 在卸货计时到期后释放厨房与果树认领。旧烟测复现 11 项失败，其中夹具的厨房未完工、未等真实派工且写死单果产出。重建为两座完工并实际到岗的厨房，调用真实经济结算，等待 `SceneTree.process_frame` 驱动派工和移动，按调度结果捕获实际运果人，产出按当前配方断言。取消回树夹具保留正数余量，因为全采空会注销果树。独立 `%APPDATA%`、`%LOCALAPPDATA%` 下按序运行 Godot 4.7.1 RC1 三组，`smoke_kitchen_fruit_flow.gd`（`--fixed-fps 60`）34 项、`smoke_town_task_priority.gd` 24 项、`smoke_town_automation.gd` 44 项通过，均退出 0。厨房烟测仍打印基线已有的退出清理告警。
- （2026-11-12）实现采集不限人数、库存缺口与基地距离排序、建材库存目标、旧自动标记校准、缺粮厨房优先补员与全员在岗时本岗供果。关键逻辑在 `worker_manager.gd` 的 `_staff_priority_kitchens`、`_run_task_scheduler`、`_pause_unreachable_task`，以及 `auto_gather_coordinator.gd` 的 `apply_snapshot` / `set_required_stock`。Godot 4.7.1 RC1 独立 `%APPDATA%`、`%LOCALAPPDATA%`，使用 `--headless --quit-after 240 --script` 跑 `smoke_marked_resource_collection.gd`、`smoke_town_task_priority.gd`、`smoke_worksite_saturation.gd`，三组断言均通过且退出 0。
  复跑定位：自动采集派工前，worker-1 至 worker-6 都已空手、`task_state=worksite`、`worksite_id=-1`。煤库存升越 120 触发工位刷新，解除夹具给其余四人设置的虚拟工位，实际派出了 10 人。六人夹具改为先移除其余工人及精灵。隔离用户目录下 `--quit-after 1800` 连跑三次，六人自动认领断言及全组均通过，退出码均为 0。引擎退出时仍打印对象与资源清理告警。
- （2026-11-08）根治工人闲置不工作与建筑门口来回走动死循环全链路 6 大根因：
  1) 修正 TaskScheduler 调度契约（src/world/task_scheduler.gd:79, 90）：将 `max_workers <= 0` 误判为无限人数修正为严格正数且未满判定，建立 `max_workers == 0` 严格暂停派单契约。
  2) 修复空闲游走越权（src/world/worker_manager.gd:520）：`_trigger_random_idle_wander_and_chat` 严格过滤 `worksite_id == -1`，游走标记 `idle_wander` 并在结束时调 `mark_dispatch_pending()`，杜绝在岗工人脱岗游走。
  3) 修复赴岗半路超时折返与全员洗牌震荡（src/world/worker_manager.gd:304-325, 715-770）：仅当抵达工位入口站定后未运转才计入停产闲置，赶路途中绝不累计 idle_time；新增缺料停产 3.0s 离岗回广场与 `_refresh_assignments` 优先保留原在岗工人，避免全局洗牌震荡。
  4) 修复缺料工地饿死采集任务与原地折返死锁（src/world/worker_manager.gd:1200-1235, 1285-1330）：工地在全局仓库无建材或在材料冷却期时立即置 `max_workers = 0`，将空闲工人让渡给采伐任务；统一取料点，原地取空立即记录 3.0s 冷却并退出；`_finish_kitchen_task` 补齐 `mark_dispatch_pending()`，周期复评保持派遣泵连续。
  5) 修复工地槽位泄漏与误删（src/world/worker_manager.gd:1030-1045, 1150-1175）：手动拖拽工人进工位时妥善清理 `construction_placement_id`；`_finish_construction_task` 仅在工地完工或不存在时才销毁任务，未完工单人退出仅 `unassign_worker`；`_target_cell` 补充 `returning` 厨房入口分支，路径耗尽妥善退回与入库。
  6) 修复不可达队首阻塞与外圈入口遍历（src/world/worker_manager.gd:775-795, 1240-1340）：`get_construction_entry_cell` 顺时针遍历四周外圈紧邻格；寻路不可达时记录 5.0s 不可达冷却，调度器在冷却期内跳过派单，彻底杜绝队首阻塞。
  7) 协作预留与降耗：`register_worker` 扩展 `initial_cell` 默认参数；新增 `relocate_worksite` 原地迁移入口接口；`_sync_all_worksite_presence` 状态向量缓存降耗。
  验证：无头运行 `tools/smoke_marked_resource_collection.gd` 全部 PASS（退出码 0）；`tools/smoke_worksite_saturation.gd` 全部 PASS（退出码 0）。
- （2026-08-02）建立本专题文档。基线核实：TaskScheduler 队列机制、十大闸门、main.gd 接口面如上三节；同期完成信息层状态框锚点统一（animated_building_sprite.gd / worksite_status_plate.gd，烟测 `tools/smoke_status_overlay_anchor.gd` PASS）。
- （2026-08-02）修复"工人不采集已标记资源点"：`_fruit_tree_provider` 注入的是 main.gd（main.gd:755），而调度器在 worker_manager.gd:1115 要求 provider 有 `marked_ids()`、:1192 要求 `get_node()`，main.gd 两者都缺 → `has_method` 静默为 false，gather 任务从未入队。修复：main.gd 新增 `marked_ids()` / `get_resource_node()` 两个委托方法（find_nearest_marked_resource 旁，转发 `_resource_nodes`）。教训：①`has_method` 防御式检查会把接口缺失变成静默故障，provider 接口变更必须同步全实现；②委托方法命名不得遮蔽 Node 原生方法（首版 `get_node` 直接导致脚本解析失败）。同时重写过时烟测 `tools/smoke_marked_resource_collection.gd`（旧版调用已删除的 `assign_marked_resource_tasks`，失效后未能拦截本次回归）。
- （2026-08-02）新增"产出饱和闸门 + 稀缺优先补员"（worker_manager.gd）：`PRODUCTION_SATURATION_LOW=30 / HIGH=120` 滞回（与 AUTO_GATHER 同数值语言）；`_update_resource_saturation()` 随 `_refresh_assignments()` 和 0.5s 派遣泵重估；`_refresh_assignments()` 补员按 `_scarcest_output_stock()` 升序、跳过饱和工位；在岗工人对饱和产出视同停产，白站 10s 自行离岗（气泡"产出堆满了，先回广场咯。"）。手动派遣（preferred_worksite_id）不受闸门限制。验证：`tools/smoke_worksite_saturation.gd` 全新烟测 10 项全过（稀缺排序/滞回带/饱和停派/在岗离岗回填）；`tools/smoke_marked_resource_collection.gd` 全过。烟测 fixture 注意事项：①开局工人数随版本变化（当时已 10 人），排除干扰须动态遍历 `_workers`；②AutoGatherCoordinator 的滞回状态会在夹具清空注册表后重标记夹具资源点，须 `set_enabled(false)`；③多工人会堆满单节点上限（gather max=3），"认领清空"不等于"全部采完"，完成条件须判节点余量+工人空手；④从 `_workers` 抹人时必须一并释放精灵，否则 main.gd:3232 悬停拾取对孤儿精灵取快照报 `cell` 键错误。

## Active Risks

- 标记资源点后每秒一次的卡顿，根因未确认（2026-08-01 记于 core-building-loop.md「工人视觉与空闲行为」节）。排查方向：0.5s 派遣泵 × `find_nearest_marked_resource` 全表扫描 × 每帧 `_sync_all_worksite_presence` 的叠加。
- `_sync_all_worksite_presence()` 每帧全量扫描 `_workers`（worker_manager.gd:386-398），工人数增长后是已知潜在热点。
- 任务队列不持久化是刻意约定；若未来需要在途任务存档恢复，需同步改 main.gd:996 约定与本篇记录。
- 悬停拾取启动竞态（2026-08-02 观察）：场景首帧若鼠标悬停在角色精灵上，main.gd:3232 可能对尚未注册进 `_workers` 的精灵取快照报 `cell` 键错误。真实游戏中仅开局瞬间可能触发，尚未修复。
- 采集不限人数时，同轮空闲工人可以全部认领排名第一的采集点。每轮根据库存重排，较低优先级的采集点等待新一轮可用工人。
