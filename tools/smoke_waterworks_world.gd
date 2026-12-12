extends SceneTree

## 仅在隔离 user:// 中运行。暂停自然时钟，用真实派工、移动和经济秒拍逐步验收。
const Main := preload("res://src/main.tscn")
const Fixture := preload("res://tools/smoke_game_save.gd")
const Registry := preload("res://src/world/world_element_registry.gd")
const Network := preload("res://src/world/waterworks_network.gd")
const Validator := preload("res://src/world/save_slot_validator.gd")
const Economy := preload("res://src/economy/economy.gd")
const FIRST := Validator.FIRST_WATERWORK_ID

var town
var checks := 0
var failures := 0
var path := "user://waterworks-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	node_added.connect(Fixture.silence_fixture_music)
	root.size = Vector2i(1980, 1080)
	root.content_scale_size = root.size
	root.notify_mouse_entered()
	_open()
	for frame in 5:
		await process_frame
	_check(town.grid.waterworks.is_empty() and not _metadata().has("waterworks"), "old save has no waterworks")
	var hover := _site("wheel")
	var screen := _focus(hover)
	town.hud._waterTab.pressed.emit()
	for key in [KEY_2, KEY_3, KEY_1]:
		_key(key)
		var kind: String = town.hud._waterMenu.cards.keys()[key - KEY_1]
		_check(town.waterwork_status().kind == kind and not town._preview_enabled, "waterworks number selects " + kind)
	town.select_waterwork("wheel")
	for key in range(KEY_4, KEY_9 + 1):
		_key(key)
		_check(town.waterwork_status().kind == "wheel" and not town._preview_enabled, "hidden card blocked " + str(key - KEY_1 + 1))
	town._waterworks.update_preview(screen)
	_check(town.waterwork_status().kind == "wheel" and not town.waterwork_status().ok, "HUD selects unaffordable wheel")
	_click(screen)
	_check(town.grid.waterworks.is_empty(), "insufficient stock")
	town._economy.refund({"wood": 300, "stone": 300})
	_check(town.waterwork_status().ok and "石材" in town.waterwork_status().message, "cost refresh")
	for key in [KEY_Q, KEY_ESCAPE]:
		_key(key)
		_check(town.waterwork_status().kind.is_empty(), "cancel by key")
		town.select_waterwork("wheel")
	_click(screen, MOUSE_BUTTON_RIGHT)
	_check(town.waterwork_status().kind.is_empty(), "cancel by right click")
	await process_frame
	_key(KEY_1)
	_check(town._preview_enabled and town._selected_index == town._card_buttons[0].get_meta("definition_index"), "normal tray regains number keys")
	town.select_waterwork("wheel")
	_check(not town._preview_enabled, "waterworks cancels normal construction")
	town._select_building(0)
	_check(town.waterwork_status().kind.is_empty() and town._preview_enabled, "building cancels waterworks")
	town.select_waterwork("wheel")
	town.hud._layout_editor.set_editing_mode(true)
	_key(KEY_2)
	_check(town.waterwork_status().kind == "wheel", "F10 owns number keys")
	_click(screen)
	_check(town.grid.waterworks.is_empty(), "layout editor blocks placement")
	town.hud._layout_editor.set_editing_mode(false)
	town.select_waterwork("wheel")
	town.hud.open_town_map()
	_click(screen)
	_check(town.grid.waterworks.is_empty() and town.waterwork_status().kind.is_empty(), "map cancels and blocks")
	town.hud.close_town_map()
	screen = _focus(hover)
	town.select_waterwork("wheel")
	town._waterworks.update_preview(screen)
	var plan: Dictionary = town._waterworks._plan.duplicate(true)
	if not _check(town.waterwork_status().ok, "valid preview " + town.waterwork_status().message):
		_finish()
		return
	var cost := Economy.waterwork_cost(plan)
	var before: Dictionary = town._economy.get_snapshot()
	var flow: Dictionary = town._economy.export_state().resource_flow
	_fail_writes(true)
	_click(screen)
	_check(town.grid.waterworks.is_empty() and town._economy.get_snapshot() == before and not _metadata().has("waterworks"), "write failure rolls back")
	_check(town._economy.export_state().resource_flow == flow and not town._worker_manager._pending_construction_tasks.has(FIRST), "rollback includes spending and tasks")
	_fail_writes(false)
	_click(screen)
	if not _check(town.grid.waterworks.has(FIRST), "click creates wheel"):
		_finish()
		return
	var wheel: Dictionary = town.grid.waterworks[FIRST]
	var paid: Dictionary = town._economy.get_snapshot()
	_check(wheel.channel == plan.channel and wheel.anchor == plan.anchor and town.waterwork_status().kind.is_empty(), "commit exactly preview and exit")
	_check(paid.wood == before.wood - cost.wood and paid.stone == before.stone - cost.stone, "single debit")
	_check(not town.grid.can_place(wheel.entry, Vector2i(2, 2)) and town._road_network.place_road(wheel.entry), "channel reserves construction but allows road")
	town._on_worker_road_built(wheel.entry)
	town._economy.run_production_tick()
	_check(town._economy.get_snapshot().water == paid.water, "unfinished wheel has no flow")
	_work(wheel, 0.25)
	var progress: float = wheel.progress
	_check(progress >= 0.25 and progress < 1.0, "real worker started construction")
	_fail_writes(true)
	_check(not town._waterworks.advance_building_construction(FIRST, 4.0) and not wheel.complete and wheel.progress == progress, "failed completion keeps site")
	_fail_writes(false)
	town._economy.run_production_tick()
	_check(town._economy.get_snapshot().water == paid.water and town._worker_manager._pending_construction_tasks.has(FIRST), "failed completion neither delivers nor cancels")
	_check(town.save_game_slot(1).ok, "save construction")
	_bad_slots()
	var result: Dictionary = town.load_game_slot(1)
	if not _check(result.ok, "load construction " + str(result)):
		_finish()
		return
	await scene_changed
	town = current_scene
	town._simulation_speed.select(0)
	wheel = town.grid.waterworks[FIRST]
	_check(is_equal_approx(wheel.progress, progress) and wheel.channel == plan.channel and town._economy.get_snapshot() == paid, "resume exact progress and stock")
	_work(wheel, 1.0)
	_check(wheel.complete, "worker completes resumed wheel")
	town._economy.run_production_tick()
	_check(town._economy.get_snapshot().water == paid.water + 1, "one water per tick")
	_check(town._save_world_if_dirty(), "save complete wheel")
	town.free()
	_open()
	await process_frame
	wheel = town.grid.waterworks[FIRST]
	_check(town._economy.get_snapshot().water == paid.water + 1, "no delivery on reload")
	town._economy.run_production_tick()
	_check(town._economy.get_snapshot().water == paid.water + 2, "resumes delivery")
	_test_bridges()
	await _test_wheel_face(wheel)
	_remove_wheel(wheel)
	# 等确认弹窗的收起声自然结束，避免脚本强退截断真实的界面音频。
	await create_timer(0.8).timeout
	_finish()


