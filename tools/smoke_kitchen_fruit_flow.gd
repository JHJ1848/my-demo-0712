extends SceneTree

## Two staffed kitchens share finite fruit sources through normal production and dispatch.
const MainScene := preload("res://src/main.tscn")
const SAVE_PATH := "user://smoke-kitchen-fruit-flow.json"
const KITCHEN := 2
const NEAR_TREE := "smoke.fruit.near"
const FAR_TREE := "smoke.fruit.far"
const CANCEL_TREE := "smoke.fruit.cancel"

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	# Step through real process frames; sample production explicitly at logistics boundaries.
	Engine.max_fps = 60
	Engine.time_scale = 4.0
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var main := MainScene.instantiate()
	main.save_path = SAVE_PATH
	main.generation_seed = 19
	root.add_child(main)
	main.set_process(false)
	main._economy._timer.stop()
	main._auto_gather.set_enabled(false)
	main._registry.clear()
	main._economy.charge({"food": main._economy.get_snapshot()["food"]})
	var manager = main.get_node("WorkerManager")
	manager.remove_all_workers()

	var kitchen_id := _place(main, Vector2i(8, 2))
	var other_kitchen := _place(main, Vector2i(8, 8))
	if _expect(kitchen_id > 0 and other_kitchen > 0, "two completed kitchens register their worksites"):
		var plaza: Vector2i = main._town_square_center_cell()
		main._spawn_worker("smoke-cook-a", 0, plaza, "Cook A", plaza)
		main._spawn_worker("smoke-cook-b", 1, plaza, "Cook B", plaza)
		if _expect(await _until(func(): return _staffed(main, kitchen_id) and _staffed(main, other_kitchen)), "both kitchens have a cook physically at work before production"):
			await _check_delivery(main, manager, kitchen_id, other_kitchen)
			await _check_cancellation(main, manager, other_kitchen)
			_check_demolition(main, kitchen_id)

	main.queue_free()
	await process_frame
	_finish()


