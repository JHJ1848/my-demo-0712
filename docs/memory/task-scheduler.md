# 任务队列与工人自动分配

## Owner

`game-任务队列` 负责工人派工、工位认领、逐件采集、实物运输和移动步态。Main 注册资源点、工地与生产工位，经济层维护各处库存并发布稀缺度，道路系统提供脚下成熟度。

## 当前派工方式

工人管理器每 0.5 个模拟秒复核现场。标记、工地登记、工位变更和任务完成会唤醒派工。空手且可派的工人通过 `_collect_jobs`、`_eligible_job` 和 `TaskScheduler.choose_candidate` 从同一批采集、加工、建造和运输候选中选择一项。确认已有工位也复用这些入口。持货者先交付。加工以工人实际到岗、厂内原料齐备为条件，一次生产周期结束后才重新参与派工。

- 默认采集、加工、建造和运输权重分别为 1、2、3 和 2.5。实际可走路线每 12 格权重减半，搬运包含到来源和到目的地两段。续作默认加 60%。目标资源偏好乘以 `1 + 3 × pressure`。工人从经济层已发布的 `get_scarcity_snapshot()` 读取小数压力，等待时间提高权重，已有认领降低权重。测试可用 `set_dispatch_seed` 重放。
- 工位需要可达的空闲站位。采集按剩余件数和已认领工人背包剩余容量派人。工地材料齐后派施工工人。原料与成品的取送订单均来自 `Economy.get_logistics_jobs()`。计算可领件数时，在来源的 `available` 扣除未取货量，在目的地的 `needed` 扣除全部待到货量。广场、注册仓库、生产建筑、升级住宅和负编号散料堆使用各自的实际取送位置。
- 先复核在途运单，再向空闲工人派单。去取货的工人可将订单补足至 20 件。新单按扣除两端预约后的余量和经济层的 `batch_ready`、`batch_min_amount` 判断。普通补料或成品低于批量时，余量连续稳定 8 个模拟秒便放行。已能开单但广场供给不足时，新单留 1 秒合并来货。能满足当趟实际缺口的急单和尾单直接派发。
- 工人在广场入口进入 `loading_at_plaza`，按“实际件数 ÷ 20”个模拟秒装货。此阶段只占预约。存档记录 `loading_elapsed`，读档续用剩余时间。完成取货后一次扣库、入包，并发出一次 `plaza_material_picked(at, amount, capacity)`。装货等待帧直接返回，沿用派工轮次复核数量，实际出库当帧再核对实时供需。
- 手动标记与内置自动采集共享采集状态。默认每 0.25 秒从资源点取一件，保留不足一件的模拟时间。同一帧可完成多个逐件事件。果树直供厨房也逐件采，已认领的果实与送往同一厨房的原料共用待到货量。采集期间使用待机姿势。
- 每件自然采出物通过 `register_collected_cargo` 计入全镇实物和收入。已有物资只在来源取货点调用 `take_logistics_goods`，到目的地才调用 `put_logistics_goods`。取消标记后已采出的货物继续送达。目的地拆除后载货工人改走广场，暂时断路时保留背包。
- `export_worker_logistics` 与 `restore_worker_logistics` 随工人记录保存、恢复尚未提货的预约与在途货物，包括数量、来源、目的地及可序列化的端点坐标。保存中途采集的背包后，恢复时先完成交付。旧档由 Main 用 `register_carried_goods` 补一次期初在途余额，再用 `restore_marked_delivery` 恢复返程。恢复本身不产生收入。
- 移动速度沿用出发格的成熟度倍率。动画按精灵实际脚下路面判断，默认连续进入两个相邻且成熟度至少为 0.5 的格子才跑，离开合格路面切回走，站定清空连续格计数并播放待机。步相按实际位移推进。走 80 像素推进 14 帧，跑 160 像素推进 105 帧，均为素材原速的 1.75 倍。工人走跑均静音，闲聊与广场装货各自保留空间音效。
- HUD 可用 `get_worker_ids()` 与 `get_worker_snapshot(worker_id, false)` 读取载货、任务、目标和实际到岗情况。`false` 省略路线复制。
- 工人与派工共用 `BuildGrid.find_worker_path` 的四邻接导航图。进入道路花 1，进入空地花 8。建筑、道路放置和移除同步更新占地与路线版本。查询先检查起点能否走出，再从终点倒查，断路时双向缓存不可达结果。取消标记仍按活跃任务撤销认领。

