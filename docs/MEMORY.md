# Project Memory

This is the only global memory entry for `my-demo-0712`. Read it before the assigned
topic record; topic records hold evidence and local decisions, not a second global index.

## Stable Project Facts

- The project is a Godot 4.7 mine/town builder. Its default entry is `src/main.tscn`.
- The game direction is emergent play: players place simple buildings while characters
  autonomously gather, produce, build, and route. Manual micromanagement is out of scope
  unless explicitly approved.
- The grid is the placement authority. Gameplay state changes are validated atomically;
  world and UI nodes project accepted state rather than becoming separate authorities.
- Runtime assets resolve through logical IDs in `assets/processed/manifest.json`. Do not
  restore deleted placeholder paths.
- Main building-grid geometry uses `ISOMETRIC_HALF_HEIGHT_RATIO := 0.5773502691896257`
  (`tan(30°)`) in `src/world/build_grid.gd`; all cell/world conversions and grid drawing
  share it. Source PNGs remain unmodified and sprites are uniformly scaled; `src/main.gd`
  retains visible-bottom alpha anchoring from `get_image().get_used_rect()` for transparent
  bottom padding in preview, placement, move, and restore.
- Headless checks prove parsing and deterministic contracts only. User-facing changes also
  require target-resolution runtime and screenshot evidence.
- **Foreground Visible Process Constraint**: Never launch or keep running GUI Godot game
  processes inside hidden sandboxed background desktops (where audio plays invisibly without
  a desktop window). All runtime control, inspection, and verification must operate on
  user-visible foreground processes/windows via Godot MCP (`127.0.0.1:9090`), desktop mouse,
  or visible application window interactions.

## Topic Records

- [项目默认三维建模流程](memory/static-modeling.md) — 主动查工具库与现有母模，默认通过 Forma MCP 分件建模、Blender 精修和正交出图。含矿车、矿井试制与复现方法。

| Topic session or purpose | Record |
| --- | --- |
| Topic maintenance convention | [memory/README.md](memory/README.md) |
| `game-视角相机` | [memory/camera.md](memory/camera.md) |
| `game-静态资源管理` | [memory/static-assets.md](memory/static-assets.md) |
| `game-游戏数值机制` | [memory/game-numbers.md](memory/game-numbers.md) |
| `game-核心流程` | [memory/core-building-loop.md](memory/core-building-loop.md) |
| `game-界面交互` | [memory/ui-interaction.md](memory/ui-interaction.md) |
| `game-UI设计开发` | [memory/ui-design.md](memory/ui-design.md) |
| `game-验证工具` | [memory/validation-tools.md](memory/validation-tools.md) |
| `game-Godot-MCP维护` | [memory/godot-mcp.md](memory/godot-mcp.md) |
| `game-主场景` | [memory/main-scenario.md](memory/main-scenario.md) |
| `game-矿区场景` | [memory/mine-scenario.md](memory/mine-scenario.md) |
| `game-港口场景` | [memory/port-scenario.md](memory/port-scenario.md) |
| `game-道路` | [memory/road-system.md](memory/road-system.md) |
| `game-详情框` | [memory/ui-interaction.md](memory/ui-interaction.md) |
| `game-ICON与资源集` | [memory/static-assets.md](memory/static-assets.md) |
| `game-资源采集` | [memory/core-building-loop.md](memory/core-building-loop.md) |
| `game-角色动画` | [memory/main-scenario.md](memory/main-scenario.md) |
| `game-详情栏目` | [memory/ui-design.md](memory/ui-design.md) |
| `game-建造栏` | [memory/ui-design.md](memory/ui-design.md) |
| `game-资源栏` | [memory/ui-design.md](memory/ui-design.md) |
| `game-存档机制与注册表` | [memory/main-scenario.md](memory/main-scenario.md) |
| `game-MCP状态检查` | [memory/godot-mcp.md](memory/godot-mcp.md) |
| `game-规则配置` | [rule/ui-style-assets.md](rule/ui-style-assets.md) |
| `game-招聘中心` | [memory/recruitment-center.md](memory/recruitment-center.md) |
| `game-任务队列` | [memory/task-scheduler.md](memory/task-scheduler.md) |
| `game-性能基线` | [memory/perf-baseline.md](memory/perf-baseline.md) |
| Product milestones | [memory/development-plan.md](memory/development-plan.md) |
| Historical migration boundary | [memory/migration-record.md](memory/migration-record.md) |