func _test_bridges() -> void:
	var id := FIRST
	for kind in ["wood_bridge", "stone_bridge"]:
		id += 1
		var target := _focus(_site(kind))
		town.select_waterwork(kind)
		_click(target)
		if not _check(town.grid.waterworks.has(id), "place " + kind + " " + town.waterwork_status().message):
			return
		var bridge: Dictionary = town.grid.waterworks[id]
		_check(not town.grid.is_bridge_cell(bridge.anchor), "deck closed during work")
		_work(bridge, 1.0)
		_check(town.grid.is_bridge_cell(bridge.anchor), "worker opens " + kind)
		_click(_focus(bridge.cells[bridge.cells.size() / 2]), MOUSE_BUTTON_RIGHT)
		_check(town._waterworks._dialog.visible and town._waterworks._pending_removal == id and town.grid.waterworks.has(id), "bridge confirmation")
		_cancel()
		_check(town.grid.is_bridge_cell(bridge.anchor), "cancel leaves bridge")


func _test_wheel_face(wheel: Dictionary) -> void:
	_focus(wheel.anchor)
	var controller = town._waterworks
	var sprite: Sprite2D = controller._view.get_node("Waterwork%d/Wheel" % FIRST)
	var dialog: ConfirmationDialog = controller._dialog
	# 取高出地面、落在本设施占格之外的轮面，覆盖图集偏移与不同动画帧。
	for frame in [0, 7, 15]:
		sprite.frame = frame
		var hit := false
		for y in range(-84, -28, 4):
			for x in range(-36, 37, 4):
				var local := Vector2(x, y)
				var world := sprite.to_global(local)
				if town.grid.waterwork_at(town.grid.world_to_cell(world)) == -1 and sprite.is_pixel_opaque(local):
					_click(town.camera.world_to_screen(world), MOUSE_BUTTON_RIGHT)
					hit = true
					break
			if hit:
				break
		_check(hit and dialog.visible and controller._pending_removal == FIRST, "opaque wheel face frame " + str(frame))
		if dialog.visible:
			await process_frame
			_check(dialog.get_cancel_button().has_focus(), "safe focus")
			if frame == 0:
				var label := dialog.get_label()
				print("HYDRO dialog=", dialog.size, " label=", label.get_rect(), " text=", label.get_combined_minimum_size())
				_check(dialog.size.x >= 400 and dialog.size.y >= 168 and label.get_line_count() == 2 \
						and label.position.x >= 20 and label.position.y >= 16 \
						and label.size.x >= label.get_combined_minimum_size().x and label.get_rect().end.y <= dialog.get_cancel_button().global_position.y,
						"two lines clear the panel edges and buttons")
			_cancel()
	var corner := sprite.to_global(sprite.get_rect().position + Vector2.ONE)
	_check(not controller.request_removal(town.camera.world_to_screen(corner)), "transparent corner outside facility passes through")
	if dialog.visible:
		_cancel()


