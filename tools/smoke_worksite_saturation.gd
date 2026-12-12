extends "res://tools/smoke_foundation_haul.gd"

const Facing := preload("res://src/world/building_facing.gd")


class BuildProbe:
	var progress := 0.0

	func get_construction_status(_site: int) -> Dictionary:
		return {"is_constructing": true, "materials_complete": true}

	func advance_building_construction(_site: int, delta: float) -> bool:
		progress += delta
		return false


func _run() -> void:
	_setup("wood", 0)
	var manager = _manager
	_add_worker("worker-1", SQUARE, SQUARE)
	_add_worker("worker-2", SQUARE, SQUARE)
	_economy.register_building(90, 10)
	_economy.register_building(91, 13)
	manager.add_worksite(90, Vector2i(4, 3), 1)
	manager.add_worksite(91, Vector2i(5, 3), 1)
	_economy.refund({"stone": 500, "plank": 500})
	manager._run_task_scheduler()
	_expect(_worksite_of(manager, "worker-1") == 90 and _worksite_of(manager, "worker-2") == -1, "abundant mine output still permits a worker while the unfed workshop stays vacant")
	_economy.register_collected_cargo("wood", 2)
	_economy.put_logistics_goods(91, "wood", 2)
	manager._run_task_scheduler()
	_expect(_worksite_of(manager, "worker-2") == 91, "actual local input fills the workshop despite abundant output")
	manager.remove_worksite(90)
	manager.remove_worksite(91)

	# 阶段 D：两人竞争同一下一格时只让稳定优先者进入；前方角色离开后另一人继续，窄道不死锁。
	manager._worksites.clear()
	_set_route(manager, "worker-1", [Vector2i(8, 20), Vector2i(9, 20), Vector2i(10, 20)])
	_set_route(manager, "worker-2", [Vector2i(10, 20), Vector2i(9, 20), Vector2i(8, 20)])
	var first_enters: bool = manager._can_enter_cell("worker-1", Vector2i(9, 20))
	var second_waits: bool = not manager._can_enter_cell("worker-2", Vector2i(9, 20))
	var first_narrow: Dictionary = manager.get_worker_snapshot("worker-1")
	first_narrow["cell"] = Vector2i(9, 20)
	first_narrow["route_index"] = 2
	manager._workers["worker-1"] = first_narrow
	_expect(first_enters and second_waits and manager._can_enter_cell("worker-2", Vector2i(9, 20)), "next-cell conflict waits for one worker then releases the narrow path without a deadlock")

	# 旧记录只有一个明确登记的入口，导入后也不能分配到它的边上。
	manager._worksites.clear()
	_position_worker(manager, "worker-1", Vector2i(8, 16))
	_position_worker(manager, "worker-2", Vector2i(12, 16))
	_economy.register_building(990, 10)
	manager.add_worksite(990, Vector2i(10, 18), 2)
	manager._run_task_scheduler()
	var first_slot: Dictionary = manager.get_worker_snapshot("worker-1")
	var second_slot: Dictionary = manager.get_worker_snapshot("worker-2")
	_expect(_worksite_of(manager, "worker-1") == 990 and _worksite_of(manager, "worker-2") == -1, "legacy worksite only reserves its one registered cell")
	_expect(first_slot.target_cell == Vector2i(10, 18), "legacy worksite targets the registered entry exactly")
	for _step in 160:
		manager._process(0.1)
	first_slot = manager.get_worker_snapshot("worker-1")
	second_slot = manager.get_worker_snapshot("worker-2")
	_expect(first_slot.at_worksite and not second_slot.at_worksite and first_slot.cell == Vector2i(10, 18), "only the worker on the registered entry counts as present")
	var restored_state: Dictionary = manager.export_state()
	manager._worksites.clear()
	manager.import_state(restored_state)
	_reset_worker(manager, "worker-1")
	_reset_worker(manager, "worker-2")
	manager._run_task_scheduler()
	_expect(_worksite_of(manager, "worker-1") == 990 and _worksite_of(manager, "worker-2") == -1 and manager.get_worker_snapshot("worker-1").target_cell == Vector2i(10, 18), "restore preserves the old registered entry")

	# 阶段 F：不可达的保留岗位必须释放，后续可达空闲工人可立即补员。
	manager._worksites.clear()
	var trapped_cell := Vector2i(5, 24)
	_position_worker(manager, "worker-1", trapped_cell)
	_position_worker(manager, "worker-2", Vector2i(12, 24))
	for cell in [trapped_cell + Vector2i(1, 0), trapped_cell + Vector2i(-1, 0), trapped_cell + Vector2i(0, 1), trapped_cell + Vector2i(0, -1)]:
		_grid.place(cell, Vector2i.ONE, {"smoke_blocker": true})
	_economy.register_building(991, 10)
	manager.add_worksite(991, Vector2i(14, 24), 1)
	var trapped: Dictionary = manager.get_worker_snapshot("worker-1")
	trapped["worksite_id"] = 991
	trapped["worksite_standing_cell"] = Vector2i(14, 24)
	manager._workers["worker-1"] = trapped
	manager._run_task_scheduler()
	_expect(_worksite_of(manager, "worker-1") == -1 and _worksite_of(manager, "worker-2") == 991, "unreachable retained worker releases slot for a reachable idle worker")

	_check_oriented_doors()
	_check_production_door()
	_check_interrupted_threshold()
	_check_overlapping_sawmill_move()
	_check_construction_door()
	_world.free()
	print("smoke_worksite_saturation: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _place_facing(site: int, origin: Vector2i, turns: int, mirrored: bool) -> Vector2i:
	var size := Facing.footprint(Vector2i(3, 5), turns, mirrored)
	_grid.place_with_id(site, origin, size, {"definition_index": 1, "quarter_turns": turns, "mirrored": mirrored})
	return Facing.door(origin, size, 1, turns, mirrored)


func _check_oriented_doors() -> void:
	_setup("wood", 0)
	_add_worker("worker-1", SQUARE, SQUARE)
	var site := 50
	var origin := Vector2i(5, 8)
	for mirrored in [false, true]:
		for turns in 4:
			var door := _place_facing(site, origin, turns, mirrored)
			var inside := door - Facing.direction(1, turns, mirrored)
			_manager.add_worksite(site, origin - Vector2i.ONE, 1)
			_manager.add_construction_task(site, origin, Facing.footprint(Vector2i(3, 5), turns, mirrored), BuildProbe.new())
			_expect(_grid.get_placement_at(inside).get("id") == site and _manager._worksite_standing_cell("worker-1", site) == inside and _manager._construction_standing_cell("worker-1", site) == inside, "both jobs use the first inside cell at turn %d, mirror %s" % [turns, mirrored])
			_manager.remove_worksite(site)
			_grid.remove_at(origin)
	var enclosed := _place_facing(site, origin, 0, false)
	_manager.add_worksite(site, enclosed, 1)
	_manager.add_construction_task(site, origin, Vector2i(3, 5), BuildProbe.new())
	for direction in [Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		_grid.place(enclosed + direction, Vector2i.ONE)
	_expect(_manager.is_walkable_cell(enclosed) and _manager._worksite_standing_cell("worker-1", site) == Vector2i.MAX and _manager._construction_standing_cell("worker-1", site) == Vector2i.MAX, "unreachable open door cannot dispatch either job")
	_grid.remove_at(enclosed + Vector2i.RIGHT)
	_expect(_manager._worksite_standing_cell("worker-1", site) == enclosed + Vector2i.LEFT and _manager._construction_standing_cell("worker-1", site) == enclosed + Vector2i.LEFT, "reopening the path recovers the same inside station")


func _check_production_door() -> void:
	_setup("wood", 0)
	var site := 50
	var origin := Vector2i(5, 8)
	var door := _place_facing(site, origin, 0, false)
	var inside := door + Vector2i.LEFT
	_economy.register_building(site, 1)
	_add_worker("worker-1", SQUARE, door)
	_manager.add_worksite(site, door, 1)
	_expect(_manager.assign_worker_to_worksite("worker-1", site), "worker takes the interior work assignment")
	var en_route: Dictionary = _manager.get_worker_snapshot("worker-1")
	_expect(not en_route.at_worksite and en_route.route == [door, inside] and _economy.get_building_snapshot(site).present_workers == 0, "the outdoor approach is only the first step, not attendance")
	_expect(not _manager.is_walkable_cell(inside) and _grid.find_worker_path(door, inside).is_empty() and _manager._find_route(door, inside) == [door], "ordinary navigation never opens an occupied door cell")
	_manager._process(0.04)
	var crossing: Dictionary = _manager.get_worker_snapshot("worker-1")
	_expect(crossing.cell == door and crossing.sprite.position != _grid.cell_to_world_center(door) and not crossing.at_worksite, "worker walks across the threshold before attendance")
	_expect(_until(func(): return _manager.get_worker_snapshot("worker-1").at_worksite), "production starts after reaching the interior door center")
	_expect(_manager.get_worker_snapshot("worker-1").sprite.position == _grid.cell_to_world_center(inside), "the visible worker stands at the center of the interior cell")
	for i in 5:
		_manager._record_road_step("worker-1", door)
	_manager._refresh_road_traffic()
	_expect(is_equal_approx(_manager._road_network.get_road_maturity(door), 0.5) and is_zero_approx(_manager._road_network.get_road_maturity(inside)), "only the public approach develops a mud road")
	for i in 5:
		_manager._record_road_step("worker-1", door)
	_expect(_manager._road_network.has_road(door) and _manager.get_worker_snapshot("worker-1").at_worksite, "the exterior naturally matures into a road while production stays staffed")
	_manager._road_network.remove_road(door)
	_grid.place(door, Vector2i.ONE)
	_manager.refresh_assignments()
	_manager._run_task_scheduler()
	_economy.run_production_tick()
	_expect(not _manager.get_worker_snapshot("worker-1").at_worksite and _worksite_of(_manager, "worker-1") == -1 and _economy.get_building_snapshot(site).output_inventory.is_empty(), "a solid blocker on the approach stops production even with side access")
	_grid.remove_at(door)
	_expect(_manager._road_network.place_road(door), "a player road can occupy the same approach")
	_manager._run_task_scheduler()
	_expect(_manager.get_worker_snapshot("worker-1").at_worksite, "clearing the blocker and laying a road restores production")
	var saved_worker: Dictionary = _manager.export_workers_for_save()["worker-1"]
	var saved_cell := Vector2i(saved_worker.cell[0], saved_worker.cell[1])
	var saved_state: Dictionary = _manager.export_state()
	_manager.remove_all_workers()
	_manager.import_state(saved_state)
	_add_worker("worker-1", SQUARE, saved_cell)
	_expect(not _manager.get_worker_snapshot("worker-1").at_worksite and _manager.get_worker_snapshot("worker-1").route[1] == door, "a saved interior position restores an exit through its door")
	_manager._run_task_scheduler()
	_expect(_manager.get_worker_snapshot("worker-1").at_worksite, "dispatch can confirm the worker restored at the exact interior station")
	_grid.get_placement(site).metadata["is_paused"] = true
	_manager.remove_worksite(site)
	_manager._run_task_scheduler()
	var leaving: Dictionary = _manager.get_worker_snapshot("worker-1")
	_expect(leaving.cell == inside and leaving.route[1] == door and not leaving.at_worksite, "leaving work takes the first step out through the door")
	_expect(_until(func(): return _manager.get_worker_snapshot("worker-1").cell == door), "departing worker physically reaches the outside road")
	_grid.get_placement(site).metadata["is_paused"] = false
	_manager.add_worksite(site, door, 1)
	var side := door + Vector2i.UP
	_position_worker(_manager, "worker-1", side)
	_manager._workers["worker-1"].worksite_id = site
	_manager._sync_all_worksite_presence()
	_expect(not _manager.get_worker_snapshot("worker-1").at_worksite and _economy.get_building_snapshot(site).present_workers == 0, "a stale side assignment never counts as present")
	_manager._run_task_scheduler()
	_expect(_until(func(): return _manager.get_worker_snapshot("worker-1").at_worksite), "dispatch corrects the stale side assignment to the actual door")
	_grid.remove_at(origin)
	var next_door := _place_facing(site, origin, 2, false)
	var next_inside := next_door - Facing.direction(1, 2, false)
	_manager.relocate_worksite(site, next_door)
	_expect(not _manager.get_worker_snapshot("worker-1").at_worksite and _economy.get_building_snapshot(site).present_workers == 0, "rotation in place clears old presence immediately")
	_expect(_until(func(): return _manager.get_worker_snapshot("worker-1").at_worksite) and _manager.get_worker_snapshot("worker-1").cell == next_inside, "worker walks to the new interior door before counting as present")
	_grid.remove_at(origin)
	next_door = _place_facing(site, origin + Vector2i(5, 0), 2, false)
	next_inside = next_door - Facing.direction(1, 2, false)
	_manager.relocate_worksite(site, next_door)
	_expect(_economy.get_building_snapshot(site).present_workers == 0 and _until(func(): return _manager.get_worker_snapshot("worker-1").at_worksite) and _manager.get_worker_snapshot("worker-1").cell == next_inside, "moving the building requires arrival at its relocated interior cell")


func _check_interrupted_threshold() -> void:
	_setup("wood", 0)
	var site := 50
	var origin := Vector2i(5, 8)
	var outside := _place_facing(site, origin, 0, false)
	var center: Vector2 = _grid.cell_to_world_center(outside)
	_economy.register_building(site, 1)
	_add_worker("worker-1", SQUARE, outside)
	_manager.add_worksite(site, outside, 1)
	_manager.assign_worker_to_worksite("worker-1", site)
	_manager._process(0.1)
	var worker: Dictionary = _manager.get_worker_snapshot("worker-1")
	var midway: Vector2 = worker.sprite.position
	_grid.remove_at(origin)
	var new_outside := _place_facing(site, origin, 2, false)
	_manager.relocate_worksite(site, new_outside)
	worker = _manager.get_worker_snapshot("worker-1")
	_expect(worker.cell == outside and midway != center and worker.sprite.position == midway and worker.route[1] == outside and not worker.at_worksite,
		"rotation during the threshold step keeps the worker mid-stride and routes back via the outside center")
	_manager._process(0.04)
	worker = _manager.get_worker_snapshot("worker-1")
	_expect(worker.sprite.position.distance_to(center) < midway.distance_to(center) and worker.sprite.position != center and not worker.at_worksite,
		"interrupted entry walks back at normal speed before changing direction")
	_expect(_until(func(): return _manager.get_worker_snapshot("worker-1").at_worksite), "the worker resumes after physically entering the rotated door")
	_manager.remove_worksite(site)
	_manager._run_task_scheduler()
	_manager._process(0.1)
	worker = _manager.get_worker_snapshot("worker-1")
	var inner_center: Vector2 = _grid.cell_to_world_center(worker.cell)
	midway = worker.sprite.position
	_grid.place(new_outside, Vector2i.ONE)
	_manager._process(0.02)
	_manager._process(0.04)
	worker = _manager.get_worker_snapshot("worker-1")
	_expect(midway != inner_center and worker.sprite.position.distance_to(inner_center) < midway.distance_to(inner_center) and worker.cell == new_outside + Vector2i.RIGHT,
		"an obstruction during exit sends the worker back to the inside center")
	_grid.remove_at(new_outside)
	_expect(_until(func(): return _manager.get_worker_snapshot("worker-1").cell == new_outside), "the interrupted exit resumes when the approach clears")


func _check_overlapping_sawmill_move() -> void:
	_setup("wood", 0)
	var site := 50
	var size := Vector2i(5, 5)
	var origin := Vector2i(0, 6)
	var metadata := {"definition_index": 13, "quarter_turns": 0}
	var inside := Vector2i(4, 8)
	var outside := Vector2i(5, 8)
	_grid.place_with_id(site, origin, size, metadata)
	_economy.register_building(site, 13)
	_economy.register_collected_cargo("wood", 2)
	_economy.put_logistics_goods(site, "wood", 2)
	_add_worker("worker-1", SQUARE, outside)
	_manager.add_worksite(site, outside, 1)
	_expect(_manager.assign_worker_to_worksite("worker-1", site) and _until(func(): return _manager.get_worker_snapshot("worker-1").at_worksite), "sawmill worker first reaches the original inside station")
	_grid.remove_at(origin)
	_grid.place_with_id(site, origin + Vector2i.RIGHT, size, metadata)
	var new_inside := outside
	var new_outside := outside + Vector2i.RIGHT
	_manager.relocate_worksite(site, new_outside)
	var worker: Dictionary = _manager.get_worker_snapshot("worker-1")
	_expect(worker.cell == inside and not worker.at_worksite and worker.route == [inside, new_inside, new_outside, new_inside],
		"overlapping sawmill move requires the original worker to leave through the new door before entering")
	_expect(not _manager.is_walkable_cell(new_inside) and _grid.find_worker_path(new_outside, new_inside).is_empty(), "relocation escape never opens the interior to ordinary navigation")
	_expect(_until(func(): return _manager.get_worker_snapshot("worker-1").cell == new_inside) and not _manager.get_worker_snapshot("worker-1").at_worksite, "worker crossing the new inside cell to leave is not counted as present")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_manager.export_workers_for_save()["worker-1"]))
	var saved_state: Dictionary = _manager.export_state()
	_manager.remove_all_workers()
	_manager.import_state(saved_state)
	_add_worker("worker-1", SQUARE, Vector2i(saved.cell[0], saved.cell[1]))
	_manager.restore_worker_door("worker-1", saved.work_door)
	_manager._run_task_scheduler()
	_expect(not _manager.get_worker_snapshot("worker-1").at_worksite, "restoring during overlapping relocation does not count retreat as arrival")
	_expect(_until(func(): return _manager.get_worker_snapshot("worker-1").cell == new_outside), "the restored worker still exits at the new outside cell")
	_expect(_until(func(): return _manager.get_worker_snapshot("worker-1").at_worksite) and _manager.get_worker_snapshot("worker-1").cell == new_inside, "worker re-enters through the new door and resumes work")
	_grid.remove_at(origin + Vector2i.RIGHT)
	_grid.place_with_id(site, origin + Vector2i(6, 0), size, metadata)
	var last_outside := Vector2i(11, 8)
	_manager.relocate_worksite(site, last_outside)
	worker = _manager.get_worker_snapshot("worker-1")
	_expect(worker.cell == new_inside and _manager.is_walkable_cell(worker.cell) and not _manager.is_walkable_cell(new_outside) and worker.route[1] != new_outside,
		"when relocation leaves the worker outdoors it routes around an old approach covered by the moved building")
	_expect(_until(func(): return _manager.get_worker_snapshot("worker-1").at_worksite) and _manager.get_worker_snapshot("worker-1").cell == last_outside + Vector2i.LEFT,
		"the worker reaches the relocated sawmill through its new approach")


