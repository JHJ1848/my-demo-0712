# 2D Planar Builder Development Plan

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

- [ ] **站定时播放待机动作。** 当前工人停下时保持最后朝向，显示该方向的行走首帧。检查现有男女工人待机素材，在角色站定时接入自然的待机循环，验证走、跑、停之间切换时朝向和脚点稳定。[工人动作](worker-animation.md)
- [ ] **补上工人自身的声音。** 从游戏内工人走路、奔跑和冒出对话气泡的场景确认需要的声音，接入后在小镇中试听，检查声音与动作的时机和多人同时发声时的音量。
- [ ] **角色详情头像实时显示所选工人的精灵动画。** 面板打开期间，头像持续同步场景中该工人的当前动作、朝向和动画帧，覆盖行走、奔跑、待机及后续新增动作。验收时保持详情打开，观察同一工人从空地走上道路再停下，确认头像同步切换；改选另一名工人后，头像立即跟随新角色。

## 2026-11-12 开发就绪复核

本轮复核和美术建议见 [UI 与就绪审查](../change/ui-and-readiness-review-2026-11-12.md)。原“8 项全部通过待提交”暂不作为当前门禁结论：历史烟测证据只代表当时版本，当前另发现建造栏零高度裁切、移动确认占地不一致、在途货物恢复接口错误和放置失败凭空返还成本。

本轮已接通采集与首次完工的经验奖励、小镇成长存档和三个手动存档位。To-do 面板显示食物不足时的厨房建设建议，并支持由玩家放置或由居民在主广场附近自动开工。[主场景](main-scenario.md) · [核心建造与自动化](core-building-loop.md)
