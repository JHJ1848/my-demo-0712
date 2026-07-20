# HUD tray scene pass R2

- `HUD/BottomPanel` now uses the approved 1075 × 152 `panel_build_tray_hd.png` at a centered-bottom 1280 × 720 default (`x=102.5`, `y=568`), while remaining a normal runtime-editable `Control`.
- `Backdrop` uses `TextureRect.STRETCH_KEEP_ASPECT_CENTERED`; the scene does not stretch the texture.
- The existing `HUD/BottomPanel/Margin/Content/ItemBar` path is unchanged. Its 60/22/60/18 content insets leave a 955 × 112 region for the 111 × 107 build cards.
- Verification: the registered Godot 4.7.1 RC1 console passed `--headless --path . --quit` after importing the new texture; `git diff --check` passed. The only remaining startup log is the pre-existing MCP port 9090 listener contention.
