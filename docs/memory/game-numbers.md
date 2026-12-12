# Game Numbers

## 功能与场景索引

<!-- project-memory:features:start -->
- [居民自主行为](../rule/emergent-town-simulation.md) - 放置、采集、调度与生产
<!-- project-memory:features:end -->

## 水利造价与供水（2026-12-12）

- `Economy.waterwork_cost(record)` 供预览和扣款共用。木桥每水格 2 木，石桥每水格 1 木 3 石。水车 20 木 10 石，含两端的水渠每 4 格加 1 石，余数向上取整。控制器对有效方案用 `validate_affordability` 核对广场可用量，施工前调用一次 `charge`。
- `set_active_waterwheels(count)` 接收已完工且连通的总台数。每模拟秒每台直送广场 1 水，收入在当秒采样前计一次，无搬运。成功读档清零台数，由控制器恢复设施后重设，存量和流量沿用原账本。
- 隔离无窗口验证 `smoke_waterworks_economy.gd` 29 项、`smoke_foundation_economy.gd` 98 项通过。两台运行三秒比零台多 6 水，农场、厨房产出及搬运任务一致。本机 Godot_Docs 参考 `classes/class_@globalscope.rst`（`ceili`）。

## 当前资源收支与派工口径（2026-12-02）

全镇资源分别统计实际增加量与实际消耗量。5、10、30 个游戏秒的收支样本用于估算供需，人口单独按住房容量展示。建筑加工读取厂内实物，工人承担入料和成品运输。当前覆盖公式、五格边界、可调权重和结算时序见[资源物流与调度约定](../change/core-building-loop/2026-12-02_资源物流与调度约定.md)。

## Owner

`game-游戏数值机制` owns the data-driven economy: resources, construction costs,
production, capacity, upkeep, unlock conditions, and deterministic rule evaluation. It
does not own pointer input or camera position.

## Stable Direction

- Define building types and resources in data files or Godot resources before writing UI.
- A single state service validates a requested action, applies a transaction, emits a
  change signal, and exposes a read-only snapshot to UI.
- Costs, yields, and timings use named units and integer values where possible to avoid
  frame-rate-dependent economy drift.
- Placement validation must be pure: bounds, occupancy, terrain, unlock, and affordability
  return reasons without mutating state. Mutation occurs only after validation succeeds.

## Acceptance

For each building type, exercise accepted and rejected placement, production tick, and
demolition refund. Verify snapshots, resource deltas, and event log entries agree.

## Decoration Harvest Yields (2026-07-19)

- Clearing a tree grants `{wood: 20}`, a stone grants `{coal: 10}`, and grass grants
  `{wood: 1}`. These use only the existing `wood` and `coal` resource types.
- A footprint aggregates all cleared yields and credits them exactly once through the
  economy positive-entry API, only after registry persistence succeeds. Failed placement,
  building movement, duplicate clear attempts, and registry-save rollback grant no yield.

## 有工人时的建筑运行（2026-07-19）

- 建筑目录是经济唯一数据源；每项明确 `build_cost`、`required_workers`、`upkeep_per_second` 与 `output_per_second`。UI 和主场景只读取其快照，不能复制或另行推导成本、维护和产出。
- 经济以 1 秒为一个生产节拍。只有已分配工人不少于需求、且能支付本节拍维护费的建筑才执行“先扣维护、再加产出”；不满足任一条件时本节拍不发生资源变动。
- 当前开局资源为金币 0、木材 1000、煤炭 0。系统广场为零成本系统建筑，不参与升级或拆除退款。

## 生产工位目录筛选（2026-07-19）

- `category == "生产"` 是角色工位的唯一目录筛选条件；`required_workers` 不能单独把贸易等建筑变成生产工位。工位状态仍只读经济快照中的 `upkeep_per_second`、`output_per_second`、`assigned_workers` 与 `required_workers`，不在展示层复制数值规则。

## 建筑通用存储（2026-07-19）

- 当前资源类型为：金币 `gold`、木材 `wood`、煤炭 `coal`、农作物 `crop`、食物 `food`、铁矿 `iron_ore`、铜矿 `copper_ore`、铁锭 `iron_ingot`、铜锭 `copper_ingot`、水 `water`。
- 每个建筑都有独立的 `storage_inventory`。普通建筑默认可混存所有资源，总容量为 `20`；特殊建筑覆盖默认容量，不与通用 `20` 叠加。
- 仓库可混存全部资源，总容量为 `200`；供水塔只允许 `water`，总容量为 `200`。
- `deposit_storage(placement_id, resource, amount)` 与 `withdraw_storage(placement_id, resource, amount)` 是核心流程的原子存取接口；非法资源、超容量、超账本余额或超库存均不修改状态。
- 建筑移动保留原库存；拆除时库存资源与建造退款一次性回到全局账本，保持资源守恒。
- 建筑详情直接消费经济快照中的 `storage_inventory`、`storage_used`、`storage_capacity` 和 `storage_resources`，展示存储类型、内容以及“已用/总容量”。