跨专题的配置键、稀缺度与物流接口见[资源物流与调度约定](../change/core-building-loop/2026-12-02_资源物流与调度约定.md)。

## 优化 / 改动记录

按时间倒序追加，每条记：改动点、文件:行号、验证证据（smoke 脚本 / 截图 / 退出码）。

- （2026-12-02）修复交互后派工的多秒停顿。种子 1、11 人、第二栋住宅落下时，原 GDScript 堆对多个候选反复搜索，第三帧实测 2605.613 ms。`worker_navigation_grid.gd` 使用原生 AStarGrid2D 搜索，以横纵轴的道路分布计算代价下界；`worker_manager.gd` 用外围格距离下界裁去无法获选的查询。原 `profile_building_actions.gd` 在隔离用户目录连跑三次，第三帧为 6.767、5.811、5.678 ms。所有操作各观察三帧，跨三轮峰值 9.680 ms，搬迁峰值 8.694 ms，取消标记峰值 2.625 ms。额外铺一格道路后，住宅第三帧三轮为 7.186–10.208 ms。
- （同次验证）`profile_worker_routes.gd` 的 70/110/140 步首次寻路由 59.701/153.859/257.014 ms 降到 0.065/0.097/0.106 ms。四面封闭目标由 844.699 ms 降到 0.019 ms，打开一侧后路线恢复为 136 步。另测双向道路绕行、覆盖起点、先恢复占地再首查，以及 300 次固定种子混合地图采样，与原生保守估价的最低通行代价一致。调度、采集、物流、建造、站位、存读档和步态共 13 组烟测，754 条通过。引擎参数和进入格权重见只读官方文档 `classes/class_astargrid2d.rst`。

- （2026-12-02）移除工人走跑的脚步声。原声来自 `worker_manager.gd` 的接地帧信号，经 Main 连到 `worker-sounds.gd`；道路落成仅登记和保存。已移除接地帧计算、信号、两段脚步音的预载及四个专用播放器。男女各四组方向的行走 PNG 每组均有 9 张不同像素帧。按[美术帧率约定](../rule/prerender-camera-light.md)，原速为 8 FPS，实测正式男女工人各走 80 像素均顺序推进 14 帧，倍率已达 1.75。`smoke_worker_idle_animation.gd` 173 项通过，含闲聊和装料分别触发自己的播放器。另跑 `smoke_worker_speed.gd`、`smoke_emerging_road_gait.gd`、`verify-worker-run.gd`、`smoke_unit_gather_and_haul.gd`，五组隔离无窗口回归均退出 0。同期 MCP 的 9090 端口已占用，烟测通过本地场景直接执行。

- （2026-12-02）修复已有运单只缩不增，以及在途补货期间重复派小单。四人处理增长至 20 木的同一订单，实际载量由 1、1、1、1、16 变为单趟 20。五人给一座锯木厂供料 60 秒，最终 11 趟各 10 木。`worker_manager.gd:273` 按到仓后的模拟时间装货，`worker_manager.gd:1576` 跟踪扣预约后的尾量。`smoke_unit_gather_and_haul.gd` 98 项通过，覆盖 23 件分成 20+3、装货中读档、音效事件计数、低帧率抵达和停产尾货。`smoke_foundation_loop.gd` 207 项通过，含矿井停止生产后运回 2 石及后续配方切换。

