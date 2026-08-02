extends SceneTree

const WorkerManager := preload("res://src/world/worker_manager.gd")
const IDLE_WANDER_RADIUS_CELLS := 10

var _failures := 0


class FakeGrid:
	func is_footprint_in_bounds(_cell: Vector2i, _footprint: Vector2i) -> bool:
		return true

	func can_place(cell: Vector2i, _footprint: Vector2i) -> bool:
		return cell != Vector2i(9, 0)


class FakeRoadNetwork:
	func has_road(_cell: Vector2i) -> bool:
		return false


class OpenGrid:
	func is_footprint_in_bounds(_cell: Vector2i, _footprint: Vector2i) -> bool:
		return true

	func can_place(_cell: Vector2i, _footprint: Vector2i) -> bool:
		return true


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var manager = WorkerManager.new()
	manager.configure(FakeGrid.new(), null, null, FakeRoadNetwork.new(), null, func() -> Vector2i: return Vector2i.ZERO)
	var idle_route: Array[Vector2i] = manager._find_random_wander_route(Vector2i(8, 0), Vector2i.ZERO, 3, 3)
	_expect(idle_route.size() == 4, "idle wander produces a three-step route")
	for cell in idle_route:
		_expect(abs(cell.x) + abs(cell.y) <= IDLE_WANDER_RADIUS_CELLS, "idle route cell %s stays inside the plaza radius" % cell)
		_expect(cell != Vector2i(9, 0), "idle route avoids an occupied cell")

	var open_manager = WorkerManager.new()
	open_manager.configure(OpenGrid.new(), null, null, FakeRoadNetwork.new(), null, func() -> Vector2i: return Vector2i.ZERO)
	var boundary_route: Array[Vector2i] = open_manager._find_random_wander_route(Vector2i(10, 0), Vector2i.ZERO, 3, 3)
	_expect(boundary_route.size() == 4, "idle wander still moves three steps from the radius edge")
	for cell in boundary_route:
		_expect(abs(cell.x) + abs(cell.y) <= IDLE_WANDER_RADIUS_CELLS, "radius-edge route cell %s stays inside the plaza radius" % cell)

	var outside_route: Array[Vector2i] = open_manager._find_random_wander_route(Vector2i(11, 0), Vector2i.ZERO, 3, 3)
	_expect(outside_route.size() == 1 and outside_route[0] == Vector2i(11, 0), "out-of-radius idle workers do not receive a fallback wander path")

	var work_route: Array[Vector2i] = open_manager._find_route(Vector2i(8, 0), Vector2i(12, 0))
	_expect(work_route.back() == Vector2i(12, 0), "non-idle routing still reaches an out-of-radius target")
	_finish()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_idle_wander_radius: all checks passed")
		quit(0)
	else:
		printerr("smoke_idle_wander_radius: %d check(s) failed" % _failures)
		quit(1)
