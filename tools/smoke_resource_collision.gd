extends "res://tools/smoke_foundation_haul.gd"

const ROAD := {"kind": "road"}
const LEFT := Vector2i(-3, 0)
const RIGHT := Vector2i(6, 0)
var _harvest_cell := Vector2i.MAX


func _run() -> void:
	for side in [1, 2, 4]:
		_check_footprint(side)
		_check_harvest(side)
	_check_reload()
	_check_old_road()
	_check_clearance()
	_world.free()
	print("smoke_resource_collision: %d failure(s)" % _failures)
	quit(int(_failures > 0))


func _check_footprint(side: int) -> void:
	_setup("wood", 0)
	var area := Rect2i(0, 1 - side, side, side)
	var entry := {"id": "tree", "origin": area.position, "size": area.size}
	var direct: Array = _manager._find_route(LEFT, RIGHT)
	var revision := _grid.get_navigation_revision()
	_grid.set_resource_hotspots([entry])
	var around: Array = _manager._find_route(RIGHT, LEFT)
	_expect(_grid.get_navigation_revision() > revision and around.size() > direct.size() and around.back() == LEFT and not around.any(area.has_point), "%d: a live footprint invalidates the cached reverse route" % side)
	var blocked := true
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			blocked = blocked and _grid.is_resource_cell(cell) and _grid._navigation.is_point_solid(cell) \
				and _grid.find_worker_path(LEFT, cell).is_empty() and _grid.place(cell, Vector2i.ONE, ROAD) < 0
	_expect(blocked and not _grid.is_resource_cell(area.end), "%d: all and only footprint cells reject walking targets and roads" % side)
	revision = _grid.get_navigation_revision()
	_grid.set_resource_hotspots([entry, entry])
	_expect(_grid.get_navigation_revision() == revision and _grid.place_with_id(700, Vector2i.LEFT, Vector2i(2, 1), ROAD) == -1 and _grid.get_placement_at(Vector2i.LEFT).is_empty(), "%d: repeated sync and overlapping road rejection leave occupancy unchanged" % side)
	_grid.remove_resource_hotspot(entry.id, area.position, area.size)
	_expect(_grid.get_navigation_revision() > revision and _manager._find_route(LEFT, RIGHT) == direct and _grid.place_with_id(700, SQUARE, Vector2i.ONE, ROAD) == 700, "%d: depletion restores direct travel and road construction" % side)


func _check_reload() -> void:
	_setup("wood", 0)
	var a := {"id": "a", "origin": Vector2i(-1, -1), "size": Vector2i(2, 2)}
	var b := {"id": "b", "origin": SQUARE, "size": Vector2i.ONE}
	_grid.set_resource_hotspots([a, b])
	var path := _grid.find_worker_path(LEFT, RIGHT)
	_expect(not path.is_empty() and SQUARE not in path, "first navigation query honors restored resources")
	_grid.remove_resource_hotspot("a", a.origin, a.size)
	var revision := _grid.get_navigation_revision()
	_grid.remove_resource_hotspot("a", a.origin, a.size)
	_expect(revision == _grid.get_navigation_revision() and _grid.is_resource_cell(SQUARE) and not _grid.is_resource_cell(a.origin), "duplicate removal keeps another live owner")
	_grid.set_resource_hotspots([{"id": "b", "origin": Vector2i.UP, "size": Vector2i.ONE}])
	_grid.remove_resource_hotspot("b", SQUARE, Vector2i.ONE)
	_expect(_grid.is_resource_cell(Vector2i.UP) and SQUARE in _grid.find_worker_path(LEFT, RIGHT), "reload replaces a moved footprint and ignores stale removal")
	_grid.set_resource_hotspots([])
	_expect(not _grid.is_resource_cell(Vector2i.UP) and _grid.find_worker_path(LEFT, Vector2i.UP).back() == Vector2i.UP, "empty snapshot clears the previous map")
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT]:
		_grid.place(Vector2i.RIGHT + direction, Vector2i.ONE)
	_grid.set_resource_hotspots([b])
	_expect(_manager._find_route(LEFT, Vector2i.RIGHT) == [LEFT], "a resource can block the final approach to a free target")
	_grid.remove_resource_hotspot("b", SQUARE, Vector2i.ONE)
	_expect(_manager._find_route(LEFT, Vector2i.RIGHT).back() == Vector2i.RIGHT, "release invalidates a cached unreachable target")


