extends SceneTree

## 放置、装饰清理与资源收益验收（headless 自包含，不依赖 9090 交互服务器）：
##   godot --headless --path . --script tools/smoke_placement.gd
## 覆盖屏幕坐标放置、占地内外装饰、精确收益、重复清理、拒绝放置及重启持久化。
const MainScene := preload("res://src/main.tscn")
const SMOKE_SAVE_PATH := "user://smoke-placement-world.json"

var _failures := 0


func _initialize() -> void:
	_run_checks()


func _run_checks() -> void:
	_delete_smoke_save()
	var main := MainScene.instantiate()
	main.save_path = SMOKE_SAVE_PATH
	root.add_child(main)
	await process_frame
	var camera: Camera2D = main.get_node("Camera2D")
	_expect(camera.global_position == Vector2.ZERO, "无输入启动后相机锚定 (0,0)，实际 %s" % camera.global_position)

	# 等价于 MCP 注入点击 (550,300) 放置 工坊（index 2）：走同一条 _place_selected 坐标链。
	var placement_screen := Vector2(300, 140)
	var footprint: Vector2i = main.BUILDING_FOOTPRINTS[2]
	var origin: Vector2i = main._placement_origin_for_screen(placement_screen, footprint)
	_expect(not main._is_pointer_over_ui(placement_screen), "装饰点击位置应落在世界区域")
	await _replace_decorations(main, origin, footprint)
	_expect(main.is_valid_decoration_cell(origin + Vector2i(footprint.x, 0)), "半开区间外的装饰格应为有效地块")
	var resources_before: Dictionary = main._economy.get_snapshot()
	main._select_building(2)
	var build_click := InputEventMouseButton.new()
	build_click.button_index = MOUSE_BUTTON_LEFT
	build_click.pressed = true
	build_click.position = placement_screen
	main._unhandled_input(build_click)
	_expect(main._placed_buildings.size() == 2, "放置成功（起始基地+新建筑），实际 %d" % main._placed_buildings.size())
	var max_id := 0
	for id in main._placed_buildings:
		max_id = maxi(max_id, id)
	var sprite: Sprite2D = main._placed_buildings[max_id]
	var delta: Vector2 = root.get_canvas_transform() * sprite.global_position - placement_screen
	# 锚点是 footprint 底顶点，允许向下偏 footprint 半高（5×5 → +40px）及单格取整误差。
	_expect(absf(delta.x) <= 32.0 and delta.y >= -24.0 and delta.y <= 96.0, "落点投影偏差在锚定容差内，delta=%s" % delta)
	var expected_resources: Dictionary = resources_before.duplicate()
	for resource in main._building_definitions[2]["cost"]:
		expected_resources[resource] -= main._building_definitions[2]["cost"][resource]
	expected_resources["wood"] += 21
	expected_resources["coal"] += 10
	var resources_after_harvest: Dictionary = main._economy.get_snapshot()
	_expect(resources_after_harvest == expected_resources, "建筑成本和树/草/石收益应精确入账，实际 %s" % resources_after_harvest)
	_expect(main.get_decoration_count() == 1 and _has_decoration(main, "smoke.outside"), "仅清理占地内树/草/石，外部装饰应保留")
	_expect(main.hint_label.text.contains("收获") and main.hint_label.text.contains("木材"), "放置反馈应显示收获资源，实际 %s" % main.hint_label.text)
	var duplicate_clear: Dictionary = main._clear_decorations_in_footprint(origin, footprint)
	_expect(duplicate_clear["ok"] and duplicate_clear["removed"].is_empty() and main._economy.get_snapshot() == resources_after_harvest, "重复清理不得重复获得资源")
	main._place_selected(placement_screen)
	_expect(main._placed_buildings.size() == 2 and main.get_decoration_count() == 1 and main._economy.get_snapshot() == resources_after_harvest, "占用格拒绝放置不得清理装饰或改变资源")
	var move_origin := Vector2i(80, 80)
	_register_decoration(main, "smoke.move", "tree", move_origin)
	var resources_before_move: Dictionary = main._economy.get_snapshot()
	main._begin_selected_building_move()
	main._complete_building_move(move_origin)
	_expect(_has_decoration(main, "smoke.move") and main._economy.get_snapshot() == resources_before_move, "移动建筑到装饰上不得清理或收获")

	main.queue_free()
	await process_frame
	var reloaded := MainScene.instantiate()
	reloaded.save_path = SMOKE_SAVE_PATH
	root.add_child(reloaded)
	await process_frame
	_expect(reloaded.get_decoration_count() == 1 and _has_decoration(reloaded, "smoke.outside"), "重启后已收获装饰保持移除，外部装饰仍存在")
	await _assert_save_failure_rollback(reloaded, placement_screen, footprint)
	_finish()


func _replace_decorations(main, origin: Vector2i, footprint: Vector2i) -> void:
	for child in main.decoration_layer.get_children():
		child.queue_free()
	main._registry.clear()
	_register_decoration(main, "smoke.tree", "tree", origin)
	_register_decoration(main, "smoke.grass", "grass", origin + Vector2i(footprint.x - 1, footprint.y - 1))
	_register_decoration(main, "smoke.stone", "stone", origin + Vector2i(1, 1))
	_register_decoration(main, "smoke.outside", "grass", origin + Vector2i(footprint.x, 0))
	await process_frame


func _assert_save_failure_rollback(main, screen_position: Vector2, footprint: Vector2i) -> void:
	var origin: Vector2i = main._placement_origin_for_screen(screen_position, footprint)
	_register_decoration(main, "smoke.save_failure", "tree", origin)
	main._registry.save(SMOKE_SAVE_PATH)
	var resources_before: Dictionary = main._economy.get_snapshot()
	var decorations_before: Array = main.get_decoration_snapshot()
	var sprite_count: int = main.decoration_layer.get_child_count()
	main.save_path = SMOKE_SAVE_PATH + "/blocked"
	main._select_building(2)
	main._place_selected(screen_position)
	await process_frame
	_expect(main.get_building_count() == 1 and main._economy.get_snapshot() == resources_before, "保存失败应回滚建筑放置和完整成本")
	_expect(main.get_decoration_snapshot() == decorations_before and main.decoration_layer.get_child_count() == sprite_count, "保存失败应恢复注册表和装饰精灵")


func _register_decoration(main, id: String, display_kind: String, cell: Vector2i) -> void:
	var asset_id: String = main.DECORATION_ASSETS[display_kind][0]
	var result: Dictionary = main._registry.register({
		"id": id,
		"scenario": main.SCENARIO_ID,
		"kind": "decoration",
		"cell": cell,
		"world_position": main.grid.footprint_anchor(cell, Vector2i.ONE),
		"asset_id": asset_id,
		"metadata": {"display_kind": display_kind},
	})
	_expect(result["ok"], "注册 %s 装饰" % display_kind)
	main._add_registered_decoration(id, display_kind, asset_id, cell)


func _has_decoration(main, id: String) -> bool:
	for element in main.get_decoration_snapshot():
		if element["id"] == id:
			return true
	return false


func _delete_smoke_save() -> void:
	if FileAccess.file_exists(SMOKE_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SMOKE_SAVE_PATH))


func _finish() -> void:
	_delete_smoke_save()
	if _failures == 0:
		print("smoke_placement: all checks passed")
		quit(0)
	else:
		printerr("smoke_placement: %d check(s) failed" % _failures)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
