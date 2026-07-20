extends SceneTree

## Deterministic kitchen logistics smoke:
## hungry kitchen -> nearest fruit tree -> cargo -> kitchen input -> 1:1 food.
const MainScene := preload("res://src/main.tscn")
const SAVE_PATH := "user://smoke-kitchen-fruit-flow.json"

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var main := MainScene.instantiate()
	main.save_path = SAVE_PATH
	main.generation_seed = 19
	root.add_child(main)
	await process_frame
	var manager = main.get_node("WorkerManager")
	# The generated landscape contains unrelated trees; isolate this fixture's source set.
	main._registry.clear()
	var kitchen_id := _place(main, Vector2i(8, 2), 2)
	_expect(kitchen_id > 0, "kitchen fixture registers")
	_register_fruit_tree(main, "smoke.fruit.near", Vector2i(14, 6), 20)
	_register_fruit_tree(main, "smoke.fruit.far", Vector2i(20, 6), 20)
	main._registry.save(SAVE_PATH)

	manager._claimed_fruit_trees["smoke.fruit.near"] = "other-worker"
	main._economy.run_production_tick()
	var worker: Dictionary = manager.get_worker_snapshot("worker-1")
	_expect(worker["task_state"] == "to_resource" and worker["fruit_tree_id"] == "smoke.fruit.far", "a claimed nearest tree is skipped in favor of the next nearest source")
	manager._cancel_kitchen_task(kitchen_id)
	manager._claimed_fruit_trees.erase("smoke.fruit.near")
	main._economy.run_production_tick()
	worker = manager.get_worker_snapshot("worker-1")
	_expect(worker["task_state"] == "to_resource" and worker["fruit_tree_id"] == "smoke.fruit.near", "starved kitchen reserves its assigned worker and nearest fruit tree")
	_expect(int(worker["cargo"].get("crop", 0)) == 0, "worker starts the route with no remote crop")
	_expect(_advance_until(manager, "worker-1", "gathering"), "worker physically reaches fruit tree before harvest")
	manager._process(0.4)
	worker = manager.get_worker_snapshot("worker-1")
	_expect(worker["task_state"] == "returning" and int(worker["cargo"].get("crop", 0)) == 20, "harvest fills carried crop without exceeding capacity 20")
	_expect(_tree_crop(main, "smoke.fruit.near") == 0 and _kitchen_crop(main, kitchen_id) == 0, "harvest decreases the tree while kitchen input remains empty during transport")
	_expect(_advance_until(manager, "worker-1", "unloading"), "worker returns to the kitchen entry before unloading")
	worker = manager.get_worker_snapshot("worker-1")
	_expect(int(worker["cargo"].get("crop", 0)) == 0 and _kitchen_crop(main, kitchen_id) == 20, "unloading transfers crop to kitchen input and clears cargo")
	manager._process(0.2)
	var food_before: int = main._economy.get_snapshot()["food"]
	main._economy.run_production_tick()
	_expect(main._economy.get_snapshot()["food"] == food_before + 1 and _kitchen_crop(main, kitchen_id) == 19, "kitchen converts one input crop into one food")
	main._economy.run_production_tick()
	_expect(_kitchen_crop(main, kitchen_id) == 18 and manager._kitchen_tasks.is_empty(), "repeated ticks process existing input without duplicating harvest tasks")

	main._registry.remove("smoke.fruit.far")
	var cancel_kitchen_id := _place(main, Vector2i(30, 2), 2)
	_register_fruit_tree(main, "smoke.fruit.cancel", Vector2i(36, 6), 20)
	main._economy.run_production_tick()
	_expect(_advance_until(manager, "worker-2", "gathering"), "second kitchen worker reaches its reserved fruit tree")
	manager._process(0.4)
	var cancel_worker: Dictionary = manager.get_worker_snapshot("worker-2")
	var crop_before_cancel: int = main._economy.get_snapshot()["crop"]
	main._registry.remove("smoke.fruit.cancel")
	manager._cancel_kitchen_task(cancel_kitchen_id)
	cancel_worker = manager.get_worker_snapshot("worker-2")
	_expect(main._economy.get_snapshot()["crop"] == crop_before_cancel + 20 and int(cancel_worker["cargo"].get("crop", 0)) == 0, "cleared source on cancellation recovers carried crop to the global ledger")

	main._registry.clear()
	main._economy.run_production_tick()
	var empty_worker: Dictionary = manager.get_worker_snapshot("worker-2")
	_expect(cancel_kitchen_id > 0 and not manager._kitchen_tasks.has(cancel_kitchen_id) and empty_worker["task_state"] == "worksite", "no fruit tree leaves the kitchen in a real missing-input state")
	main._economy.run_production_tick()
	_expect(not manager._kitchen_tasks.has(cancel_kitchen_id) and int(empty_worker["cargo"].get("crop", 0)) == 0, "repeated no-tree ticks do not create duplicate assignments or crop")
	var crop_before_demolition: int = main._economy.get_snapshot()["crop"]
	var kitchen_input_before_demolition: int = _kitchen_crop(main, kitchen_id)
	main._remove_placed_building(kitchen_id)
	_expect(main._economy.get_snapshot()["crop"] == crop_before_demolition + kitchen_input_before_demolition and main._economy.get_building_snapshot(kitchen_id).is_empty(), "demolishing a kitchen recovers its remaining unprocessed local crop")
	main.queue_free()
	await process_frame
	_finish()


func _place(main, origin: Vector2i, definition_index: int) -> int:
	var definition: Dictionary = main._building_definitions[definition_index]
	var placement_id: int = main.grid.place(origin, definition["size"], {
		"definition_index": definition_index,
		"name": definition["name"],
		"cost": definition["cost"],
		"production": definition["production"],
	})
	if placement_id < 0 or not main._economy.place_building(placement_id, definition_index)["ok"]:
		return -1
	var sprite: Sprite2D = main._add_building(definition["texture"], origin, definition["size"])
	sprite.set_meta("placement_id", placement_id)
	main._placed_buildings[placement_id] = sprite
	main._register_new_worksite(placement_id, origin, definition["size"], definition_index)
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
		"metadata": {"display_kind": "tree", "crop_remaining": crop},
	})
	if result["ok"]:
		main._add_registered_decoration(element_id, "tree", asset_id, cell)


func _advance_until(manager, worker_id: String, state: String) -> bool:
	for _step in 600:
		manager._process(0.1)
		if manager.get_worker_snapshot(worker_id)["task_state"] == state:
			return true
	return false


func _tree_crop(main, element_id: String) -> int:
	for element in main.get_decoration_snapshot():
		if element["id"] == element_id:
			return int(element["metadata"].get("crop_remaining", 0))
	return -1


func _kitchen_crop(main, placement_id: int) -> int:
	return int(main._economy.get_building_snapshot(placement_id)["input_inventory"].get("crop", 0))


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_kitchen_fruit_flow: all checks passed")
		quit(0)
	else:
		printerr("smoke_kitchen_fruit_flow: %d check(s) failed" % _failures)
		quit(1)
