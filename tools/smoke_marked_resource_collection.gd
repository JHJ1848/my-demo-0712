extends SceneTree

## Marked resource logistics: 标记 → TaskScheduler 入队 → 空闲工人认领 → 采集回收入库。
## 注意：认领由 WorkerManager._run_task_scheduler 驱动（0.5s 派遣泵的核心），
## 烟测直接调用它以获得确定节拍；不再存在旧的 assign_marked_resource_tasks 入口。
const SaveFixture := preload("res://tools/smoke_game_save.gd")
const MainScene := preload("res://src/main.tscn")
const SAVE_PATH := "user://smoke-marked-resource-collection.json"

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	node_added.connect(SaveFixture.silence_fixture_music)
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var main := MainScene.instantiate()
	main.save_path = SAVE_PATH
	main.generation_seed = 23
	root.add_child(main)
	await process_frame
	paused = true
	main._economy._timer.stop()
	if not main.has_method("toggle_resource_collection"):
		_expect(false, "marked resource collection API is available")
		main.queue_free()
		await process_frame
		_finish()
		return
	var manager = main.get_node("WorkerManager")
	manager.set_dispatch_seed(23)
	print("stage: fixture")
	for element in main.get_decoration_snapshot():
		main._registry.remove(element.id)
	_register_resource(main, "smoke.tree", "tree", "wood", Vector2i(6, 6))
	_register_resource(main, "smoke.iron", "stone", "iron_ore", Vector2i(8, 6))
	_register_resource(main, "smoke.copper", "stone", "copper_ore", Vector2i(10, 6))
	_register_resource(main, "smoke.coal", "stone", "coal", Vector2i(12, 6))
	_register_resource(main, "smoke.grass", "grass", "food", Vector2i(14, 6))
	main._registry.save(SAVE_PATH)

	manager._idle_wander_timer = -1e6
	for wid in manager.get_worker_ids():
		if wid != "worker-1":
			manager.begin_drag(wid)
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
	manager._process(5.0)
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

	# 两名暂停拖动的工人不可被征用，释放其余两名让其参与四种资源的采集。
	manager.cancel_drag("worker-4")
	manager.cancel_drag("worker-5")
	var baseline: Dictionary = main._economy.get_snapshot()
	for resource_id in ["smoke.iron", "smoke.copper", "smoke.coal", "smoke.grass"]:
		_expect(main.toggle_resource_collection(resource_id), "%s can be marked" % resource_id)
	manager._run_task_scheduler()
	var claimed: Array = []
	for arr in manager._claimed_resource_nodes.values():
		claimed.append_array(arr)
	_expect(not claimed.is_empty() and not claimed.has("worker-2") and not claimed.has("worker-3"), "workers being dragged are excluded from collection")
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
	for worker_id in worker_ids.slice(6):
		manager.cancel_drag(worker_id)
		manager.get_worker_snapshot(worker_id, false)["sprite"].queue_free()
		manager._workers.erase(worker_id)
	manager._idle_wander_timer = -1e6 # Keep all six eligible between these two independent routes.
	for worker_id in workers:
		if manager._workers[worker_id].dragging:
			manager.cancel_drag(worker_id)
	var near: Vector2i = main._town_square_center_cell() + Vector2i(4, 0)
	_register_resource(main, "smoke.manual", "stone", "coal", near, 87, Vector2i(4, 4))
	var coal_before: int = main._economy.get_snapshot()["coal"]
	_expect(main.toggle_resource_collection("smoke.manual"), "manual multi-worker source can be marked")
	manager._run_task_scheduler()
	_expect(manager._claimed_resource_nodes.get("smoke.manual", []).size() == 4, "four of six idle workers reserve a large manual mark")
	# 限员后第 5 包须等名额释放，逐笔核对同一模拟步内的多次入库。
	var delivered: Array[int] = [0]
	var record_delivery := func(snapshot: Dictionary):
		var total: int = snapshot.coal - coal_before
		if total != delivered.back():
			delivered.append(total)
	main._economy.resources_changed.connect(record_delivery)
	_expect(_advance_stock(main, manager, "coal", coal_before + 87), "workers deplete a shared source and deliver exactly its stock")
	main._economy.resources_changed.disconnect(record_delivery)
	_expect(delivered == [0, 20, 40, 60, 80, 87], "four full loads and a seven-unit tail reach the plaza: %s" % [delivered])
	_expect(not manager._claimed_resource_nodes.has("smoke.manual") and _metadata(main, "smoke.manual").is_empty(), "shared depletion releases every claim and removes the node")

	_register_resource(main, "smoke.auto", "tree", "wood", near, 500)
	_register_resource(main, "smoke.kept", "stone", "coal", near + Vector2i(3, 0), 80)
	var wood_before: int = main._economy.get_snapshot().wood
	main._auto_gather.queue_resource("wood")
	manager._run_task_scheduler()
	_expect(_metadata(main, "smoke.auto").get("gather_mark_auto", false) and manager._claimed_resource_nodes.get("smoke.auto", []).size() == 1, "one of six idle workers claims a single-cell automatic mark")
	var carried := 0
	for _step in 600:
		manager._process(0.1)
		carried = 0
		for worker_id in workers:
			carried += int(manager.get_worker_snapshot(worker_id, false)["cargo"].get("wood", 0))
		if carried > 0:
			break
	_expect(main.toggle_resource_collection("smoke.kept"), "manual mark can coexist with automatic transport")
	_expect(carried > 0 and main._economy.get_snapshot().wood == wood_before, "harvested automatic stock is still in transit")
	_expect(main.cancel_resource_collection("smoke.auto"), "public cancellation releases a single automatic source")
	_expect(not _metadata(main, "smoke.auto")["gather_marked"] and _metadata(main, "smoke.kept")["gather_marked"], "canceling one automatic source preserves the manual mark")
	_expect(_advance_stock(main, manager, "wood", wood_before + carried), "canceled automatic cargo reaches the ledger exactly once")
	_expect(_advance_stock(main, manager, "coal", coal_before + 167), "manual mark still dispatches and delivers with the former target canceled")


func _advance_stock(main, manager, key: String, expected: int) -> bool:
	for _step in 900:
		if int(main._economy.get_snapshot()[key]) >= expected:
			return int(main._economy.get_snapshot()[key]) == expected
		manager._process(0.1)
	return false


func _register_resource(main, element_id: String, kind: String, resource_key: String, cell: Vector2i, remaining: int = 20, footprint := Vector2i.ONE) -> void:
	var asset_id: String = main.DECORATION_ASSETS[kind][0]
	main._registry.register({
		"id": element_id,
		"scenario": main.SCENARIO_ID,
		"kind": "decoration",
		"cell": cell,
		"footprint": footprint,
		"world_position": main.grid.footprint_anchor(cell, footprint),
		"asset_id": asset_id,
		"metadata": {"display_kind": kind, "resource_key": resource_key, "resource_remaining": remaining, "gather_marked": false, "crop_remaining": 20 if kind == "tree" else 0},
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
