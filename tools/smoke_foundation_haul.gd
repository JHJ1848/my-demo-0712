extends SceneTree

const Economy := preload("res://src/economy/economy.gd")
const WorkerManager := preload("res://src/world/worker_manager.gd")
const RoadNetwork := preload("res://src/world/road_network.gd")
const RoadTrafficTracker := preload("res://src/world/road_traffic_tracker.gd")
const SQUARE := Vector2i(0, 0)
const SAWMILL := 52

var _world: Node2D
var _grid: BuildGrid
var _economy: Node
var _manager: Node
var _entry := SQUARE
var _node: Dictionary
var _materials: Dictionary
var _build_progress := 0.0
var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_blocked_wood_return()
	_check_shared_stone_route()
	_check_saturated_wood_return()
	_check_restored_delivery()
	_check_construction_and_staffing()
	_world.free()
	print("smoke_foundation_haul: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _setup(resource: String, amount: int, footprint := Vector2i.ONE) -> void:
	if is_instance_valid(_world):
		_world.free()
	_world = Node2D.new()
	root.add_child(_world)
	_grid = BuildGrid.new()
	_world.add_child(_grid)
	_economy = Economy.new()
	_world.add_child(_economy)
	_economy._timer.stop()
	_economy.refund({"food": 40})
	_manager = WorkerManager.new()
	_world.add_child(_manager)
	_manager.set_process(false)
	_entry = SQUARE
	_manager.configure(_grid, _economy, RoadTrafficTracker.new(), RoadNetwork.new(_world, _grid), self, func(): return _entry)
	_manager.set_dispatch_seed(71)
	_node = {"resource_key": resource, "remaining": amount, "cell": Vector2i(10, 1), "footprint": footprint, "marked": false}
	_grid.place(_node["cell"], footprint)


func _add_worker(worker_id: String, home: Vector2i, spawn: Vector2i) -> void:
	var sprite := Sprite2D.new()
	_world.add_child(sprite)
	_manager.register_worker(worker_id, sprite, home, "", spawn)


func _mark_source() -> void:
	_node["marked"] = true
	_manager.mark_dispatch_pending()


func _cancel_mark() -> void:
	_node["marked"] = false
	_manager.cancel_marked_resource_task("source")


func _check_blocked_wood_return() -> void:
	_setup("wood", 50)
	_add_worker("carrier", SQUARE, SQUARE)
	_mark_source()
	_expect(_until(func(): return _cargo("carrier", "wood") == 20), "manual marking dispatches a worker and loads a finite amount")
	var worker: Dictionary = _manager.get_worker_snapshot("carrier")
	_expect(worker["cell"] != SQUARE and _stock("wood") == 0 and _node["remaining"] == 30, "harvesting takes wood out of the node while the ledger stays unchanged")
	_grid.place(SQUARE, Vector2i.ONE)
	_cancel_mark()
	_step(20)
	_expect(_stock("wood") == 0 and _cargo("carrier", "wood") == 20, "an exhausted route after cancellation keeps the load outside the ledger")
	_entry = Vector2i(-2, 0)
	_expect(_until(func(): return _stock("wood") == 20), "the carrier retries and unloads when the live square entrance moves")
	worker = _manager.get_worker_snapshot("carrier")
	_expect(worker["cell"] == _entry and _cargo("carrier", "wood") == 0, "wood is credited at the actual entry and cargo clears")
	_step(25)
	_expect(_stock("wood") == 20 and _node["remaining"] == 30, "the canceled mark neither produces new cargo nor credits the same load twice")


func _check_shared_stone_route() -> void:
	_setup("stone", 45, Vector2i(4, 4))
	for worker_id in ["worker-1", "worker-2", "worker-3", "worker-4"]:
		_add_worker(worker_id, SQUARE, SQUARE)
	_mark_source()
	_expect(_until(func(): return _stock("stone") == 45), "multiple workers use the same source and square entrances and return all 45 stone")
	_expect(_node["remaining"] == 0 and not _node["marked"] and _manager._claimed_resource_nodes.is_empty(), "depletion cancels remaining claims and the final partial load still arrives")
	for worker_id in _manager.get_worker_ids():
		_expect(_cargo(worker_id, "stone") == 0, "no worker retains already credited stone")
	_step(20)
	_expect(_stock("stone") == 45, "the shared entrance credits the finite stone supply exactly once")


func _check_saturated_wood_return() -> void:
	_setup("wood", 100, Vector2i(4, 4))
	_economy.refund({"wood": 100})
	_add_worker("worker-1", SQUARE, Vector2i(9, 0))
	_add_worker("worker-2", SQUARE, Vector2i(9, 0))
	_add_worker("worker-3", Vector2i(75, 0), Vector2i(75, 0))
	# Mirror Main synchronously revoking the auto mark when the first delivery reaches the upper bound.
	_economy.resources_changed.connect(func(snapshot):
		if snapshot["wood"] >= 120 and _node["marked"]:
			_cancel_mark())
	_mark_source()
	_expect(_until(func(): return _stock("wood") == 120), "the first wood delivery reaches the automatic stock ceiling")
	_expect(not _node["marked"] and _manager._claimed_resource_nodes.is_empty() and _cargo("worker-2", "wood") == 20 and _cargo("worker-3", "wood") == 0, "cancellation clears the approaching worker and keeps the other carrier's load")
	_expect(_until(func(): return _stock("wood") == 140), "the other carrier unloads after the mark was revoked")
	_step(20)
	_expect(_stock("wood") == 140 and _node["remaining"] == 60, "saturation does not duplicate deliveries or harvest the canceled remainder")


func _check_restored_delivery() -> void:
	_setup("stone", 0)
	var saved_cell := Vector2i(6, 0)
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		_grid.place(saved_cell + direction, Vector2i.ONE)
	_add_worker("restored", SQUARE, saved_cell)
	var opening: Dictionary = _economy.export_state()
	opening.in_transit = {"stone": 13, "wood": 2}
	_economy.import_state(opening)
	_manager.restore_marked_delivery("restored", {"stone": 13, "wood": 2})
	_step(20)
	_expect(_stock("stone") == 0 and _cargo("restored", "stone") == 13 and _manager.get_worker_snapshot("restored")["cell"] == saved_cell, "restored cargo waits at its saved position while no route reaches the square")
	var saved: Dictionary = _manager.export_worker_logistics("restored")
	_manager.remove_all_workers()
	_add_worker("restored", SQUARE, saved_cell)
	_manager.restore_worker_logistics("restored", JSON.parse_string(JSON.stringify(saved)))
	_grid.remove_at(saved_cell + Vector2i.LEFT)
	_expect(_until(func(): return _stock("stone") == 13), "restored stone walks to the reopened square and unloads")
	_expect(_manager.get_worker_snapshot("restored")["cell"] == SQUARE and _cargo("restored", "stone") == 0, "restored stone credits only at the square and clears its cargo")
	_step(20)
	_expect(_stock("stone") == 13 and _stock("wood") == 2 and _economy.get_total_stock().stone == 13, "a re-saved legacy backpack delivers every resource exactly once")


func _check_construction_and_staffing() -> void:
	_setup("wood", 45)
	var residence: Dictionary = _economy.place_building(51, 0)
	_expect(residence["ok"], "the real economy can register a residence")
	_economy.register_collected_cargo("wood", 20)
	_economy.put_logistics_goods(51, "wood", 20)
	_economy.complete_construction(51)
	var sawmill: Dictionary = _economy.place_building(SAWMILL, 13)
	_expect(sawmill["ok"], "the finished residence unlocks the sawmill")
	_economy.refund({"stone": 10})
	_materials = {}
	_build_progress = 0.0
	_add_worker("builder", SQUARE, SQUARE)
	_mark_source()
	_expect(_until(func(): return _cargo("builder", "wood") > 0), "the worker is away gathering before the construction order")
	var site := Vector2i(0, 4)
	_grid.place(site, Vector2i.ONE)
	_manager.add_construction_task(SAWMILL, site, Vector2i.ONE, self)
	_expect(_until(func(): return not _economy.get_building_snapshot(SAWMILL)["is_constructing"]), "after returning to the square, the worker picks up real stocks and builds without manual reassignment")
	_expect(_materials == {"wood": 20, "stone": 10} and _build_progress >= 0.7, "the sawmill requires both materials and actual construction progress")
	_cancel_mark()
	_economy.refund({"wood": 8})
	_expect(_until(func(): return _economy.get_building_snapshot(SAWMILL)["present_workers"] == 1), "the sawmill fills when the worker is released and local inputs arrive")
	var wood_before: int = _economy.get_building_snapshot(SAWMILL).input_inventory.get("wood", 0)
	_economy.run_production_tick()
	var mill: Dictionary = _economy.get_building_snapshot(SAWMILL)
	_expect(mill.output_inventory.get("plank", 0) == 1 and mill.input_inventory.wood == wood_before - 2 and _stock("plank") == 0, "the restaffed sawmill consumes two local wood and holds the finished plank")


func marked_ids() -> Array:
	return ["source"] if _node["marked"] else []


func get_resource_node(_node_id: String) -> Dictionary:
	return _node


func harvest_marked_resource(_node_id: String, capacity: int) -> Dictionary:
	if not _node["marked"]:
		return {"amount": 0}
	var amount := mini(_node["remaining"], capacity)
	_node["remaining"] -= amount
	# Main cancels claims synchronously while the last carrier is still inside this call.
	if _node["remaining"] == 0:
		_cancel_mark()
	return {"amount": amount, "resource_key": _node["resource_key"], "remaining": _node["remaining"]}


func get_construction_status(placement_id: int) -> Dictionary:
	var needed := {}
	var building: Dictionary = _economy.get_building_snapshot(placement_id)
	for resource in building["build_cost"]:
		var remaining: int = building["build_cost"][resource] - building.materials.get(resource, 0)
		if remaining > 0:
			needed[resource] = remaining
	return {"is_constructing": building["is_constructing"], "materials_needed": needed, "materials_complete": needed.is_empty()}


func advance_building_construction(placement_id: int, delta: float) -> bool:
	if not _economy.get_building_snapshot(placement_id)["is_constructing"]:
		return true
	_build_progress += delta
	if _build_progress < 0.7:
		return false
	_materials = _economy.get_building_snapshot(placement_id).materials.duplicate()
	_economy.complete_construction(placement_id)
	var workers: int = _economy.get_building_snapshot(placement_id)["required_workers"]
	_manager.add_worksite(placement_id, _manager._workers["builder"]["cell"], workers)
	return true


func _cargo(worker_id: String, resource: String) -> int:
	return _manager.get_worker_snapshot(worker_id)["cargo"].get(resource, 0)


func _stock(resource: String) -> int:
	return _economy.get_snapshot()[resource]


func _step(count: int) -> void:
	for _i in count:
		_manager._idle_wander_timer = 0.0
		_manager._process(0.1)


func _until(condition: Callable) -> bool:
	for _i in 300:
		if condition.call():
			return true
		_step(1)
	return condition.call()


func _expect(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		_failures += 1
