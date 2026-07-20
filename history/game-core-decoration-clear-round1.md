# Round 1：建筑放置清理装饰

- 新建建筑在网格和经济放置事务均成功后，清理占地内已注册的 tree、stone、grass；收益分别为 wood 20、coal 10、wood 1，并通过 Economy.refund 一次性入账。
- 被清理记录立即从 WorldElementRegistry 与对应 Sprite2D 删除，并走 `save_if_dirty(save_path)`；已收获后的 0..初始目标数量装饰记录在重启时可恢复，不再被重新生成。
- `tools/smoke_placement.gd` 使用专用 `user://smoke-placement-world.json`，启动前后只删除该存档；覆盖占地内外、精确成本/收益、重复清理、拒绝放置与重启恢复。

## Gates

- `Godot_v4.7.1-rc1_mono_win64_console.exe --headless --path . --quit`：通过（端口 9090 已占用时保留既有 McpInteractionServer warning）。
- `Godot_v4.7.1-rc1_mono_win64_console.exe --headless --path . --script res://tools/smoke_placement.gd`：通过。
- godot-mcp `validate_script src/main.gd`：通过，0 errors。

## Windowed Visual Evidence

- `tools/capture_decoration_clear.gd` uses only `user://capture-decoration-clear-world.json`, deletes that exact file before and after capture, and saves [building-decoration-clear-1280x720.png](../artifacts/screenshots/building-decoration-clear-1280x720.png).
- The registered Godot 4.7.1 RC1 console ran the capture script with exit `0`; output is a nonblank 1,732,063-byte `1280×720` PNG. Runtime output recorded `wood=841`, `coal=10`, one remaining decoration, and the exact harvest hint text.
- Visual review after the HUD label fill fix: the placed kitchen, resource HUD (`wood=841`, `coal=10`), and readable harvest feedback are visible. The hint now lays out at `306×53` pixels and reads `厨房 放置成功，-180 木材；清理装饰并收获 +21 木材 +10 煤炭`.

## Atomic Rollback Fix

- Decoration removal now returns `{ok, removed, harvested}`. Matching sprites are freed and yield is credited only after registry persistence succeeds. A save failure restores the removed registry entries and the placement is fully rolled back through grid removal, sprite removal, and Economy's full-cost `rollback_placed_building` transaction.
- The focused smoke test now awaits the forced-failure coroutine after sending a real preview-mode decoration click, proving the half-open boundary cell remains, moving onto a decoration earns nothing, and an `open_temp_failed` save restores buildings, resources, registry records, and sprites before the test exits.
- Revalidated: RC1 headless startup, `smoke_placement.gd`, windowed `capture_decoration_clear.gd`, and godot-mcp validation of `main.gd`, `economy.gd`, `hud_controller.gd`, and both scripts all passed. The refreshed PNG is nonblank `1280×720` (1,745,573 bytes).
