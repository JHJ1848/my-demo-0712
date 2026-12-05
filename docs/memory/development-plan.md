# 2D Planar Builder Development Plan

## 当前里程碑 · 木石开局（2026-11-29）

新局从任务广场和工人起步。玩家放置建筑、选择矿种，也可标记感兴趣的自然资源点。居民从开局就会自己寻找资源、领取任务、搬运、施工和到岗生产。

| 阶段 | 玩家可做的事 | 完成条件与初版数值 |
| --- | --- | --- |
| 采集原料 | 观察工人自行采木采石，也可标记资源点 | 木、石、板起始均为 0。新树点有 80 木，新石堆有 40 石。工人默认每 0.25 秒采 1 件，每趟最多运 20 件，采出时计入全镇持有，实际送到广场时入库。 |
| 建居民房 | 花 20 木建第一座居民房 | 住宅首次完工开放木材加工厂。住宅首次升级消耗 40 木。 |
| 加工木板 | 花 20 木和 10 石建木材加工厂 | 工人到岗后每个有效生产周期用 2 木加工 1 板。加工厂首次完工开放矿井。 |
| 开采矿产 | 花 20 石和 10 板建矿井，从详情面板选择石矿、铁矿或煤矿 | 矿井每个有效生产周期产出 2 份所选矿物。木石、板材和当前选择均能在对应详情中核对。 |

本阶段的建造托盘只包含居民房、木材加工厂和矿井。铁矿与煤矿的下游用途、其他生产建筑和动画迭代留待后续里程碑。

本阶段已从正式入口实测采集、运输、建造、升级、加工、切换矿种和恢复存档。操作与画面记录见[核心建造流程](core-building-loop.md)。

## Product Boundary

Build a top-down 2D planar construction game. The initial playable loop is selecting one
building, previewing a grid footprint, placing it with a resource cost, observing a simple
production effect, and removing it. This plan deliberately excludes full gameplay,
procedural worlds, multiplayer, and production artwork.

## Architecture Direction

- World: a grid model is the placement authority; visual nodes mirror accepted cells.
- Camera: `Camera2D` follows the world, clamps to map limits, and converts input to cells.
- Assets: sprite-sheet source, extracted sprites, and animations follow the directories
  documented in [static-assets.md](static-assets.md). A manifest maps logical IDs to assets.
- Rules: resource and building definitions are data-driven. One state service performs
  validation and atomic mutations, then publishes snapshots and signals.
- UI: catalog, preview, inspector, and HUD render snapshots and submit intents. Explicit
  interaction modes prevent build actions from leaking into inspection.

## State Flow

`input -> UI intent -> validation -> atomic state change -> world projection + UI snapshot -> feedback`

Invalid requests stop at validation and report a reason. The world projection never charges
resources or decides affordability.

## Milestones

| Stage | Scope | Acceptance |
| --- | --- | --- |
| M0 Foundation | Godot project, folder convention, empty main scene, docs and asset placeholder | Godot headless startup exits 0 |
| M1 Grid And Camera | Map bounds, cell conversion, pan and discrete zoom | Edge and zoom inspection selects expected cells |
| M2 Data And Placement | One resource, one building definition, preview, validation, placement and removal | Valid and invalid placement preserve stated invariants |
| M3 Simulation Slice | A placed building changes one observable production value per tick | Resource delta matches data definition over deterministic ticks |
| M4 UI Loop | Catalog, HUD, inspector, unavailable reasons and cancellation | Player completes the loop without editing data or restarting |
| M5 Asset Pipeline | Manifest, one placeholder sprite sheet, sprite slicing and animation contract | Logical IDs resolve and license metadata is complete |
| M6 Persistence And Expansion | Versioned save boundary, additional buildings, terrain and unlocks | Save/load preserves grid and economy snapshot |
| M7 Performance And Reliability | Frame-loop texture readback elimination, event-driven hover, O(1) picking, placement/move transactions, exit-state capture | See [perf-baseline.md](perf-baseline.md): headless pick assertions green; manual play, screenshot, and profiling comparison pending user pass |

## Verification Matrix