func _check_delivery(main, manager, kitchen_id: int, other_kitchen: int) -> void:
	var capacity: int = manager.get_cargo_capacity()
	var tree_stock := capacity + 5
	_register_fruit_tree(main, NEAR_TREE, Vector2i(14, 6), tree_stock)
	_register_fruit_tree(main, FAR_TREE, Vector2i(21, 6), capacity)
	var before: Dictionary = main._economy.get_snapshot()
	main._economy.run_production_tick()
	main._economy.run_production_tick()
	if not _expect(await _until(func(): return not _supplier(manager, kitchen_id).is_empty() and not _supplier(manager, other_kitchen).is_empty()), "both shortage requests dispatch through the periodic scheduler"):
		return
	var near_worker := _supplier(manager, kitchen_id)
	var far_worker := _supplier(manager, other_kitchen)
	var worker: Dictionary = manager.get_worker_snapshot(near_worker, false)
	var other: Dictionary = manager.get_worker_snapshot(far_worker, false)
	_expect(worker["fruit_tree_id"] == NEAR_TREE and other["fruit_tree_id"] == FAR_TREE
		and manager._claimed_fruit_trees.get(NEAR_TREE) == near_worker and manager._claimed_fruit_trees.get(FAR_TREE) == far_worker,
		"first kitchen selects the near tree and the second skips that live claim")
	_expect(worker["task_state"] == "to_resource" and worker["cargo"].is_empty()
		and worker["cell"] != worker["target_cell"], "supplier starts away from its fruit source without cargo")
	manager._cancel_kitchen_task(other_kitchen)
	main._registry.remove(FAR_TREE)
	_expect(not manager._claimed_fruit_trees.has(FAR_TREE) and _supplier(manager, kitchen_id) == near_worker,
		"canceling the second route releases only its own fruit claim")

	if not _expect(await _until(func(): return _worker_in_state(manager, near_worker, "gathering")), "supplier physically reaches the fruit entry before harvest"):
		return
	worker = manager.get_worker_snapshot(near_worker, false)
	_expect(worker["cell"] == worker["fruit_tree_cell"] and worker["cargo"].is_empty()
		and _tree_crop(main, NEAR_TREE) == tree_stock, "arriving does not harvest or credit cargo")
	if not _expect(await _until(func(): return _worker_in_state(manager, near_worker, "returning")), "supplier starts its return after the harvest delay"):
		return
	worker = manager.get_worker_snapshot(near_worker, false)
	_expect(worker["cargo"].get("crop", 0) == capacity and _tree_crop(main, NEAR_TREE) == tree_stock - capacity
		and worker["cell"] != worker["target_cell"], "in transit cargo is limited to carry capacity and deducted from the tree")
	main._economy.run_production_tick()
	_expect(_kitchen_crop(main, kitchen_id) == 0 and main._economy.get_snapshot() == before
		and _supplier(manager, kitchen_id) == near_worker, "another production tick cannot use or claim in transit fruit twice")

	if not _expect(await _until(func(): return _worker_in_state(manager, near_worker, "unloading")), "supplier returns to the kitchen entry before unloading"):
		return
	worker = manager.get_worker_snapshot(near_worker, false)
	_expect(worker["cell"] == worker["target_cell"] and worker["cargo"].is_empty()
		and _kitchen_crop(main, kitchen_id) == capacity and main._economy.get_snapshot() == before,
		"unloading credits only local kitchen input and clears carried crop")
	if not _expect(await _until(func(): return not manager._kitchen_tasks.has(kitchen_id) and not manager._claimed_fruit_trees.has(NEAR_TREE) and _staffed(main, kitchen_id)), "unloading releases both claims and the cook resumes the worksite"):
		return
	main._registry.remove(NEAR_TREE)
	var building: Dictionary = main._economy.get_building_snapshot(kitchen_id)
	var crop_per_tick: int = building["upkeep_per_second"]["crop"]
	var food_per_tick: int = building["output_per_second"]["food"]
	for _tick in 2:
		main._economy.run_production_tick()
	_expect(main._economy.get_snapshot()["food"] == before["food"] + 2 * food_per_tick
		and _kitchen_crop(main, kitchen_id) == capacity - 2 * crop_per_tick
		and main._economy.get_snapshot()["crop"] == before["crop"] and not manager._kitchen_tasks.has(kitchen_id),
		"two production ticks consume local fruit at the configured recipe rate without another claim")


func _check_cancellation(main, manager, kitchen_id: int) -> void:
	var capacity: int = manager.get_cargo_capacity()
	# Leave fruit on the tree so harvesting does not remove the intact source case.
	var tree_stock := capacity + 5
	_register_fruit_tree(main, CANCEL_TREE, Vector2i(18, 8), tree_stock)
	var global_crop: int = main._economy.get_snapshot()["crop"]
	for source_exists in [true, false]:
		if not _expect(await _until(func(): return _staffed(main, kitchen_id)), "cancel fixture cook is at the kitchen"):
			return
		main._economy.run_production_tick()
		if not _expect(await _until(func(): return _worker_in_state(manager, _supplier(manager, kitchen_id), "returning")), "cancel fixture harvests fruit and starts a real return route"):
			return
		var worker_id := _supplier(manager, kitchen_id)
		var cargo: int = manager.get_worker_snapshot(worker_id, false)["cargo"].get("crop", 0)
		_expect(cargo == capacity and _tree_crop(main, CANCEL_TREE) == tree_stock - capacity, "cancel fixture carries fruit debited from its tree")
		if not source_exists:
			main._registry.remove(CANCEL_TREE)
		manager._cancel_kitchen_task(kitchen_id)
		_expect(manager.get_worker_snapshot(worker_id, false)["cargo"].is_empty()
			and not manager._kitchen_tasks.has(kitchen_id) and not manager._claimed_fruit_trees.has(CANCEL_TREE)
			and _kitchen_crop(main, kitchen_id) == 0, "cancellation clears cargo and both claims without delivering to the kitchen")
		if source_exists:
			_expect(_tree_crop(main, CANCEL_TREE) == tree_stock and main._economy.get_snapshot()["crop"] == global_crop,
				"canceling with an intact source returns the cargo to the fruit tree")
		else:
			_expect(main._economy.get_snapshot()["crop"] == global_crop + capacity,
				"canceling after source removal recovers cargo in the global ledger")

	for _tick in 2:
		main._economy.run_production_tick()
		_expect(manager._kitchen_tasks.has(kitchen_id), "an empty staffed kitchen posts a shortage request")
		if not _expect(await _until(func(): return not manager._kitchen_tasks.has(kitchen_id)), "missing source clears the queued request on the dispatch clock"):
			return
	_expect(_kitchen_crop(main, kitchen_id) == 0 and manager._claimed_fruit_trees.is_empty()
		and main._economy.get_snapshot()["crop"] == global_crop + capacity,
		"repeated requests with no fruit produce no cargo or claims")


