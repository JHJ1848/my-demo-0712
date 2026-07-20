# Texture Directory And Container Texture Editing (2026-07-19)

- Replaced the all-Control tree with a draggable, viewport-clamped TextureRect directory.
- Directory selection synchronizes with canvas selection, expands the active item, and flashes its outline without changing the component transform.
- Locked/hidden textures are excluded. Direct Container TextureRect children are listed and become editable by a scoped editor-overlay detachment; their original parent remains the movement boundary and is restored by reset.
- Verification: Godot 4.7 RC1 headless startup and `res://tools/smoke_ui_layout.gd` passed. The MCP port was already occupied, so no live MCP capture was claimed.