func _check_old_road() -> void:
	_setup("wood", 0)
	var covered := Vector2i.DOWN
	# 与旧档恢复顺序相同。绕一格的便宜道路比横穿空地更受工人偏好。
	for x in range(LEFT.x, RIGHT.x + 1):
		_grid.place(Vector2i(x, 1), Vector2i.ONE, ROAD)
	var tree := {"id": "old", "origin": covered, "size": Vector2i.ONE}
	_grid.set_resource_hotspots([tree])
	var path := _grid.find_worker_path(LEFT, RIGHT)
	_expect(not path.is_empty() and covered not in path and not _grid.get_placement_at(covered).is_empty(), "cold navigation blocks a legacy road under a tree without deleting it")
	_expect(_grid.find_worker_path(covered, SQUARE) == [covered, SQUARE] and _grid.find_worker_path(SQUARE, covered).is_empty(), "a saved worker can step out but nobody can enter the covered road")
	_grid.remove_resource_hotspot(tree.id, covered, tree.size)
	_expect(covered in _grid.find_worker_path(LEFT, RIGHT), "the underlying road regains its original weight after depletion")
	_grid.set_resource_hotspots([tree])
	_grid.remove_at(covered)
	_expect(covered not in _grid.find_worker_path(LEFT, RIGHT) and _grid.find_worker_path(SQUARE, covered).is_empty(), "removing an old road does not remove a live resource")


func _check_clearance() -> void:
	_setup("wood", 0)
	var rock := {"id": "rock", "origin": SQUARE, "size": Vector2i(2, 2)}
	_grid.set_resource_hotspots([rock])
	_grid.find_worker_path(LEFT, RIGHT)
	_expect(_grid.can_place(SQUARE, rock.size, true) and _grid.place(SQUARE, rock.size) > 0, "building clearance may still place before removing resources")
	_grid.remove_resource_hotspot(rock.id, SQUARE, rock.size)
	_expect(SQUARE not in _grid.find_worker_path(LEFT, RIGHT), "clearing resources does not open the new building")
	_grid.remove_at(SQUARE)
	_expect(SQUARE in _grid.find_worker_path(LEFT, RIGHT), "demolishing the cleared building restores open ground")


func _check_harvest(side: int) -> void:
	var size := Vector2i(side, side)
	_setup("wood", 3, size)
	# 基础夹具用建筑模拟阻挡，这里只保留 Main 实际登记的资源热点。
	_grid.remove_at(_node.cell)
	_grid.set_resource_hotspots([{"id": "source", "origin": _node.cell, "size": size}])
	_harvest_cell = Vector2i.MAX
	_add_worker("logger", SQUARE, SQUARE)
	_mark_source()
	var area := Rect2i(_node.cell, size)
	var outside := true
	for tick in 200:
		_step(1)
		if _node.remaining > 0 and area.has_point(_manager._workers.logger.cell):
			outside = false
		if _stock("wood") == 3:
			break
	_expect(outside and not area.has_point(_harvest_cell) and area.grow(1).has_point(_harvest_cell), "%d: marked wood is harvested from a reachable edge" % side)
	_expect(_stock("wood") == 3 and _node.remaining == 0 and not _grid.is_resource_cell(area.end - Vector2i.ONE), "%d: last unit releases the footprint and reaches the plaza" % side)


func harvest_marked_resource(node_id: String, capacity: int) -> Dictionary:
	_harvest_cell = _manager._workers.logger.cell
	var result := super.harvest_marked_resource(node_id, capacity)
	if _node.remaining == 0:
		_grid.remove_resource_hotspot(node_id, _node.cell, _node.footprint)
	return result
