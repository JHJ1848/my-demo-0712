extends "res://tools/smoke_foundation_haul.gd"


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

	# 阶段 E：同一工位的多名工人分配不同可走站位；存档导入后仍重新派工并保留该约束。
	manager._worksites.clear()
	_position_worker(manager, "worker-1", Vector2i(8, 16))
	_position_worker(manager, "worker-2", Vector2i(12, 16))
	_economy.register_building(990, 10)
	manager.add_worksite(990, Vector2i(10, 18), 2)
	manager._run_task_scheduler()
	var first_slot: Dictionary = manager.get_worker_snapshot("worker-1")
	var second_slot: Dictionary = manager.get_worker_snapshot("worker-2")
	_expect(_worksite_of(manager, "worker-1") == 990 and _worksite_of(manager, "worker-2") == 990, "new multi-worker worksite fills both vacant slots")
	_expect(first_slot["target_cell"] != second_slot["target_cell"], "multi-worker worksite assigns distinct reachable standing cells")
	for _step in 160:
		manager._process(0.1)
	first_slot = manager.get_worker_snapshot("worker-1")
	second_slot = manager.get_worker_snapshot("worker-2")
	_expect(first_slot["at_worksite"] and second_slot["at_worksite"] and first_slot["cell"] != second_slot["cell"], "workers remain at separate cells after reaching the same worksite")
	var restored_state: Dictionary = manager.export_state()
	manager._worksites.clear()
	manager.import_state(restored_state)
	_reset_worker(manager, "worker-1")
	_reset_worker(manager, "worker-2")
	manager._run_task_scheduler()
	_expect(_worksite_of(manager, "worker-1") == 990 and _worksite_of(manager, "worker-2") == 990 and manager.get_worker_snapshot("worker-1")["target_cell"] != manager.get_worker_snapshot("worker-2")["target_cell"], "restore refreshes staffing and standing cells")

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

	_world.free()
	print("smoke_worksite_saturation: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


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
