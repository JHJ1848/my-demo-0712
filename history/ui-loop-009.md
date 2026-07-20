# UI LOOP-009

## Mini plan before edits

1. Replace the duplicate building-detail and operation-log surfaces with the existing inspection panel as the only detail entry, while preserving actual placement feedback in the status hint.
2. Extend that panel with intent buttons backed only by the selected building's LOOP-008 economy snapshot, then route selection, placement, upgrade, deletion, Escape, and build-mode transitions through its clear/refresh path.
3. Replace fixed world-input exclusion bands with HUD-control hit testing and run the Godot headless plus available project validation checks.

## Implementation

- Modified `src/ui/hud_controller.gd`, `src/ui/inspection_panel.gd`, and `src/main.gd`.
- The main detail entry is `HUD/InspectionPanel`, anchored above the 130px bottom build
  palette. The former `BuildingDetail` and `LogPanel` are no longer instantiated, so no
  left/bottom/right detail surfaces compete for the same information.
- Snapshot fields are limited to real LOOP-008 economy and main-scene projection data:
  resource cards use `wood` and `coal`; the building panel uses `name`, `level`,
  `production`, `cost`, `upgrade_cost`, sprite texture, footprint, and grid origin.
  Upgrade, move, and delete buttons send existing UI intents only.
- Selection, successful placement, upgrade, deletion, movement completion/restore, Escape,
  and build-mode entry refresh or clear the same panel. World pointer exclusion now checks
  visible HUD control rectangles, preserving UI input ownership without a fixed screen band.
- Existing minimap, shortcut, and build-tab controls remain mounted to preserve the prior
  click-action contract. No stone, iron, gold, gems, XP, task, chat, or fake smelter UI was
  introduced.

## Validation

- `Godot_v4.7-stable_win64_console.exe --headless --path C:\jhj\Develop\Project\my-demo-0712 --script ...validate_script.gd res://src/ui/inspection_panel.gd` exited `0`.
- The same validate-script command for `res://src/ui/hud_controller.gd` and `res://src/main.gd` exited `0`.
- `Godot_v4.7-stable_win64_console.exe --headless --path C:\jhj\Develop\Project\my-demo-0712 --quit` exited `0`; main scene loaded its item library without `SCRIPT ERROR`.
- Combined `smoke_economy.gd` and `smoke_placement.gd` command timed out after 34 seconds;
  it is not counted as a pass and needs separate investigation.
- No project MCP tool was exposed to this worker, so no screenshot was created. Visual and
  28-target click-matrix verification remain constrained to a MCP-enabled runtime session.

## Known risk

- The responsive detail placement is derived from the current fixed 130px palette height.
  A later palette-height change must update the inspection offset and be visually checked at
  narrow height.

## Follow-up layout repair

- Runtime MCP inspection found the bottom-anchor offset reported as negative and the panel
  offscreen. `InspectionPanel` now uses explicit top-left viewport coordinates:
  `x=16`, `y=viewport_height - 184 - 140` (396 at 1280x720), with an 8px top clamp and
  viewport `size_changed` update. Its action buttons and snapshot contract are unchanged.
- The existing 9090 runtime UI tree still reported `InspectionPanel y=-324` after the source
  repair, proving that process is stale. A fresh MCP run could not start because the user's
  Godot process owns 9090; screenshot, narrow-window, performance, and click-matrix visual
  runtime verification are therefore not passed, and no screenshot is claimed.
- One direct `screenshot` command against the existing 9090 runtime returned no successful
  image. No final 1280px, narrow-window, performance, or click-matrix result is accepted.

## Follow-up HUD anchor repair

- MCP UI-tree evidence found `ResourceStrip x=-100.5` and `SelectionLabel y=-126`, both
  caused by CanvasLayer anchor-local offsets. The resource strip now fills the top bar and
  centers its real cards through `HBoxContainer.alignment`; the selection label uses explicit
  viewport-top offsets (`y=564` at 1280x720) and moves above the inspection panel on narrow
  widths. Existing action controls are unchanged.

## Follow-up narrow layout repair

- Runtime evidence at a 900x700 window showed the prior 1280x720 layout persisted for the
  bottom panel, hint, tabs, and resource strip. HUD now relayouts from the smaller canvas or
  window dimensions on viewport resize: top and bottom bars receive explicit bounds, the hint
  and tabs reserve the inspection-panel column at narrow widths, and build-card widths shrink
  inside the palette without removing action entries.
- `hud_controller.gd` validate-script and the main-scene headless startup both exited `0`
  after the resize repair. No MCP input, screenshot, or performance check was run in this
  follow-up, so the existing runtime visual-verification limitation remains unchanged.

## Final runtime evidence

- `run_project` launched the latest source. `game_get_ui` confirmed the 1280 layout:
  `ResourceStrip 0..1280`, `InspectionPanel (16,396)`, and `SelectionLabel (334,564)`.
  One 1280x720 image was saved at `artifacts/screenshots/ui-1280x720.png` (1,638,744 bytes).
- The narrow-window switch attempted through raw evaluation timed out, then produced only an
  injected-eval parser error in debug output; the runtime stopped and was not retried. No
  narrow screenshot, click matrix, HUD passthrough, or performance sample is accepted.
