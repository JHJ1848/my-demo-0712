# UI layout editor nil `global_position` fix

## Scope

- Fixed the F10 editor's blank-canvas click path. `_select_target_at()` clears the active selection when it finds no HUD control, but the following code previously read `control.global_position` unconditionally.
- The drag transaction now starts only when the post-selection control exists. This preserves all selected-control behavior and leaves a blank click as a selection clear rather than a drag.
- Reviewed dynamic reparent, pending confirmation/cancel, snapshot restoration, and test hooks: they retain registered controls and already guard missing selected/target controls; no stale-ID state transition reaches a `global_position` access.

## Deterministic coverage

- `tools/smoke_ui_layout.gd` selects `Minimap`, sends an actual F10-mode left-click outside all HUD bounds, and verifies that selection clears without entering drag state.

## Three concise loops

1. Diagnosis: traced every `global_position` write/read in the F10 input, reparent, snapshot, and test paths; the only nil path was selection clearing before drag initialization. Critique: a blank click is a normal editor action and must not become a failed drag.
2. Correction: scoped drag setup to the selected-control branch and added the direct input contract. Critique: the change affects only editor state, leaving the mine/town HUD and emergent gameplay untouched.
3. Acceptance: RC1 smoke and validation pass; managed F10 injection remains blocked by the configured MCP runtime mismatch, recorded below. Critique: restore the MCP launcher/runtime connection before relying on live visual F10 evidence for a later UI change.

## Verification

- Godot 4.7.1 RC1 `--headless --path . --quit`: exit 0.
- Godot 4.7.1 RC1 `--headless --path . --script res://tools/smoke_ui_layout.gd`: `ui layout smoke: PASS`.
- `godotMCP validate_script` for `src/ui/ui_layout_editor.gd`: valid, 0 errors.
- Managed MCP F10 input was attempted. Its configured launcher started 4.7 stable, but did not connect to the interaction server on port 9090, so F10 could not be injected; its error stream was empty and the managed instance was stopped. The RC1 smoke test is the runtime reproduction coverage for this fix.
