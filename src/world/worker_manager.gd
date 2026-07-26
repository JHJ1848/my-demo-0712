extends Node

## Five autonomous workers take staffed worksites, otherwise return to their plaza cells.
const WALK_SPEED_PIXELS_PER_SECOND := 80.0
const CARGO_CAPACITY := 20
const FRUIT_SEARCH_RANGE_CELLS := 48
const GATHER_SECONDS := 0.35
const UNLOAD_SECONDS := 0.1

signal assignments_changed
signal worker_cells_changed(cells: Array)

var _grid
var _economy
var _traffic_tracker
var _road_network
var _fruit_tree_provider
var _workers: Dictionary = {}
var _worksites: Dictionary = {}
var _kitchen_tasks: Dictionary = {} # kitchen placement id -> worker id
var _claimed_fruit_trees: Dictionary = {} # registry id -> worker id
var _claimed_resource_nodes: Dictionary = {} # registry id -> worker id
var _elapsed := 0.0
var _last_road_build_time := -1.0
var _last_highlight_cells: Array[Vector2i] = []


func configure(grid, economy, traffic_tracker, road_network, fruit_tree_provider) -> void:
	_grid = grid
	_economy = economy
	_traffic_tracker = traffic_tracker
	_road_network = road_network
	_fruit_tree_provider = fruit_tree_provider


func register_worker(worker_id: String, sprite: Sprite2D, plaza_cell: Vector2i) -> void:
	_workers[worker_id] = {"sprite": sprite, "plaza_cell": plaza_cell, "cell": plaza_cell, "worksite_id": -1, "road_build_cell": null, "dragging": false, "drag_origin_cell": plaza_cell, "route": [plaza_cell], "route_index": 1, "target_cell": plaza_cell, "task_state": "worksite", "cargo": {}, "kitchen_id": -1, "fruit_tree_id": "", "fruit_tree_cell": plaza_cell, "resource_node_id": "", "resource_node_cell": plaza_cell, "task_ready_at": 0.0}
	sprite.position = _grid.cell_to_world_center(plaza_cell)
	_traffic_tracker.register_worker(worker_id, plaza_cell, _elapsed)
	_refresh_assignments()
	_publish_worker_cells_if_changed()


func add_worksite(placement_id: int, entry_cell: Vector2i, required_workers: int) -> void:
	_worksites[placement_id] = {"entry_cell": entry_cell, "required_workers": required_workers}
	_refresh_assignments()


func remove_worksite(placement_id: int) -> void:
	if _kitchen_tasks.has(placement_id):
		_cancel_kitchen_task(placement_id)
	_worksites.erase(placement_id)
	_refresh_assignments()


func get_worker_count() -> int:
	return _workers.size()


func get_worker_snapshot(worker_id: String) -> Dictionary:
	return _workers.get(worker_id, {}).duplicate(true)


func get_cargo_capacity() -> int:
	return CARGO_CAPACITY


func begin_drag(worker_id: String) -> bool:
	if not _workers.has(worker_id):
		return false
	var worker: Dictionary = _workers[worker_id]
	if worker["dragging"]:
		return false
	# A builder may be repositioned, but its unbuilt road must remain available.
	if worker["road_build_cell"] != null:
		_traffic_tracker.release_candidate(worker["road_build_cell"])
		worker["road_build_cell"] = null
	worker["drag_origin_cell"] = worker["cell"]
	worker["dragging"] = true
	_workers[worker_id] = worker
	return true


func update_drag(worker_id: String, world_position: Vector2) -> void:
	if not _workers.has(worker_id):
		return
	var worker: Dictionary = _workers[worker_id]
	if not worker["dragging"]:
		return
	var sprite: Sprite2D = worker["sprite"]
	sprite.position = world_position


