extends "res://tools/smoke_foundation_haul.gd"

## 用正式注册表、自动标记器和工人派工，固定模拟步检查名额与实物。
var _registry: WorldElementRegistry
var _nodes: ResourceNodeService
var _auto: AutoGatherCoordinator


func _run() -> void:
	for size in [1, 2, 4]:
		_check_limit(size)
	_check_auto()
	_check_manual_only()
	_check_fruit()
	_check_release()
	_check_legacy_delivery()
	_world.free()
	print("smoke_gather_capacity: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _reset() -> void:
	_setup("wood", 0)
	_grid.remove_at(_node.cell)
	_registry = WorldElementRegistry.new()
	_nodes = ResourceNodeService.new()
	_nodes.configure(_registry, "test")
	_auto = AutoGatherCoordinator.new()
	_auto.configure(_nodes, func(): return SQUARE, ["wood"], _select_source)
	_auto.commands_ready.connect(_commands)
	_manager.set_auto_gather_coordinator(_auto)


func _source(id: String, x: int, size: int, marked := true, amount := 500) -> void:
	var origin := Vector2i(x, 1)
	var footprint := Vector2i(size, size)
	_grid.place(origin, footprint)
	_registry.register({"id": id, "scenario": "test", "kind": "decoration", "cell": origin,
		"footprint": footprint, "metadata": {"resource_key": "wood", "display_kind": "tree",
		"crop_remaining": 20, "resource_remaining": amount, "gather_marked": marked}})


func _select_source(resource: String, nearest: Dictionary, _anchor: Vector2i, _skip_id: String) -> Dictionary:
	var ids := _nodes.auto_marked_ids(resource)
	return nearest if ids.is_empty() else _nodes.get_node(ids.front())


func _commands(commands: Array) -> void:
	for command in commands:
		var meta: Dictionary = _registry.get_element(command.id).metadata
		meta.gather_marked = command.op == "mark"
		meta["gather_mark_auto"] = meta.gather_marked
		_registry.update(command.id, {"metadata": meta})
		if not meta.gather_marked:
			_manager.cancel_marked_resource_task(command.id)


func marked_ids() -> Array:
	return _nodes.marked_ids()


func get_resource_node(id: String) -> Dictionary:
	return _nodes.get_node(id)


func find_nearest_fruit_tree(origin: Vector2i, distance: int, excluded: Dictionary) -> Dictionary:
	return _nodes.find_nearest_fruit_tree(origin, distance, excluded)


func harvest_marked_resource(id: String, amount: int) -> Dictionary:
	var meta: Dictionary = _registry.get_element(id).metadata
	meta.resource_remaining -= amount
	_registry.update(id, {"metadata": meta})
	if meta.resource_remaining == 0:
		_commands([{"id": id, "op": "unmark"}])
	return {"resource_key": "wood", "amount": amount, "remaining": meta.resource_remaining}


func _crew(count: int, spawn := SQUARE) -> void:
	for i in count:
		_add_worker(str(i), SQUARE, spawn)
	_manager._run_task_scheduler()


func _claims(id: String) -> int:
	return _manager._claimed_resource_nodes.get(id, []).size()


func _check_limit(size: int) -> void:
	_reset()
	_source("a", 8, size)
	_crew(7)
	_manager._run_task_scheduler()
	_expect(_claims("a") == size, "%dx%d reserves %d on the way without duplicating reservations" % [size, size, size])
	_expect(_until(func(): return _cargo("0", "wood") > 0), "workers reach the source")
	_manager._run_task_scheduler()
	_expect(_claims("a") == size, "partially filled backpacks still occupy the same slots")
	_commands([{"op": "unmark", "id": "a"}])
	var taken: int = 500 - get_resource_node("a").remaining
	_expect(_claims("a") == 0 and _until(func(): return _stock("wood") == taken), "cancellation releases everyone and delivers partial cargo")
	_step(10)
	_expect(_economy.get_total_stock().wood == taken and _stock("wood") == taken, "cancellation neither loses nor duplicates goods")


func _check_auto() -> void:
	_reset()
	_source("a", 5, 1, false)
	_source("blocked", 10, 1, false)
	for x in range(9, 12):
		for y in range(3):
			if Vector2i(x, y) != Vector2i(10, 1):
				_grid.place(Vector2i(x, y), Vector2i.ONE)
	_source("b", 15, 2, false)
	_source("c", 20, 4, false)
	_auto.apply_snapshot({}, 1)
	_crew(3)
	_expect(_claims("a") == 1 and _claims("b") == 2 and marked_ids() == ["a", "b"], "overflow skips a sealed source and opens only the next needed automatic point")
	_auto.apply_snapshot({}, 2)
	_manager._run_task_scheduler()
	_expect(_claims("a") == 1 and _claims("b") == 2, "navigation refresh keeps reachable active claims")
	_commands([{"op": "unmark", "id": "b"}])
	_auto.queue_resource("wood", "b")
	_manager._run_task_scheduler()
	_expect(_claims("b") == 0 and _claims("c") == 2, "a canceled source is not immediately reopened by idle workers")
	_source("manual", 26, 1)
	for i in range(3, 7):
		_add_worker(str(i), SQUARE, SQUARE)
	_manager._run_task_scheduler()
	_expect(_claims("a") == 1 and _claims("c") == 4 and _claims("manual") == 1, "automatic and manual marks share one bounded dispatch round")


func _check_manual_only() -> void:
	_reset()
	_source("manual", 5, 1)
	_source("unmarked", 9, 2, false)
	_crew(3)
	_expect(_claims("manual") == 1 and marked_ids() == ["manual"], "a manual mark never starts automatic expansion")
	_commands([{"op": "mark", "id": "manual"}])
	_auto.apply_snapshot({}, 1)
	_auto.commands_ready.disconnect(_commands)
	_manager._run_task_scheduler()
	_expect(_claims("unmarked") == 0, "a rejected automatic mark never creates a reservation")
	_auto.commands_ready.connect(_commands)
	_manager.set_auto_gather_coordinator(null)
	_manager._run_task_scheduler()
	_expect(marked_ids() == ["manual"], "disconnecting automation leaves existing marks intact without adding more")


func _check_fruit() -> void:
	_reset()
	_source("a", 5, 1)
	_source("b", 9, 1, false)
	_crew(2)
	_economy.register_building(40, 2)
	_manager.add_worksite(40, SQUARE, 1)
	var job := {"id": "supply_40", "kind": "gather", "kitchen": 40, "needed": 1, "output_resource": "food"}
	var candidate: Dictionary = _manager._observe_job_candidate("1", job)
	_expect(candidate.get("node") == "b", "a fruit picker skips a full tree")
	_manager._start_job("1", candidate)
	_commands([{"op": "mark", "id": "b"}])
	var raw: Array = _manager._collect_jobs().filter(func(j): return j.get("node") == "b")
	_add_worker("2", SQUARE, SQUARE)
	_expect(_manager._observe_job_candidate("2", raw.front()).is_empty(), "a woodcutter cannot claim the picker's single slot")
	_manager._workers["1"].sprite.free()
	_manager._workers.erase("1")
	_manager._run_task_scheduler()
	_expect(_claims("b") == 1 and not _manager._claimed_fruit_trees.has("b"), "a departed fruit picker frees the tree for a woodcutter")


func _check_release() -> void:
	_reset()
	_source("a", 8, 1, true, 21)
	_crew(2, Vector2i(7, 0))
	_step(50)
	_expect(_cargo("0", "wood") == 20 and _stock("wood") == 0 and _claims("a") == 0, "a full load leaves after five seconds and immediately frees its slot")
	_manager._run_task_scheduler()
	_expect(_claims("a") == 1 and _manager._workers["1"].resource_node_id == "a", "another worker can collect the tail before the first unloads")
	_expect(_until(func(): return _stock("wood") == 21) and _claims("a") == 0, "depletion revokes all claims and delivers the final unit once")
	_source("b", 12, 4, true, 21)
	_manager.remove_all_workers()
	_crew(5)
	_expect(_claims("b") == 2, "four slots still need only two workers for 21 units")
	_manager._release_empty_task("0")
	_expect(_claims("b") == 1, "stopping an approaching worker releases one slot")
	_manager._workers["1"].sprite.free()
	_manager._workers.erase("1")
	_manager._run_task_scheduler()
	_expect(_claims("b") == 2 and not _manager._claimed_resource_nodes.b.has("1"), "a departed worker does not retain a reservation")
	_manager.remove_all_workers()
	_expect(_claims("b") == 0, "removing the workforce clears the remaining slot")


func _check_legacy_delivery() -> void:
	_reset()
	_source("a", 8, 1, true, 9)
	for i in 4:
		_add_worker(str(i), SQUARE, Vector2i(7, 0))
		_economy.register_carried_goods("wood", 3)
		_manager.restore_marked_delivery(str(i), {"wood": 3})
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_manager.export_workers_for_save()))
	_manager.remove_all_workers()
	for id in saved:
		_add_worker(id, SQUARE, Vector2i(7, 0))
		_manager.restore_worker_logistics(id, saved[id].logistics)
	_add_worker("free", SQUARE, SQUARE)
	_manager._run_task_scheduler()
	_expect(_claims("a") == 1 and _manager._workers.free.resource_node_id == "a", "legacy over-capacity carriers resume deliveries without occupying the new slot")
	_expect(_until(func(): return _stock("wood") == 21), "all four old backpacks and the remaining stock arrive")
	_step(10)
	_expect(_stock("wood") == 21 and _economy.get_total_stock().wood == 21 and _economy.get_resource_flow_snapshot().wood.gained_total == 9, "only the nine newly gathered units count as new income")
