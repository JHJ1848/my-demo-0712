# Game Numbers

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