## Cross-topic Rules

- [建筑资源制作流程](rule/building-art-workflow.md)：从文字布局、设计图和三维分件母模，到机械动作、透明精灵和正式建筑验收。
- [预渲染相机与光照](rule/prerender-camera-light.md)：世界资产统一投影与灯位，工人的参考渲染参数。

Cross-topic rules belong in [rule/](rule/); this is the only rules entry point, not a
second index.

- [UI style and asset rules](rule/ui-style-assets.md): shared HUD visual language,
  texture use, layout, and UI visual checks.
- [Emergent town simulation](rule/emergent-town-simulation.md): player/building boundary,
  autonomous simulation, placement, and input authority.
- [Runtime acceptance](rule/runtime-acceptance.md): formal-entry runtime evidence and
  Godot-MCP acceptance sequence.
- [Scenario boundaries](rule/scenario-boundaries.md): scenario ownership, mine/town art
  direction, spatial contracts, and integration limits.
- [Asset pipeline architecture](rule/asset-pipeline-architecture.md): three-tier asset directory
  layout (master source, release distribution, runtime client cache), on-demand first-load baking,
  hash invalidation, and admission gates.
- [Image scaling quality](rule/image-scaling-quality.md): scale-ratio tiers, offline
  prescale (Lanczos, alpha bleeding), source protection, manifest `display_px`, audit gate.
- [Skip heavy test verification](rule/skip-heavy-test-verification.md): guideline on avoiding
  unnecessary automated test execution and preferring user preview instead.

<!-- project-memory:main-index:start -->
agents_file: ../AGENTS.md
topics: memory/
change_records: change/
apis: api/
<!-- project-memory:main-index:end -->

## 专题索引

<!-- project-memory:topics:start -->
- [prerender-sprites](memory/prerender-sprites.md) - 共骨架、动作集与固定相机预渲染契约，正式模型待用户回传。
- [工人动作](memory/worker-animation.md) - 专题记忆：工人动作
<!-- project-memory:topics:end -->

## 全局变更索引

<!-- project-memory:changes:start -->
- [全镇收支、实物物流与工人派工（2026-12-02）](change/core-building-loop/2026-12-02_资源物流与调度约定.md) - 定时计算五格稀缺度，分别统计收入与消耗，工人自动备料、到岗并运走成品。包含存档对照与游戏画面。
- [小镇自动化与 HUD 验收（2026-11-12）](change/town-automation-hud-acceptance-2026-11-12.md) - 建造交互、派工、成长、存档、道路和 HUD 的行为与复测记录
- [固定比例背板与 Mini 音乐盒（2026-11-12）](change/ui-panel-kit-and-music-box-2026-11-12.md) - 一次批量生图拆出 9 张固定尺寸背板、HUD/详情安全区与抽屉定位、地图下音乐盒、两种逻辑视口回归和前台截图
- [界面美术与开发就绪复核（2026-11-12）](change/ui-and-readiness-review-2026-11-12.md) - 持久专题模型调整、建造栏/提示与经济存档修复、5 项烟测及未完成验收项
- [按需多分辨率图层缓存与资产目录治理规范](change/static-assets/2026-11-08_按需多分辨率图层缓存与资产目录治理规范.md) - 确立母图源库、发布库与运行时本地缓存三层架构，支持首次加载按需烘焙与目录防混放
- [3D预渲染角色工作流归档](change/prerender-sprites/2026-11-24_3d预渲染角色工作流.md) - 记录外接模型回传、共骨架动作与Blender到Godot的验收边界。
- [Blender 工人奔跑制作与视口跳帧排查](change/prerender-sprites/2026-12-01_工人奔跑制作与视口跳帧排查.md) - 从当前绑定工程制作大步奔跑，验证交叉摆臂与触地，再用同一视口实测播放帧率。
- [小镇实机巡检与工人动作复验](change/validation-tools/2026-12-02_小镇实机巡检.md) - 固定独立存档和采集路线完成工人详情修复闭环，留下首栋住宅、加工厂派工、库存读档与成长节奏的对照实验。
<!-- project-memory:changes:end -->

## 接口契约索引

<!-- project-memory:apis:start -->

<!-- project-memory:apis:end -->
