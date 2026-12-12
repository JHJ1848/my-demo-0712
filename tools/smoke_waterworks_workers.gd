extends "res://tools/smoke_foundation_haul.gd"

const Waterworks := preload("res://src/world/waterworks_network.gd")
const SITE := 1000000000
const HOVER := Vector2i(3, 0)
const FAR_BANK := Vector2i(7, 0)

var _finishes := 0


func _run() -> void:
	_check_build_and_cross()
	_check_access()
	_check_cancel_and_resume()
	_check_demolition()
	_world.free()
	print("smoke_waterworks_workers: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _river(kind: String, complete := false, sealed := false) -> Dictionary:
	_setup("wood", 0)
	_finishes = 0
	for y in range(BuildGrid.MIN_CELL.y if sealed else -4, BuildGrid.MAX_CELL.y + 1 if sealed else 5):
		_grid.water_cells[Vector2i(3, y)] = true
		_grid.water_cells[Vector2i(4, y)] = true
	var record := Waterworks.plan(_grid, kind, HOVER, Rect2i(SQUARE, Vector2i.ONE), {})
	record.merge({"id": SITE, "complete": complete, "progress": 1.0 if complete else 0.0})
	_expect(record.ok and _grid.install_waterwork(record), "real grid installs " + kind)
	return record


# 只替代控制器的工秒回调。工人、寻路、施工队列、通桥与交货都走正式实现。
func get_construction_status(id: int) -> Dictionary:
	return {"is_constructing": _grid.waterworks.has(id) and not _grid.waterworks[id].complete, "materials_complete": true}


func advance_building_construction(id: int, delta: float) -> bool:
	var record: Dictionary = _grid.waterworks[id]
	record.progress += delta / 4.0
	if record.progress < 1.0 and not is_equal_approx(record.progress, 1.0):
		return false
	_finishes += 1
	_grid.finish_waterwork(id)
	return true


func _send_carrier() -> void:
	_add_worker("carrier", SQUARE, FAR_BANK)
	_economy.register_collected_cargo("stone", 13)
	_manager.restore_marked_delivery("carrier", {"stone": 13})


func _check_build_and_cross() -> void:
	var bridge := _river("wood_bridge", false, true)
	_economy.refund({"wood": 11})
	_expect(_economy.charge(Economy.waterwork_cost(bridge)) and _stock("wood") == 7, "two water cells consume four wood at placement")
	_expect(_manager._road_network.place_road(bridge.entry), "dry construction bank accepts roads")
	_send_carrier()
	_expect(not _manager.is_walkable_cell(HOVER) and _manager._find_route(FAR_BANK, SQUARE) == [FAR_BANK], "unfinished bridge blocks the full river")
	_add_worker("builder", SQUARE, SQUARE)
	for repeat in 2:
		_manager.add_waterwork_task(SITE, bridge.entry, self)
	_step(5)
	var builder: Dictionary = _manager._workers.builder
	_expect(_manager._pending_construction_tasks.size() == 1 and builder.task_state == "to_construction" and bridge.progress == 0.0, "one prepaid task dispatches without advancing on the walk")
	_expect(_until(func(): return builder.task_state == "constructing_building") and builder.cell == bridge.entry and builder.sprite.position == _grid.cell_to_world_center(bridge.entry), "builder reaches the exact paved bank")
	_step(39)
	_expect(is_equal_approx(bridge.progress, 0.975) and not bridge.complete and _stock("stone") == 0, "3.9 worker seconds leave the deck closed and cargo outstanding")
	_step(1)
	_expect(bridge.complete and _finishes == 1 and _manager._pending_construction_tasks.is_empty(), "four worker seconds finish and retire the task once")
	_expect(_stock("wood") == 7 and _economy.get_building_snapshot(SITE).is_empty() and _economy.get_logistics_jobs().is_empty(), "prepayment creates no second debit, economy building or shipment")
	_expect(_manager.is_walkable_cell(HOVER) and not _manager.is_walkable_cell(HOVER + Vector2i.UP), "only completed deck cells are walkable on water")
	_expect(not _manager.is_walkable_cell(_node.cell) and _manager.is_walkable_cell(SQUARE), "land and occupied cells retain their navigation rules")
	var carrier: Dictionary = _manager._workers.carrier
	_expect(_until(func(): return carrier.cell == bridge.exit), "a waiting carrier retries after completion")
	_manager._process(0.05)
	_expect(carrier.cell == bridge.exit and carrier.sprite.position != _grid.cell_to_world_center(bridge.exit) and not _manager.can_remove_waterwork(bridge), "the first step onto the deck prevents demolition")
	_expect(_until(func(): return carrier.cell == bridge.cells.back()) and not _manager.can_remove_waterwork(bridge), "an occupied deck prevents demolition")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_manager.export_workers_for_save().carrier))
	_manager.remove_all_workers()
	_add_worker("carrier", SQUARE, Vector2i(saved.cell[0], saved.cell[1]))
	_manager.restore_worker_logistics("carrier", saved.logistics)
	_expect(not _manager.can_remove_waterwork(bridge) and _cargo("carrier", "stone") == 13, "reloaded bridge occupant retains the load and demolition lock")
	_expect(_until(func(): return _manager._workers.carrier.cell == HOVER) and _stock("stone") == 0, "the restored worker crosses the other deck cell before credit")
	_expect(_until(func(): return _stock("stone") == 13) and _manager.can_remove_waterwork(bridge), "the load reaches the plaza and the empty bridge is removable")
	for step in RoadTrafficTracker.TARGET_TRAFFIC:
		_manager._record_road_step("carrier", HOVER)
	_manager._refresh_road_traffic()
	_step(10)
	_expect(_manager._road_network.get_road_maturity(HOVER) == 0.0 and not _manager._road_network.has_road(HOVER) and _stock("stone") == 13, "bridge traffic creates neither a road nor a duplicate payment")


