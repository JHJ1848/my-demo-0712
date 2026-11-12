extends SceneTree

## Marked resource logistics: 标记 → TaskScheduler 入队 → 空闲工人认领 → 采集回收入库。
## 注意：认领由 WorkerManager._run_task_scheduler 驱动（0.5s 派遣泵的核心），
## 烟测直接调用它以获得确定节拍；不再存在旧的 assign_marked_resource_tasks 入口。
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
	# 关闭自动采集协调器：其滞回状态会在夹具清空注册表后自动重标记 smoke 资源点，干扰手动标记断言。
	main._auto_gather.set_enabled(false)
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

	# 阶段一只保留 worker-1 空闲：其余工人全部固定到虚拟工位（开局工人数随版本变化，动态处理），
	# worksite_id != -1 即被排除在采集候选池外。
	var pin_index := 92
	for wid in manager._workers.keys():
		if wid != "worker-1":
			_pin_worksite(manager, wid, pin_index)
			pin_index += 1
	# 库存精确设为 60：避开自动采集滞回（< 30 会自动标记），也低于生产饱和阈值（120），防止干扰断言。
	for resource_key in ["wood", "iron_ore", "copper_ore", "coal", "food"]:
		var current := int(main._economy.get_snapshot().get(resource_key, 0))
		if current < 60:
			main._economy.refund({resource_key: 60 - current})
		elif current > 60:
			main._economy.charge({resource_key: current - 60})

	_expect(not main.toggle_resource_collection("missing"), "non-resource ids cannot be marked")
	manager._run_task_scheduler()
	_expect(manager._claimed_resource_nodes.is_empty(), "unmarked sources do not assign an idle worker")
	_expect(main.toggle_resource_collection("smoke.tree"), "a selected tree can be marked for collection")
	_expect(_metadata(main, "smoke.tree")["gather_marked"], "the collection mark persists in registry metadata")
	manager._run_task_scheduler()
	_expect(manager._claimed_resource_nodes.get("smoke.tree", []).size() == 1, "one marked source assigns one eligible idle worker")
	manager._run_task_scheduler()
	_expect(manager._claimed_resource_nodes.get("smoke.tree", []).size() == 1, "a claimed source cannot be assigned twice")
	print("stage: first route")
	_expect(_advance_until(manager, "worker-1", "gathering_marked_resource"), "worker reaches the marked source before harvesting")
	manager._process(0.4)
	var worker: Dictionary = manager.get_worker_snapshot("worker-1")
	_expect(worker["task_state"] == "returning_marked_resource" and int(worker["cargo"].get("wood", 0)) == 20, "a worker carries at most 20 source units before returning")
	var resources_before_return: Dictionary = main._economy.get_snapshot()
	_expect(_advance_until(manager, "worker-1", "worksite"), "worker returns to its plaza before the task is released")
	_expect(main._economy.get_snapshot()["wood"] == resources_before_return["wood"] + 20, "cargo credits Economy only after return")
	# 采空即移除：元素不再存在（或余量归零）都视为已枯竭。
	var tree_meta: Dictionary = _metadata(main, "smoke.tree")
	_expect(tree_meta.is_empty() or int(tree_meta.get("resource_remaining", 0)) == 0, "collection depletes the persisted generic resource stock")
	manager._run_task_scheduler()
	_expect(manager._claimed_resource_nodes.is_empty(), "a depleted marked source cannot award a second load")
	print("stage: second fixture")

	# 阶段二：worker-2 在岗、worker-3 厨房任务途中，二者不得被采集任务征用；worker-4/5 解除固定恢复空闲。
	_unpin(manager, "worker-4")
	_unpin(manager, "worker-5")
	var kitchen_worker: Dictionary = manager.get_worker_snapshot("worker-3")
	kitchen_worker["task_state"] = "to_resource"
	kitchen_worker["kitchen_id"] = 93
	manager._workers["worker-3"] = kitchen_worker
	var baseline: Dictionary = main._economy.get_snapshot()
	for resource_id in ["smoke.iron", "smoke.copper", "smoke.coal", "smoke.grass"]:
		_expect(main.toggle_resource_collection(resource_id), "%s can be marked" % resource_id)
	manager._run_task_scheduler()
	var claimed: Array = []
	for arr in manager._claimed_resource_nodes.values():
		claimed.append_array(arr)
	_expect(not claimed.is_empty() and not claimed.has("worker-2") and not claimed.has("worker-3"), "worksite and kitchen workers are excluded from generic collection")
	print("stage: second routes")
	# 完成条件：全部标记节点采空（元素移除或余量归零）且所有工人空手归位。
	# 旧条件"认领清空"会在多工人堆单节点时提前退出（其余节点尚未分配）。
	var all_done := false
	for _step in 900:
		all_done = true
		for rid in ["smoke.iron", "smoke.copper", "smoke.coal", "smoke.grass"]:
			var m: Dictionary = _metadata(main, rid)
			if not m.is_empty() and int(m.get("resource_remaining", 0)) > 0:
				all_done = false
		for wid in manager._workers.keys():
			var dw: Dictionary = manager.get_worker_snapshot(wid)
			if str(dw.get("task_state", "")) != "worksite" or not (dw.get("cargo", {}) as Dictionary).is_empty():
				all_done = false
		if all_done:
			break
		manager._process(0.4)
	_expect(all_done, "all marked resources are collected and unloaded")
	_expect(manager._claimed_resource_nodes.is_empty(), "all marked resources finish and release their claims")
	var snapshot: Dictionary = main._economy.get_snapshot()
	_expect(snapshot["iron_ore"] == baseline["iron_ore"] + 20 and snapshot["copper_ore"] == baseline["copper_ore"] + 20 and snapshot["coal"] == baseline["coal"] + 20 and snapshot["food"] == baseline["food"] + 20, "tree, deterministic stones, and grass credit their configured Economy resources")
	_check_multi_worker_delivery(main, manager)
	main.queue_free()
	await process_frame
	_finish()


