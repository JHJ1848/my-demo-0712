extends SceneTree

const SaveFixture := preload("res://tools/smoke_game_save.gd")
const IDS := ["worker-1", "worker-2"]
const STEP := 1.0 / 60.0
const LENGTH := 13
const CAPTURE_ROOT := "res://artifacts/screenshots/worker-road-"


func _initialize() -> void:
	call_deferred("_verify")


## 同一正式场景从独立存档读回两种外观，再验证连续路段；不会写入玩家存档位。
func _verify() -> void:
	node_added.connect(SaveFixture.silence_fixture_music)
	var main = load("res://src/main.tscn").instantiate()
	main.save_path = "user://worker-run-check-%d.json" % Time.get_ticks_usec()
	root.add_child(main)
	current_scene = main
	await process_frame
	await process_frame
	if not _standing_at_spawn(main):
		quit(1)
		return
	if not main.save_game_slot(1).ok or not main.load_game_slot(1).ok:
		quit(1)
		return
	await scene_changed
	await process_frame
	var passed := _standing_at_spawn(current_scene) and await exercise(current_scene, false)
	print("worker-road-run: ", "PASS" if passed else "FAIL")
	current_scene.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	quit(0 if passed else 1)


static func _standing_at_spawn(main) -> bool:
	for id in IDS:
		var sprite: Sprite2D = main._worker_manager._workers[id].sprite
		if sprite.texture != sprite.get_meta("idle_frame"):
			return false
	return true


## 在前台正式入口上覆盖独立验收场景，完成后归还原场景、相机和 HUD。
static func capture_foreground(main) -> void:
	var tree: SceneTree = main.get_tree()
	var original_mode: int = main.process_mode
	var visible_layers := []
	for layer in main.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			visible_layers.append(layer)
			layer.hide()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.hide()
	var fresh = load("res://src/main.tscn").instantiate()
	fresh.save_path = "user://worker-run-visual-%d.json" % Time.get_ticks_usec()
	tree.root.add_child(fresh)
	tree.current_scene = fresh
	fresh.camera.make_current()
	await tree.process_frame
	var old_limit := Engine.max_fps
	Engine.max_fps = 60
	var passed := await exercise(fresh, true)
	Engine.max_fps = old_limit
	fresh.queue_free()
	tree.current_scene = main
	main.show()
	for layer in visible_layers:
		layer.show()
	main.process_mode = original_mode
	main.camera.make_current()
	main.set_meta("worker_run_check", "PASS" if passed else "FAIL")


## 前台 MCP 在独立主场景上复用相同路线；固定步长推进生产逻辑，让两次取证的时刻可重复。
static func exercise(main, capture: bool) -> bool:
	var manager = main._worker_manager
	manager.set_process(false)
	manager._idle_wander_timer = 0.0
	var start := _find_lanes(main.grid)
	if start == Vector2i.MAX:
		push_error("worker run check: no empty test lanes")
		return false
	for i in IDS.size():
		var w: Dictionary = manager._workers[IDS[i]]
		var sprite: Sprite2D = w.sprite
		var atlas: AtlasTexture = sprite.get_meta("run_frame")
		var sex := "male" if i == 0 else "female"
		if atlas.atlas.resource_path.get_file() != sex + "-worker-run-8way.png" or not atlas.atlas.get_image().has_mipmaps():
			return false
		# 四邻接路网自然使用四个斜向；逐行额外验证图集八向及末帧回到首帧。
		for row in 8:
			var direction := Vector2.DOWN.rotated(-row * PI / 4.0)
			for n in 39:
				manager._update_run_animation(sprite, direction, (n + 0.1) / 105.0)
				if atlas.region != Rect2(n % 38 * 72, row * 84, 72, 84) or sprite.flip_h:
					return false
		var route: Array[Vector2i] = []
		for n in LENGTH:
			var cell := start + Vector2i(n if i == 0 else LENGTH - 1 - n, i * 3)
			route.append(cell)
			if n in range(1, 4):
				main._road_network.update_road_overlay(cell, 5)
			elif n in range(4, LENGTH - 1) and not main._road_network.place_road(cell):
				return false
		w.cell = route.front()
		w.route = route
		w.route_index = 1
		w.target_cell = route.back()
		w.task_state = "idle_wander" if i == 0 else "worksite"
		w.worksite_id = -1
		sprite.position = main.grid.cell_to_world_center(w.cell)
	main.camera.set_zoom_level(2.0)
	main.camera.focus_world_position(main.grid.cell_to_world_center(start + Vector2i(floori(LENGTH * 0.5), 1)))
	var stages: Array[String] = []
	var last_column := -1
	var wrapped := false
	for tick in 300:
		# 隔离采集派遣，避免正式场景在验收途中重分配这两名工人。
		manager._dispatch_timer = 0.0
		manager._process(STEP)
		var first: Sprite2D = manager._workers[IDS[0]].sprite
		var stage := "walk"
		if first.texture == first.get_meta("run_frame"):
			stage = "run"
			var col := int((first.texture as AtlasTexture).region.position.x / 72)
			wrapped = wrapped or col < last_column
			last_column = col
		elif first.texture == first.get_meta("idle_frame"):
			stage = "stop"
		for i in IDS.size():
			var sprite: Sprite2D = manager._workers[IDS[i]].sprite
			if stage == "run":
				var frame := sprite.texture as AtlasTexture
				if frame != sprite.get_meta("run_frame") or int(frame.region.position.y / 84) != (1 if i == 0 else 5) or not sprite.offset.is_equal_approx(Vector2(0, -27.07)):
					return false
			elif not sprite.offset.is_equal_approx(Vector2(0, -30.07)):
				return false
			elif stage == "stop" and (sprite.texture != sprite.get_meta("idle_frame") or int((sprite.texture as AtlasTexture).region.position.y / 84) != (1 if i == 0 else 5)):
				return false
		if stages.is_empty() or stages.back() != stage:
			stages.append(stage)
			print("road-check tick=", tick, " stage=", stage, " male=", first.position, " female=", manager._workers[IDS[1]].sprite.position)
		if capture:
			await main.get_tree().process_frame
			await RenderingServer.frame_post_draw
			# 保存路段中间的画面，避免切换瞬间的姿势遮蔽跑步差异。
			if tick == 3 or (stage == "run" and last_column in [10, 11] and wrapped) or stage == "stop":
				if main.get_viewport().get_texture().get_image().save_png(CAPTURE_ROOT + stage + ".png") != OK:
					return false
		if stage == "stop":
			break
	if not wrapped or stages != ["walk", "run", "walk", "stop"]:
		return false
	return _check_distance_and_stop(main, start) and _check_blocked_and_worksite(main, start)


