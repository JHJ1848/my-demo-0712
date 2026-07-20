# UI construction info wiring r1

## Scope

- Wired the construction HUD public API from `src/main.gd` only.
- The board receives the active building name, formatted cost, footprint, and live grid-preview validity on each preview update.
- Build cards show only the building name; their existing tooltip retains cost and footprint details.
- Existing build, move, placement, and drag state transitions remain unchanged; leaving build mode and successful placement/move completion hide the board.

## Verification

- `Godot_v4.7.1-rc1_mono_win64_console.exe --headless --path . --quit` exited `0` after the HUD public API landed.
- `Godot_v4.7.1-rc1_mono_win64_console.exe --headless --path . --script tools/smoke_initial_play.gd` exited `0`; all startup, placement, drag, move, economy, and road checks passed.
- `git diff --check` exited `0`.

## Follow-up cost/readability correction

- The construction board contract now passes `_format_cost(definition["cost"])`, producing the requested `成本 木材… · 占地 5×5m` information beside live validity.
- `_add_build_card_content` now renders the building name only; its unchanged tooltip remains the detailed source for cost and footprint.
- The required headless startup and `smoke_initial_play.gd` checks both exited `0` after the contract update; no smoke assertion targets this visual-only label content.
