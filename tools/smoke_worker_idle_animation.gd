extends SceneTree

const WorkerManagerClass = preload("res://src/world/worker_manager.gd")
const MainScene = preload("res://src/main.tscn")
const IDLE_FRAME_001 := preload("res://assets/processed/main/role_anim/idle/001.png")
const IDLE_FRAME_002 := preload("res://assets/processed/main/role_anim/idle/002.png")
const WALK_FRAME_001 := preload("res://assets/processed/main/role_anim/front/001.png")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var manager = WorkerManagerClass.new()
	var sprite := Sprite2D.new()
	sprite.scale = Vector2.ONE * 2.0
	sprite.position = Vector2(57.0, 83.0)
	sprite.set_meta("idle_frames", [IDLE_FRAME_001, IDLE_FRAME_002])
	sprite.set_meta("walk_frames_front", [WALK_FRAME_001])
	var original_scale := sprite.scale
	var original_position := sprite.position

	manager._elapsed = 0.0
	manager._set_idle_frame(sprite)
	_expect(sprite.texture == IDLE_FRAME_001, "idle worker starts on the prepared idle sequence")
	_expect(sprite.scale == original_scale and sprite.position == original_position, "idle animation preserves worker scale and logical position")
	_expect(_is_foot_anchored(sprite), "idle frame bottom remains on the worker foot anchor")

	manager._elapsed = 0.26
	manager._set_idle_frame(sprite)
	_expect(sprite.texture == IDLE_FRAME_002, "idle animation advances at the recorded low FPS")

	manager._elapsed = 0.0
	manager._update_walk_animation(sprite, Vector2(-1.0, 1.0))
	_expect(sprite.texture == WALK_FRAME_001, "walking continues to select the existing walk artwork")
	_expect(sprite.flip_h, "leftward walking retains the existing horizontal-facing convention")
	_expect(sprite.scale == original_scale and sprite.position == original_position, "walking keeps its existing scale and logical position behavior")
	_expect(_is_foot_anchored(sprite), "walk frame retains the existing foot-offset alignment")

	manager._set_idle_frame(sprite, {"is_flipped_h": true})
	_expect(sprite.flip_h, "idle frame mirrors for the opposite facing direction")
	_expect(sprite.scale == original_scale and sprite.position == original_position and _is_foot_anchored(sprite), "idle mirroring preserves the same scale, position, and foot pivot")
	sprite.free()
	manager.free()

	var main = MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var worker_ids: Array = main._worker_manager.get_worker_ids()
	var worker: Dictionary = main._worker_manager.get_worker_snapshot(worker_ids[0]) if not worker_ids.is_empty() else {}
	var worker_sprite: Sprite2D = worker.get("sprite")
	var idle_frames: Array = worker_sprite.get_meta("idle_frames", []) if is_instance_valid(worker_sprite) else []
	if is_instance_valid(worker_sprite):
		worker["route"] = [worker["cell"]]
		worker["route_index"] = 1
		main._worker_manager._workers[worker_ids[0]] = worker
		main._worker_manager._process(0.01)
	_expect(idle_frames.size() == 8 and idle_frames.has(worker_sprite.texture), "main assigns idle frames and uses them only after the worker route is complete")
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
