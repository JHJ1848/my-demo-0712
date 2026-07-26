# LOOP-015 Preview Hint And Shortcuts

Date: 2026-07-21

## Scope

- Place construction information above the visible preview sprite instead of beside the pointer.
- Add Q cancellation and H visual-only horizontal mirroring in build preview.

## Red/Green Evidence

- `Godot_v4.7.1-rc1_mono_win64_console.exe --version` reported
  `4.7.1.rc1.mono.official.17e2686e0`.
- The first run of `res://tools/smoke_preview_hint_shortcuts.gd` failed five expected checks:
  no visible-top screen API, no preview-owned hint refresh, no H mirror, no Q cancellation,
  and no Q hint clear.
- After the minimal implementation, the same RC1 smoke exited 0. It proved a 12px gap between
  the construction information bottom and preview visible top, retained that gap after camera
  pan, verified H only changed `flip_h` while footprint and preview size stayed unchanged, and
  verified Q cleared both preview and ConstructionInfo.

## Runtime Attempt

- MCP Main UI inspection returned the live compact five-tab tray and its first card at
  `(112, 980)` to `(190, 1040)`. Clicking `(150, 1010)` entered preview.
- Runtime inspection then returned `preview_enabled=true`, `hint_visible=true`,
  `hint_bottom=707.7`, `preview_top=719.7`, and a 12px anchor gap.
- The bundled MCP launcher used Godot 4.7 stable rather than the required RC1. Its interaction
  connection disconnected immediately after the initial UI call, so H/Q injection, screenshot,
  performance, and final log collection could not be accepted. The managed project was stopped.
- An RC1 headless viewport screenshot attempt did not return within 50 seconds and was
  terminated. No screenshot artifact was left behind.

## Remaining Risk

- Formal visual screenshot and performance evidence remain blocked by the stable-MCP/RC1
  mismatch and connection failure. The focused RC1 smoke remains the accepted behavior proof.