### 验证事实

- `tools/smoke_economy.gd` 覆盖普通建筑混存 `20`、仓库多资源混存 `200`、供水塔储水 `200` 与拒绝木材，并验证非法存取原子性、移动保存和拆除回收。
- Godot 4.7 正式入口 `res://src/main.tscn` 已实际放置仓库和供水塔；详情面板分别读到“混存 · 0/200”和“仅水 · 0/200”。MCP 截图为 `1980x1080`，运行期增量错误为 `0`，孤儿节点为 `0`。

## 小镇成长与三阶段分层经济（2026-11-10）

- `src/economy/economy.gd` 新增小镇名称、经验与 Lv.1~5 成长机制：默认名 `"开拓者小镇"`（`set_town_name` 自动去空白并上限 16 字），升下一级所需经验阈值为 `{1: 100, 2: 240, 3: 480, 4: 800}`（Lv.5 满级阈值为 0），支持 `add_town_exp` 跨级升级并发射 `town_info_changed` 与 `town_leveled_up` 信号。
- `BUILDING_CATALOG` 保持 0~12 下标与全部 `id` 不变，为每项补充 `unlock_level` 与 `first_build_exp`（由 `claim_first_build_exp` 按 `id` 去重发放，系统建筑不发）：
  1) Lv.1（前期 · 原始开拓）：`residence`（木100, +35xp）、`farm`（木120, +40xp）、`kitchen`（木140, 1农作物->2食物, +45xp）、`warehouse`（木150, +40xp）、`task_square`（系统）。
  2) Lv.2（前期 · 矿脉开拓）：`underground_mine`（木220, 煤/铁矿/铜矿切换, +60xp）、`water_tower`（木180, +50xp）。
  3) Lv.3（中期 · 城镇经济）：`blacksmith`（木260石60, 铸币/锻铁锭, +80xp）、`ironworks`（木300石80, 默认炼焦木2->煤2兼容饱和测试/熔炼铁锭, +85xp）、`copper_smelter`（木300石80, 熔炼铜锭/焦炭产煤兼容, +85xp）、`retail_shop`（木240石40, 食物/木材/煤炭换金币, +80xp）。
  4) Lv.4（后期 · 工业升级）：`tool_shop`（木320石80, 精工/基础工具, +110xp），并解锁建筑升至 2 级。
  5) Lv.5（巅峰 · 繁荣大镇）：`chemical_plant`（木380石100, 煤化工/进阶化工, +150xp），并解锁建筑升至 3 级。
- 建筑等级上限收拢至 `MAX_BUILDING_LEVEL := 3`：`upgrade_building` 入口调用 `validate_building_upgrade_unlock`（Lv.1~3 上限 1 级，Lv.4 上限 2 级，Lv.5 上限 3 级），升级提供效率倍率 `1x/2x/4x`、容量扩展 `base_capacity * level` 及 `+40` 小镇经验；`export_state`/`import_state` 持久化 `town_name`、`town_level`、`town_exp`、`first_built_ids`，旧存档缺失字段时回落默认值并标记现有非系统建筑为已首建，且保留高于 3 级的旧建筑不回退但禁止继续升级。
- 修复 `_is_operational` 校验当前选中配方实际维护消耗（`_upkeep_for`）及厨房消耗（`_kitchen_crop_per_tick`）按目录 `upkeep_per_second` 读取。

### 验证事实（2026-11-10）

- `Godot_v4.7.1-rc1_mono_win64_console.exe --headless --path C:\jhj\Develop\Project\my-demo-0712 --quit` 退出码 `0`。
- `res://tools/smoke_worksite_saturation.gd` 全部 10 项断言 PASS 并退出码 `0`。
- 专题 scratch 脚本 `verify_town_progression.gd` 覆盖目录 0~12 索引、名称规范化、跨级经验、建筑解锁与 1~3 级升级门控、配方停工校验与新旧存档兼容，全部 76 项断言 PASS。
- 观察 `res://tools/smoke_economy.gd`：存储容积/原子存取断言（15 项）PASS；住宿位、建造扣费及二级升级断言因历史施工材料搬运模式（广场住宿 10、`place_building` 标施工不预扣费）与新增 Lv.4 升级门控而按预期不匹配（脚本第 82 行在旧 `refund["wood"]` 处报错退出，未修改 `tools/`）。

