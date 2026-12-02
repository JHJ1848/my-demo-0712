extends SceneTree

func _initialize() -> void:
	call_deferred("_verify")

func _banks(main) -> Dictionary:
	var result := {}
	for id in main._worker_manager.get_worker_ids():
		var sprite: Sprite2D = main._worker_manager.get_worker_snapshot(id)["sprite"]
		result[id] = sprite.get_meta("walk_frames_front")[0].resource_path
	return result

func _verify() -> void:
	var scene = load("res://src/main.tscn").instantiate()
	scene.save_path = "user://worker-appearance-%d.json" % Time.get_ticks_usec()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	var initial := _banks(scene)
	if initial.values().count("res://assets/processed/main/role_anim/female-worker/front/001.png") == 0 or initial.values().count("res://assets/processed/main/role_anim/front/001.png") == 0:
		quit(1)
		return
	if not scene.save_game_slot(1).ok or not scene.load_game_slot(1).ok:
		quit(1)
		return
	await scene_changed
	await process_frame
	var restored := _banks(current_scene)
	if DisplayServer.get_name() == "headless":
		print("Restored appearance banks: ", restored)
		quit(0 if restored == initial else 1)
		return
	var worker = current_scene._worker_manager.get_worker_snapshot("worker-2")
	current_scene.camera.focus_world_position(worker.sprite.position)
	current_scene.camera.set_zoom_level(2.0)
	await create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png("res://artifacts/screenshots/female-worker-runtime.png")
	print("Restored appearance banks: ", restored)
	quit(0 if restored == initial and error == OK else 1)
