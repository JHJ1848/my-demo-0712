extends SceneTree

const MainScene := preload("res://src/main.tscn")
const SAVE_PATH := "user://smoke-town-task-priority.json"

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var main := MainScene.instantiate()
	main.save_path = SAVE_PATH
	main.generation_seed = 23
	root.add_child(main)
	await process_frame
	var manager = main.get_node("WorkerManager")
	main._auto_gather.set_enabled(false)
	main._registry.clear()
	for key in main._economy.get_snapshot():
		_set_stock(main, key, 60)
	var anchor: Vector2i = main._town_square_center_cell()
	_check_existing_task_slots()
	_check_restored_marks_and_goals(main, manager, anchor)
	_check_dispatch_priority(main, manager, anchor)
	_check_kitchen(main, manager, anchor)
	main.queue_free()
	await process_frame
	print("smoke_town_task_priority: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check_existing_task_slots() -> void:
	var scheduler := TaskScheduler.new()
	scheduler.queue_task("gather", "gather", "tree", TaskScheduler.UNLIMITED_GATHER_WORKERS)
	scheduler.queue_task("paused", "gather", "paused", 0)
	scheduler.queue_task("haul", "construct_haul", "worksite-a", 2)
	scheduler.queue_task("build", "construct_build", "worksite-b", 2)
	scheduler.queue_task("supply", "supply", "kitchen", 1)
	var types := []
	for assignment in scheduler.assign_tasks(["1", "2", "3", "4", "5", "6", "7"]):
		types.append(assignment["task_id"])
	_expect(types == ["supply", "build", "build", "haul", "haul", "gather", "gather"], "supply and construction keep their priority and slot limits while zero remains paused")

	var failed_attempts := []
	scheduler.queue_task("a_blocked", "gather", "a", TaskScheduler.UNLIMITED_GATHER_WORKERS)
	var assignments := scheduler.assign_tasks(["8", "9", "10"], func(worker, task_id, _type, _target, _extra):
		if task_id == "a_blocked":
			failed_attempts.append(worker)
			scheduler.get_task(task_id)["max_workers"] = 0
			scheduler.unassign_worker(task_id, worker)
	)
	_expect(failed_attempts == ["8"] and assignments.size() == 3 and assignments[0]["task_id"] == "gather", "failed dispatch is tried once and the same worker can claim the next task")


func _check_restored_marks_and_goals(main, manager, anchor: Vector2i) -> void:
	_set_stock(main, "coal", 120)
	_register(main, "coal.old", "coal", anchor + Vector2i(10, 1), true, true)
	_register(main, "wood.old", "wood", anchor + Vector2i(12, 0), true, true)
	_register(main, "wood.a", "wood", anchor + Vector2i(5, 0))
	_register(main, "wood.b", "wood", anchor + Vector2i(4, 1))
	_register(main, "wood.empty", "wood", anchor + Vector2i(1, 0), false, false, 0)
	var auto := _replace_coordinator(main, manager, true)
	auto.apply_snapshot(main._economy.get_snapshot())
	_expect(not main.get_resource_node("coal.old")["marked"] and main.get_resource_node("wood.old")["automatic"], "first snapshot removes full restored marks and adopts marks in the hysteresis band")
	_set_stock(main, "wood", 125)
	_expect(not main.get_resource_node("wood.old")["marked"], "adopted mark stops at the default upper bound")
	auto.set_required_stock({"wood": 140})
	_expect(main.get_resource_node("wood.a")["automatic"] and not main.get_resource_node("wood.b")["marked"] and not main.get_resource_node("wood.empty")["marked"], "target above 120 chooses the nearest nonempty node and breaks equal distance by id")
	_set_stock(main, "wood", 139)
	_expect(main.get_resource_node("wood.a")["automatic"], "active material goal continues through stock 139")
	_set_stock(main, "wood", 140)
	_expect(not main.get_resource_node("wood.a")["marked"], "material goal stops at stock 140")
	_set_stock(main, "wood", 125)
	_expect(main.get_resource_node("wood.a")["automatic"], "material shortage reopens above the ordinary upper bound")
	auto.set_required_stock({})
	_expect(not main.get_resource_node("wood.a")["marked"], "clearing material goals restores default hysteresis")
	_register(main, "wood.manual.far", "wood", anchor + Vector2i(16, 0), true)
	_set_stock(main, "wood", 30)
	_expect(not main.get_resource_node("wood.a")["marked"], "normal hysteresis does not activate at 30")
	_set_stock(main, "wood", 29)
	_expect(main.get_resource_node("wood.a")["automatic"] and main.get_resource_node("wood.manual.far")["marked"], "below 30 the closer node is automatically marked alongside a farther manual mark")
	_set_stock(main, "coal", 10)
	_expect(main.get_resource_node("wood.a")["automatic"] and main.get_resource_node("coal.old")["automatic"], "distinct scarce resources can both have active automatic marks")

	auto.set_enabled(false)
	auto = _replace_coordinator(main, manager, false)
	# Simulate the registry loading after the disabled setting is applied.
	_register(main, "wood.disabled", "wood", anchor + Vector2i(9, 0), true, true)
	_register(main, "coal.manual", "coal", anchor + Vector2i(9, 1), true)
	auto.apply_snapshot(main._economy.get_snapshot())
	_expect(not auto.is_enabled() and not main.get_resource_node("wood.disabled")["marked"] and main.get_resource_node("coal.manual")["marked"], "disabled first snapshot clears restored automatic marks only")
	main._registry.clear()


func _check_dispatch_priority(main, manager, anchor: Vector2i) -> void:
	_set_stock(main, "wood", 130)
	_set_stock(main, "coal", 115)
	main._auto_gather.set_required_stock({"wood": 140})
	_register(main, "wood.far", "wood", anchor + Vector2i(14, 0), true)
	_register(main, "wood.near", "wood", anchor + Vector2i(4, 0), true)
	_register(main, "coal.blocked", "coal", Vector2i(-200, -200), true)
	manager._run_task_scheduler()
	_expect(manager._claimed_resource_nodes.has("wood.near") and not manager._claimed_resource_nodes.has("wood.far"), "larger live goal deficit ranks first, then nearest mark of that resource")
	manager.cancel_marked_resource_task("wood.near")
	main._auto_gather.set_required_stock({})
	_set_stock(main, "coal", 3)
	manager._run_task_scheduler()
	_expect(manager._unreachable_target_cooldowns.has("gather_coal.blocked") and manager._claimed_resource_nodes.get("wood.near", []).size() == manager.get_worker_count(), "unreachable highest priority yields to a reachable task in the same dispatch")
	manager.cancel_marked_resource_task("wood.near")
	main._registry.update("coal.blocked", {"cell": [anchor.x + 6, anchor.y]})
	manager._run_task_scheduler()
	_expect(not manager._claimed_resource_nodes.has("coal.blocked"), "a newly reachable node still honors its dispatch cooldown")
	manager.cancel_marked_resource_task("wood.near")
	manager._elapsed += 5.1
	manager._run_task_scheduler()
	_expect(manager._claimed_resource_nodes.get("coal.blocked", []).size() == manager.get_worker_count(), "expired cooldown restores unlimited dispatch to the scarcest resource")
	manager.cancel_marked_resource_task("coal.blocked")
	main._registry.clear()


func _check_kitchen(main, manager, anchor: Vector2i) -> void:
	# Three real economy jobs, with no idle worker when food drops below the threshold.
	var worker_ids: Array = manager.get_worker_ids()
	for worker_id in worker_ids.slice(3):
		manager.get_worker_snapshot(worker_id, false)["sprite"].queue_free()
		manager._workers.erase(worker_id)
	_set_stock(main, "wood", 60)
	_set_stock(main, "food", 60)
	_set_stock(main, "crop", 12)
	_set_stock(main, "coal", 80)
	_add_worksite(main, manager, 91, 1, anchor + Vector2i(3, 0)) # Farm
	_add_worksite(main, manager, 92, 1, anchor + Vector2i(4, 0)) # Farm
	_add_worksite(main, manager, 93, 4, anchor + Vector2i(5, 0)) # Ironworks
	_add_worksite(main, manager, 94, 2, anchor + Vector2i(6, 0)) # Kitchen
	_add_worksite(main, manager, 95, 2, anchor + Vector2i(7, 0), false)
	manager._workers[worker_ids[0]]["preferred_worksite_id"] = 91
	_set_stock(main, "food", 29)
	manager._run_task_scheduler()
	_expect(manager.get_worker_snapshot(worker_ids[0])["worksite_id"] == 91 and manager.get_worker_snapshot(worker_ids[1])["worksite_id"] == 92 and manager.get_worker_snapshot(worker_ids[2])["worksite_id"] == 94, "food shortage borrows only one ordinary worker from the least scarce output")
	_expect(not manager.request_kitchen_supply(95), "a kitchen still under construction cannot request fruit")
	var cook: String = worker_ids[2]
	_register(main, "smoke.fruit", "wood", anchor + Vector2i(9, 0))
	_expect(_advance_to_worksite(manager, cook), "borrowed worker arrives at the kitchen's normal entry")
	var at_worksite: Dictionary = manager.get_worker_snapshot(cook, false)
	_expect(at_worksite["at_worksite"] and not at_worksite.has("route"), "monitor snapshot reports actual presence without copying the route")
	main._economy.run_production_tick()
	manager._run_task_scheduler()
	var supplying: Dictionary = manager.get_worker_snapshot(cook, false)
	_expect(supplying["task_state"] == "to_resource" and supplying["kitchen_id"] == 94 and not supplying["at_worksite"], "with no idle worker the cook leaves to fetch fruit for the same kitchen")
	var delivered := false
	for _step in 600:
		manager._process(0.1)
		if manager.get_worker_snapshot(cook, false)["at_worksite"] and main._economy.get_building_snapshot(94)["input_inventory"].get("crop", 0) > 0:
			delivered = true
			break
	_expect(delivered and manager._kitchen_tasks.is_empty(), "cook unloads fruit locally, releases the supply claim and returns to work")
	main._economy.run_production_tick()
	_expect(main._economy.get_snapshot()["food"] > 29, "the staffed kitchen turns its delivered fruit into food")


func _add_worksite(main, manager, id: int, definition: int, entry: Vector2i, complete: bool = true) -> void:
	main._economy.place_building(id, definition)
	if complete:
		main._economy.complete_construction(id)
	manager.add_worksite(id, entry, 1)


func _advance_to_worksite(manager, worker_id: String) -> bool:
	for _step in 600:
		if manager.get_worker_snapshot(worker_id, false)["at_worksite"]:
			return true
		manager._process(0.1)
	return false


func _replace_coordinator(main, manager, enabled: bool) -> AutoGatherCoordinator:
	var auto := AutoGatherCoordinator.new()
	auto.configure(main._resource_nodes, main._town_square_center_cell, main._economy.RESOURCE_NAMES.keys(), 30, 120)
	auto.commands_ready.connect(main._apply_auto_gather_commands)
	main._auto_gather = auto
	manager.set_auto_gather_coordinator(auto)
	auto.set_enabled(enabled)
	return auto


func _register(main, id: String, key: String, cell: Vector2i, marked: bool = false, automatic: bool = false, remaining: int = 200) -> void:
	var kind := "tree" if key == "wood" else "stone"
	var result: Dictionary = main._registry.register({
		"id": id, "scenario": main.SCENARIO_ID, "kind": "decoration", "cell": cell,
		"world_position": main.grid.footprint_anchor(cell, Vector2i.ONE), "asset_id": main.DECORATION_ASSETS[kind][0],
		"metadata": {"display_kind": kind, "resource_key": key, "resource_remaining": remaining,
			"crop_remaining": 20 if kind == "tree" else 0, "gather_marked": marked, "gather_mark_auto": automatic},
	})
	if not result["ok"]:
		_expect(false, "resource fixture registers: " + id)


func _set_stock(main, key: String, value: int) -> void:
	var delta := value - int(main._economy.get_snapshot()[key])
	if delta > 0:
		main._economy.refund({key: delta})
	elif delta < 0:
		main._economy.charge({key: -delta})


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		printerr("FAIL: ", message)
