extends SceneTree

## Two staffed kitchens share finite fruit sources through normal production and dispatch.
const SaveFixture := preload("res://tools/smoke_game_save.gd")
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
	node_added.connect(SaveFixture.silence_fixture_music)
	# 夹具只推进真实工人的模拟步，在交接边界手动触发生产。
	paused = true
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var main := MainScene.instantiate()
	main.save_path = SAVE_PATH
	main.generation_seed = 19
	root.add_child(main)
	for element in main.get_decoration_snapshot():
		main._registry.remove(element.id)
	# 把旧档建筑元素写进隔离世界，再走正式入口恢复厨房的几何、工位与状态。
	var kitchen_id := 41
	var other_kitchen := 42
	SaveFixture.add_legacy_site(main, kitchen_id, KITCHEN, Vector2i(8, 2))
	SaveFixture.add_legacy_site(main, other_kitchen, KITCHEN, Vector2i(8, 8))
	SaveFixture.add_legacy_site(main, 43, KITCHEN, Vector2i(25, 14), true)
	main.free()
	main = MainScene.instantiate()
	main.save_path = SAVE_PATH
	root.add_child(main)
	main._economy.charge({"food": main._economy.get_snapshot()["food"]})
	var manager = main.get_node("WorkerManager")
	manager.remove_all_workers()

	_expect(main.get_construction_status(43).get("is_constructing") and not manager.request_kitchen_supply(43), "an unfinished legacy kitchen cannot request fruit or a cook")
	if _expect(manager._worksites.has(kitchen_id) and manager._worksites.has(other_kitchen), "two completed kitchens register their worksites"):
		var plaza: Vector2i = main._town_square_center_cell()
		manager.set_dispatch_seed(48)
		var start := Vector2i(9, 7)
		main._spawn_worker("smoke-cook-a", 0, plaza, "Cook A", start)
		main._spawn_worker("smoke-cook-b", 1, plaza, "Cook B", start)
		_check_delivery(main, manager, kitchen_id, other_kitchen)
		var supplied := kitchen_id if _kitchen_crop(main, kitchen_id) > 0 else other_kitchen
		var empty := other_kitchen if supplied == kitchen_id else kitchen_id
		_check_cancellation(main, manager, empty)
		_check_demolition(main, supplied)

	main.queue_free()
	await process_frame
	_finish()


func _check_delivery(main, manager, kitchen_id: int, other_kitchen: int) -> void:
	var capacity: int = mini(manager.get_cargo_capacity(), main._economy.INPUT_BUFFER_CYCLES)
	var tree_stock := capacity + 5
	_register_fruit_tree(main, NEAR_TREE, Vector2i(14, 6), tree_stock)
	_register_fruit_tree(main, FAR_TREE, Vector2i(21, 6), capacity)
	var before: Dictionary = main._economy.get_snapshot()
	main._economy.run_production_tick()
	main._economy.run_production_tick()
	if not _expect(SaveFixture.step_until(main, func(): return not _supplier(manager, kitchen_id).is_empty() and not _supplier(manager, other_kitchen).is_empty()), "both shortage requests dispatch through the periodic scheduler"):
		return
	if manager.get_worker_snapshot(_supplier(manager, kitchen_id), false).fruit_tree_id == FAR_TREE:
		var swapped := kitchen_id
		kitchen_id = other_kitchen
		other_kitchen = swapped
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

	if not _expect(SaveFixture.step_until(main, func(): return _worker_in_state(manager, near_worker, "gathering")), "supplier physically reaches the fruit entry before harvest"):
		return
	worker = manager.get_worker_snapshot(near_worker, false)
	_expect(worker["cell"] == worker["fruit_tree_cell"] and worker["cargo"].is_empty()
		and _tree_crop(main, NEAR_TREE) == tree_stock, "arriving does not harvest or credit cargo")
	if not _expect(SaveFixture.step_until(main, func(): return _worker_in_state(manager, near_worker, "returning")), "supplier starts its return after the harvest delay"):
		return
	worker = manager.get_worker_snapshot(near_worker, false)
	_expect(worker["cargo"].get("crop", 0) == capacity and _tree_crop(main, NEAR_TREE) == tree_stock - capacity
		and worker["cell"] != worker["target_cell"], "in transit cargo is limited to carry capacity and deducted from the tree")
	main._economy.run_production_tick()
	_expect(_kitchen_crop(main, kitchen_id) == 0 and main._economy.get_snapshot() == before
		and _supplier(manager, kitchen_id) == near_worker, "another production tick cannot use or claim in transit fruit twice")

	if not _expect(SaveFixture.step_until(main, func(): return _worker_in_state(manager, near_worker, "unloading")), "supplier returns to the kitchen entry before unloading"):
		return
	worker = manager.get_worker_snapshot(near_worker, false)
	_expect(worker["cell"] == worker["target_cell"] and worker["cargo"].is_empty()
		and _kitchen_crop(main, kitchen_id) == capacity and main._economy.get_snapshot() == before,
		"unloading credits only local kitchen input and clears carried crop")
	main._registry.remove(NEAR_TREE)
	main._economy.run_production_tick()
	var waiting: Dictionary = main._economy.get_building_snapshot(kitchen_id)
	_expect(not waiting.can_staff_production and waiting.output_inventory.get("food", 0) == 0
		and _kitchen_crop(main, kitchen_id) == capacity, "fruit alone cannot start cooking or consume crops")
	# 两座厨房从广场各领一批肉。等真实送达后才允许厨师上岗。
	main._economy.refund({"meat": 2 * main._economy.INPUT_BUFFER_CYCLES * waiting.upkeep_per_second.meat})
	if not _expect(SaveFixture.step_until(main, func(): return not manager._kitchen_tasks.has(kitchen_id) and not manager._claimed_fruit_trees.has(NEAR_TREE) and _staffed(main, kitchen_id)), "unloading releases both claims and a meat delivery allows staffing"):
		return
	var building: Dictionary = main._economy.get_building_snapshot(kitchen_id)
	var crop_per_tick: int = building["upkeep_per_second"]["crop"]
	var food_per_tick: int = building["output_per_second"]["food"]
	for _tick in 2:
		main._economy.run_production_tick()
	_expect(main._economy.get_building_snapshot(kitchen_id).output_inventory.get("food", 0) == 2 * food_per_tick and main._economy.get_snapshot()["food"] == before["food"]
		and _kitchen_crop(main, kitchen_id) == capacity - 2 * crop_per_tick
		and main._economy.get_building_snapshot(kitchen_id).input_inventory.meat == building.input_inventory.meat - 2 * building.upkeep_per_second.meat
		and main._economy.get_snapshot()["crop"] == before["crop"] and not manager._kitchen_tasks.has(kitchen_id),
		"two production ticks consume local fruit and meat at the configured recipe rate")


