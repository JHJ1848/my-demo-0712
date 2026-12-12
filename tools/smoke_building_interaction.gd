extends SceneTree

## Formal scene with a private save and a manually stepped worker manager.
const SaveFixture := preload("res://tools/smoke_game_save.gd")
const MainScene = preload("res://src/main.tscn")
const Metrics = preload("res://src/world/texture_metrics_cache.gd")
const AnimSprite = preload("res://src/world/animated_building_sprite.gd")
const VIEW_SIZE := Vector2i(1980, 1080)
const MILL_ORIGIN := Vector2i(12, -10)
const HOUSE_ORIGIN := Vector2i(17, 2)
const WORKER := "smoke-worker"

var _save_path := "user://smoke-building-interaction-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	node_added.connect(SaveFixture.silence_fixture_music)
	create_timer(15.0).timeout.connect(func() -> void:
		printerr("BUILDING_INTERACTION_SMOKE timed out")
		quit(1)
	)
	root.gui_embed_subwindows = true
	root.content_scale_size = VIEW_SIZE
	root.size = VIEW_SIZE
	var main := _load_world()
	await _settle()
	main._worker_manager.remove_all_workers()
	main._economy.refund({"wood": 100, "stone": 10})
	await process_frame
	var starter := _place(main, 0, Vector2i(-15, -12))
	_deliver_materials(main, starter)
	if not _expect(main.advance_building_construction(starter, 24.0), "delivered wood completes the first residence and unlocks the sawmill"):
		quit(1)
		return
	var mill := _place(main, 13, MILL_ORIGIN)
	var house := _place(main, 0, HOUSE_ORIGIN)
	if not _expect(mill > 0 and house > 0 and mill != house, "formal placement created two construction sites"):
		quit(1)
		return

	_check_frames(main, mill)
	_deliver_materials(main, mill)
	if not _expect(main.advance_building_construction(mill, 36.0), "normal construction completes"):
		quit(1)
		return
	_deliver_materials(main, house)
	main.advance_building_construction(house, 12.0)
	_expect(main.get_worksite_status_plate(house) == null, "incomplete site has no production plate")
	_expect(await _check_staffing(main, mill), "production remains paused for the save")
	main.free()

	main = _load_world()
	await _settle()
	var restored := main._placed_buildings[house] as AnimSprite
	_expect(restored.progress == 0.5 and restored.frame == 14, "reload restores half-built progress and the residence art frame")
	_check_frame_anchor(main, house, restored, restored.texture.get_image(), restored.frame, 0.0)
	_expect(not main.advance_building_construction(house, 3.0) and restored.progress == 0.625 and restored.frame == 16, "restored construction continues from saved progress")
	var plate = main.get_worksite_status_plate(mill)
	_expect(not plate._needs_workers and not main._worker_manager._worksites.has(mill), "reload keeps paused production out of recruitment")

	await _check_drawer(main, mill, house)
	main.free()
	main = _load_world()
	await _settle()
	plate = main.get_worksite_status_plate(mill)
	_expect(plate._needs_workers and main._worker_manager._worksites.has(mill), "reload restores the open worksite and its recruitment badge")
	await _check_removal(main, mill, house)
	main.free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_save_path))
	print("BUILDING_INTERACTION_SMOKE %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(0 if _failures == 0 else 1)


func _load_world() -> Node:
	var main := MainScene.instantiate()
	main.save_path = _save_path
	main.generation_seed = 9173
	root.add_child(main)
	main.set_process(false)
	main.camera.set_process(false)
	main._economy._timer.stop() # fixture steps production, construction and workers explicitly
	main._worker_manager.set_process(false)
	return main


func _place(main: Node, definition: int, origin: Vector2i) -> int:
	var footprint: Vector2i = main._building_definitions[definition]["size"]
	var pointer_cell := origin + Vector2i(floori(footprint.x * 0.5), floori(footprint.y * 0.5))
	main._select_building(definition)
	main._place_selected(main.camera.world_to_screen(main.grid.cell_to_world_center(pointer_cell)))
	var placement: Dictionary = main.grid.get_placement_at(origin)
	main._exit_build_mode()
	return int(placement.get("id", -1))


func _deliver_materials(main: Node, placement_id: int) -> void:
	while true:
		var cargo: Dictionary = main.pickup_construction_material(placement_id, 1000)
		if cargo.is_empty():
			return
		main.deliver_construction_material(placement_id, cargo)


func _check_frames(main: Node, placement_id: int) -> void:
	var sprite := main._placed_buildings[placement_id] as AnimSprite
	var image := sprite.texture.get_image()
	var cache_reads := Metrics.get_image_calls
	var frames := sprite.hframes * sprite.vframes
	for frame_index in frames:
		sprite.set_frame_by_ratio((frame_index + 0.25) / frames)
		_check_frame_anchor(main, placement_id, sprite, image, frame_index, 0.0)
	_expect(Metrics.get_image_calls == cache_reads, "all authored frames reuse cached alpha metrics")
	_key(root, KEY_BRACKETRIGHT)
	_check_frame_anchor(main, placement_id, sprite, image, frames - 1, 2.0)
	_key(root, KEY_BRACKETLEFT)
	_check_frame_anchor(main, placement_id, sprite, image, frames - 1, 0.0)


func _check_frame_anchor(main: Node, id: int, sprite: Sprite2D, image: Image, index: int, adjustment: float) -> void:
	var frame_size := image.get_size() / Vector2i(sprite.hframes, sprite.vframes)
	var region := Rect2i(Vector2i(index % sprite.hframes, index / sprite.hframes) * frame_size, frame_size)
	var alpha := image.get_region(region).get_used_rect()
	var placement: Dictionary = main.grid.get_placement(id)
	var anchor: Vector2 = main.grid.footprint_anchor(placement["origin"], placement["size"])
	var sprite_top := sprite.get_rect().position.y
	# 试点沿用成品投影。住宅按底座中心对齐，加工厂按成品可见底边对齐。
	var pivot_y := 266.0
	if placement.metadata.definition_index == 0:
		pivot_y = 202.16
		anchor = main._building_center_anchor(placement.origin, placement.size)
	var pivot := sprite.to_global(Vector2(0.0, sprite_top + pivot_y))
	var top := sprite.to_global(Vector2(0.0, sprite_top + alpha.position.y))
	var glow := sprite.get_node("MapItemHoverGlow") as Sprite2D
	var progress := sprite.get_node("FloatingProgressBar") as Control
	_expect(sprite.frame == index and pivot.is_equal_approx(anchor) and main.anim_y_offset == adjustment
		and glow.frame == index and glow.offset == sprite.offset
		and is_equal_approx(progress.global_position.y + 12.0, top.y - AnimSprite.STATUS_TOP_GAP),
		"frame %d: footprint, glow and progress bar align (adjustment %.0f)" % [index, adjustment])


func _check_staffing(main: Node, mill: int) -> bool:
	var plate = main.get_worksite_status_plate(mill)
	var placement: Dictionary = main.grid.get_placement(mill)
	var entry: Vector2i = placement.origin + Vector2i(placement.size.x, placement.size.y / 2)
	var manager = main._worker_manager
	_expect(plate._needs_workers, "completed, open mill advertises an unassigned position")
	var point := _foot_point(main, mill)
	_mouse_click(root, point)
	_expect(plate._needs_workers and plate.get_resource_icon_count() > 0, "selected mill keeps its resource plate with the badge")
	var wood := int(main._economy.take_logistics_goods(0, "wood", 10))
	_expect(wood == 10 and main._economy.put_logistics_goods(mill, "wood", wood), "sawmill receives ten raw wood locally before recruiting")
	main._spawn_worker(WORKER, 0, entry + Vector2i.RIGHT * 2)
	_expect(manager.assign_worker_to_worksite(WORKER, mill), "open sawmill can reserve its ready position")
	manager._process(0.0)
	plate.refresh()
	var snapshot: Dictionary = main._economy.get_building_snapshot(mill)
	_expect(snapshot["assigned_workers"] == 1 and snapshot["present_workers"] == 0 and plate._needs_workers,
		"assigned worker still travelling keeps the badge")
	for _step in 30:
		manager._process(0.1)
		if main._economy.get_building_snapshot(mill)["present_workers"] == 1:
			break
	plate.refresh()
	_expect(main._economy.get_building_snapshot(mill)["present_workers"] == 1 and not plate._needs_workers,
		"badge clears when the worker reaches the entry")
	manager.begin_drag(WORKER)
	manager.end_drag(WORKER, entry + Vector2i.RIGHT * 2)
	manager._process(0.0)
	plate.refresh()
	_expect(main._economy.get_building_snapshot(mill)["present_workers"] == 0 and plate._needs_workers, "badge returns when the worker leaves")

	var blocker: int = main.grid.place(entry, Vector2i.ONE, {})
	plate.refresh()
	_expect(blocker > 0 and not plate._needs_workers, "blocked entry suppresses recruitment")
	_mouse_click(root, point, MOUSE_BUTTON_LEFT, true)
	_expect(placement["metadata"]["is_paused"] and not manager._worksites.has(mill) and not plate._needs_workers,
		"world double click pauses and removes the worksite")
	_mouse_click(root, point, MOUSE_BUTTON_LEFT, true)
	_expect(placement["metadata"]["is_paused"] and not manager._worksites.has(mill), "blocked resume leaves the pause state intact")
	main.grid.remove_at(entry)
	_mouse_click(root, point, MOUSE_BUTTON_LEFT, true)
	_expect(not placement["metadata"]["is_paused"] and manager._worksites.has(mill)
		and plate._needs_workers and main.get_worksite_status_plate(mill) == plate,
		"unblocked resume reuses the plate and reopens the job")
	_mouse_click(root, point, MOUSE_BUTTON_LEFT, true)
	await process_frame
	return bool(placement["metadata"]["is_paused"]) and not plate._needs_workers


func _check_drawer(main: Node, mill: int, house: int) -> void:
	var panel = main.hud.get_node("InspectionPanel")
	var toggle := panel.get_node("DrawerToggle") as Button
	var editor = main.hud.get_node("UiLayoutEditor")
	var foot := _foot_point(main, mill)
	var roof := _roof_point(main, mill)
	_expect(roof != Vector2.INF, "mill has a visible roof point outside its footprint")
	_mouse_click(root, foot, MOUSE_BUTTON_LEFT, true)
	_mouse_click(root, foot)
	await _settle()
	_expect(panel._is_expanded and main._selected_placed_id == mill, "real left click on the footprint opens the mill")
	_mouse_click(root, toggle.get_global_rect().get_center())
	main._economy.set_assigned_workers(mill, 1, 0)
	main._economy.production_ticked.emit({}, main._economy.get_snapshot())
	main._economy.refund({"wood": 1})
	await _settle()
	_expect(not panel._is_expanded and absf(panel.get_global_rect().end.x) < 0.01
		and _has_label(panel, "1 / 1"), "passive production and resource updates refresh the folded snapshot")
	if roof != Vector2.INF:
		_mouse_click(root, roof)
		_expect(panel._is_expanded and main._selected_placed_id == mill, "real left click on the same roof reopens the drawer")
		_mouse_click(root, _foot_point(main, house))
		_expect(main._selected_placed_id == house and panel._is_expanded, "switching buildings during animation preserves the open drawer")
	await _settle()
	_mouse_click(root, toggle.get_global_rect().get_center())
	await _settle()
	_key(root, KEY_F10)
	await _settle()
	var original_dock_x: float = panel.get_global_rect().position.x
	editor.move_root_to("InspectionPanel", panel.global_position + Vector2(38.0, 0.0))
	var edited_x: float = panel.get_global_rect().position.x
	_expect(is_equal_approx(edited_x, original_dock_x + 38.0), "F10 edits the unfolded dock")
	_key(root, KEY_F10)
	await _settle()
	_expect(not panel._is_expanded and absf(panel.get_global_rect().end.x) < 0.01, "leaving F10 restores the folded gameplay state")
	_resize(Vector2i(880, 720))
	await _settle()
	_expect(not panel.visible, "narrow mode hides the drawer")
	_resize(VIEW_SIZE)
	await _settle()
	_expect(panel.visible and not panel._is_expanded, "wide mode restores the folded drawer")
	_mouse_click(root, foot)
	await _settle()
	_expect(panel._is_expanded and is_equal_approx(panel.get_global_rect().position.x, edited_x), "real click opens at the F10 dock after resizing")


func _check_removal(main: Node, mill: int, house: int) -> void:
	var dialog := main.hud.get_node("BuildingRemovalDialog") as ConfirmationDialog
	var mill_name: String = main.grid.get_placement(mill)["metadata"]["name"]
	var mill_save_id: String = main._building_save_id(mill)
	var foot := _foot_point(main, mill)
	main._select_building(0)
	_mouse_click(root, foot, MOUSE_BUTTON_RIGHT)
	_expect(not main._preview_enabled and not dialog.visible, "right click cancels a construction preview")
	_mouse_click(root, foot)
	main._begin_selected_building_move()
	_mouse_click(root, foot, MOUSE_BUTTON_RIGHT)
	_expect(main._moving_placement_id == -1 and not dialog.visible and not main.grid.get_placement(mill).is_empty(),
		"right click cancels a move without demolishing")
	await _settle()
	main._save_world_if_dirty()
	var save_hash := FileAccess.get_sha256(_save_path)
	var stock: Dictionary = main._economy.get_snapshot()
	var total: Dictionary = main._economy.get_total_stock()
	var worksites: Dictionary = main._worker_manager.export_state()["worksites"]
	_mouse_click(root, foot, MOUSE_BUTTON_RIGHT)
	_expect(dialog.visible and dialog.dialog_text.contains(mill_name), "world right click opens a confirmation with the target name")
	await _settle()
	var cancel := dialog.get_cancel_button()
	_mouse_click(root, Vector2(dialog.position) + cancel.get_global_rect().get_center())
	await _settle()
	_expect(not dialog.visible and main._pending_removal_id == -1 and not main.grid.get_placement(mill).is_empty()
		and main._economy.get_snapshot() == stock and main._worker_manager.export_state()["worksites"] == worksites
		and FileAccess.get_sha256(_save_path) == save_hash, "cancel leaves grid, economy, worksite and saved file intact")
	_key(root, KEY_DELETE)
	_expect(dialog.visible and main._pending_removal_id == mill, "Delete opens the same confirmation")
	_key(root, KEY_ESCAPE)
	await _settle()
	_expect(not dialog.visible and main._pending_removal_id == -1, "Escape cancels the confirmation")
	_mouse_click(root, _foot_point(main, house))
	await _settle()
	var remove := main.hud.get_node("InspectionPanel").find_child("Action_remove", true, false) as Button
	if _expect(remove != null, "construction detail exposes its remove button"):
		_mouse_click(root, remove.get_global_rect().get_center())
		_expect(dialog.visible and main._pending_removal_id == house, "construction detail delete uses the same confirmation")
		_key(root, KEY_ESCAPE)
		await _settle()

	_mouse_click(root, foot, MOUSE_BUTTON_RIGHT)
	_expect(main._pending_removal_id == mill and main._selected_placed_id == house, "right click captures the mill while the house remains selected")
	await _settle()
	_mouse_click(root, Vector2(dialog.position) + dialog.get_ok_button().get_global_rect().get_center())
	await _settle()
	var after: Dictionary = main._economy.get_snapshot()
	dialog.confirmed.emit()
	_expect(not dialog.visible and main.grid.get_placement(mill).is_empty() and main._economy.get_building_snapshot(mill).is_empty()
		and not main._worker_manager._worksites.has(mill) and not main.grid.get_placement(house).is_empty()
		and main._selected_placed_id == house and main._economy.get_snapshot() == after
		and after == stock and main._economy.get_total_stock().wood == total.wood + 10 and main._economy.get_total_stock().stone == total.stone + 5 and main._registry.get_element(mill_save_id).is_empty(),
		"confirmation recovers half the sawmill cost at its site once and keeps its existing inputs in town")


func _foot_point(main: Node, id: int) -> Vector2:
	var origin: Vector2i = main.grid.get_placement(id)["origin"]
	return main.camera.world_to_screen(main.grid.cell_to_world_center(origin))


func _roof_point(main: Node, id: int) -> Vector2:
	var sprite: Sprite2D = main._placed_buildings[id]
	var image := sprite.texture.get_image()
	for y in range(0, image.get_height(), 3):
		for x in range(0, image.get_width(), 3):
			if image.get_pixel(x, y).a <= 0.1:
				continue
			var world := sprite.to_global(sprite.get_rect().position + Vector2(x + 0.5, y + 0.5))
			var screen: Vector2 = main.camera.world_to_screen(world)
			if main.grid.get_placement_at(main.grid.world_to_cell(world)).is_empty() and root.get_visible_rect().has_point(screen) and not main.hud.is_pointer_over_ui(screen):
				return screen
	return Vector2.INF


func _mouse_click(viewport: Viewport, point: Vector2, button := MOUSE_BUTTON_LEFT, double_click := false) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = button
		event.pressed = pressed
		event.double_click = double_click and pressed
		viewport.push_input(event, true)


func _key(viewport: Viewport, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	viewport.push_input(event, true)


func _resize(size: Vector2i) -> void:
	root.content_scale_size = size
	root.size = size


func _settle() -> void:
	await create_timer(0.28).timeout


func _has_label(panel: Control, text: String) -> bool:
	for label: Label in panel.find_children("*", "Label", true, false):
		if label.text == text:
			return true
	return false


func _expect(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		printerr("FAIL: ", message)
	return condition
