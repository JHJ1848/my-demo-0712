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

- Every milestone: run `Godot_v4.7-stable_win64_console.exe --headless --path <project> --quit`.
- M1: camera edge, zoom, and screen-to-cell checks.
- M2-M3: focused headless smoke scripts for placement validation and resource deltas.
- M4-M6: target-resolution visual and interaction checks, plus compatibility tests for
  saved state when persistence exists.

## Visual Baseline Pending User Direction

No formal artwork is generated or imported in this foundation. Before M5, define a visual
reference covering tile size, top-down camera scale, building silhouette hierarchy, palette,
sprite animation cadence, and icon set. Record its source and licensing before use.
