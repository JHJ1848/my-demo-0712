extends "res://tools/smoke_foundation_haul.gd"

const Options := preload("res://src/world/town_game_options.gd")


func _run() -> void:
	Options.reset_defaults()
	_setup("wood", 0)
	_add_worker("scout", SQUARE, SQUARE)
	var worker: Dictionary = _manager._workers.scout
	var sprite: Sprite2D = worker.sprite
	var walk := GradientTexture1D.new()
	var run := AtlasTexture.new()
	var idle := AtlasTexture.new()
	sprite.set_meta("run_frame", run)
	sprite.set_meta("idle_frame", idle)
	sprite.set_meta("avatar_index", 0)
	sprite.set_meta("prerender_offset", Vector2.ZERO)
	for key in ["walk_frames_back", "walk_frames_front", "walk_frames_back_flipped", "walk_frames_front_flipped"]:
		sprite.set_meta(key, [walk])
	var road = _manager._road_network
	var route: Array[Vector2i] = []
	for x in 10:
		route.append(Vector2i(x, 0))
		if x in [1, 2, 4]:
			road.update_road_overlay(Vector2i(x, 0), 1)
		elif x in [5, 6, 7]:
			road.place_road(Vector2i(x, 0))
	worker.task_state = "idle_wander"
	worker.route = route
	worker.route_index = 1
	worker.target_cell = route.back()
	var seen: Array = []
	var exploratory_run := false
	var road_run := false
	var old_position := sprite.position
	var max_position_error := 0.0
	for i in 400:
		var departure: Vector2i = worker.cell
		var velocity: float = WorkerManager.WALK_SPEED_PIXELS_PER_SECOND * (1.0 + road.get_road_maturity(departure))
		var index: int = worker.route_index
		var remaining := 0.0 if index >= worker.route.size() else sprite.position.distance_to(_grid.cell_to_world_center(worker.route[index]))
		_manager._idle_wander_timer = 0.0
		_manager._process(1.0 / 60.0)
		if index < worker.route.size():
			var expected := minf(velocity / 60.0, remaining)
			max_position_error = maxf(max_position_error, absf(old_position.distance_to(sprite.position) - expected))
		old_position = sprite.position
		var foot := _grid.world_to_cell(sprite.position)
		var animation := "run" if sprite.texture == run else ("idle" if sprite.texture == idle else "walk")
		if seen.is_empty() or seen.back() != animation:
			seen.append(animation)
		if foot.x <= 5 and animation == "run":
			exploratory_run = true
		if foot.x in [6, 7] and animation == "run":
			road_run = true
		if animation == "idle":
			break
	_expect(not exploratory_run and road_run, "fresh prints and the first mature cell remain walking; consecutive mature cells run")
	_expect(seen == ["walk", "run", "walk", "idle"], "one continuous gait transition per surface and a standing frame at rest")
	_expect(max_position_error < 0.0001, "each frame matches the original maturity speed (maximum pixel error %.8f)" % max_position_error)
	_expect(WorkerManager.STRIDE_RATE_SCALE == 1.75 and WorkerManager.WALK_ANIM_FPS == 14.0 and WorkerManager.RUN_ANIM_FPS == 105.0, "walk and run retain the 1.75 stride scale")
	Options.set_value("run_entry_cells", 3)
	for x in [5, 6]:
		_expect(not _manager._can_run_on_cell(worker, Vector2i(x, 0)), "live three-cell threshold defers running")
	_expect(_manager._can_run_on_cell(worker, Vector2i(7, 0)), "third adjacent mature cell enables running")
	Options.reset_defaults()
	_world.free()
	print("smoke_emerging_road_gait: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)
