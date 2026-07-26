# LOOP-015 UI implementation evidence

Date: 2026-07-20

## Scope

- The bottom build UI has five building categories only. No UI source emits a manual road action;
  `minimap_control.gd` retains road rendering as a read-only world projection.
- `InspectionPanel._make_label()` now supplies a one-pixel black outline to every Label created
  by that helper. The requested empty-label local 2px override was already absent.
- Character inspection is rebuilt at selection time from `WorkerManager.get_worker_snapshot()`.
  It shows cargo rows and `used/capacity`; empty cargo renders `空` and `0/20`.

## Regression evidence

1. `res://tools/smoke_ui_inventory_and_roads.gd` was red before the implementation: it reported
   the non-black label outline and missing non-empty/empty worker cargo rows. It now passes the
   outline, road-free build UI, non-empty `农作物 7` / `7/20`, and empty `空` / `0/20` cases.
2. `Godot_v4.7.1-rc1_mono_win64_console.exe --headless --path . --quit` exited 0.
3. Existing `smoke_hud_tabs.gd`, `smoke_placement.gd`, and `smoke_upgrade_locked_free.gd` passed.
   They were launched concurrently and two emitted expected shared-port 9090 listener warnings;
   the focused LOOP-015 smoke was rerun independently with no listener or script errors.
4. `git diff --check` exited 0.

## Handoff

- A fresh runtime screenshot, narrow-screen click matrix, and performance sample remain outside
  this implementation pass. They should validate the final persisted-world state through MCP.
- `src/ui/inspection_panel.gd` already had an unrelated `free()` to `queue_free()` worktree change;
  it was preserved and not attributed to this task.
