extends "res://tools/smoke_foundation_haul.gd"


func _run() -> void:
	_check_queue_slots()
	_check_gather_above_former_limit()
	_check_worksite_confirmation()
	_world.free()
	print("smoke_town_task_priority: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check_queue_slots() -> void:
	var scheduler := TaskScheduler.new()
	scheduler.set_dispatch_seed(42)
	scheduler.queue_task("gather", "gather", "tree", TaskScheduler.UNLIMITED_GATHER_WORKERS)
	scheduler.queue_task("paused", "gather", "paused", 0)
	scheduler.queue_task("haul", "construct_haul", "worksite-a", 2)
	scheduler.queue_task("build", "construct_build", "worksite-b", 2)
	scheduler.queue_task("supply", "supply", "kitchen", 1)
	var idle := []
	for i in 48:
		idle.append(str(i))
	var assigned: Array = scheduler.assign_tasks(idle)
	_expect(assigned.size() == idle.size() and scheduler.get_task("paused").assigned_workers.is_empty(), "each idle worker gets one job and a closed slot stays closed")
	_expect(scheduler.get_task("haul").assigned_workers.size() == 2 and scheduler.get_task("build").assigned_workers.size() == 2 and scheduler.get_task("supply").assigned_workers.size() == 1, "weighted dispatch respects each finite slot limit")
	var retry := TaskScheduler.new()
	retry.queue_task("blocked", "gather", "old", 1)
	var attempts := []
	var result := retry.assign_tasks(["free"], func(worker, task_id, _kind, _target, _extra):
		attempts.append(task_id)
		if task_id == "blocked":
			retry.unassign_worker(task_id, worker)
			retry.queue_task("reachable", "gather", "new", 1))
	_expect(attempts == ["blocked", "reachable"] and result.front().task_id == "reachable", "one rejected offer releases the claim and the same worker accepts a reachable task")


func _check_worksite_confirmation() -> void:
	_setup("wood", 0)
	_add_worker("worker", SQUARE, SQUARE)
	var mine := 84
	var mill := 85
	_economy.register_building(mine, 10)
	_economy.register_building(mill, 13)
	_manager.add_worksite(mine, Vector2i(4, 3), 1)
	_manager.add_worksite(mill, Vector2i(-4, 3), 1)
	_expect(not _manager.assign_worker_to_worksite("worker", mill), "a confirmed position still requires real local inputs")
	_expect(_manager.assign_worker_to_worksite("worker", mine), "confirmation uses the available production slot")
	_add_worker("other", SQUARE, SQUARE)
	_expect(not _manager.assign_worker_to_worksite("other", mine), "a booked position cannot be taken through confirmation")
	_economy.refund({"wood": 2})
	_manager._run_task_scheduler()
	_until(func(): return _cargo("other", "wood") == 2)
	_expect(_cargo("other", "wood") == 2 and not _manager.assign_worker_to_worksite("other", mine), "a loaded worker retains the physical order on confirmation")
	_expect(_until(func(): return _economy.get_building_snapshot(mill).input_inventory.get("wood") == 2), "delivery reopens the mill for staffing")
	_expect(_manager.assign_worker_to_worksite("other", mill), "the newly supplied slot is available to the same worker")
	_manager.relocate_worksite(mill, Vector2i(7, -3))
	_expect(_manager.get_worker_snapshot("other").target_cell == Vector2i(7, -3), "moving a confirmed worksite updates the reserved standing position")

## 120 是旧版自动停采点；同一工人应继续完成第二趟，资源只随取送改变位置。
func _check_gather_above_former_limit() -> void:
	_setup("wood", 25)
	_economy.refund({"wood": 119})
	_add_worker("carrier", SQUARE, SQUARE)
	_mark_source()
	var income: int = _economy.get_resource_flow_snapshot().wood.gained_total
	_expect(_until(func(): return _stock("wood") == 139), "first physical delivery crosses the former 120-unit threshold")
	_expect(_until(func(): return _stock("wood") == 144), "revisiting the same eligible source returns the remaining five wood")
	_expect(_node.remaining == 0 and _cargo("carrier", "wood") == 0 and _economy.get_resource_flow_snapshot().wood.gained_total - income == 25, "high-stock dispatch conserves all 25 units across both trips")
