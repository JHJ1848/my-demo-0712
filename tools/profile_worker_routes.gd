extends "res://tools/smoke_foundation_haul.gd"

const WorkerNavigationGrid := preload("res://src/world/worker_navigation_grid.gd")


func _run() -> void:
	_setup("wood", 20)
	# 先初始化共享导航图，再分别计量各目标的冷查询和回程缓存。
	_manager._find_route(Vector2i.ZERO, Vector2i.ONE)
	for distance: int in [70, 110, 140]:
		var target := Vector2i(distance / 2, distance / 2)
		_check_route(Vector2i.ZERO, target, distance)
		_check_route(target, Vector2i.ZERO, distance)
	var island := Vector2i(68, 68)
	for direction: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		_grid.place(island + direction, Vector2i.ONE)
	_check_route(Vector2i.ZERO, island, -1)
	_manager._route_cache.clear()
	_check_route(island, Vector2i.ZERO, -1)
	_grid.remove_at(island + Vector2i.UP)
	_check_route(Vector2i.ZERO, island, 136)

	# 同一张图从无路到有路再拆除；道路绕行多走两格，但总进入代价更低。
	var start := Vector2i(-10, -10)
	var end := start + Vector2i(6, 0)
	_check_route(start, end, 6)
	for offset in 7:
		_manager._road_network.place_road(start + Vector2i(offset, 1))
	_check_route(start, end, 8)
	_manager._route_cache.clear()
	_check_route(end, start, 8)
	for offset in 7:
		_manager._road_network.remove_road(start + Vector2i(offset, 1))
	_check_route(start, end, 6)
	_grid.place(start, Vector2i.ONE)
	_check_route(start, end, 6)
	_check_route(end, start, -1)
	# 读档可先恢复整批道路、建筑，再由首个工人首次查询。
	_setup("wood", 20)
	for offset in 7:
		_manager._road_network.place_road(start + Vector2i(offset, 1))
	_grid.place(start + Vector2i.RIGHT, Vector2i.ONE)
	_check_route(start, end, 8)
	_check_route(end, start + Vector2i.RIGHT, -1)
	_compare_weighted_paths()
	_world.free()
	print("profile_worker_routes: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check_route(start: Vector2i, target: Vector2i, expected: int) -> void:
	var begin := Time.get_ticks_usec()
	var distance: int = _manager._travel_steps(start, target)
	var elapsed := Time.get_ticks_usec() - begin
	_expect(distance == expected, "%s -> %s steps=%d expected=%d us=%d" % [start, target, distance, expected, elapsed])


## 在既有路网、死路和建筑混合的小地图上，与原生 Manhattan 搜索的最优代价逐对比对。
func _compare_weighted_paths() -> void:
	var bounds := Rect2i(-7, -4, 15, 12)
	var nav := WorkerNavigationGrid.new(bounds)
	var reference := AStarGrid2D.new()
	reference.region = bounds
	reference.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	reference.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	reference.update()
	reference.fill_weight_scale_region(bounds, 8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 271828
	var cells: Array[Vector2i] = []
	for x in range(bounds.position.x, bounds.end.x):
		for y in range(bounds.position.y, bounds.end.y):
			var cell := Vector2i(x, y)
			var terrain := rng.randi_range(0, 4)
			if terrain < 2:
				nav.set_occupancy(Rect2i(cell, Vector2i.ONE), terrain == 1, true)
			if terrain == 0:
				reference.set_point_solid(cell)
			else:
				cells.append(cell)
				if terrain == 1:
					reference.set_point_weight_scale(cell, 1)
	var mismatches := 0
	for trial in 300:
		var start := cells[rng.randi_range(0, cells.size() - 1)]
		var end := cells[rng.randi_range(0, cells.size() - 1)]
		if start != end and _path_cost(nav.find_path(start, end), reference) != _path_cost(reference.get_id_path(start, end), reference):
			mismatches += 1
	_expect(mismatches == 0, "seeded mixed roads match native least-cost routes (%d mismatches)" % mismatches)


func _path_cost(path: Array[Vector2i], reference: AStarGrid2D) -> int:
	if path.is_empty():
		return -1
	var cost := 0
	for i in range(1, path.size()):
		cost += int(reference.get_point_weight_scale(path[i]))
	return cost
