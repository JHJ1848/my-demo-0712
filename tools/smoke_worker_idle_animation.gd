extends SceneTree

const MainScene = preload("res://src/main.tscn")
const SaveFixture := preload("res://tools/smoke_game_save.gd")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	node_added.connect(SaveFixture.silence_fixture_music)
	var main = MainScene.instantiate()
	main.save_path = "user://standing-frame-%d.json" % Time.get_ticks_usec()
	root.add_child(main)
	await process_frame
	var worker_ids: Array = main._worker_manager.get_worker_ids()
	var worker: Dictionary = main._worker_manager.get_worker_snapshot(worker_ids[0]) if not worker_ids.is_empty() else {}
	var worker_sprite: Sprite2D = worker.get("sprite")
	_expect(worker_sprite.texture == worker_sprite.get_meta("idle_frame"), "new worker starts with idle")
	for sample in [[Vector2(1, 1), "front"], [Vector2(-1, 1), "front-left"], [Vector2(-1, -1), "back"], [Vector2(1, -1), "back-right"]]:
		main._worker_manager._update_walk_animation(worker_sprite, sample[0], 0.25)
		_expect(worker_sprite.texture.resource_path.ends_with("/%s/004.png" % sample[1]) and worker_sprite.offset.is_equal_approx(Vector2(0, -30.07)), "walk direction selects its lit frame and stable ground pivot")
		worker.facing_row = main._worker_manager._direction_row(sample[0])
		main._worker_manager._set_standing_frame(worker)
		_expect(int(worker_sprite.texture.region.position.y / 84) == worker.facing_row, "idle preserves the previous heading")
	for id in ["worker-1", "worker-2"]:
		worker = main._worker_manager._workers[id]
		_check_walk_cycle(main._worker_manager, worker, id)
		var sprite: Sprite2D = worker.sprite
		var anchor := sprite.position
		for row in 8:
			worker.facing_row = row
			var columns := {}
			for tick in 9:
				main._worker_manager._elapsed = tick * 0.25
				main._worker_manager._set_standing_frame(worker)
				var frame := sprite.texture as AtlasTexture
				columns[frame.region.position.x] = true
				_expect(frame.region.position.y == row * 84 and sprite.position == anchor and sprite.offset.is_equal_approx(Vector2(0, -30.07)) and not sprite.flip_h, "idle holds row and ground pivot")
			_expect(columns.size() == 8, "4 FPS loop displays eight columns")
	_check_worker_audio(main)
	main.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	_finish()


## 直接采样正式角色移动后的纹理，按 80 像素的实走距离数帧，并覆盖跨第九帧的回绕。
func _check_walk_cycle(manager, worker: Dictionary, id: String) -> void:
	var sprite: Sprite2D = worker.sprite
	var origin := sprite.position
	var target := origin + Vector2.RIGHT * 82.0
	worker.walk_animation_time = 0.0
	manager._move_worker_toward(worker, target, 0.5)
	var measured_from := sprite.position
	var frames: Array[int] = [int(sprite.texture.resource_path.get_file().get_basename())]
	for tick in 160:
		manager._move_worker_toward(worker, target, 0.5)
		var column := int(sprite.texture.resource_path.get_file().get_basename())
		if frames.back() != column:
			frames.append(column)
	var distance := measured_from.distance_to(sprite.position)
	_expect(is_equal_approx(distance, 80.0) and frames == [1, 2, 3, 4, 5, 6, 7, 8, 9, 1, 2, 3, 4, 5, 6],
		"%s walked %.1f px at base speed with %d frame advances through its nine textures" % [id, distance, frames.size() - 1])
	sprite.position = origin


func _check_worker_audio(main) -> void:
	var manager = main._worker_manager
	var mixer = main.get_node("WorkerSounds")
	_expect(not manager.has_signal("footfall") and not mixer.has_method("footfall") and mixer.get_child_count() == 6
		and mixer.get_children().all(func(player): return not player.playing),
		"movement has no footfall event or playback pool")
	var at: Vector2 = main.camera.get_screen_center_position()
	manager.chatter.emit(at, true)
	manager.plaza_material_picked.emit(at, 20, 20)
	_expect(mixer._voices.any(func(player): return player.playing and player.stream == mixer.HIGH_VOICE)
		and mixer._pickups.any(func(player): return player.playing and player.stream == mixer.MATERIAL_PICKUP),
		"chatter and plaza loading reach their distinct spatial audio players")
	for player: AudioStreamPlayer2D in mixer.get_children():
		player.stop()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_worker_idle_animation: all checks passed")
		quit(0)
	else:
		printerr("smoke_worker_idle_animation: %d check(s) failed" % _failures)
		quit(1)
