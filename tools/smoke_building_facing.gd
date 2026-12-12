extends SceneTree

## 正式场景的键盘、落位、施工与读档共用本次测试独立存档。
const Scene := preload("res://src/main.tscn")
const Fixture := preload("res://tools/smoke_game_save.gd")
const Facing := preload("res://src/world/building_facing.gd")
const Registry := preload("res://src/world/world_element_registry.gd")
var main
var path := "user://facing-%d.json" % Time.get_ticks_usec()
var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _open() -> void:
	main = Scene.instantiate()
	main.generation_seed = 9173
	main.save_path = path
	root.add_child(main)
	main.set_process(false)
	main.camera.set_process(false)
	main._worker_manager.set_process(false)
	main._economy._timer.stop()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _key(code: Key, echo := false, ctrl := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.echo = echo
	event.ctrl_pressed = ctrl
	root.push_input(event, true)


func _place(origin: Vector2i) -> int:
	var point := origin + Vector2i(main._preview_footprint()) / 2
	main._place_selected(main.camera.world_to_screen(main.grid.cell_to_world_center(point)))
	return main._selected_placed_id


func _supply(id: int) -> void:
	while true:
		var cargo: Dictionary = main.pickup_construction_material(id, 20)
		if cargo.is_empty():
			break
		main.deliver_construction_material(id, cargo)


func _check_door_arrival(site: int, worker_id: String, outside: Vector2i, inside: Vector2i) -> void:
	var manager = main._worker_manager
	# 物流停在门外，员工沿真实路线跨过门槛后才有门内驻留点。
	_check(manager.begin_drag(worker_id) and manager.end_drag(worker_id, outside).ok, "worker can stand outside site %d" % site)
	var job: Dictionary = manager._process_job(site, main._economy.get_building_snapshot(site))
	var candidate: Dictionary = manager._observe_job_candidate(worker_id, job)
	_check(candidate.get("entry") == inside, "worksite targets first inside cell at site %d" % site)
	if candidate.is_empty():
		return
	manager._start_job(worker_id, candidate)
	var worker: Dictionary = manager._workers[worker_id]
	_check(worker.route == [outside, inside] and manager._get_work_visual_spot(worker_id, worker).is_empty(), "no work spot before crossing site %d threshold" % site)
	# 以正常步速走完一格，两次过门合计短于 0.5 秒的下一轮派工。
	manager._process(0.24)
	var spot: Dictionary = manager._get_work_visual_spot(worker_id, worker)
	var center: Vector2 = main.grid.cell_to_world_center(inside)
	_check(worker.get("work_exit") == outside and worker.sprite.position == center and spot.get("position") == center, "worker stays at the oriented door after arrival at site %d" % site)
	_check(main._economy.get_building_snapshot(site).present_workers == 1, "arrival counts as on-site staffing at site %d" % site)


func _run() -> void:
	node_added.connect(Fixture.silence_fixture_music)
	root.size = Vector2i(1980, 1080)
	root.content_scale_size = root.size
	_open()
	await process_frame
	main._economy.refund({"wood": 150, "stone": 100, "plank": 40})
	var origin := Vector2i(15, -12)
	main._select_building(0)
	var arrow = main._entry_arrow
	var editor := LineEdit.new()
	root.add_child(editor)
	editor.grab_focus()
	_key(KEY_R)
	_key(KEY_H)
	editor.release_focus()
	editor.free()
	_key(KEY_R, true)
	_key(KEY_H, false, true)
	_check(main._preview_turns == 0 and not main._preview_mirrored, "text focus, repeats and modified keys leave the plan alone")
	_check(Facing.footprint(Vector2i(3, 5), 1, false) == Vector2i(5, 3) and Facing.footprint(Vector2i(3, 5), 1, true) == Vector2i(3, 5), "ground rotation and screen reflection swap rectangular axes")
	var doors := [Vector2i(4, 2), Vector2i(1, 4), Vector2i(-1, 1), Vector2i(2, -1)]
	for turns in 4:
		main._position_building_preview(origin)
		_check(arrow.visible and arrow.z_index > main.preview.z_index and arrow.position == main.grid.cell_to_world_center(origin + doors[turns]), "visible arrow starts at door %d" % turns)
		var facing := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP][turns] as Vector2i
		_check(arrow._along.is_equal_approx(main.grid.cell_to_world_center(origin + facing) - main.grid.cell_to_world_center(origin)), "arrow points outward %d" % turns)
		var name := "item-001.png" if turns == 0 else "item-001-r%d.png" % (90 * turns)
		_check(main.preview.texture.resource_path.get_file() == name and main.preview.rotation == 0, "upright house view " + name)
		_key(KEY_R)
	_key(KEY_H)
	_key(KEY_R)
	_check(main._preview_turns == 3 and main.preview.flip_h, "R after H remains clockwise")
	var house := _place(origin)
	_check(not main._placed_buildings[house].has_node("BuildingActivity"), "construction has no smoke")
	var first := origin + Vector2i(-1, 2)
	_check(not arrow.visible and main._placed_buildings[house].flip_h and main._economy.get_logistics_cell(house) == first, "mirrored house uses its entrance and clears arrow")
	_check(main._worker_manager._logistics_entry(house, Vector2i.ZERO) == first, "builders target the same door")
	_supply(house)
	main.advance_building_construction(house, 6.0)
	main._begin_selected_building_move()
	_key(KEY_H)
	_key(KEY_Q)
	_check(not arrow.visible and main._economy.get_logistics_cell(house) == first and main._placed_buildings[house].flip_h, "cancel never changes the house")
	main._begin_selected_building_move()
	_key(KEY_R)
	main.save_path = path + "/blocked"
	_place(origin)
	main.save_path = path
	_check(main.grid.get_placement(house).metadata.quarter_turns == 3 and main._economy.get_logistics_cell(house) == first, "failed same-origin commit rolls back facing and logistics")
	_place(origin)
	var second := origin + Vector2i(1, -1)
	_check(main._placed_buildings[house].progress == 0.25 and main._economy.get_logistics_cell(house) == second, "same-origin retry keeps construction progress and moves entrance")
	_check(main._worker_manager._haul_entry({"destination": house, "destination_cell": first}, "destination", Vector2i.ZERO, origin) == second, "existing order follows rotated entrance")
	main._begin_selected_building_move()
	_key(KEY_H)
	main.advance_building_construction(house, 18.0)
	_check(not main.preview.flip_h and main._placed_buildings[house].flip_h, "completion during drag preserves pending mirror separately")
	_place(origin)
	_check(not main._placed_buildings[house].flip_h and main._placed_buildings[house].texture.resource_path.ends_with("-r180.png"), "committed house retains rear view")
	var home = main._placed_buildings[house]
	var chimney = home.get_node("BuildingActivity")._stacks[0]
	var uv: Vector2 = (chimney.position - home.get_rect().position) / home.get_rect().size
	_check(chimney.color_ramp.sample(.17).a > .6 and chimney.color_ramp.sample(1).a == 0, "smoke fades out before recycling")
	_check(chimney.emitting and uv.is_equal_approx(Vector2(174.6, 78.5) / 320.0), "completed rear house emits at its chimney")
	main._select_building(13)
	_key(KEY_R)
	var mill := _place(Vector2i(-17, -13))
	_supply(mill)
	main.advance_building_construction(mill, 36.0)
	var factory = main._placed_buildings[mill]
	var saw = factory.get_node("BuildingActivity")
	var plate = main.get_worksite_status_plate(mill)
	var mill_door := Vector2i(-15, -8)
	_check(main._worker_manager._worksites[mill].entry_cell == mill_door and main._economy.get_logistics_cell(mill) == mill_door, "completed mill uses left-front entrance")
	var workers: Array = main._worker_manager.get_worker_ids()
	_check_door_arrival(mill, workers[0], mill_door, mill_door + Vector2i.UP)
	plate.refresh()
	_check(not saw._motion.visible and not saw._stacks[0].emitting, "staffed mill waits for local wood")
	main._economy.register_carried_goods("wood", 2)
	main._economy.put_logistics_goods(mill, "wood", 2)
	plate.refresh()
	saw._process(.125)
	_check(saw._motion.visible and saw._motion.frame == 1 and saw._stacks[0].emitting, "delivered wood starts saw and smoke")
	_check(saw._motion.get_rect() == factory.get_rect() and factory.get_node("MapItemHoverGlow").frame == 1, "work frame keeps anchor and outline")
	main._economy.run_production_tick()
	plate.refresh()
	_check(not saw._motion.visible and not saw._stacks[0].emitting and factory.self_modulate.a == 1, "last input consumed restores still and stops emission")
	main._select_building(0)
	var neighbor := _place(mill_door)
	_check(main._worker_manager._worksites[mill].entry_cell != mill_door and main._worker_manager._worksites[mill].entry_cell == main._economy.get_logistics_cell(mill), "blocked front automatically uses the nearest available edge")
	main._remove_placed_building(neighbor)
	_check(main._worker_manager._worksites[mill].entry_cell == mill_door, "clearing the front restores the original door")
	main._select_building(10)
	_key(KEY_R)
	_key(KEY_H)
	var mine := _place(Vector2i(14, 11))
	_supply(mine)
	main.advance_building_construction(mine, 4.0)
	main._select_building_production("iron_mining")
	var sprite: Sprite2D = main._placed_buildings[mine]
	var hoist = sprite.get_node("BuildingActivity")
	var mine_door := Vector2i(19, 13)
	_check(main._economy.get_logistics_cell(mine) == mine_door, "mirrored mine uses right-front entrance")
	_check_door_arrival(mine, workers[1], mine_door, mine_door + Vector2i.LEFT)
	main.get_worksite_status_plate(mine).refresh()
	hoist._process(.4)
	_check(hoist._motion.visible and hoist._motion.frame > 0 and hoist._motion.flip_h, "staffed mine winds mirrored hoist")
	_check(main._building_inspection_snapshot(main.grid.get_placement(mine)).flip_h, "inspection follows mirror")
	hoist._process(.6)
	_check(hoist._motion.frame == 8 and hoist._motion.frame_coords == Vector2i(0, 1), "hoist reaches top on second atlas row")
	var glow = sprite.get_node("MapItemHoverGlow")
	_check(glow.frame == 8 and glow.get_rect() == sprite.get_rect(), "second-row outline matches the building")
	# 选转轮辐条移走后露空的一点，验证镜像拾取确实使用第二行的透明遮罩。
	var sheet: Image = hoist._motion.texture.get_image()
	var hole := Vector2i(-1, -1)
	for y in 320:
		for x in 320:
			if sheet.get_pixel(x, y).a > .8 and sheet.get_pixel(x, y + 320).a < .05:
				hole = Vector2i(x, y)
				break
		if hole.x >= 0:
			break
	var probe := sprite.to_global(sprite.get_rect().position + Vector2(319.5 - hole.x, hole.y + .5))
	_check(hole.x >= 0 and not main._sprite_hit_at(sprite, probe), "active hit mask follows the mirrored spoke")
	paused = true
	await process_frame
	_check(not hoist.can_process() and not chimney.can_process(), "simulation pause freezes motion and smoke")
	paused = false
	main._select_building_production("stone_mining")
	_check(hoist._motion.texture.resource_path.ends_with("stone-mine-r90-working.png"), "live recipe switches atlas")
	main._select_building_production("iron_mining")
	main._economy.set_production_paused(mine, true)
	main.get_worksite_status_plate(mine).refresh()
	_check(not hoist._motion.visible and not hoist.is_processing(), "paused mine does not animate")
	_check(main._sprite_hit_at(sprite, probe), "idle hit mask returns to the stationary spoke")
	main._economy.set_production_paused(mine, false)
	_check(sprite.texture.resource_path.ends_with("iron-mine-r90.png") and sprite.flip_h and sprite.get_node("MapItemHoverGlow").flip_h, "ore change preserves view, mirror and hover")
	main._begin_selected_building_move()
	_key(KEY_R)
	_key(KEY_R)
	_key(KEY_R)
	_place(Vector2i(22, 11))
	main._select_building_production("coal_mining")
	_check(sprite.texture.resource_path.ends_with("stone-mine-r180.png") and sprite.flip_h, "hidden ore shares rear texture")
	var save_id: String = main._building_save_id(mine)
	_check(main._registry.get_element(save_id).asset_id.ends_with("coal-mine.png"), "canonical save ID still identifies coal")
	_check(main.save_game_slot(1).ok, "manual slot accepts oriented world")
	var slot: String = main._save_slot_path(1)
	var reader := Registry.new()
	_check(main._read_save_slot(reader, slot).ok, "independent slot validation succeeds")
	var entry: Vector2i = main._economy.get_logistics_cell(mine)
	main.free()
	_open()
	sprite = main._placed_buildings[mine]
	_check(sprite.texture.resource_path.ends_with("stone-mine-r180.png") and sprite.flip_h and main._worker_manager._worksites[mine].entry_cell == entry and main._economy.get_logistics_cell(mine) == entry, "restore keeps mine view, worksite and delivery together")
	main._select_building_for_inspection(mine)
	main._begin_selected_building_move()
	_key(KEY_R)
	_place(Vector2i(22, 11))
	_check(sprite.texture.resource_path.ends_with("coal-mine-r90.png"), "turning back reveals coal after reload")
	for index in [3, 4, 8, 9]:
		var legacy := Sprite2D.new()
		root.add_child(legacy)
		legacy.texture = main._oriented_texture(main._building_asset_path(index), 0)
		main._apply_building_mirror(legacy, {"definition_index":index, "quarter_turns":0, "mirrored":true})
		var activity = legacy.get_node("BuildingActivity")
		activity.set_running(true)
		var stack = activity._stacks[0]
		var at: Vector2 = (stack.position - legacy.get_rect().position) / legacy.get_rect().size
		_check(stack.emitting and is_equal_approx(at.x, 1.0 - activity.STACKS[index][0].x) and activity._stacks.size() == (2 if index == 4 else 1), "legacy mirrored chimney %d" % index)
		activity.set_running(false)
		_check(not stack.emitting, "legacy idle stops smoke %d" % index)
		legacy.free()
	# 早期存档只记录规范资产和占地。去掉两个字段，重新走正式恢复入口。
	var old: Dictionary = main._registry.get_element(save_id).metadata
	old.erase("quarter_turns")
	old.erase("mirrored")
	main._registry.update(save_id, {"metadata": old})
	main.free()
	_open()
	sprite = main._placed_buildings[mine]
	_check(not sprite.flip_h and sprite.texture.resource_path.ends_with("/coal-mine.png"), "old save restores canonical unmirrored coal view")
	main.free()
	for file in [path, slot]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("smoke_building_facing: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