func end_drag(worker_id: String, target_cell: Vector2i) -> Dictionary:
	if not _workers.has(worker_id):
		return {"ok": false, "cell": Vector2i.ZERO}
	var worker: Dictionary = _workers[worker_id]
	if not worker["dragging"]:
		return {"ok": false, "cell": worker["cell"]}
	var accepted: bool = _road_network.has_road(target_cell) or _grid.can_place(target_cell, Vector2i.ONE)
	var settled_cell: Vector2i = target_cell if accepted else worker["drag_origin_cell"]
	worker["cell"] = settled_cell
	worker["dragging"] = false
	var sprite: Sprite2D = worker["sprite"]
	sprite.position = _grid.cell_to_world_center(settled_cell)
	_workers[worker_id] = worker
	_traffic_tracker.set_worker_cell(worker_id, settled_cell)
	_rebuild_route(worker_id)
	_publish_worker_cells_if_changed()
	return {"ok": accepted, "cell": settled_cell}


func cancel_drag(worker_id: String) -> Dictionary:
	if not _workers.has(worker_id):
		return {"ok": false, "cell": Vector2i.ZERO}
	var worker: Dictionary = _workers[worker_id]
	return end_drag(worker_id, worker["drag_origin_cell"])


func refresh_assignments() -> void:
	_refresh_assignments()


func is_walkable_cell(cell: Vector2i) -> bool:
	return _road_network.has_road(cell) or _grid.can_place(cell, Vector2i.ONE)


## Production ticks call this once per starved kitchen. A task reserves one worker and
## one fruit tree until its carried crops are delivered or the worksite disappears.
func request_kitchen_supply(kitchen_id: int) -> bool:
	if _kitchen_tasks.has(kitchen_id) or not _worksites.has(kitchen_id):
		return false
	var worker_id := _available_kitchen_worker(kitchen_id)
	if worker_id.is_empty():
		return false
	var worker: Dictionary = _workers[worker_id]
	var source: Dictionary = _fruit_tree_provider.find_nearest_fruit_tree(worker["cell"], FRUIT_SEARCH_RANGE_CELLS, _claimed_fruit_trees)
	if source.is_empty():
		return false
	worker["task_state"] = "to_resource"
	worker["kitchen_id"] = kitchen_id
	worker["fruit_tree_id"] = source["id"]
	worker["fruit_tree_cell"] = source["cell"]
	worker["task_ready_at"] = 0.0
	_workers[worker_id] = worker
	_kitchen_tasks[kitchen_id] = worker_id
	_claimed_fruit_trees[source["id"]] = worker_id
	_rebuild_route(worker_id)
	return true


## Marking a source or finishing a delivery invokes this discrete assignment pass; it never scans per frame.
func assign_marked_resource_tasks() -> int:
	var assigned := 0
	while true:
		var worker_id := _available_resource_worker()
		if worker_id.is_empty():
			return assigned
		var worker: Dictionary = _workers[worker_id]
		var source: Dictionary = _fruit_tree_provider.find_nearest_marked_resource(worker["cell"], _claimed_resource_nodes)
		if source.is_empty():
			return assigned
		worker["task_state"] = "to_marked_resource"
		worker["resource_node_id"] = source["id"]
		worker["resource_node_cell"] = source["cell"]
		worker["task_ready_at"] = 0.0
		_workers[worker_id] = worker
		_claimed_resource_nodes[source["id"]] = worker_id
		_rebuild_route(worker_id)
		assigned += 1
	return assigned


