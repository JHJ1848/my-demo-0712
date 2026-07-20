# UI Layout Save Feedback

## Scope

Runtime HUD editing mode now acknowledges saves only. A successful `Save` click or `Ctrl+S`
write shows `布局已保存` and the absolute `user://ui_layout.json` path for 2.75 seconds;
a failed write shows `保存失败` for the same interval. The feedback sits below the editor action
buttons, leaving the editable HUD roots and resize handles unobscured. No authored HUD geometry,
assets, or gameplay behavior changed.

`Ctrl+S` is isolated twice: the editor saves, marks the event handled, and returns immediately;
`main.gd` also handles and returns for Ctrl+S before normal gameplay shortcuts.

## Three-loop evidence (2026-07-19)

1. Implemented the save result path and feedback expiry. Godot 4.7.1 RC1 headless startup exited
   0.
2. Extended `tools/smoke_ui_layout.gd` to verify successful feedback with its globalized absolute
   path, immediate visibility, expiry, deterministic missing-directory failure feedback, and
   Ctrl+S input handling/gameplay-selection isolation. `smoke_ui_layout: PASS`.
3. Re-ran headless startup, `tools/smoke_ui_layout.gd`, and `tools/smoke_initial_play.gd`; all
   passed. `git diff --check` exited 0. Runtime MCP screenshot evidence remains unavailable:
   the project autoload reported port 9090 listen error 22. No process was stopped because the
   occupied endpoint was not owned by this task.

## Critique / next loop input

The acknowledgement is deliberately a canvas-drawn editor-only notification, so it avoids
adding a persistent HUD control or changing the mine/town interaction surface. A future visual
acceptance run should capture F10 edit mode immediately after Save and confirm the 680 px feedback
panel remains clear of handles at both 1280x720 and a narrow window once MCP port ownership is
available.
