# UI Card Content Bounds — 1280×720

## Containment contract

All rectangles below are in window pixels at 1280×720. They follow from the scene anchor
contract and the margins applied by `hud_controller.gd` / `inspection_panel.gd`.

| Element | Outer rect | Safe/content rect | Result |
| --- | --- | --- | --- |
| HintPanel | `(320, 446, 640, 30)` | label stays inside its textured panel | 12 px vertical gap before BuildTabs |
| BuildTabs | `(592, 488, 672, 68)` | buttons begin at y=488 | no overlap with HintPanel (`476 < 488`) |
| Build card | `(x, 574, 132, 132)` | caption y=586..604; thumbnail y=604..692 | 12 px caption top inset, 14 px image side/bottom inset |
| InspectionPanel | `(16, 228, 320, 320)` | `(36, 246, 280, 284)` | 20 px horizontal and 18 px vertical ornate-frame safe inset |
| Inspection thumbnail frame | `(36, 246, 128, 128)` | image inset 4 px | fixed square preview, clipped to frame |
| Inspection action row | `(36, 495, 280, 35)` | ends at the safe rect bottom | no button/frame collision |

The five building snapshot rows occupy y=289..381 in the 144 px detail row, leaving 9 px
before its lower edge. Caption/thumbnail and every inspection child are additionally clipped
at their respective content owner.

## Validation

- `godotMCP validate_script`: `src/ui/hud_controller.gd` and `src/ui/inspection_panel.gd` both
  reported `valid: true`, `errorCount: 0`.
- Godot `4.7.1.rc1.mono.official.17e2686e0` headless `--path . --quit` exited 0.
- Runtime screenshot/UI dump was blocked: an unknown process already held `127.0.0.1:9090`.
  Only MCP sessions started during this check were stopped; the unknown holder was not
  terminated or otherwise interacted with.
