extends SceneTree

## Marked resource logistics: only a player-marked source can reserve an idle worker.
const MainScene := preload("res://src/main.tscn")
const SAVE_PATH := "user://smoke-marked-resource-collection.json"

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var main := MainScene.instantiate()
	main.save_path = SAVE_PATH
	main.generation_seed = 23
	root.add_child(main)
	await process_frame
	if not main.has_method("toggle_resource_collection"):
		_expect(false, "marked resource collection API is available")
		main.queue_free()
		await process_frame
		_finish()
		return
	var manager = main.get_node("WorkerManager")
	print("stage: fixture")
	main._registry.clear()
	_register_resource(main, "smoke.tree", "tree", "wood", Vector2i(6, 6))
	_register_resource(main, "smoke.iron", "stone", "iron_ore", Vector2i(8, 6))
	_register_resource(main, "smoke.copper", "stone", "copper_ore", Vector2i(10, 6))
	_register_resource(main, "smoke.coal", "stone", "coal", Vector2i(12, 6))
	_register_resource(main, "smoke.grass", "grass", "food", Vector2i(14, 6))
	main._registry.save(SAVE_PATH)

	_expect(not main.toggle_resource_collection("missing"), "non-resource ids cannot be marked")
	_expect(manager.assign_marked_resource_tasks() == 0, "unmarked sources do not assign an idle worker")
	_expect(main.toggle_resource_collection("smoke.tree"), "a selected tree can be marked for collection")
	_expect(_metadata(main, "smoke.tree")["gather_marked"], "the collection mark persists in registry metadata")
	_expect(manager._claimed_resource_nodes.size() == 1, "one marked source assigns one eligible idle worker")
	_expect(manager.assign_marked_resource_tasks() == 0, "a claimed source cannot be assigned twice")
	print("stage: first route")
	_expect(_advance_until(manager, "worker-1", "gathering_marked_resource"), "worker reaches the marked source before harvesting")
	manager._process(0.4)
	var worker: Dictionary = manager.get_worker_snapshot("worker-1")
	_expect(worker["task_state"] == "returning_marked_resource" and int(worker["cargo"].get("wood", 0)) == 20, "a worker carries at most 20 source units before returning")
	var resources_before_return: Dictionary = main._economy.get_snapshot()
	_expect(_advance_until(manager, "worker-1", "worksite"), "worker returns to its plaza before the task is released")
	_expect(main._economy.get_snapshot()["wood"] == resources_before_return["wood"] + 20, "cargo credits Economy only after return")
	_expect(int(_metadata(main, "smoke.tree")["resource_remaining"]) == 0, "collection depletes the persisted generic resource stock")
	_expect(manager.assign_marked_resource_tasks() == 0, "a depleted marked source cannot award a second load")
	print("stage: second fixture")

	var road_worker: Dictionary = manager.get_worker_snapshot("worker-2")
	road_worker["road_build_cell"] = road_worker["cell"]
	manager._workers["worker-2"] = road_worker
	var kitchen_worker: Dictionary = manager.get_worker_snapshot("worker-3")
	kitchen_worker["worksite_id"] = 91
	kitchen_worker["task_state"] = "to_resource"
	kitchen_worker["kitchen_id"] = 91
	manager._workers["worker-3"] = kitchen_worker
	for resource_id in ["smoke.iron", "smoke.copper", "smoke.coal", "smoke.grass"]:
		_expect(main.toggle_resource_collection(resource_id), "%s can be marked" % resource_id)
	var assigned: int = manager.assign_marked_resource_tasks()
	_expect(assigned >= 1 and not manager._claimed_resource_nodes.values().has("worker-2") and not manager._claimed_resource_nodes.values().has("worker-3"), "road and kitchen workers are excluded from generic collection")
	print("stage: second routes")
	for _step in 300:
		if manager._claimed_resource_nodes.is_empty():
			break
		manager._process(0.4)
	_expect(manager._claimed_resource_nodes.is_empty(), "all marked resources finish and release their claims")
	var snapshot: Dictionary = main._economy.get_snapshot()
	_expect(snapshot["iron_ore"] == 20 and snapshot["copper_ore"] == 20 and snapshot["coal"] == 20 and snapshot["food"] == 20, "tree, deterministic stones, and grass credit their configured Economy resources")
	main.queue_free()
	await process_frame
	_finish()


func _register_resource(main, element_id: String, kind: String, resource_key: String, cell: Vector2i) -> void:
	var asset_id: String = main.DECORATION_ASSETS[kind][0]
	main._registry.register({
		"id": element_id,
		"scenario": main.SCENARIO_ID,
		"kind": "decoration",
		"cell": cell,
		"world_position": main.grid.footprint_anchor(cell, Vector2i.ONE),
		"asset_id": asset_id,
		"metadata": {"display_kind": kind, "resource_key": resource_key, "resource_remaining": 20, "gather_marked": false, "crop_remaining": 20 if kind == "tree" else 0},
	})


func _metadata(main, element_id: String) -> Dictionary:
	for element in main.get_decoration_snapshot():
		if element["id"] == element_id:
			return element["metadata"]
	return {}


func _advance_until(manager, worker_id: String, state: String) -> bool:
	for _step in 900:
		manager._process(0.1)
		if manager.get_worker_snapshot(worker_id)["task_state"] == state:
			return true
	return false


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_marked_resource_collection: all checks passed")
		quit(0)
	else:
		printerr("smoke_marked_resource_collection: %d check(s) failed" % _failures)
		quit(1)
