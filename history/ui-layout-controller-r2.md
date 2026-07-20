# UI layout controller R2

- Added the runtime `UiLayoutEditor` before composing the HUD, then registered the nine named HUD roots once their existing controls were mounted. The top title and resource roots leave their HBox after its first layout pass so editor drag/scale values persist.
- Build-card summary text now uses the existing tooltip's building name; tooltip retains footprint and cost supplied by `main.gd`.
- Added a mouse-ignoring construction information board, exposed through `show_construction_info(name, footprint, is_valid)` and `hide_construction_info()`.
- The inspection panel is handled in its dedicated follow-up change; no scene or texture stretch settings were modified here.
- Validation: `validate_script` reports both owned scripts valid. Godot 4.7.1 RC1 headless startup completed without parse/load errors; live MCP UI capture was unavailable because port 9090 was already held.
