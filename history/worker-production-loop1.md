# Worker Production Worksites — Loop 1

## Scope

Implement automatic worker dispatch to production buildings only, a fixed lower-right
exterior entry cell, cached grid routes with smooth movement, and an icon-first world
status plate.

## Evidence

- `Godot_v4.7.1-rc1_mono_win64_console.exe --headless --path . --quit` exited `0`.
- `Godot_v4.7.1-rc1_mono_win64_console.exe --headless --path . --script res://tools/smoke_worker_worksites.gd` exited `0`: production filtering, `origin + footprint` endpoint, ordered orthogonal cells, road preference, non-teleport movement, icon count, worker count, a real production tick, and upgrade/move/remove status updates all passed.
- Windowed `--script res://tools/capture_worker_worksites.gd` exited `0` and wrote `artifacts/screenshots/worker-production-worksite-1280x720.png`. It reported target `(11,4)`, worker arrival `(11,4)`, two HUD resource icons, and `工 1/1`.

## Critique → Next Loop

The status plate is legible at the focused game camera and its icon-first hierarchy is clear. It uses a 150px world panel, so the next visual pass should check an unfocused overview and crowded multi-building composition for overlap before increasing information density.

## Loop 2 P1 Entry Repair

- Exact entry coordinates remain `origin + footprint`, but `main` only registers a production worksite when that cell is a road or an empty walkable cell.
- Reassignment now rejects a worksite whose fixed entry later becomes occupied, sets its economy worker count to zero, and rebuilds workers toward no worksite rather than allowing the route finder to enter the blocked cell.
- `tools/smoke_worker_worksites.gd` passed the occupied-entry fixture; headless project startup also exited `0`.