func _process(delta: float) -> void:
	_elapsed += delta
	_assign_ready_road_builder()
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker["dragging"]:
			continue
		_advance_kitchen_task(worker_id)
		_advance_marked_resource_task(worker_id)
		worker = _workers[worker_id]
		if worker["road_build_cell"] != null and worker["cell"] == worker["road_build_cell"]:
			_complete_road_build(worker_id, worker)
			continue
		var route: Array = worker["route"]
		var route_index: int = worker["route_index"]
		if route_index >= route.size():
			continue
		var next_cell: Vector2i = route[route_index]
		var target: Vector2 = _grid.cell_to_world_center(next_cell)
		var sprite: Sprite2D = worker["sprite"]
		sprite.position = sprite.position.move_toward(target, WALK_SPEED_PIXELS_PER_SECOND * delta)
		if sprite.position == target:
			worker["cell"] = next_cell
			worker["route_index"] = route_index + 1
			_workers[worker_id] = worker
			_traffic_tracker.record_arrival(worker_id, next_cell, _elapsed, _grid.can_place(next_cell, Vector2i.ONE))
			if worker["road_build_cell"] != null and next_cell == worker["road_build_cell"]:
				_complete_road_build(worker_id, worker)
			elif worker.get("task_state", "worksite") == "to_resource" and next_cell == worker["target_cell"]:
				worker = _workers[worker_id]
				worker["task_state"] = "gathering"
				worker["task_ready_at"] = _elapsed + GATHER_SECONDS
				_workers[worker_id] = worker
			elif worker.get("task_state", "worksite") == "to_marked_resource" and next_cell == worker["target_cell"]:
				worker = _workers[worker_id]
				worker["task_state"] = "gathering_marked_resource"
				worker["task_ready_at"] = _elapsed + GATHER_SECONDS
				_workers[worker_id] = worker
			elif worker.get("task_state", "worksite") == "returning" and next_cell == worker["target_cell"]:
				_unload_kitchen_crop(worker_id)
			elif worker.get("task_state", "worksite") == "returning_marked_resource" and next_cell == worker["target_cell"]:
				_unload_marked_resource(worker_id)
	_publish_worker_cells_if_changed()


func get_highlight_cells() -> Array[Vector2i]:
	return _last_highlight_cells.duplicate()


## Use the live sprite position: a moving role lights the diamond it currently occupies.
func _publish_worker_cells_if_changed() -> void:
	var unique_cells := {}
	for worker_id in _workers:
		var sprite: Sprite2D = _workers[worker_id]["sprite"]
		unique_cells[_grid.world_to_cell(sprite.global_position)] = true
	var cells: Array[Vector2i] = []
	for cell in unique_cells:
		cells.append(cell)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	if cells == _last_highlight_cells:
		return
	_last_highlight_cells = cells
	worker_cells_changed.emit(_last_highlight_cells)


func _refresh_assignments() -> void:
	var available_workers: Array = []
	var retained_workers := {}
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		var kitchen_id: int = int(worker.get("kitchen_id", -1))
		if worker.get("task_state", "worksite") != "worksite":
			if _worksites.has(kitchen_id):
				retained_workers[worker_id] = kitchen_id
			else:
				worker["worksite_id"] = -1
				_workers[worker_id] = worker
		else:
			worker["worksite_id"] = -1
			_workers[worker_id] = worker
			available_workers.append(worker_id)
	for placement_id in _worksites:
		var worksite: Dictionary = _worksites[placement_id]
		# The fixed entry may later be occupied; it then has no active staff or route.
		if not is_walkable_cell(worksite["entry_cell"]):
			_economy.set_assigned_workers(placement_id, 0)
			continue
		var assigned := 0
		for worker_id in retained_workers:
			if retained_workers[worker_id] == placement_id:
				var retained_worker: Dictionary = _workers[worker_id]
				retained_worker["worksite_id"] = placement_id
				_workers[worker_id] = retained_worker
				assigned += 1
		for _slot in int(worksite["required_workers"]):
			if assigned >= int(worksite["required_workers"]) or available_workers.is_empty():
				break
			var worker_id: String = available_workers.pop_front()
			_workers[worker_id]["worksite_id"] = placement_id
			assigned += 1
		_economy.set_assigned_workers(placement_id, assigned)
	for worker_id in available_workers:
		_workers[worker_id]["worksite_id"] = -1
	for worker_id in _workers:
		_rebuild_route(worker_id)
	assignments_changed.emit()