func _check_construction_door() -> void:
	_setup("wood", 0)
	var site := 50
	var origin := Vector2i(5, 8)
	var door := _place_facing(site, origin, 0, false)
	var provider := BuildProbe.new()
	_add_worker("worker-1", SQUARE, door)
	_expect(_manager._road_network.place_road(door), "a road can lead to a construction door")
	_manager.add_construction_task(site, origin, Vector2i(3, 5), provider)
	_manager._run_task_scheduler()
	_manager._process(0.04)
	_expect(is_zero_approx(provider.progress), "builder does not earn progress before crossing the threshold")
	_expect(_until(func(): return provider.progress > 0.0) and _manager.get_worker_snapshot("worker-1").cell == door + Vector2i.LEFT, "construction advances on the interior cell reached from a road")
	var progress := provider.progress
	_manager._road_network.remove_road(door)
	_grid.place(door, Vector2i.ONE)
	_manager._advance_construction_task("worker-1", 0.1)
	_expect(is_equal_approx(provider.progress, progress) and _manager.get_worker_snapshot("worker-1").construction_placement_id == -1, "physical blocker stops construction before the next dispatch")
	_grid.remove_at(door)
	_manager._run_task_scheduler()
	_manager._process(0.1)
	_expect(is_equal_approx(provider.progress, progress + 0.1), "unblocking the door resumes construction")
	progress = provider.progress
	_grid.remove_at(origin)
	var next_door := _place_facing(site, origin + Vector2i(1, 2), 2, false)
	_manager.add_construction_task(site, origin + Vector2i(1, 2), Vector2i(3, 5), provider)
	_manager.relocate_worksite(site, next_door)
	_manager._run_task_scheduler()
	_manager._advance_construction_task("worker-1", 0.1)
	_expect(is_equal_approx(provider.progress, progress), "moving a worksite does not credit construction from its old door")
	_expect(_until(func(): return provider.progress > progress + 0.00001) and _manager.get_worker_snapshot("worker-1").cell == next_door + Vector2i.RIGHT, "construction resumes only inside the new door")