## 施工落位持久化失败回滚（2026-11-12）

- `place_building` 只登记工地，资源在工人取料时扣除。装饰清理保存失败发生在派发施工任务之前，`rollback_placed_building` 仅撤销工地登记并通知住房状态，资源账本保持原样。缺失登记与开局建筑仍拒绝回滚。
- 独立回归脚本 `res://tools/smoke_placement_rollback.gd` 覆盖落位与回滚的账本和信号、重复回滚、开局建筑保护、施工取料及普通拆除。主会话已用 RC1 可见窗口和隔离 APPDATA 执行，全部断言 PASS、退出 0；日志见 [本轮验收](../change/ui-and-readiness-review-2026-11-12.md)。

## 基础开拓经济（2026-11-29）

- 本轮新局全部资源初值为 `0`，新增 `plank`（木板），旧存档资源数值原样导入，缺少木板字段时补 `0`。下述目录和解锁约定取代本专题前述阶段数值对新建的约束。
- 保留目录 `0~12` 的索引与 id，追加 `sawmill` 于 `13`。`FOUNDATION_BUILDING_INDICES == [0, 13, 10]` 供主场景建造栏筛选；任务广场仍为 `task_square(12)`。旧目录项继续支持注册、恢复、生产和导入。
- 居民房 `residence(0)` 造价 `20 wood`，完工即可在镇 Lv.1 用 `40 wood` 升至 2 级；后续等级沿用既有镇等级门控。加工厂 `sawmill(13)` 造价 `20 wood + 10 stone`，矿井 `underground_mine(10)` 造价 `20 stone + 10 plank`。成本仍在施工取料时扣账。
- `validate_building_unlock` / `is_building_unlocked` 以首次完工链判断新建资格，居民房完工开放加工厂，加工厂完工开放矿井，镇等级与单独领取首建经验均不能替代完工。`place_building` 复核资格；历史注册与存档导入继续绕过新建筛选。
- `complete_construction` 记录 `completed_building_ids` 并发布 `town_info_changed`，主场景据此刷新建造资格。该记录随存档导出，拆除前置建筑后仍保留。旧档缺字段时从首建历史和已有完工建筑迁移；在建工地不新增完工记录。
- 加工厂每 1 秒在工人实际到岗、施工完成且输入足够时从全局账本消耗 `2 wood` 产出 `1 plank`。升级同时放大两端数值，持续保持 `2:1`。无工人、未到岗、未完工、缺材料时本周期不变账。
- 矿井默认 `stone_mining`，三选一为石材、铁矿 `iron_mining`、煤炭 `coal_mining`，每周期只产所选资源 `2` 个，旧档矿井等级仍保留。旧 `copper_mining` 在导入时显式迁移为 `stone_mining` 并在下次导出中保存，现有铜矿资源数值保留。

### 定向验证

- `tools/smoke_foundation_economy.gd` 在 RC1 `4.7.1.rc1.mono.official.17e2686e0` 下完成 `73` 项断言，退出码 `0`，覆盖三种配方、全零新局、完工链、旧账本/旧建筑/旧铜矿、存档往返与非法导入原子性、居民房早期升级、木板输入守恒和复工。
- 独立只读复核发现普通新建接口仍允许任务广场，已去除系统豁免并补测新建拒绝与开局注册成功。新建经济入口严格限定 `[0, 13, 10]`。
- 在临时最小项目中仅复制经济脚本与烟测，隔离 `APPDATA` 后执行 `--headless --script res://tools/smoke_foundation_economy.gd`；原 `smoke_placement_rollback.gd` 同样通过，退出码 `0`。正式主场景与可见窗口由核心流程统筹统一验收。

## 生产产物强制入独立货仓与满仓停产（2026-12-11）

