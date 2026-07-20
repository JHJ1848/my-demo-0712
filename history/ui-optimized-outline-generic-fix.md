# UI outline generic-array fix

- `_draw_selected_outline()` receives selection IDs as a non-generic `Array` and explicitly converts the selected value to `String`.
- The smoke test clicks a hierarchy child through `_input`, waits for its queued redraw frame, then executes the outline path.
- Verification: Godot 4.7.1 RC1 headless boot, `smoke_ui_layout.gd`, and MCP `validate_script` all pass. A managed F10 and Minimap click emitted no generic-array error; the managed server later disconnected because port 9090 was already occupied.