func _reset_worker(manager, worker_id: String) -> void:
	var w: Dictionary = manager.get_worker_snapshot(worker_id)
	w["worksite_id"] = -1
	w.erase("process_tick")
	w["task_state"] = "worksite"
	w["cargo"] = {}
	w["route"] = []
	w["route_index"] = 0
	manager._workers[worker_id] = w


func _position_worker(manager, worker_id: String, cell: Vector2i) -> void:
	_reset_worker(manager, worker_id)
	var worker: Dictionary = manager.get_worker_snapshot(worker_id)
	worker["cell"] = cell
	worker.erase("work_exit")
	worker.erase("work_building")
	worker.erase("threshold_step")
	worker["plaza_cell"] = cell
	worker["worksite_standing_cell"] = cell
	worker["target_cell"] = cell
	worker["route"] = [cell]
	worker["route_index"] = 1
	worker["sprite"].position = manager._grid.cell_to_world_center(cell)
	manager._workers[worker_id] = worker


func _set_route(manager, worker_id: String, route: Array[Vector2i]) -> void:
	_position_worker(manager, worker_id, route.front())
	var worker: Dictionary = manager.get_worker_snapshot(worker_id)
	worker["route"] = route
	worker["route_index"] = 1
	worker["target_cell"] = route.back()
	manager._workers[worker_id] = worker


func _worksite_of(manager, worker_id: String) -> int:
	return int(manager.get_worker_snapshot(worker_id).get("worksite_id", -1))