## 同一路程分一帧或多帧，末段超出目标的预算、受阻和持续站立均不能多推进步相。
static func _check_distance_and_stop(main, start: Vector2i) -> bool:
	var manager = main._worker_manager
	var w: Dictionary = manager._workers[IDS[0]]
	var sprite: Sprite2D = w.sprite
	for road in [false, true]:
		var cell := start + (Vector2i(5, 0) if road else Vector2i(0, 1))
		var origin: Vector2 = main.grid.cell_to_world_center(cell)
		var target := origin + Vector2(7.0, 0)
		var key := "run_animation_time" if road else "walk_animation_time"
		for budget in [1.2, 12.5]:
			sprite.position = origin
			if road:
				manager._can_run_on_cell(w, cell + Vector2i.LEFT)
			w[key] = 0.0
			while sprite.position != target:
				manager._move_worker_toward(w, target, budget)
			var expected := 7.0 / (160.0 if road else 80.0)
			if not is_equal_approx(w[key], expected):
				return false
			if road and (sprite.texture as AtlasTexture).region.position.x != 4 * 72:
				return false
			if not road and sprite.texture != sprite.get_meta("walk_frames_front")[1]:
				return false
			manager._move_worker_toward(w, target, 100.0)
			if not is_equal_approx(w[key], expected):
				return false
			if sprite.texture != sprite.get_meta("idle_frame"):
				return false
	return true


static func _check_blocked_and_worksite(main, start: Vector2i) -> bool:
	var manager = main._worker_manager
	var first: Dictionary = manager._workers[IDS[0]]
	var second: Dictionary = manager._workers[IDS[1]]
	var road := start + Vector2i(5, 0)
	for w in [first, second]:
		w.cell = road
		w.sprite.position = main.grid.cell_to_world_center(road)
		w.route = [road, road + Vector2i.RIGHT]
		w.route_index = 1
		w.facing_row = 5
	var before: Vector2 = second.sprite.position
	var phase: float = second.run_animation_time
	manager._process(STEP)
	if before != second.sprite.position or phase != second.run_animation_time or second.sprite.texture != second.sprite.get_meta("idle_frame") or int(second.sprite.texture.region.position.y) != 5 * 84:
		printerr("Blocked worker moved, changed phase or lost its heading")
		return false
	# 从道路靠近生产建筑、驻留，再从道路上的偏移位置归格。
	var texture := preload("res://assets/processed/main/building/item-001.png")
	var building: Sprite2D = main._add_building(texture, start + Vector2i(4, 6), Vector2i.ONE, false)
	second.worksite_id = 123456
	building.set_meta("placement_id", second.worksite_id)
	second.task_state = "worksite"
	second.cell = road
	second.worksite_standing_cell = road
	manager._update_resting_visual_position(IDS[1], second, STEP)
	if second.sprite.texture in [second.sprite.get_meta("run_frame"), second.sprite.get_meta("idle_frame")] or second.sprite.position == before:
		printerr("Approaching a worksite after a stop must walk on the first road cell")
		return false
	var spot: Dictionary = manager._get_work_visual_spot(IDS[1], second)
	second.sprite.position = spot.position
	manager._update_resting_visual_position(IDS[1], second, STEP)
	if second.sprite.texture != second.sprite.get_meta("idle_frame"):
		printerr("Stationary worksite worker: ", second.sprite.texture.resource_path)
		return false
	second.worksite_id = -1
	second.sprite.position = before + Vector2(5, 0)
	manager._update_resting_visual_position(IDS[1], second, STEP)
	return second.sprite.texture not in [second.sprite.get_meta("idle_frame"), second.sprite.get_meta("run_frame")]


static func _find_lanes(grid) -> Vector2i:
	for y in range(6, 42):
		for x in range(6, 42):
			var start := Vector2i(x, y)
			if grid.can_place(start, Vector2i(LENGTH, 4)):
				return start
	return Vector2i.MAX
