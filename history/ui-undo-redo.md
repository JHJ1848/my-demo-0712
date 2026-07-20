# UI Layout Editor Undo / Redo

## Scope

- Added session-only v2 layout snapshot history to `UiLayoutEditor`, capped at 256 entries.
- Snapshots contain the registered roots and F10-scanned editable children, including transform,
  visibility, and Label font size. History never writes to `user://`.
- A mouse press starts one transaction and mouse release commits it only when the layout changed.
  Keyboard scaling/font changes, Ctrl+wheel, Reset, and manual Load record one snapshot each;
  Save remains persistence-only.
- `undo_layout()` / `redo_layout()` and count accessors are public for smoke coverage. Applying a
  snapshot restores roots and scanned children directly and does not create another history entry.
- In edit mode, Ctrl+Z and Ctrl+Shift+Z are consumed before gameplay input. The editor overlay
  now documents both shortcuts and shows transient `已撤回` / `已重做` feedback independently of
  Save feedback.

## Smoke Coverage

`tools/smoke_ui_layout.gd` now verifies root move undo/redo, redo clearing after a new edit,
manual Load history, the 256-entry cap, Ctrl+Z/Ctrl+Shift+Z isolation, Reset undo, Label font
undo/redo, and a corner-drag transaction committing exactly once on mouse release. Existing
v1/v2 persistence, hierarchy, save, and resize checks remain.

## Three Iterations (2026-07-19)

Each round ran the Godot 4.7.1 RC1 headless startup, `smoke_ui_layout`,
`smoke_initial_play`, and `git diff --check`.

| Round | Headless | UI smoke | Initial-play smoke | Diff |
| --- | --- | --- | --- | --- |
| 1 | pass | pass | 3 existing failures | clean |
| 2 | pass | pass | same 3 failures | clean |
| 3 | pass | pass | same 3 failures | clean |

The unrelated initial-play failures are: expected 8x8 town square/five workers, invalid worker
drop restoration, and workshop build/output metadata. This change only edits the runtime layout
editor and its smoke script.

## Runtime Evidence And Critique

- `godotMCP validate_scripts` passed both changed scripts with zero errors.
- Runtime MCP project launch was attempted, but the server did not connect to port 9090. Later
  headless runs identified listener PID 33332; it was not stopped because it is outside this task.
  Therefore no valid MCP screenshot/performance evidence was produced.
- The feature preserves the mine/town emergent-play boundary: it edits only HUD arrangement and
  consumes edit-mode shortcuts, without adding gameplay micromanagement. The remaining visual
  acceptance re-entry is to capture the F10 overlay at 1280x720 with a free 9090 port and confirm
  the longer shortcut line neither overlaps the Save/Reset controls nor clips at narrow widths.