- Engine baseline: Godot `4.7.1.rc1.mono.official.17e2686e0`; use the registered installation in `AGENTS.md`. Select checks for the changed contract and use the existing visible game for visual acceptance.
- M1: camera edge, zoom, and screen-to-cell checks.
- M2-M3: focused headless smoke scripts for placement validation and resource deltas.
- M4-M6: target-resolution visual and interaction checks, plus compatibility tests for
  saved state when persistence exists.

## Visual Baseline Pending User Direction

No formal artwork is generated or imported in this foundation. Before M5, define a visual
reference covering tile size, top-down camera scale, building silhouette hierarchy, palette,
sprite animation cadence, and icon set. Record its source and licensing before use.

## 待办事项清单

1. **建档命名**。首次建档或重新开局时开放镇名输入。现有镇名会随成长状态写入存档，左上角已展示镇名、等级和经验进度。
2. **等级解锁与分阶段经济**。将目录的建筑解锁等级接入建造入口，升级时展示新解锁建筑。经济层已有 1–3 级建筑升级门槛和效率倍率。玩法计划从前期采集与生存建造，过渡到中期加工、市场和招聘，再进入后期产业升级。
3. **继续推广图标与统一悬浮提示**。右上资源栏与建造栏已采用图标和统一提示。其余入口按可辨识度继续复用图标，并使用自定义光标纹理尺寸、热点及视口缩放计算提示位置。[UI 样式与资源规则](../rule/ui-style-assets.md)

### 2026-12-03 工人动作与声音

- [x] **站定时播放待机动作。** 男女工人停下时保留朝向和脚点，八个方向各循环八帧。已从正式场景复核空地行走、道路奔跑和到达后待机的切换。[工人动作](worker-animation.md)
- [x] **补上工人自身的声音。** 落脚时播放土地或道路脚步，气泡出现时播放短促人声。两段实录共记录 49 次脚步和 4 次人声，站定后脚步停止。[带声实录](../../artifacts/screenshots/worker-presentation.mp4)
- [x] **角色详情头像实时显示所选工人的精灵动画。** 头像逐帧跟随所选精灵，换人后切换绑定。独立测试镇里同一名工人自然搬运经过 34 个格子，55 次抽样的头像与位置文字均与场景一致。[搬运复测记录](../../artifacts/screenshots/town-review-20261202-1443/worker-position-after.json)

### 2026-12-02 实机巡检建议

- [x] **P1　首次施工自动补料。** 零库存新镇只放住宅，居民自动采木并运送 20 木完工。施工时可见待送数量和工地状态。
- [x] **P1　让加工岗位得到实际补员。** 工厂缺料会派运输任务，到料后空闲工人参与加工，采集和搬运继续。工位回归覆盖不可达工人释放位置、可达工人补位；正式新镇已产出并送回首批木板。
- [x] **P1　读档保持供需判断及实物去向。** 途中保存一名正往加工厂送 20 木的工人并从存档槽读取，在途数量、目的地、全镇库存、三个窗口的收支和已发布的稀缺度均一致。[验收记录](../change/core-building-loop/2026-12-02_资源物流与调度约定.md)
- [ ] **P2　校准成长节奏。** 让住宅与首批加工产出等里程碑参与晋级条件，复测只采石头时的小镇等级。
- [x] **P2　更新本轮玩法回归用例。** 开局、手动存档槽、工地备料、果实与三种矿产运输、清场失败回滚和岗位认领均按实物结算复测。旧档载入后保留背包货物和实际目的地。[验证工具专题](validation-tools.md)

## 2026-11-12 开发就绪复核

本轮复核和美术建议见 [UI 与就绪审查](../change/ui-and-readiness-review-2026-11-12.md)。原“8 项全部通过待提交”暂不作为当前门禁结论：历史烟测证据只代表当时版本，当前另发现建造栏零高度裁切、移动确认占地不一致、在途货物恢复接口错误和放置失败凭空返还成本。

本轮已接通采集与首次完工的经验奖励、小镇成长存档和三个手动存档位。To-do 面板显示食物不足时的厨房建设建议，并支持由玩家放置或由居民在主广场附近自动开工。[主场景](main-scenario.md) · [核心建造与自动化](core-building-loop.md)
