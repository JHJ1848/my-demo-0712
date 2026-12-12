extends SceneTree

const MainScene := preload("res://src/main.tscn")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var main := MainScene.instantiate()
	main.generation_seed = 712
	main.save_path = "user://smoke_worker_detail_cargo_refresh_%d.json" % Time.get_ticks_msec()
	root.add_child(main)
	for _frame in 8:
		await process_frame

	var worker_manager: Node = main.get("_worker_manager")
	var worker_id := "worker-1"
	var workers: Dictionary = worker_manager.get("_workers")
	var worker: Dictionary = workers[worker_id]
	worker["cargo"] = {}
	workers[worker_id] = worker
	worker_manager.set("_workers", workers)
	_show_worker_details(main, worker_id)

	var inspection := (main.get_node("HUD") as CanvasLayer).get("_inspection_panel") as Control
	_expect(_contains_labels(_labels_under(inspection), ["存储 0/20"]), "worker detail starts with an empty 20-slot cargo grid")
	var grid := (inspection.get("_storage_box") as Control).find_child("StorageGrid", true, false) as GridContainer
	_expect(grid.columns == 5 and grid.get_child_count() == 20, "worker detail renders 20 storage cells in five columns")

	worker["cargo"] = {"wood": 5}
	workers[worker_id] = worker
	worker_manager.set("_workers", workers)
	await process_frame
	_expect(_contains_labels(_labels_under(inspection), ["存储 5/20"]), "open worker detail refreshes after material pickup")
	grid = (inspection.get("_storage_box") as Control).find_child("StorageGrid", true, false) as GridContainer
	_expect(_occupied_cells(grid) == 5, "refreshed cargo grid shows five carried materials")

	# 让持有五份木材的工人连续走完两格，并始终检查同一批详情节点。
	worker_manager.set_process(false)
	var sprite: Sprite2D = worker.sprite
	var portrait: TextureRect = inspection.get("_texture_rect")
	var position_row := inspection.find_child("Field_位置", true, false)
	var position_value := position_row.get_child(-1) as Label
	var first_cell := grid.get_child(0)
	var logical_cell: Vector2i = worker.cell
	sprite.position = sprite.position.lerp(main.grid.cell_to_world_center(logical_cell + Vector2i.RIGHT), 0.5)
	await process_frame
	await process_frame
	_expect(position_value.text == "%d, %d" % [logical_cell.x, logical_cell.y], "between cells the detail still reports the last logical cell")
	var start := Vector2i(8, 7)
	while start.y < 40 and not main.grid.can_place(start, Vector2i(3, 1)):
		start.y += 1
	worker.cell = start
	sprite.position = main.grid.cell_to_world_center(start)
	worker.route = [start, start + Vector2i.RIGHT, start + 2 * Vector2i.RIGHT]
	worker.route_index = 1
	worker.target_cell = worker.route.back()
	worker.task_state = "idle_wander"
	for step in 2:
		var target: Vector2i = worker.route[step + 1]
		for tick in 120:
			worker_manager._process(1.0 / 60.0)
			if worker.cell == target:
				break
		await process_frame
		await process_frame
		var expected := "%d, %d" % [target.x, target.y]
		_expect(worker.cell == target and position_value.text == expected, "position follows the worker arriving at " + expected)
		_expect(inspection.get("_snapshot").rows[0][1] == expected and position_row.get_meta(inspection.TooltipPlacement.TEXT_META) == "位置 · " + expected, "snapshot and tooltip match the displayed cell")
		_expect(position_row == inspection.find_child("Field_位置", true, false) and portrait == inspection.get("_texture_rect") and grid.get_child(0) == first_cell and _occupied_cells(grid) == 5, "movement with unchanged cargo preserves position, portrait and cargo nodes")

	# 后续动作可用 Sprite2D 网格和区域裁切。
	sprite.texture = sprite.get_meta("idle_frame").atlas
	sprite.hframes = 8
	sprite.vframes = 8
	sprite.frame_coords = Vector2i(3, 5)
	sprite.flip_h = true
	await process_frame
	await process_frame
	_expect(portrait.texture.atlas == sprite.texture and portrait.texture.region == Rect2(216, 420, 72, 84) and portrait.flip_h, "selected worker grid frame and horizontal flip reach the portrait")
	_expect(grid == inspection.get("_storage_box").find_child("StorageGrid", true, false), "animating a portrait preserves the cargo cells")
	sprite.hframes = 1
	sprite.vframes = 1
	sprite.region_enabled = true
	sprite.region_rect = Rect2(72, 168, 72, 84)
	sprite.flip_v = true
	await process_frame
	await process_frame
	_expect(portrait.texture.region == sprite.region_rect and portrait.flip_v, "selected worker subregion and vertical flip reach the portrait")

	worker.cell = start + Vector2i(3, 0)
	worker.cargo = {}
	await process_frame
	await process_frame
	var arrived: Vector2i = worker.cell
	_expect(_contains_labels(_labels_under(inspection), ["存储 0/20", "%d, %d" % [arrived.x, arrived.y]]), "cargo refresh also reports the newly reached cell")

	await _show_worker_details(main, "worker-2")
	var second: Dictionary = workers["worker-2"]
	var second_position := inspection.find_child("Field_位置", true, false).get_child(-1) as Label
	worker.cell = Vector2i(-11, -11)
	second.cell = Vector2i(-6, 3)
	await process_frame
	await process_frame
	_expect(second_position.text == "-6, 3" and inspection.get("_portrait_source") == second.sprite, "selecting another worker replaces both bindings")
	main._select_building_for_inspection(main._placed_buildings.keys()[0])
	_expect(inspection.get("_portrait_source") == null and not inspection.get("_snapshot").has("read_worker_cell"), "building inspection releases the selected worker")
	await _show_worker_details(main, worker_id)
	for item in main.decoration_layer.get_children():
		var point: Vector2 = item.get_global_transform_with_canvas() * item.get_rect().get_center()
		if item.has_meta("registry_id") and main._pick_item_at_screen(point) == item and main._building_at_screen(point, item).is_empty():
			main._inspect_at_screen_position(point)
			break
	_expect(not main._selected_resource_element_id.is_empty() and inspection.get("_portrait_source") == null and not inspection.get("_snapshot").has("read_worker_cell"), "resource inspection releases the selected worker")
	await _show_worker_details(main, worker_id)
	_expect(main._selected_resource_element_id.is_empty() and inspection.get("_portrait_source") == sprite, "short-clicking a worker releases the selected resource")

	var read_cell: Callable = inspection.get("_snapshot")["read_worker_cell"]
	var last_cell: Vector2i = worker.cell
	worker_manager.remove_all_workers()
	main._sync_worker_detail()
	_expect(main.get("_selected_worker_id").is_empty() and read_cell.call() == last_cell, "removal clears selection and a pending position read is safe")
	await process_frame
	await process_frame
	_expect(inspection.get("_portrait_source") == null and not inspection.get("_snapshot").has("read_worker_cell"), "inspection releases the removed worker's portrait and position")

	main.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	_finish()


func _show_worker_details(main: Node, worker_id: String) -> void:
	var sprite := main.get_node("World/Roles").get_children().filter(func(child: Node) -> bool: return str(child.get_meta("worker_id", "")) == worker_id)[0] as Sprite2D
	main.set("_pressed_worker_id", worker_id)
	main.set("_pressed_worker_sprite", sprite)
	main.call("_finish_worker_short_press")
	await process_frame


func _occupied_cells(grid: GridContainer) -> int:
	var occupied := 0
	for cell in grid.get_children():
		if cell.has_node("Icon"):
			occupied += 1
	return occupied


func _labels_under(node: Node) -> Array[String]:
	var result: Array[String] = []
	if node is Label:
		result.append((node as Label).text)
	for child in node.get_children():
		result.append_array(_labels_under(child))
	return result


func _contains_labels(labels: Array[String], expected: Array[String]) -> bool:
	for value in expected:
		if not labels.has(value):
			return false
	return true


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
		return
	_failures += 1
	printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_worker_detail_cargo_refresh: PASS")
		quit(0)
	else:
		printerr("smoke_worker_detail_cargo_refresh: %d check(s) failed" % _failures)
		quit(1)