func _check_cancellation(main, manager, kitchen_id: int) -> void:
	var capacity: int = mini(manager.get_cargo_capacity(), main._economy.INPUT_BUFFER_CYCLES)
	for source_exists in [true, false]:
		var tree_stock := capacity + 5
		_register_fruit_tree(main, CANCEL_TREE, Vector2i(15, 8), tree_stock)
		var initial: int = main._economy.get_snapshot().crop
		main._economy.run_production_tick()
		if not _expect(SaveFixture.step_until(main, func(): return _worker_in_state(manager, _supplier(manager, kitchen_id), "returning")), "a real fruit carrier starts the cancellation route"):
			return
		var worker_id := _supplier(manager, kitchen_id)
		var carried: int = manager.get_worker_snapshot(worker_id, false).cargo.crop
		_expect(carried == capacity and _tree_crop(main, CANCEL_TREE) == tree_stock - carried, "the carrier holds exactly the fruit debited from its source")
		if not source_exists:
			main._registry.remove(CANCEL_TREE)
		manager._cancel_kitchen_task(kitchen_id)
		_expect(manager.get_worker_snapshot(worker_id, false).cargo.crop == carried and main._economy.get_snapshot().crop == initial
			and not manager._claimed_fruit_trees.has(CANCEL_TREE), "cancellation releases the tree and preserves the moving cargo")
		if source_exists:
			_expect(_tree_crop(main, CANCEL_TREE) == tree_stock - carried, "an intact source keeps its actual remainder after cancellation")
			main._registry.remove(CANCEL_TREE)
		if not _expect(SaveFixture.step_until(main, func(): return main._economy.get_snapshot().crop == initial + carried), "the canceled cargo reaches the square before credit"):
			return
		main._economy.charge({"crop": carried})
	main._economy.run_production_tick()
	for _i in 25:
		manager._process(0.2)
	_expect(_supplier(manager, kitchen_id).is_empty() and manager._claimed_fruit_trees.is_empty(), "a shortage with no fruit cannot reserve a worker or a tree")


func _check_demolition(main, kitchen_id: int) -> void:
	var remaining := _kitchen_crop(main, kitchen_id)
	var initial: int = main._economy.get_snapshot().crop
	main._remove_placed_building(kitchen_id)
	_expect(remaining > 0 and main._economy.get_snapshot().crop == initial and main._economy.get_building_snapshot(kitchen_id).is_empty(), "demolition leaves unfinished fruit at the kitchen site")
	_expect(SaveFixture.step_until(main, func(): return main._economy.get_snapshot().crop == initial + remaining), "a carrier retrieves the displaced fruit from the former kitchen")


func _register_fruit_tree(main, element_id: String, cell: Vector2i, crop: int) -> void:
	var asset_id: String = main.DECORATION_ASSETS["tree"][0]
	var result: Dictionary = main._registry.register({
		"id": element_id,
		"scenario": main.SCENARIO_ID,
		"kind": "decoration",
		"cell": cell,
		"world_position": main.grid.footprint_anchor(cell, Vector2i.ONE),
		"asset_id": asset_id,
		"metadata": {"display_kind": "tree", "resource_key": "wood", "resource_remaining": 0, "crop_remaining": crop},
	})
	if _expect(result["ok"], "fruit source registers: " + element_id):
		main._add_registered_decoration(element_id, "tree", asset_id, cell)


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
