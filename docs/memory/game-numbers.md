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
