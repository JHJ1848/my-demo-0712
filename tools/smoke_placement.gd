extends SceneTree

## 放置、装饰清理与资源收益验收（headless 自包含，不依赖 9090 交互服务器）：
## 复跑前先隔离 user://，见 docs/memory/validation-tools.md。
## 覆盖屏幕坐标放置、装饰收益、移动、拒绝放置及重启持久化。
const MainScene := preload("res://src/main.tscn")
const KITCHEN_INDEX := 2

var _save_path := "user://smoke-placement-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _failures := 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	paused = true # 固定经济时钟和工人调度，所有操作由夹具显式推进。
	var main := _load_world()
	await process_frame
	var camera: Camera2D = main.get_node("Camera2D")
	_expect(camera.global_position == Vector2.ZERO, "无输入启动后相机锚定 (0,0)，实际 %s" % camera.global_position)

	# 直接调用同一个点击处理入口，覆盖屏幕坐标到占地格的换算。
	var placement_screen := Vector2(300, 140)
	var footprint: Vector2i = main.BUILDING_FOOTPRINTS[KITCHEN_INDEX]
	var origin: Vector2i = main._placement_origin_for_screen(placement_screen, footprint)
	_expect(not main._is_pointer_over_ui(placement_screen), "装饰点击位置应落在世界区域")
	await _replace_decorations(main, origin, footprint)
	_expect(main.is_valid_decoration_cell(origin + Vector2i(footprint.x, 0)), "半开区间外的装饰格应为有效地块")
	var resources_before: Dictionary = main._economy.get_snapshot()
	main._select_building(KITCHEN_INDEX)
	var build_click := InputEventMouseButton.new()
	build_click.button_index = MOUSE_BUTTON_LEFT
	build_click.pressed = true
	build_click.position = placement_screen
	main._unhandled_input(build_click)
	var placement_id: int = main._selected_placed_id
	if not _expect(main.get_building_count() == 2 and main.grid.get_placement(placement_id).get("origin") == origin, "点击应在预期占地放置建筑"):
		main.free()
		_finish()
		return
	var sprite: Sprite2D = main._placed_buildings[placement_id]
	camera.force_update_scroll()
	var delta: Vector2 = root.get_canvas_transform() * sprite.global_position - placement_screen
	# 锚点是占地底顶点，允许半个占地高度及单格取整误差。
	_expect(absf(delta.x) <= 32.0 and delta.y >= -24.0 and delta.y <= 96.0, "落点投影偏差在锚定容差内，delta=%s" % delta)
	var construction: Dictionary = main.get_construction_status(placement_id)
	_expect(construction.get("is_constructing") == true and construction.get("materials_needed") == main._building_definitions[KITCHEN_INDEX]["cost"], "放置后登记待运料的工地")
	var expected_resources: Dictionary = resources_before.duplicate()
	expected_resources["wood"] += 21
	expected_resources["stone"] += 10
	var resources_after_harvest: Dictionary = main._economy.get_snapshot()
	_expect(resources_after_harvest == expected_resources, "落位时只记清理收益，木材 +21、石材 +10，实际 %s" % resources_after_harvest)
	_expect(main.get_decoration_count() == 1 and _has_decoration(main, "smoke.outside"), "仅清理占地内树/草/石，外部装饰应保留")
	_expect(main.hint_label.text.contains("收获") and main.hint_label.text.contains("木材"), "放置反馈应显示收获资源，实际 %s" % main.hint_label.text)
	var duplicate_clear: Dictionary = main._clear_decorations_in_footprint(origin, footprint)
	_expect(duplicate_clear["ok"] and duplicate_clear["removed"].is_empty() and main._economy.get_snapshot() == resources_after_harvest, "重复清理不得重复获得资源")
	main._place_selected(placement_screen)
	_expect(main._placed_buildings.size() == 2 and main.get_decoration_count() == 1 and main._economy.get_snapshot() == resources_after_harvest, "占用格拒绝放置不得清理装饰或改变资源")
	var move_origin := Vector2i(80, 80)
	_register_decoration(main, "smoke.move", "tree", move_origin)
	var resources_before_move: Dictionary = main._economy.get_snapshot()
	main._selected_placed_id = placement_id
	main._begin_selected_building_move()
	main._complete_building_move(move_origin)
	_expect(main.grid.get_placement(placement_id).get("origin") == move_origin and not _has_decoration(main, "smoke.move") and main._economy.get_snapshot() == resources_before_move, "移动应清除新占地装饰且不发放收益")

	main.queue_free()
	await process_frame
	var reloaded := _load_world()
	await process_frame
	_expect(reloaded.get_building_count() == 2 and not reloaded.get_town_square_placement().is_empty(), "重启后保留广场和玩家建筑")
	_expect(reloaded.get_decoration_count() == 1 and _has_decoration(reloaded, "smoke.outside"), "重启后已收获装饰保持移除，外部装饰仍存在")
	await _assert_save_failure_rollback(reloaded, placement_screen, footprint)
	reloaded.free()
	_finish()


func _load_world() -> Node:
	var main := MainScene.instantiate()
	main.save_path = _save_path
	main.generation_seed = 1
	root.add_child(main)
	main._auto_gather.set_enabled(false)
	return main


func _replace_decorations(main, origin: Vector2i, footprint: Vector2i) -> void:
	for child in main.decoration_layer.get_children():
		child.queue_free()
	# 仅替换装饰，保留广场和存档元数据供重载校验。
	for element in main.get_decoration_snapshot():
		main._registry.remove(element["id"])
	_register_decoration(main, "smoke.tree", "tree", origin)
	_register_decoration(main, "smoke.grass", "grass", origin + Vector2i(footprint.x - 1, footprint.y - 1))
	_register_decoration(main, "smoke.stone", "stone", origin + Vector2i(1, 1))
	_register_decoration(main, "smoke.outside", "grass", origin + Vector2i(footprint.x, 0))
	await process_frame


func _assert_save_failure_rollback(main, screen_position: Vector2, footprint: Vector2i) -> void:
	var origin: Vector2i = main._placement_origin_for_screen(screen_position, footprint)
	if not _expect(main.grid.can_place(origin, footprint), "回滚夹具的占地必须可放置"):
		return
	_register_decoration(main, "smoke.save_failure", "tree", origin)
	if not _expect(main._registry.save(_save_path)["ok"] and FileAccess.file_exists(_save_path), "回滚夹具先写入可用的测试存档"):
		return
	var building_ids: Array = main._placed_buildings.keys()
	var resources_before: Dictionary = main._economy.get_snapshot()
	var decorations_before: Array = main.get_decoration_snapshot()
	var sprite_count: int = main.decoration_layer.get_child_count()
	# 把文件用作父目录，确保实际失败发生在装饰清理的写盘阶段。
	main.save_path = _save_path + "/blocked"
	main._select_building(KITCHEN_INDEX)
	main._place_selected(screen_position)
	_expect(main.hint_label.text.contains("装饰清理保存失败"), "放置必须触发装饰清理的保存失败分支")
	main.save_path = _save_path
	await process_frame
	_expect(main._placed_buildings.keys() == building_ids and main.grid.can_place(origin, footprint) and main._economy.get_snapshot() == resources_before, "保存失败应释放占地并保持建筑和账本一致")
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


func _finish() -> void:
	if _failures == 0:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_save_path))
		print("smoke_placement: all checks passed")
	else:
		printerr("smoke_placement: %d check(s) failed, save: %s" % [_failures, _save_path])
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
	return condition