- 生产厂房、工坊与厨房的非金币物理产出统一存入**本建筑自带独立货仓**（`building["storage_inventory"]`，容量 `DEFAULT_STORAGE_CAPACITY * level`，1~4 级对应 `20/40/60/80` 格），不再要求全镇必须先另建索引 5 仓库建筑；同时保留 `WAREHOUSE_INDEX := 5` 于 `FOUNDATION_BUILDING_INDICES`（`[0, 5, 13, 10, 1, 17, 2, 14, 16, 15]`）作为可选 200 格大仓储建筑，且大仓库内存货不会被自动搬回广场。
- 规则范围由 `_requires_warehouse_output(building)` 统一判定：所有 `category == "生产"` 建筑及 `id == "kitchen"`，且本次 `_production_for(building)` 含至少 1 件非金币物理产出（`resource != "gold"`）时生效；市场、零售铺、工具店以及铁匠铺铸币、化工厂等纯金币产出不受独立货仓格位限制，沿用原 `output_inventory` 路径。
- 本厂空间校验与停产提示：
  - `_building_storage_free_capacity(building)` 计算本建筑扣除已有 `storage_inventory` 与在途 `storage_orders` 预约后的真实剩余格位；`_has_warehouse_space(building)` 校验该剩余格位不少于本次物理产出总件数。
  - `_has_warehouse_space(building)` 纳入 `_is_operational(building)`，但 `_can_staff_production(building)` 保持不变，确保本厂独立货仓满仓时工人留岗不遣散，仅停产不耗料不产出。
  - `_operation_reason(building)` 在原料与到岗工人均满足但本厂独立货仓空间不足时返回 `"独立货仓空间不足（已停产）"`。
  - 信号 `warehouse_storage_blocked(placement_id, building_name, reason)` 与追踪字典 `_storage_blocked_ids` 在 `run_production_tick()` 首次进入阻塞态时发射一次防刷屏，空间恢复、退出阻塞态、读档或拆除时清除标记（移动时迁移标记）。
- 产物落仓、工人自动搬空防死锁与快照同步：
  - `run_production_tick()` 生产成功时，满足 `_requires_warehouse_output(building)` 的全部非金币物理产出直接写入本建筑 `storage_inventory`（不写入本厂 `output_inventory`，也不直接进广场 `_resources`）；金币产出仍走 `output_inventory`；`resources_changed` 与 `resource_display_changed` 同步刷新。
  - `get_logistics_jobs()` 除继续将 `storage_inventory` 纳入 `stores` 供下游工地/厂房直送外，额外为生产类建筑 `storage_inventory` 中非 `storage_orders` 占用的物理成品生成回广场（`destination = 0`）的搬运任务，并与同资源 `output_inventory` 合并为单条 `id/0/resource` 任务避免重复 `job.id`。正常沿用 `HAUL_BATCH_UNITS` 并参与 `downstream_shortages` 放行；当本厂独立货仓剩余空间不足一次生产、已用格位达到 `容量 - 本次产出件数`、建筑已暂停或该资源为切换配方后的旧成品时，回广场批次门槛降为 `1`，防止多品种混装（如牧场 18/20 各 6 件）满仓死锁。
  - `_building_snapshot()` 的 `storage_blocked: bool` 与 `warehouse_free_space: int` 分别反映本厂独立货仓阻塞状态与本厂真实剩余格位。
  - `get_warehouse_free_space(resource = "")`、`has_active_warehouse(resource = "")` 与 `_active_warehouses(resource = "")` 保留为全镇可选大仓库建筑（含供水塔）的查询接口。

### 验证事实（2026-12-11）

- 隔离 `APPDATA` + `--headless --audio-driver Dummy` 执行 `--check-only --script res://src/economy/economy.gd`：通过，退出码 `0`。
- 隔离 `APPDATA` + `--headless --audio-driver Dummy` 执行临时专项脚本 `verify_own_storage.gd`（测完已删）：`51` 项断言全部 PASS，退出码 `0`，覆盖无索引 5 仓库直产入本厂 `storage_inventory`、满仓 `20/20` 停产不耗料不遣散工人、防刷屏信号与腾位复产重触发、牧场 `18/20` 混装降 `batch = 1` 防死锁、配方切换旧成品清运、`storage_orders` 防冲突、纯金币豁免、升 2 级自动扩容至 40 格及索引 5 大仓库保留。
- 隔离 `APPDATA` + `--headless --audio-driver Dummy` 执行 `res://tools/smoke_foundation_economy.gd`：`98 checks, 0 failures`，退出码 `0`。
- 隔离 `APPDATA` + `--headless --audio-driver Dummy` 执行 `res://tools/smoke_production_dispatch.gd`：`0 failure(s)`，退出码 `0`。
- 交叉运行 `res://tools/smoke_physical_production.gd`（未修改 `tools/`）：`446 checks, 17 failures`，失败项均因旧脚本断言成品写入 `output_inventory` 且 `storage_inventory` 为空，与本次新规则一致。
