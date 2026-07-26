extends SceneTree

const WorkerManager := preload("res://src/world/worker_manager.gd")
const EXPECTED_SPEED_PIXELS_PER_SECOND := 80.0

var _failures := 0


class FakeGrid:
	func cell_to_world_center(cell: Vector2i) -> Vector2:
		return Vector2(cell.x * 100.0, cell.y * 100.0)

	func world_to_cell(position: Vector2) -> Vector2i:
		return Vector2i(roundi(position.x / 100.0), roundi(position.y / 100.0))


class FakeTrafficTracker:
	func get_ready_candidate(_elapsed: float) -> Dictionary:
		return {"ready": false}


class FakeRoadNetwork:
	func has_road(_cell: Vector2i) -> bool:
		return false


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_expect(is_equal_approx(WorkerManager.WALK_SPEED_PIXELS_PER_SECOND, EXPECTED_SPEED_PIXELS_PER_SECOND), "worker movement uses the 80 px/s authority")
	var manager = WorkerManager.new()
	manager.configure(FakeGrid.new(), null, FakeTrafficTracker.new(), FakeRoadNetwork.new(), null)
	var sprite := Sprite2D.new()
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
	var worker: Dictionary = manager.get_worker_snapshot("smoke-worker")
	var before: Vector2 = worker["sprite"].position
	manager._process(0.1)
	var moved: float = worker["sprite"].position.distance_to(before)
	_expect(is_equal_approx(moved, EXPECTED_SPEED_PIXELS_PER_SECOND * 0.1), "active worker moves 8 px during 0.1 seconds")
	_finish()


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
