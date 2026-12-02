extends SceneTree

const WorkerManagerClass = preload("res://src/world/worker_manager.gd")
const MainScene = preload("res://src/main.tscn")
const WALK_FRAME_001 := preload("res://assets/processed/main/role_anim/front/001.png")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var manager = WorkerManagerClass.new()
	var sprite := Sprite2D.new()
	sprite.scale = Vector2.ONE * 2.0
	sprite.position = Vector2(57.0, 83.0)
	sprite.set_meta("walk_frames_front", [WALK_FRAME_001])
	manager._cache_animation_frame_foot_offsets(sprite)
	var standing_worker := {"sprite": sprite, "last_move_direction": Vector2(-1, 1)}
	manager._set_standing_frame(standing_worker)
	_expect(sprite.texture == WALK_FRAME_001 and sprite.flip_h, "stopped worker keeps the first walk frame and direction")
	manager._elapsed += 5.0
	manager._set_standing_frame(standing_worker)
	_expect(sprite.texture == WALK_FRAME_001 and sprite.position == Vector2(57, 83) and sprite.scale == Vector2.ONE * 2.0 and _is_foot_anchored(sprite), "standing over time preserves pose, foot, scale and position")
	sprite.free()
	manager.free()

	var main = MainScene.instantiate()
	main.save_path = "user://standing-frame-%d.json" % Time.get_ticks_usec()
	root.add_child(main)
	await process_frame
	var worker_ids: Array = main._worker_manager.get_worker_ids()
	var worker: Dictionary = main._worker_manager.get_worker_snapshot(worker_ids[0]) if not worker_ids.is_empty() else {}
	var worker_sprite: Sprite2D = worker.get("sprite")
	_expect(worker_sprite.texture.resource_path.ends_with("/front/001.png") and not worker_sprite.has_meta("idle_frames"), "new worker uses the first forward walking frame")
	for sample in [[Vector2(1, 1), "front"], [Vector2(-1, 1), "front-left"], [Vector2(-1, -1), "back"], [Vector2(1, -1), "back-right"]]:
		main._worker_manager._update_walk_animation(worker_sprite, sample[0], 0.25)
		_expect(worker_sprite.texture.resource_path.ends_with("/%s/004.png" % sample[1]) and worker_sprite.offset.is_equal_approx(Vector2(0, -30.07)), "walk direction selects its lit frame and stable ground pivot")
		worker.last_move_direction = sample[0]
		main._worker_manager._set_standing_frame(worker)
		_expect(worker_sprite.texture.resource_path.ends_with("/%s/001.png" % sample[1]), "standing preserves the previous heading")
	main.queue_free()
	await process_frame
	_finish()


func _is_foot_anchored(sprite: Sprite2D) -> bool:
	var used_bottom := float(sprite.texture.get_image().get_used_rect().end.y)
	var anchored_bottom := (used_bottom + sprite.offset.y - sprite.texture.get_height() * 0.5) * sprite.scale.y
	return is_zero_approx(anchored_bottom)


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
