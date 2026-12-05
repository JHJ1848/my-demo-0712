extends Node

const IDS := ["worker-1", "worker-2"]
const CELLS := 18
var main
var start: Vector2i
var events: Array = []
var origin_usec: int


## 在临时存档的正式主场景中布置两条路线。点击坐标由实际可拾取像素反查。
func prepare(scene, round_index: int) -> Array:
	main = scene
	var manager = main._worker_manager
	manager.set_process(false)
	if round_index == 0:
		manager.chatter.connect(_on_chatter)
	var extent := Vector2i(CELLS, 4) if round_index == 0 else Vector2i(4, CELLS)
	for y in range(7 + 5 * round_index, 60):
		start = Vector2i(8 + 17 * round_index, y)
		if main.grid.can_place(start, extent):
			break
	for i in 2:
		var worker: Dictionary = manager._workers[IDS[i]]
		var route: Array[Vector2i] = []
		for n in CELLS:
			var x := CELLS - 1 - n if i == round_index else n
			var cell := start + Vector2i(x, 3 * i)
			if round_index == 1:
				cell = start + Vector2i(3 * i, CELLS - 1 - x)
			route.append(cell)
			if n in range(4, CELLS - 3):
				main._road_network.place_road(cell)
		worker.cell = route.front()
		worker.route = route
		worker.route_index = 1
		worker.target_cell = route.back()
		worker.task_state = "idle_wander"
		worker.worksite_id = -1
		worker.sprite.position = main.grid.cell_to_world_center(worker.cell)
		manager._set_standing_frame(worker)
	main.camera.set_zoom_level(2)
	main.camera.focus_world_position(main.grid.cell_to_world_center(start + Vector2i(Vector2(extent) * 0.5)))
	main.camera.set_process(false)
	return [start.x, start.y]


func click_point(id: String) -> Vector2:
	var sprite: Sprite2D = main._worker_manager._workers[id].sprite
	var rect := sprite.get_rect()
	for y in range(15, 70, 3):
		for x in range(17, 55, 3):
			var screen := sprite.get_global_transform_with_canvas() * (rect.position + Vector2(x, y))
			if main._pick_item_at_screen(screen) == sprite:
				return screen
	return Vector2(-1, -1)


func _on_chatter(at: Vector2, female: bool) -> void:
	events.append([Time.get_ticks_usec() - origin_usec, "voice-f" if female else "voice-m", at.x, at.y])


## 用真实渲染间隔推进生产移动逻辑，录制 Godot Workers 总线的混音与同一时钟的视口帧。
func record_leg(id: String, directory: String) -> void:
	var manager = main._worker_manager
	var panel = main.hud._inspection_panel
	var sprite: Sprite2D = manager._workers[id].sprite
	var grid = panel._storage_box.find_child("StorageGrid", true, false)
	var bus := AudioServer.get_bus_index("Workers")
	var recorder := AudioEffectRecord.new()
	AudioServer.add_bus_effect(bus, recorder)
	var old_limit := Engine.max_fps
	Engine.max_fps = 60
	var times: Array = []
	var poses := {}
	var mismatches := 0
	var spoken := 0
	var moves_done := -1.0
	var last := 0.0
	var next_capture := 0.0
	events.clear()
	origin_usec = Time.get_ticks_usec()
	recorder.set_recording_active(true)
	while last < 9.0:
		await get_tree().process_frame
		var now := (Time.get_ticks_usec() - origin_usec) / 1000000.0
		manager._dispatch_timer = 0.0
		manager._idle_wander_timer = 0.0
		manager._process(now - last)
		last = now
		if spoken < 2 and now > 0.85 + spoken * 0.85:
			manager._show_chat_bubble(manager._workers[IDS[spoken]].sprite, manager.CHATTER_MESSAGES[spoken])
			spoken += 1
		await RenderingServer.frame_post_draw
		if main._selected_worker_id != id or panel._texture_rect.texture != sprite.texture or panel._texture_rect.flip_h != sprite.flip_h or grid != panel._storage_box.find_child("StorageGrid", true, false):
			mismatches += 1
		var action := "walk"
		if sprite.texture == sprite.get_meta("run_frame"):
			action = "run"
		elif sprite.texture == sprite.get_meta("idle_frame"):
			action = "idle"
			if manager._workers[id].route_index >= CELLS and moves_done < 0:
				moves_done = now
		var pose: String = str(sprite.texture.region) if sprite.texture is AtlasTexture else sprite.texture.resource_path
		poses[action + pose + str(sprite.flip_h)] = true
		if now >= next_capture:
			var image := get_viewport().get_texture().get_image()
			image.resize(1320, 720, Image.INTERPOLATE_BILINEAR)
			image.save_jpg(directory.path_join("%03d.jpg" % times.size()), 0.89)
			times.append(now)
			next_capture = now + 1.0 / 18
		if moves_done >= 0.0 and now - moves_done > 2.1:
			break
	recorder.set_recording_active(false)
	var wav := recorder.get_recording()
	var wav_error := wav.save_to_wav(directory.path_join("workers.wav"))
	AudioServer.remove_bus_effect(bus, AudioServer.get_bus_effect_count(bus) - 1)
	Engine.max_fps = old_limit
	var report := {"id": id, "mismatches": mismatches, "poses": poses.keys(), "events": events, "arrival": moves_done, "times": times, "wav_error": wav_error}
	var file := FileAccess.open(directory.path_join("report.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report))
	main.set_meta("presentation_report", [id, times.size(), poses.size(), mismatches, events.size(), moves_done, wav_error])
