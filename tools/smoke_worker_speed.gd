extends SceneTree

const WorkerManager := preload("res://src/world/worker_manager.gd")
const EXPECTED_SPEED_PIXELS_PER_SECOND := 80.0
const WALK_FRAME_001 := preload("res://assets/processed/main/role_anim/front/001.png")
const WALK_FRAME_002 := preload("res://assets/processed/main/role_anim/front/002.png")
const WALK_FRAME_003 := preload("res://assets/processed/main/role_anim/front/003.png")

var _failures := 0


class FakeGrid:
	func footprint_anchor(cell: Vector2i, _footprint: Vector2i) -> Vector2:
		return Vector2(cell.x * 100.0, cell.y * 100.0)

	func cell_to_world_center(cell: Vector2i) -> Vector2:
		return Vector2(cell.x * 100.0, cell.y * 100.0)


class FakeTrafficTracker:
	func get_ready_candidate(_elapsed: float) -> Dictionary:
		return {"ready": false}


class FakeRoadNetwork:
	var formed_cells := {}
	var partial_cells := {}

	func has_road(cell: Vector2i) -> bool:
		return formed_cells.has(cell)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_expect(is_equal_approx(WorkerManager.WALK_SPEED_PIXELS_PER_SECOND, EXPECTED_SPEED_PIXELS_PER_SECOND), "worker movement uses the 80 px/s authority")
	_expect(is_equal_approx(WorkerManager.FORMED_ROAD_WALK_MULTIPLIER, 1.2), "formed road multiplier is the named 1.2x tuning value")
	var off_road := _move_worker(false, false)
	var formed_road := _move_worker(true, false)
	var partial_road := _move_worker(false, true)
	_expect(is_equal_approx(off_road["distance"], EXPECTED_SPEED_PIXELS_PER_SECOND * 0.1), "off-road worker keeps baseline 80 px/s movement")
	_expect(is_equal_approx(formed_road["distance"], EXPECTED_SPEED_PIXELS_PER_SECOND * WorkerManager.FORMED_ROAD_WALK_MULTIPLIER * 0.1), "formed road worker uses increased movement speed")
	_expect(is_equal_approx(partial_road["distance"], off_road["distance"]), "partial road overlay does not increase movement speed")
	_expect(formed_road["frame"] == WALK_FRAME_003 and off_road["frame"] == WALK_FRAME_002, "formed road increases the walking animation frame rate")
	_expect(partial_road["frame"] == off_road["frame"], "partial road overlay keeps the baseline walking animation rate")
	_finish()


func _move_worker(is_formed_road: bool, is_partial_road: bool) -> Dictionary:
	var road_network := FakeRoadNetwork.new()
	if is_formed_road:
		road_network.formed_cells[Vector2i.ZERO] = true
	if is_partial_road:
		road_network.partial_cells[Vector2i.ZERO] = true
	var manager := WorkerManager.new()
	manager.configure(FakeGrid.new(), null, FakeTrafficTracker.new(), road_network, null)
	var sprite := Sprite2D.new()
	sprite.set_meta("walk_frames_front", [WALK_FRAME_001, WALK_FRAME_002, WALK_FRAME_003])
	manager._cache_animation_frame_foot_offsets(sprite)
	manager._workers["smoke-worker"] = {
		"sprite": sprite,
		"plaza_cell": Vector2i.ZERO,
		"cell": Vector2i.ZERO,
		"worksite_id": -1,
		"road_build_cell": null,
		"dragging": false,
		"route": [Vector2i.ZERO, Vector2i.RIGHT],
		"route_index": 1,
		"target_cell": Vector2i.RIGHT,
		"task_state": "worksite",
		"cargo": {},
	}
	manager._elapsed = 0.11
	var before := sprite.position
	manager._process(0.1)
	var result := {"distance": sprite.position.distance_to(before), "frame": sprite.texture}
	sprite.free()
	manager.free()
	return result


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_worker_speed: all checks passed")
		quit(0)
	else:
		printerr("smoke_worker_speed: %d check(s) failed" % _failures)
		quit(1)
