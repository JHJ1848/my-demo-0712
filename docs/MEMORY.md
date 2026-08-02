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

## Topic Records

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
- [Skip heavy test verification](rule/skip-heavy-test-verification.md): guideline on avoiding
  unnecessary automated test execution and preferring user preview instead.