func _check_access() -> void:
	var bridge := _river("stone_bridge")
	var bank: Vector2i = bridge.entry
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT]:
		_grid.place(bank + direction, Vector2i.ONE)
	_add_worker("builder", SQUARE, SQUARE)
	_manager.add_waterwork_task(SITE, bank, self)
	_step(12)
	var worker: Dictionary = _manager._workers.builder
	_expect(worker.construction_placement_id == -1 and bridge.progress == 0.0, "unreachable bank reserves no worker and earns no progress")
	_grid.remove_at(bank + Vector2i.LEFT)
	_expect(_until(func(): return worker.cell == bank), "clearing the bank automatically retries construction")
	_manager.cancel_construction_task(SITE)
	_manager._process(0.1)
	_expect(worker.cell == bank and worker.sprite.position != _grid.cell_to_world_center(bank), "cancellation starts a real departure")
	_manager.add_waterwork_task(SITE, bank, self)
	_manager._run_task_scheduler()
	_manager._process(0.05)
	_expect(worker.task_state == "to_construction" and bridge.progress == 0.0, "a half-step reassignment must return to the bank center")
	_expect(_until(func(): return bridge.progress > 0.0) and worker.sprite.position == _grid.cell_to_world_center(bank), "realignment restores work at the same bank")


func _check_cancel_and_resume() -> void:
	var wheel := _river("wheel")
	_add_worker("a", SQUARE, SQUARE)
	_manager.add_waterwork_task(SITE, wheel.entry, self)
	_step(5)
	_manager.cancel_construction_task(SITE)
	_step(10)
	_expect(_manager._workers.a.construction_placement_id == -1 and _manager._pending_construction_tasks.is_empty() and wheel.progress == 0.0, "cancel releases an approaching builder")
	_manager.add_waterwork_task(SITE, wheel.entry, self)
	_expect(_until(func(): return wheel.progress >= 0.25), "a worker builds the wheel on dry land")
	_manager.cancel_construction_task(SITE)
	var partial: float = wheel.progress
	_step(10)
	_expect(wheel.progress == partial and _manager.can_remove_waterwork(wheel), "cancel stops work in progress without locking the channel")
	_manager.remove_all_workers()
	for id in ["a", "b", "c"]:
		_add_worker(id, SQUARE, wheel.entry)
	_manager.add_waterwork_task(SITE, wheel.entry, self)
	# 读档重派不重置派工时钟，检查首次实际施工的 0.1 秒。
	_expect(_until(func(): return wheel.progress > partial) and is_equal_approx(wheel.progress, partial + 0.05), "re-enqueued progress uses the same two-worker limit")
	_expect(_until(func(): return wheel.complete) and _finishes == 1 and not _manager.is_walkable_cell(wheel.anchor), "wheel completes once and never opens its wet anchor")
	_step(1)
	_expect(_manager._workers.values().all(func(w): return w.construction_placement_id == -1), "all builders are released after completion")
	_expect(_manager._road_network.place_road(wheel.entry) and _manager.is_walkable_cell(wheel.entry), "a covered channel is walkable and accepts a road")


func _check_demolition() -> void:
	var bridge := _river("stone_bridge", true)
	_send_carrier()
	var worker: Dictionary = _manager._workers.carrier
	_expect(HOVER in worker.route and _manager.can_remove_waterwork(bridge), "a distant route does not lock an empty bridge")
	_grid.remove_waterwork(SITE)
	_expect(HOVER not in _manager._find_route(FAR_BANK, SQUARE), "removal invalidates the cached crossing")
	var dry := true
	for step in 150:
		_step(1)
		dry = dry and not _grid.water_cells.has(worker.cell) and not _grid.water_cells.has(_grid.world_to_cell(worker.sprite.position))
		if _stock("stone") == 13:
			break
	_expect(dry and worker.cell == SQUARE and _stock("stone") == 13, "the old route detours on dry ground and delivers once")
