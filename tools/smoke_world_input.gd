extends SceneTree

const Main = preload("res://src/main.tscn")
const SaveFixture = preload("res://tools/smoke_game_save.gd")
const EMPTY := Vector2i(10, -7)
const DRAG := Vector2(85, 20)

var main
var camera
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	node_added.connect(SaveFixture.silence_fixture_music)
	root.size = Vector2i(1980, 1080)
	root.content_scale_size = root.size
	root.notify_mouse_entered()
	main = Main.instantiate()
	main.generation_seed = 23
	main.save_path = "user://world-input-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	root.add_child(main)
	current_scene = main
	camera = main.camera
	main._simulation_speed.select(0)
	for frame in 6:
		await process_frame
	var start := _screen(EMPTY)
	var home: Vector2 = camera.global_position
	_check(main._pick_item_at_screen(start) == null and not main._is_pointer_over_ui(start), "empty start")
	_button(start, true)
	_motion(start + Vector2(2, 1))
	_button(start, false)
	_motion(start + DRAG)
	_check(not camera.is_dragging() and camera.global_position == home, "short click disarms pan")
	_button(start, true)
	_motion(start + DRAG)
	camera._process(0.05)
	_check(camera.is_dragging() and camera.global_position.x < home.x and main._road_drag_mode.is_empty(), "pan while simulation paused")
	_button(main.hud.get_node("BottomPanel").get_global_rect().get_center(), false)
	_check(not camera.is_dragging(), "release over HUD")
	_key(KEY_H)
	_check(camera.global_position == home, "H returns to actual plaza centre")
	_button(start, true)
	_key(KEY_ESCAPE)
	_motion(start + DRAG)
	_check(not camera.is_dragging(), "escape cancels pending pan")
	_button(start, false)
	_check_selections(start)
	_check_modes(start)
	await _check_map(start, home)
	for i in 3:
		main._worker_manager._record_road_step("test", EMPTY)
	for stone in [false, true]:
		if stone:
			_check(main.get_road_network().place_road(EMPTY), "place stone road")
		_button(start, true)
		_motion(start + DRAG)
		_check(main._road_drag_active and camera.is_input_blocked() and not camera.is_dragging(), "road precedes pan")
		_key(KEY_ESCAPE)
		_button(start, false)
		_check(not camera.is_input_blocked() and main._road_drag_mode.is_empty(), "cancel road unlocks camera")
	_button(start, true)
	_motion(start + DRAG)
	main.hud.open_town_map()
	_check(main._road_drag_mode.is_empty() and not main._road_drag_active and camera.is_input_blocked(), "map clears road drag")
	main.hud.close_town_map()
	_button(start + DRAG, false)
	_check(not camera.is_input_blocked() and main.get_road_network()._road_cells.size() == 1, "no road committed on map close")
	# 用另一处占地验证 H 按广场登记定位，固定回世界原点无法通过。
	var original: int = main._town_square_placement_id
	var offset := Vector2i(24, 16)
	var plaza: Dictionary = main.get_town_square_placement()
	main._town_square_placement_id = main.grid.place(plaza.origin + offset, plaza.size)
	_key(KEY_H)
	var expected: Vector2 = home + main.grid.cell_to_world_center(offset) - main.grid.cell_to_world_center(Vector2i.ZERO)
	_check(camera.global_position.is_equal_approx(expected), "H follows relocated plaza")
	main._town_square_placement_id = original
	main.grid.remove_at(plaza.origin + offset)
	main.queue_free()
	await create_timer(0.4, true, false, true).timeout
	print("INPUT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check_selections(start: Vector2) -> void:
	var worker: Sprite2D = main.role_layer.get_children().filter(func(node): return node.has_meta("worker_id")).front()
	var tree: Sprite2D = main._decoration_sprites.values()[0]
	for kind in ["building", "worker", "resource"]:
		match kind:
			"building":
				main._select_building_for_inspection(main.get_town_square_placement().id)
			"worker":
				main._select_worker_detail(worker.get_meta("worker_id"), worker)
			"resource":
				main._selected_resource_element_id = tree.get_meta("registry_id")
		_button(start, true)
		_motion(start + DRAG)
		_check(not camera.is_dragging() and main._selected_placed_id < 0 and main._selected_worker_id.is_empty()
			and main._selected_resource_element_id.is_empty(), "first empty press clears " + kind)
		_button(start, false)
	_button(_screen(Vector2i.ZERO), true)
	_check(main._pressed_building_id > 0 and not camera.is_dragging(), "building gets press")
	_button(_screen(Vector2i.ZERO), false)
	_check(main._selected_placed_id == main.get_town_square_placement().id, "building short press")
	_button(start, true)
	_button(start, false)


func _check_modes(start: Vector2) -> void:
	_button(start, true)
	main._select_building(0)
	_motion(start + DRAG)
	_check(main._preview_enabled and not camera.is_dragging(), "tool interrupts empty pan")
	_button(start, false)
	camera.focus_world_position(Vector2(240, 150))
	var away: Vector2 = camera.global_position
	_key(KEY_H)
	_check(main._preview_mirrored and camera.global_position == away, "H mirrors during construction")
	_key(KEY_ESCAPE)
	var field := LineEdit.new()
	main.hud.add_child(field)
	field.grab_focus()
	_key(KEY_H)
	_check(camera.global_position == away, "text input owns H")
	field.free()
	_key(KEY_F10)
	_key(KEY_H)
	_button(start, true)
	_motion(start + DRAG)
	_check(main.hud._layout_editor.is_editing_mode() and camera.global_position == away and not camera.is_dragging(), "layout editor blocks world")
	_button(start, false)
	_key(KEY_F10)
	main.hud.get_node("SettingsEntry").pressed.emit()
	_key(KEY_H)
	_check(paused and camera.global_position == away, "modal settings owns input")
	main.hud.get_node("ShortcutMenuOverlay").close()
	_key(KEY_H)
	_check(camera.global_position != away, "H available again after closing settings")
	var ui: Vector2 = main.hud.get_node("SimulationSpeedBar/Speed2").get_global_rect().get_center()
	_button(ui, true)
	_motion(ui + DRAG)
	_check(not camera.is_dragging(), "HUD press cannot drag world")
	_button(ui + DRAG, false)


func _check_map(start: Vector2, home: Vector2) -> void:
	var bar: Control = main.hud.get_node("SimulationSpeedBar")
	var rate: int = main._simulation_speed.rate
	_button(start, true)
	_motion(start + DRAG)
	main.hud.open_town_map()
	await process_frame
	_check(main.hud.is_town_map_open() and not bar.is_visible_in_tree(), "map hides speed bar")
	_check(camera.is_input_blocked() and not camera.is_dragging(), "map cancels active pan")
	_button(start, false)
	var target := Vector2i(13, 5)
	main.hud._minimap.world_position_requested.emit(main.grid.cell_to_world_center(target))
	var away: Vector2 = camera.global_position
	_check(away == main.grid.cell_to_world_center(target) and away != home, "map retains explicit focus")
	_key(KEY_F10)
	_key(KEY_1)
	_key(KEY_H)
	_check(not main.hud._layout_editor.is_editing_mode() and not main._preview_enabled
		and camera.global_position == away, "map owns keys")
	_key(KEY_ESCAPE)
	_check(not main.hud.is_town_map_open() and bar.is_visible_in_tree() and not camera.is_input_blocked()
		and rate == main._simulation_speed.rate, "Esc restores HUD and camera without changing speed")
	_key(KEY_H)
	_check(camera.global_position == home, "H after map")
	main._select_building(0)
	main.hud.open_town_map()
	_check(not main._preview_enabled and not main.preview.visible and camera.is_input_blocked(), "map cancels preview")
	main.hud.close_town_map()
	await process_frame


func _screen(cell: Vector2i) -> Vector2:
	return camera.world_to_screen(main.grid.cell_to_world_center(cell))


func _button(pos: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = pos
	event.pressed = down
	root.push_input(event, true)


func _motion(pos: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event, true)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