func _check_multi_worker_delivery(main, manager) -> void:
	var worker_ids: Array = manager.get_worker_ids()
	var workers := worker_ids.slice(0, 6)
	# Crossing stock 120 refreshes assignments and releases virtual pins from the earlier fixture.
	for worker_id in worker_ids.slice(6):
		manager.get_worker_snapshot(worker_id, false)["sprite"].queue_free()
		manager._workers.erase(worker_id)
	manager._idle_wander_timer = -1e6 # Keep all six eligible between these two independent routes.
	for worker_id in workers:
		_unpin(manager, worker_id)
	var near: Vector2i = main._town_square_center_cell() + Vector2i(4, 0)
	_register_resource(main, "smoke.manual", "stone", "coal", near, 87)
	var coal_before: int = main._economy.get_snapshot()["coal"]
	_expect(main.toggle_resource_collection("smoke.manual"), "manual multi-worker source can be marked")
	manager._run_task_scheduler()
	_expect(manager._claimed_resource_nodes.get("smoke.manual", []).size() == 6, "six idle workers claim one manual mark")
	_expect(_advance_stock(main, manager, "coal", coal_before + 87), "six workers deplete a shared source and deliver exactly its stock")
	_expect(not manager._claimed_resource_nodes.has("smoke.manual") and _metadata(main, "smoke.manual").is_empty(), "shared depletion releases every claim and removes the node")

	_register_resource(main, "smoke.auto", "tree", "wood", near, 500)
	_register_resource(main, "smoke.kept", "stone", "coal", near + Vector2i(3, 0), 80)
	var stock: Dictionary = main._economy.get_snapshot()
	main._economy.charge({"wood": int(stock["wood"]) - 5})
	main._auto_gather.set_enabled(true)
	manager._run_task_scheduler()
	_expect(_metadata(main, "smoke.auto").get("gather_mark_auto", false) and manager._claimed_resource_nodes.get("smoke.auto", []).size() == 6, "six idle workers claim one automatic mark")
	var carried := 0
	for _step in 600:
		manager._process(0.1)
		carried = 0
		for worker_id in workers:
			carried += int(manager.get_worker_snapshot(worker_id, false)["cargo"].get("wood", 0))
		if carried > 0:
			break
	_expect(main.toggle_resource_collection("smoke.kept"), "manual mark can coexist with automatic transport")
	var wood_before: int = main._economy.get_snapshot()["wood"]
	_expect(carried > 0 and wood_before == 5, "harvested automatic stock is still in transit")
	main._auto_gather.set_enabled(false)
	_expect(not _metadata(main, "smoke.auto")["gather_marked"] and _metadata(main, "smoke.kept")["gather_marked"], "disabling automatic collection unmarks only automatic sources")
	_expect(_advance_stock(main, manager, "wood", wood_before + carried), "canceled automatic cargo reaches the ledger exactly once")
	_expect(_advance_stock(main, manager, "coal", coal_before + 167), "manual mark still dispatches and delivers while automatic collection is disabled")


func _advance_stock(main, manager, key: String, expected: int) -> bool:
	for _step in 900:
		if int(main._economy.get_snapshot()[key]) >= expected:
			return int(main._economy.get_snapshot()[key]) == expected
		manager._process(0.1)
	return false


func _register_resource(main, element_id: String, kind: String, resource_key: String, cell: Vector2i, remaining: int = 20) -> void:
	var asset_id: String = main.DECORATION_ASSETS[kind][0]
	main._registry.register({
		"id": element_id,
		"scenario": main.SCENARIO_ID,
		"kind": "decoration",
		"cell": cell,
		"world_position": main.grid.footprint_anchor(cell, Vector2i.ONE),
		"asset_id": asset_id,
		"metadata": {"display_kind": kind, "resource_key": resource_key, "resource_remaining": remaining, "gather_marked": false, "crop_remaining": 20 if kind == "tree" else 0},
	})


## 把工人固定到虚拟工位：worksite_id != -1 即被排除出任务候选池。
func _pin_worksite(manager, worker_id: String, worksite_id: int) -> void:
	var w: Dictionary = manager.get_worker_snapshot(worker_id)
	w["worksite_id"] = worksite_id
	manager._workers[worker_id] = w


func _unpin(manager, worker_id: String) -> void:
	var w: Dictionary = manager.get_worker_snapshot(worker_id)
	w["worksite_id"] = -1
	manager._workers[worker_id] = w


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
