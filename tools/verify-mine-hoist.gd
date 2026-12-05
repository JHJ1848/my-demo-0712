extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _require(value: bool, message: String) -> bool:
	if not value:
		push_error(message)
		quit(1)
	return value

func _run() -> void:
	var main = load("res://src/main.tscn").instantiate()
	main.save_path = "user://mine-hoist-%d.json" % Time.get_ticks_usec()
	root.add_child(main)
	current_scene = main
	await process_frame
	main._economy.add_town_exp(300)
	main._economy.refund({"wood": 220})
	var result: Dictionary = main._commit_building_placement(10, Vector2i(7, 2), false)
	if not _require(result.ok, "Mine placement failed"): return
	var id: int = result.placement_id
	if not _require(not main._placed_buildings[id].has_node("HoistClock"), "Hoist running during construction"): return
	main.deliver_construction_material(id, main.pickup_construction_material(id, 220))
	if not _require(main.advance_building_construction(id, 20.0), "Mine construction failed"): return
	var sprite: Sprite2D = main._placed_buildings[id]
	main.camera.set_zoom_level(2.0)
	main.camera.focus_world_position(sprite.position - Vector2(0, 50))
	# Step the normal routing state until the assigned worker reaches the mine.
	for step in 300:
		main._worker_manager._process(0.08)
		if main._economy.get_building_snapshot(id).is_operational: break
	if not _require(main._economy.get_building_snapshot(id).is_operational, "Worker never reached the mine"): return
	var before: int = main._economy.get_snapshot().coal
	main._economy.run_production_tick()
	var initial := sprite.texture
	await create_timer(0.35).timeout
	if not _require(sprite.texture != initial and main._economy.get_snapshot().coal > before, "Production did not animate or credit coal"): return
	await RenderingServer.frame_post_draw
	if not _require(root.get_texture().get_image().save_png("res://artifacts/screenshots/underground-mine-operating.png") == OK, "Screenshot failed"): return
	main._toggle_building_active_state(id)
	initial = sprite.texture
	await create_timer(0.35).timeout
	if not _require(sprite.texture == initial, "Paused mine advanced"): return
	if not _require(main.save_game_slot(1).ok and main.load_game_slot(1).ok, "Slot round trip failed"): return
	await scene_changed
	await process_frame
	main = current_scene
	sprite = main._placed_buildings[id]
	initial = sprite.texture
	await create_timer(0.35).timeout
	if not _require(sprite.has_node("HoistClock") and main.grid.get_placement(id).metadata.is_paused and sprite.texture == initial, "Paused mine restore failed"): return
	print("Mine passed construction, autonomous staffing, production credit, motion, pause and slot restore.")
	quit()
