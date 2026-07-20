# UI hierarchy editor — three validation rounds

## Round 1 — baseline and scope

- Evidence: `Godot_v4.7.1-rc1_mono_win64_console.exe --headless --path . --script res://tools/smoke_ui_layout.gd` passed before the upgrade.
- Critique (readability): the root-only outline gave no indication of nested content ownership; a label or artwork could not be identified without inspecting the scene tree.
- Next focus: scan visible non-`Container` descendants only while keeping the existing nine registered HUD roots and their root-level editor contract intact.

## Round 2 — hierarchy persistence

- Implemented F10 discovery of exactly nine visible non-`Container` controls, rebuilding current child targets each time while retaining first-captured reset defaults. Overlays use cyan-blue roots, green first visual children, purple deeper children, and yellow selections; selected Labels show `字号: N`, selected `TextureRect`s show `图片大小：角点缩放`.
- Evidence: the extended `smoke_ui_layout.gd` passed on RC1; it checks the F10 hierarchy scan, deepest-child click selection, root/child transform isolation, root-scale propagation to child global bounds, v2 root/child persistence, v1 loading, Ctrl+S consumption, Label font restore, aspect-preserving TextureRect scaling and restore, and restoration of the original `user://ui_layout.json`.
- Critique (readability): nested outlines can become visually dense in content-heavy panels, but depth color and short leaf labels make parent-child selection materially clearer than the former single root rectangle.
- Next focus: validate no game-start regression and check the editor script through MCP.

## Round 3 — regression and acceptance

- Evidence: RC1 headless project start, `smoke_ui_layout.gd`, and `smoke_initial_play.gd` all passed; `godotMCP.validate_script(src/ui/ui_layout_editor.gd)` returned valid with zero errors; `git diff --check` passed.
- Runtime MCP screenshot was intentionally not attempted against port 9090: it was already owned by Godot PID 28804, an unrelated running RC1 process. No process was stopped or modified.
- Critique (hierarchy): child labels use leaf names to avoid long path overflow; identical leaf names in different branches still rely on their colored depth outline for distinction. A future improvement could draw the full path only for the selected child.
