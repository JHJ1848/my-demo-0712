# Economy Loop R1 — P0 经济闭环

2026-07-17 · game-游戏数值机制 + game-核心流程

## 目标

跑通最小经济闭环：放置建筑扣资源 → 生产建筑按 tick 产出 → HUD 顶栏显示真实数值。
保持最小改动：不做 main.gd 上帝对象重构、不动 grid 权威、不接其他 HUD 假数据。

## 改动清单

- `src/economy/economy.gd`（新建，extends Node，无 class_name，未动 project.godot autoload）
  - 唯一经济数据源：`BUILDING_CATALOG`（6 项，与 main.gd `BUILDING_FOOTPRINTS` 按下标一一对应），
    每项含 `name` / `cost` / `production`，全部整数、命名资源单位（wood=木材、coal=煤炭）。
  - 初始资源：木材 700、煤炭 60（注释注明：够放 2~3 个基础建筑，煤炭需靠采集器积累）。
  - `validate_affordability(cost) -> {ok, reason}`：纯函数，只读不改状态。
  - `charge(cost) -> bool`：扣费事务，内部复核纯校验，通过才落账并发 `resources_changed` 信号。
  - 生产：内置 Timer 每 2 秒调用 `run_production_tick()`；`register_producer` / `unregister_producer`
    按 placement id 登记/注销；`get_snapshot()` 返回只读副本。
  - 生产建筑：工坊 每拍 +2 木材；采集器 每拍 +3 煤炭；其余建筑不产出。
- `src/main.gd`
  - `_ready` 中实例化 Economy（节点名 `Economy`，代码挂载，未改 main.tscn）并 `hud.bind_economy()`。
  - 删除 `BUILDING_NAMES` / `BUILDING_COSTS` 常量，名称/成本改从 `BUILDING_CATALOG` 读取；
    占地几何 `BUILDING_FOOTPRINTS` 仍归 main。
  - `_place_selected`：grid 校验（纯）→ `validate_affordability`（纯）→ 放置落账 → `charge` +
    `register_producer`。任一校验失败即拒绝，无任何状态变化；拒绝时复用 Hint 控件红色闪现 1.6 秒
    （`_reject_placement` / `_clear_reject_flash`）。
  - 建筑 metadata 增加 `production`；移动（开始/完成/取消还原）与删除（右键/Delete）路径均同步
    注销/重登记生产者，避免生产泄漏。
- `src/ui/hud_controller.gd`
  - `_add_resource_strip` 记录 `_resource_bars`（资源名 → ResourceValueBar）。
  - 新增 `bind_economy(economy)`：订阅 `resources_changed`，木材/煤炭两张卡片改为真实值；
    其余四张卡片仍是占位假数据（后续轮次）。
  - `_format_amount` 沿用 K 格式化风格（<1000 原样，≥1000 显示如 12.4K）。
- `tools/smoke_economy.gd`（新建，extends SceneTree）
  - 13 项断言：①资源不足拒绝且资源不变 ②扣费后正确减少（且不影响无关资源）
    ③模拟 tick 产出正确增加、注销后不再产出 ④主场景挂载 Economy 且 HUD 显示真实初始值。
  - 注意点：`--script` SceneTree 模式下 `root.add_child` 不会同步触发 `_ready`，
    集成断言前必须 `await process_frame`。

## 验证

- `Godot_v4.7-stable_win64_console.exe --headless --path . --quit` → exit 0
  （输出中 `McpInteractionServer: Failed to listen on port 9090` 为既有现象：9090 端口被另一实例占用，
  与本次改动无关，未触碰 autoload。）
- `--headless --path . --script tools/smoke_economy.gd` → 13/13 PASS，exit 0。

## 遗留问题（后续轮次）

- HUD 顶栏石料/铁锭/金币/宝石仍是假数据；任务面板、建筑详情、聊天框均未接真实数据。
- 删除建筑不退还成本（demolition refund 在 game-numbers.md 验收项里，P0 未做）。
- 建筑升级目前只改等级数字，未与成本/产出挂钩。
- 成本现仅木材/煤炭两种资源；目录仍是 GDScript 常量，未外置为数据文件。
- 未做截图验收（本轮聚焦 headless 可验证的逻辑闭环；视觉验收走 game-iteration 下一轮）。