func _remove_wheel(wheel: Dictionary) -> void:
	var target := _focus(wheel.channel.back())
	_click(target, MOUSE_BUTTON_RIGHT)
	var dialog: ConfirmationDialog = town._waterworks._dialog
	_check(dialog.visible and town._waterworks._pending_removal == FIRST and "水车" in dialog.dialog_text, "channel names wheel")
	_check(dialog.title == "删除水利设施" and dialog.ok_button_text == "确认删除" and dialog.dialog_text.count("\n") == 1 \
			and "删除" in dialog.dialog_text and "不会退回" in dialog.dialog_text, "two-line named delete and material notice")
	_fail_writes(true)
	_confirm()
	_check(town.grid.waterwork_at(wheel.exit) == FIRST, "failed removal restores wheel")
	_fail_writes(false)
	_click(target, MOUSE_BUTTON_RIGHT)
	_confirm()
	var water: int = town._economy.get_snapshot().water
	town._economy.run_production_tick()
	_check(town._economy.get_snapshot().water == water and town.grid.waterwork_at(wheel.entry) == -1, "removal stops delivery")
	_check(town._road_network.has_road(wheel.entry), "removal preserves crossing road")
	_check(town.save_game_slot(2).ok and town._read_save_slot(Registry.new(), town._save_slot_path(2)).ok, "surviving bridges validate")


func _bad_slots() -> void:
	town._registry.flush_async_saves()
	var digest := FileAccess.get_sha256(path)
	var slot: String = town._save_slot_path(3)
	var candidate := Registry.new()
	candidate.load(town._save_slot_path(1))
	for field in ["progress", "channel", "id", "axis", "duplicate", "complete", "next_id", "kind", "overlap"]:
		var meta := _metadata()
		var record: Dictionary = meta.waterworks.records[0]
		match field:
			"progress": record.progress = 1.5
			"channel": record.channel.pop_back()
			"id": record.id = 1
			"axis": record.axis = [0.5, 0]
			"duplicate": meta.waterworks.records.append(record)
			"complete": record.complete = true
			"next_id": meta.waterworks.next_id = FIRST
			"kind": record.kind = "invalid"
			"overlap":
				var second := record.duplicate(true)
				second.id = FIRST + 1
				meta.waterworks.records.append(second)
				meta.waterworks.next_id = FIRST + 2
		_check(candidate.update(town._game_meta_slot(), {"metadata": meta}).ok and candidate.save_snapshot(slot).ok, "bad fixture " + field)
		var result: Dictionary = town.load_game_slot(3)
		_check(not result.ok and "水利" in result.reason and FileAccess.get_sha256(path) == digest, "atomic rejection " + field)


func _metadata() -> Dictionary:
	return town._registry.get_element(town._game_meta_slot()).metadata


func _open() -> void:
	town = Main.instantiate()
	town.generation_seed = 712
	town.save_path = path
	root.add_child(town)
	current_scene = town
	town._simulation_speed.select(0)
	town._worker_manager.set_dispatch_seed(41)


func _site(kind: String) -> Vector2i:
	var blocked := Validator.blocked_cells(town._registry, town.SCENARIO_ID, "decoration")
	var plaza: Rect2i = town._waterworks._plaza()
	var cells: Array = town.grid.water_cells.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	for cell in cells:
		var plan := Network.plan(town.grid, kind, cell, plaza, blocked)
		if plan.ok:
			return cell
	_check(false, "fixture site for " + kind)
	return Vector2i.ZERO


func _work(record: Dictionary, target: float) -> void:
	for step in 3000:
		if record.progress >= target:
			break
		town._worker_manager._process(0.05)
	print("HYDRO ", record.kind, " ", record.entry, " channel=", record.channel.size(), " span=", record.cells.size(), " progress=", record.progress)


func _focus(cell: Vector2i) -> Vector2:
	var point: Vector2 = town.grid.cell_to_world_center(cell)
	town.camera.focus_world_position(point)
	return town.camera.world_to_screen(point)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)


func _click(screen: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = screen
		event.button_index = button
		event.pressed = pressed
		root.push_input(event, true)


func _fail_writes(enabled: bool) -> void:
	town._registry.flush_async_saves()
	var file := ProjectSettings.globalize_path(path + ".tmp")
	_check((DirAccess.make_dir_absolute(file) if enabled else DirAccess.remove_absolute(file)) == OK, "toggle real disk failure")


func _confirm() -> void:
	town._waterworks._dialog.hide()
	town._waterworks._dialog.confirmed.emit()


func _cancel() -> void:
	town._waterworks._dialog.hide()
	town._waterworks._dialog.canceled.emit()


func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("HYDRO " + message)
	return ok


func _finish() -> void:
	town.free()
	print("HYDRO checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