- （2026-12-02）采集、加工、施工和搬运共用比例派工。入口见 `worker_manager.gd:1662`，权重和抽样见 `task_scheduler.gd:17`。用同一种子抽取 12,000 次，四类分别获选 1,348、2,856、4,314 和 3,482 次。`smoke_weighted_dispatch.gd` 的 16 项检查覆盖实际工位、阻断绕路、有效认领和同一显示档内的小数压力。
- （2026-12-02）`worker_manager.gd:1158` 按采集时钟逐件入包，`worker_manager.gd:258` 在实际端点取送，`export_worker_logistics` 与 `restore_worker_logistics` 恢复预约和在途货。`smoke_unit_gather_and_haul.gd` 63 项通过，含两处各需 4 木时按 4+2 分配现有 6 木、分帧与合帧采集、断路后恢复配送、多种投入与产物、散料和拆除。`worker_manager.gd:720` 按脚下连续成熟路格切换步态。`smoke_emerging_road_gait.gd` 7 项与 `smoke_worker_speed.gd` 29 项通过，四档实测速度为 80、88、120、160 像素/秒，走跑步频保留 1.75 倍。上述四组及基础搬运、工位、厨房、标记采集和双外观跑步等七组回归均使用 Godot 4.7.1 RC1、独立用户目录和无窗口模式，退出码均为 0。

- （2026-11-29）工人工作态移至目标贴图中心靠下 2/3 处（不站在路上）。在 `worker_manager.gd` 引入 `WORK_SPOT_VERTICAL_RATIO := 2.0 / 3.0` 与 `_building_sprite_cache` / `_decoration_sprite_cache`，新增 `_get_work_visual_spot`、`_compute_sprite_work_anchor` 与 `_update_resting_visual_position`。工人抵达入口并进入生产值守（worksite）、施工（constructing_building）、采集（gathering_marked_resource / gathering）或厨房卸货（unloading）工作态时，平滑移至目标贴图可见区域水平中心、垂直 2/3 处（距底边 1/3），多人同目标对称微分散防重叠，渲染深度设为 `target_sprite.z_index + 1`；离岗或非工作态平滑走回逻辑格中心并恢复 `_apply_worker_render_depth`。保持 `worker["cell"]`、寻路及道路流量契约 100% 不变，零 `get_image()` 回读。Gate 3 驳回后二次修复：①重构工位同行判定，按各自 `other_standing` 统计真实在岗同伴，彻底根除多人同工位重叠；②累加 `walk_animation_time` 并回写 `_workers` 字典，根除平滑移动时的滑步与动画卡帧；③路径耗尽分支重新获取最新 `worker` 字典并守卫路线长度，防止误处理刚启程工人，并在 `_compute_sprite_work_anchor` 增加 `texture == null` 守卫防崩溃。Godot 4.7.1 RC1 `--check-only` 验证 `worker_manager.gd` 与 `main.gd` 均零错误退出 0。
- （2026-11-29）适配多格资源点（1×1 / 2×2 / 4×4）采集外围停靠。在 `worker_manager.gd:1567` 构造 `gather` 任务 `extra` 时解析并注入 `"footprint": node_footprint`（兼容数组 `[w, h]` 与缺省 `Vector2i.ONE`）；在 `_execute_task_assignment`（`:1673` 与 supply 分支 `:1655`）传入真实占格调用 `get_construction_entry_cell`，工人始终停靠在多格矩形四周相邻外围格，杜绝进入大树/大矿内部穿模。Godot 4.7.1 RC1 无头脚本解析与轻量调度回归退出码均为 0。
- （2026-11-29）修复木石采集提前入账、共享入口堵塞与工位空缺不补员。关键逻辑见 `worker_manager.gd` 的 `_can_enter_cell`、`_retry_marked_deliveries`、`_unload_marked_resource`、`_fill_worksite_vacancies`。Godot 4.7.1 RC1 隔离 `%APPDATA%` 和 `%LOCALAPPDATA%`，无窗口运行 `tools/smoke_foundation_haul.gd`，原逻辑复现 8 项失败，修复后 28 项通过并退出 0。用实际寻路、经济与派工验证断路等待、入口迁移、多人采尽 45 石、库存触顶取消后交付剩余货物、恢复在途货物、施工和加工厂补员。测试隔离了 Main 的资源节点和施工回调。引擎自加载的 9090 端口报告已占用，定向测试仍完成。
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
- 悬停拾取启动竞态（2026-08-02 观察）：场景首帧若鼠标悬停在角色精灵上，main.gd:3232 可能对尚未注册进 `_workers` 的精灵取快照报 `cell` 键错误。真实游戏中仅开局瞬间可能触发，尚未修复。