func _target_cell(worker: Dictionary) -> Vector2i:
	if worker["road_build_cell"] != null:
		return worker["road_build_cell"]
	if worker.get("task_state", "worksite") == "to_resource" or worker.get("task_state", "worksite") == "gathering":
		return worker["fruit_tree_cell"]
	if worker.get("task_state", "worksite") == "to_marked_resource" or worker.get("task_state", "worksite") == "gathering_marked_resource":
		return worker["resource_node_cell"]
	if worker.get("task_state", "worksite") == "returning_marked_resource":
		return worker["plaza_cell"]
	var worksite_id: int = worker["worksite_id"]
	if worksite_id >= 0 and _worksites.has(worksite_id):
		return _worksites[worksite_id]["entry_cell"]
	return worker["plaza_cell"]


func _rebuild_route(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	var target: Vector2i = _target_cell(worker)
	worker["target_cell"] = target
	worker["route"] = _find_route(worker["cell"], target)
	worker["route_index"] = 1
	_workers[worker_id] = worker


## Route cells include the worker's current cell and always end at its assigned target.
func _find_route(current: Vector2i, target: Vector2i) -> Array[Vector2i]:
	if current == target or not _grid.is_footprint_in_bounds(target, Vector2i.ONE) or not is_walkable_cell(target):
		return [current]
	var queue: Array[Vector2i] = [current]
	var previous: Dictionary = {}
	var directions: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not queue.is_empty() and previous.size() < 90000:
		var cell: Vector2i = queue.pop_front()
		for roads_first in [true, false]:
			for direction in directions:
				var next := cell + direction
				if not _grid.is_footprint_in_bounds(next, Vector2i.ONE):
					continue
				if previous.has(next) or _road_network.has_road(next) != roads_first:
					continue
				if not is_walkable_cell(next):
					continue
				previous[next] = cell
				if next == target:
					var route: Array[Vector2i] = [target]
					var step: Vector2i = target
					while step != current:
						step = previous[step]
						route.push_front(step)
					return route
				queue.append(next)
	return [current]


func _available_kitchen_worker(kitchen_id: int) -> String:
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker["worksite_id"] == kitchen_id and not worker["dragging"] and worker["road_build_cell"] == null \
				and worker.get("task_state", "worksite") == "worksite" and worker.get("cargo", {}).is_empty():
			return worker_id
	return ""


func _available_resource_worker() -> String:
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker["worksite_id"] == -1 and not worker["dragging"] and worker["road_build_cell"] == null \
				and worker.get("task_state", "worksite") == "worksite" and worker.get("cargo", {}).is_empty():
			return worker_id
	return ""


func _advance_kitchen_task(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	if worker.get("task_state", "worksite") == "gathering" and _elapsed >= float(worker["task_ready_at"]):
		var harvest: Dictionary = _fruit_tree_provider.harvest_fruit_crop(worker["fruit_tree_id"], CARGO_CAPACITY)
		var amount: int = int(harvest.get("amount", 0))
		if amount <= 0:
			_finish_kitchen_task(worker_id)
			return
		worker["cargo"] = {"crop": amount}
		worker["task_state"] = "returning"
		worker["task_ready_at"] = 0.0
		_workers[worker_id] = worker
		_rebuild_route(worker_id)
		return
	if worker.get("task_state", "worksite") == "unloading" and _elapsed >= float(worker["task_ready_at"]):
		_finish_kitchen_task(worker_id)


func _advance_marked_resource_task(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	if worker.get("task_state", "worksite") != "gathering_marked_resource" or _elapsed < float(worker["task_ready_at"]):
		return
	var harvest: Dictionary = _fruit_tree_provider.harvest_marked_resource(worker["resource_node_id"], CARGO_CAPACITY)
	var amount: int = int(harvest.get("amount", 0))
	if amount <= 0:
		_finish_marked_resource_task(worker_id)
		return
	worker["cargo"] = {str(harvest["resource_key"]): amount}
	worker["task_state"] = "returning_marked_resource"
	worker["task_ready_at"] = 0.0
	_workers[worker_id] = worker
	_rebuild_route(worker_id)


func _unload_kitchen_crop(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	var amount: int = int(worker.get("cargo", {}).get("crop", 0))
	var delivery: Dictionary = _economy.deposit_kitchen_crop(int(worker["kitchen_id"]), amount)
	if not delivery["ok"]:
		return
	worker["cargo"] = {}
	worker["task_state"] = "unloading"
	worker["task_ready_at"] = _elapsed + UNLOAD_SECONDS
	_workers[worker_id] = worker


func _unload_marked_resource(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	_economy.refund(worker.get("cargo", {}))
	_finish_marked_resource_task(worker_id)


func _finish_marked_resource_task(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	var resource_node_id := str(worker.get("resource_node_id", ""))
	if not resource_node_id.is_empty():
		_claimed_resource_nodes.erase(resource_node_id)
	worker["task_state"] = "worksite"
	worker["cargo"] = {}
	worker["resource_node_id"] = ""
	worker["task_ready_at"] = 0.0
	_workers[worker_id] = worker
	_rebuild_route(worker_id)
	assign_marked_resource_tasks()


func _finish_kitchen_task(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	var kitchen_id: int = int(worker.get("kitchen_id", -1))
	var tree_id: String = str(worker.get("fruit_tree_id", ""))
	if kitchen_id >= 0:
		_kitchen_tasks.erase(kitchen_id)
	if not tree_id.is_empty():
		_claimed_fruit_trees.erase(tree_id)
	worker["task_state"] = "worksite"
	worker["cargo"] = {}
	worker["kitchen_id"] = -1
	worker["fruit_tree_id"] = ""
	worker["task_ready_at"] = 0.0
	_workers[worker_id] = worker
	_rebuild_route(worker_id)


func _cancel_kitchen_task(kitchen_id: int) -> void:
	var worker_id: String = str(_kitchen_tasks.get(kitchen_id, ""))
	if worker_id.is_empty() or not _workers.has(worker_id):
		_kitchen_tasks.erase(kitchen_id)
		return
	var worker: Dictionary = _workers[worker_id]
	var cargo: int = int(worker.get("cargo", {}).get("crop", 0))
	if cargo > 0:
		if not _fruit_tree_provider.return_fruit_crop(str(worker["fruit_tree_id"]), cargo):
			# Cancellation after the source has been cleared must preserve harvested crop.
			# Normal gathering, transport, and unloading never use the global ledger.
			_economy.refund({"crop": cargo})
	_finish_kitchen_task(worker_id)


func _assign_ready_road_builder() -> void:
	if _elapsed - _last_road_build_time < 1.0:
		return
	var result: Dictionary = _traffic_tracker.get_ready_candidate(_elapsed)
	if not result["ready"]:
		return
	var cell: Vector2i = result["cell"]
	if not _grid.can_place(cell, Vector2i.ONE) or _road_network.has_road(cell):
		_traffic_tracker.discard_candidate(cell)
		return
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if not worker["dragging"] and worker["worksite_id"] == -1 and worker["road_build_cell"] == null and worker.get("task_state", "worksite") == "worksite":
			worker["road_build_cell"] = cell
			_workers[worker_id] = worker
			_traffic_tracker.claim_candidate(cell)
			_rebuild_route(worker_id)
			return


func _complete_road_build(worker_id: String, worker: Dictionary) -> void:
	if _elapsed - _last_road_build_time < 1.0:
		return
	var cell: Vector2i = worker["road_build_cell"]
	if _grid.can_place(cell, Vector2i.ONE) and not _road_network.has_road(cell):
		_road_network.place_road(cell)
		_last_road_build_time = _elapsed
	worker["road_build_cell"] = null
	_workers[worker_id] = worker
	_rebuild_route(worker_id)