func _check_demolition(main, kitchen_id: int) -> void:
	var remaining := _kitchen_crop(main, kitchen_id)
	var global_crop: int = main._economy.get_snapshot()["crop"]
	main._remove_placed_building(kitchen_id)
	_expect(remaining > 0 and main._economy.get_snapshot()["crop"] == global_crop + remaining
		and main._economy.get_building_snapshot(kitchen_id).is_empty() and main.grid.get_placement(kitchen_id).is_empty(),
		"demolishing a completed kitchen recovers its remaining unprocessed local fruit")


func _place(main, origin: Vector2i) -> int:
	var definition: Dictionary = main._building_definitions[KITCHEN]
	var size: Vector2i = definition["size"]
	var placement_id: int = main.grid.place(origin, size, {
		"definition_index": KITCHEN,
		"name": definition["name"],
		"cost": definition["cost"],
		"production": definition["production"],
	})
	if placement_id < 0 or not main._economy.place_building(placement_id, KITCHEN)["ok"]:
		return -1
	main._economy.complete_construction(placement_id)
	var sprite: Sprite2D = main._add_building(definition["texture"], main.grid.footprint_anchor(origin, size), size)
	sprite.set_meta("placement_id", placement_id)
	main._placed_buildings[placement_id] = sprite
	main._register_new_worksite(placement_id, origin, size, KITCHEN)
	return placement_id


func _register_fruit_tree(main, element_id: String, cell: Vector2i, crop: int) -> void:
	var asset_id: String = main.DECORATION_ASSETS["tree"][0]
	var result: Dictionary = main._registry.register({
		"id": element_id,
		"scenario": main.SCENARIO_ID,
		"kind": "decoration",
		"cell": cell,
		"world_position": main.grid.footprint_anchor(cell, Vector2i.ONE),
		"asset_id": asset_id,
		"metadata": {"display_kind": "tree", "resource_key": "wood", "resource_remaining": 40, "crop_remaining": crop},
	})
	if _expect(result["ok"], "fruit source registers: " + element_id):
		main._add_registered_decoration(element_id, "tree", asset_id, cell)


func _until(condition: Callable) -> bool:
	for _frame in 600:
		if condition.call():
			return true
		await process_frame
	return false


func _staffed(main, kitchen_id: int) -> bool:
	var building: Dictionary = main._economy.get_building_snapshot(kitchen_id)
	return not building["is_constructing"] and building["present_workers"] == building["required_workers"]


func _supplier(manager, kitchen_id: int) -> String:
	return str(manager._kitchen_tasks.get(kitchen_id, ""))


func _worker_in_state(manager, worker_id: String, state: String) -> bool:
	return manager.get_worker_snapshot(worker_id, false).get("task_state") == state


func _tree_crop(main, element_id: String) -> int:
	return int(main.get_resource_node(element_id).get("crop_remaining", -1))


func _kitchen_crop(main, placement_id: int) -> int:
	return int(main._economy.get_building_snapshot(placement_id)["input_inventory"].get("crop", 0))


func _expect(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
	return condition


func _finish() -> void:
	if _failures == 0:
		print("smoke_kitchen_fruit_flow: all checks passed")
		quit(0)
	else:
		printerr("smoke_kitchen_fruit_flow: %d check(s) failed" % _failures)
		quit(1)
