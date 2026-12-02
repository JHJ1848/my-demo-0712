extends Node

## Five autonomous workers take staffed worksites, otherwise return to their plaza cells.
const WALK_SPEED_PIXELS_PER_SECOND := 80.0
const STRIDE_RATE_SCALE := 1.75
const WALK_ANIM_FPS := 8.0 * STRIDE_RATE_SCALE
const RUN_REFERENCE_SPEED := 160.0
const RUN_ANIM_FPS := 60.0 * STRIDE_RATE_SCALE
const RUN_FRAME_COUNT := 38
const RUN_FRAME_SIZE := Vector2(72, 84)
const RUN_PIVOT := Vector2(36, 69.07)
const RoadTrafficTrackerClass := preload("res://src/world/road_traffic_tracker.gd")
const CARGO_CAPACITY := 20
const FRUIT_SEARCH_RANGE_CELLS := 48
const GATHER_SECONDS := 0.35
const UNLOAD_SECONDS := 0.1
const FOOD_PRIORITY_STOCK := 30
const UNREACHABLE_TASK_SECONDS := 5.0

signal assignments_changed
signal worker_cells_changed(cells: Array)
signal road_built(cell: Vector2i) # 工人修路落成后广播，供 main 侧登记世界元素注册表

var _grid
var _economy
var _traffic_tracker
var _road_network
var _fruit_tree_provider
var _task_scheduler
var _auto_gather: AutoGatherCoordinator
var _workers: Dictionary = {}
var _worksites: Dictionary = {}
var _kitchen_tasks: Dictionary = {} # kitchen placement id -> worker id
var _claimed_fruit_trees: Dictionary = {} # registry id -> worker id
var _claimed_resource_nodes: Dictionary = {} # registry id -> Array[worker_id]
var _pending_construction_tasks: Dictionary = {} # placement_id -> {placement_id, cell, provider}
var _claimed_construction_sites: Dictionary = {} # placement_id -> worker_id
var _claimed_material_haulers: Dictionary = {} # placement_id -> worker_id
var _animation_foot_offsets: Dictionary = {} # texture resource path -> cached bottom-foot offset
var _route_cache: Dictionary = {} # Vector4i(start, target) -> route
var _route_cache_revision := -1
var _elapsed := 0.0
var _last_road_build_time := -1.0
var _last_highlight_cells: Array[Vector2i] = []
var _worksite_auto_assign_cooldowns: Dictionary = {}
var _construction_material_cooldowns: Dictionary = {}
var _unreachable_target_cooldowns: Dictionary = {} # task_id -> cooldown_end_time，不可达目标冷却
var _starved_worksites: Dictionary = {} # placement_id -> true，缺料工位状态跟踪
var _last_synced_presence: Dictionary = {} # placement_id -> Vector2i(assigned, present)，工位在岗状态缓存降耗

# 延迟派遣：标记变化只设脏位，由 _process 定时轮询实际派遣，避免单帧大量计算导致卡顿
var _dispatch_pending: bool = false
var _dispatch_timer: float = 0.0
const DISPATCH_INTERVAL: float = 0.5 # 每 0.5 秒处理一轮派遣
# 工人工作站位垂直比例：贴图可见区域中心靠下，整体自顶向下 2/3 处（距底边 1/3）
const WORK_SPOT_VERTICAL_RATIO := 2.0 / 3.0
var _building_sprite_cache: Dictionary = {} # placement_id -> Sprite2D
var _decoration_sprite_cache: Dictionary = {} # registry_id -> Sprite2D
# 生产饱和滞回（与 main.gd AUTO_GATHER_LOW/HIGH_STOCK 同一数值语言）：
# 产出资源库存 >= HIGH 视为饱和——工位停止自动补员、在岗工人自行离岗；库存 < LOW 才恢复。
const PRODUCTION_SATURATION_LOW := 30
const PRODUCTION_SATURATION_HIGH := 120
var _saturated_resources: Dictionary = {} # resource_key -> true（滞回状态，见 _update_resource_saturation）
const IDLE_WANDER_INTERVAL: float = 5.0 # 每 5 秒选取一名空闲工人游走与发言
const IDLE_WANDER_RADIUS_CELLS := 10
var _idle_wander_timer: float = 0.0
var _town_square_center_provider: Callable
var _worker_render_z_index_provider: Callable

const CHATTER_MESSAGES: Array[String] = [
	"今天小镇天气不错呢！",
	"听说附近发现了新的矿脉？",
	"这路走着挺顺脚的！",
	"休息会儿，等会继续干活。",
	"去看看到底有什么新差事……",
	"感觉咱们小镇越来越热闹了！",
	"不知道厨房今天做啥好吃的？",
	"干劲满满，为了小镇建设！",
	"今天收益不错，辛苦也值了！",
	"这路走起来确实快不少！",
	"擦擦汗，继续加油工作！",
	"得空到处转转，看看镇子里的新变化。",
	"矿山那边好像挺忙碌的。",
	"咱们小镇的发展真是越来越好了！",
	"等忙完了，去广场散散步。",
]


func configure(grid, economy, traffic_tracker, road_network, fruit_tree_provider, town_square_center_provider: Callable = Callable(), worker_render_z_index_provider: Callable = Callable()) -> void:
	_grid = grid
	_economy = economy
	_traffic_tracker = traffic_tracker
	_road_network = road_network
	_fruit_tree_provider = fruit_tree_provider
	_town_square_center_provider = town_square_center_provider
	_worker_render_z_index_provider = worker_render_z_index_provider
	_task_scheduler = load("res://src/world/task_scheduler.gd").new()


func set_auto_gather_coordinator(coordinator: AutoGatherCoordinator) -> void:
	_auto_gather = coordinator


## Main owns the universal grid-depth policy; visual anchoring never changes this logical-cell decision.
func _apply_worker_render_depth(sprite: Sprite2D, cell: Vector2i) -> void:
	sprite.z_index = int(_worker_render_z_index_provider.call(cell)) if _worker_render_z_index_provider.is_valid() else 0


func register_worker(worker_id: String, sprite: Sprite2D, plaza_cell: Vector2i, display_name: String = "", initial_cell: Vector2i = Vector2i(999999, 999999)) -> void:
	_cache_animation_frame_foot_offsets(sprite)
	# 预留协作坐标：若传入有效初始坐标则使用 initial_cell，未传入则保持原行为使用 plaza_cell
	var spawn_cell: Vector2i = initial_cell if initial_cell != Vector2i(999999, 999999) else plaza_cell
	_workers[worker_id] = {"sprite": sprite, "plaza_cell": plaza_cell, "cell": spawn_cell, "worksite_id": -1, "dragging": false, "drag_origin_cell": spawn_cell, "route": [spawn_cell], "route_index": 1, "target_cell": spawn_cell, "task_state": "worksite", "cargo": {}, "kitchen_id": -1, "fruit_tree_id": "", "fruit_tree_cell": plaza_cell, "resource_node_id": "", "resource_node_cell": plaza_cell, "construction_placement_id": -1, "construction_site_cell": plaza_cell, "construction_provider": null, "task_ready_at": 0.0, "display_name": display_name}
	_set_standing_frame(_workers[worker_id])
	sprite.position = _grid.cell_to_world_center(spawn_cell)
	_apply_worker_render_depth(sprite, spawn_cell)
	_traffic_tracker.register_worker(worker_id, spawn_cell, _elapsed)
	_refresh_assignments()
	_publish_worker_cells_if_changed()


func add_worksite(placement_id: int, entry_cell: Vector2i, required_workers: int) -> void:
	_worksites[placement_id] = {"entry_cell": entry_cell, "required_workers": required_workers}
	_refresh_assignments()


## 存档导出：工位为几何+人数，运行时任务状态（运输/认领）跨会话不保留。
func export_state() -> Dictionary:
	var worksites: Dictionary = {}
	for placement_id in _worksites:
		var worksite: Dictionary = _worksites[placement_id]
		worksites[str(placement_id)] = {
			"entry_cell": [worksite["entry_cell"].x, worksite["entry_cell"].y],
			"required_workers": worksite["required_workers"],
		}
	return {"worksites": worksites, "traffic": _traffic_tracker.export_state()}


## 存档导入：建筑与道路恢复完成后调用，placement id 与落盘时一致（main 侧 place_with_id 保证）。
func import_state(state: Dictionary) -> void:
	for id_key in state.get("worksites", {}):
		var worksite: Dictionary = state["worksites"][id_key]
		var entry: Array = worksite["entry_cell"]
		_worksites[int(id_key)] = {"entry_cell": Vector2i(int(entry[0]), int(entry[1])), "required_workers": int(worksite["required_workers"])}
	_traffic_tracker.import_state(state.get("traffic", {}))
	_refresh_assignments()


## 恢复流程重建世界前清空全部工人（含精灵）；新开局不受调用。
func remove_all_workers() -> void:
	for worker_id in _workers:
		var sprite: Sprite2D = _workers[worker_id]["sprite"]
		if is_instance_valid(sprite):
			sprite.queue_free()
	_workers.clear()
	_kitchen_tasks.clear()
	_claimed_fruit_trees.clear()
	_claimed_resource_nodes.clear()
	_building_sprite_cache.clear()
	_decoration_sprite_cache.clear()
	_publish_worker_cells_if_changed()


func remove_worksite(placement_id: int) -> void:
	if _kitchen_tasks.has(placement_id):
		_cancel_kitchen_task(placement_id)
	_worksites.erase(placement_id)
	_building_sprite_cache.erase(placement_id)
	_last_synced_presence.erase(placement_id)
	_starved_worksites.erase(placement_id)
	cancel_construction_task(placement_id)
	_refresh_assignments()


## 工位位置迁移接口：原地更新入口与人数需求，重构关联工人路径
func relocate_worksite(placement_id: int, new_entry_cell: Vector2i, required_workers: int = -1) -> void:
	if not _worksites.has(placement_id):
		return
	_worksites[placement_id]["entry_cell"] = new_entry_cell
	if required_workers > 0:
		_worksites[placement_id]["required_workers"] = required_workers
	if not is_walkable_cell(new_entry_cell):
		_refresh_assignments()
		return
	for worker_id in _workers:
		var w: Dictionary = _workers[worker_id]
		if int(w.get("worksite_id", -1)) == placement_id or int(w.get("kitchen_id", -1)) == placement_id:
			_rebuild_route(worker_id)


func cancel_construction_task(placement_id: int) -> void:
	_task_scheduler.cancel_task("construct_" + str(placement_id))
	_pending_construction_tasks.erase(placement_id)
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker.get("construction_placement_id", -1) == placement_id:
			if worker.get("task_state", "") in ["to_material_pickup", "to_construction_delivery"]:
				_finish_material_hauling(worker_id)
			elif worker.get("task_state", "") in ["to_construction", "constructing_building"]:
				_finish_construction_task(worker_id)


## 按登记顺序返回工人 ID，可供存档及监视面板遍历。
func get_worker_ids() -> Array:
	return _workers.keys()


func get_worker_count() -> int:
	return _workers.size()


func get_worker_snapshot(worker_id: String, include_route: bool = true) -> Dictionary:
	var worker: Dictionary = _workers.get(worker_id, {})
	if worker.is_empty():
		return {}
	var snapshot := worker.duplicate()
	if not include_route:
		snapshot.erase("route")
	var worksite: Dictionary = _worksites.get(worker["worksite_id"], {})
	snapshot["at_worksite"] = worker["task_state"] == "worksite" and not worker["dragging"] and worker["cell"] == worksite.get("entry_cell")
	return snapshot.duplicate(true)


func get_cargo_capacity() -> int:
	return CARGO_CAPACITY


func begin_drag(worker_id: String) -> bool:
	if not _workers.has(worker_id):
		return false
	var worker: Dictionary = _workers[worker_id]
	if worker["dragging"]:
		return false
	worker["drag_origin_cell"] = worker["cell"]
	worker["dragging"] = true
	var sprite: Sprite2D = worker["sprite"]
	_set_standing_frame(worker)
	var ghost := Sprite2D.new()
	ghost.texture = sprite.texture
	ghost.hframes = sprite.hframes
	ghost.vframes = sprite.vframes
	ghost.frame = sprite.frame
	ghost.scale = sprite.scale
	ghost.offset = sprite.offset
	ghost.flip_h = sprite.flip_h
	ghost.flip_v = sprite.flip_v
	ghost.modulate.a = 0.5
	ghost.z_index = 4000
	ghost.z_as_relative = false
	if is_instance_valid(sprite.get_parent()):
		sprite.get_parent().add_child(ghost)
	worker["drag_ghost"] = ghost
	_workers[worker_id] = worker
	return true


func update_drag(worker_id: String, world_position: Vector2) -> void:
	if not _workers.has(worker_id):
		return
	var worker: Dictionary = _workers[worker_id]
	if not worker["dragging"]:
		return
	var ghost: Sprite2D = worker.get("drag_ghost")
	if is_instance_valid(ghost):
		ghost.position = world_position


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
	var ghost: Sprite2D = worker.get("drag_ghost")
	if is_instance_valid(ghost):
		ghost.queue_free()
	worker.erase("drag_ghost")
	_apply_worker_render_depth(sprite, settled_cell)
	_set_standing_frame(worker)
	_workers[worker_id] = worker
	_traffic_tracker.set_worker_cell(worker_id, settled_cell)
	_rebuild_route(worker_id)
	_publish_worker_cells_if_changed()
	mark_dispatch_pending()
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


func _can_enter_cell(worker_id: String, next_cell: Vector2i) -> bool:
	var worker: Dictionary = _workers[worker_id]
	var stopping_at_worksite: bool = worker["task_state"] == "worksite" and worker["worksite_id"] >= 0 and next_cell == worker["target_cell"]
	for other_id in _workers:
		if other_id == worker_id:
			continue
		var other: Dictionary = _workers[other_id]
		if other.get("dragging", false):
			continue
		var other_route: Array = other.get("route", [])
		var other_index: int = int(other.get("route_index", 0))
		var other_has_next: bool = other_index < other_route.size()
		var other_next: Vector2i = other_route[other_index] if other_has_next else other["cell"]
		# Stable id ordering resolves two agents choosing the same next cell this tick.
		if other_has_next and other_next == next_cell and worker_id > str(other_id):
			return false
		if stopping_at_worksite and not other_has_next and other["cell"] == next_cell and other["task_state"] == "worksite" and other["worksite_id"] >= 0:
			return false
	return true


func request_kitchen_supply(kitchen_id: int) -> bool:
	if _kitchen_tasks.has(kitchen_id) or not _worksites.has(kitchen_id) or not _is_finished_kitchen(_economy.get_building_snapshot(kitchen_id)):
		return false
	_task_scheduler.queue_task("supply_" + str(kitchen_id), "supply", str(kitchen_id), 1)
	_kitchen_tasks[kitchen_id] = "" # 占位，避免重复请求
	mark_dispatch_pending()
	return true


## 外部调用入口（main.gd 标记变更后调用，不立即派遣）
func mark_dispatch_pending() -> void:
	_dispatch_pending = true


func add_construction_task(placement_id: int, cell: Vector2i, size: Vector2i, provider: Object) -> void:
	_pending_construction_tasks[placement_id] = {
		"placement_id": placement_id,
		"cell": cell,
		"size": size,
		"provider": provider
	}
	_task_scheduler.queue_task("construct_" + str(placement_id), "construct_haul", str(placement_id), 2, _pending_construction_tasks[placement_id])
	mark_dispatch_pending()


func _process(delta: float) -> void:
	_elapsed += delta
	# 定时轮询派遣：使用 TaskScheduler
	_dispatch_timer += delta
	if _dispatch_timer >= DISPATCH_INTERVAL:
		_dispatch_timer = 0.0
		_refresh_road_traffic()
		# 饱和与缺料状态周期重估：库存被消耗解除饱和或新进账解除缺料时，自动触发工位补员
		var sat_changed := _update_resource_saturation()
		var starved_changed := _update_input_starvation()
		if sat_changed or starved_changed:
			_refresh_assignments()
		# 保持唤醒泵送：只要有待建工地或调度队列有任务，周期复评派单
		if not _pending_construction_tasks.is_empty() or not _task_scheduler.get_all_tasks().is_empty():
			_dispatch_pending = true
		if _dispatch_pending or int(_economy.get_snapshot().get("food", 0)) < FOOD_PRIORITY_STOCK:
			_dispatch_pending = false
			_run_task_scheduler()
		
	var needs_reassignment := false

	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker["dragging"]:
			continue
			
		var worksite_id: int = worker.get("worksite_id", -1)
		if worksite_id >= 0 and worker.get("task_state", "worksite") == "worksite" and (worker.get("cargo", {}) as Dictionary).is_empty():
			var building_snapshot = _economy.get_building_snapshot(worksite_id)
			var resource_snapshot = _economy.get_snapshot()
			var at_entry: bool = _worksites.has(worksite_id) and worker["cell"] == _worksites[worksite_id]["entry_cell"]
			# 产出饱和视同停产：在岗工人面对饱和产出白站 10 秒后自行离岗，饱和期间不再自动回填
			var saturated: bool = not building_snapshot.is_empty() and _is_output_saturated(building_snapshot)
			# 缺料停产：原料不足无法生产，仅在站定门口后计时，白站 3 秒快速离岗回广场，优先去采集原料或修建筑
			var starved: bool = at_entry and _is_worksite_input_starved(worksite_id, building_snapshot, resource_snapshot)
			# 赴岗防早退：仅当工人抵达工位入口站定后，建筑未运转才算停产干站；赶路途中不计入停产闲置（彻底根治赴岗半路超时折返）
			# 低粮厨房保留厨工等候果实，避免缺果时反复离岗再补员。
			var waiting_for_kitchen_supply: bool = _is_finished_kitchen(building_snapshot) and int(resource_snapshot.get("food", 0)) < FOOD_PRIORITY_STOCK
			var halted: bool = at_entry and not waiting_for_kitchen_supply and (not building_snapshot.is_empty() and not building_snapshot.get("is_operational", false))
			if halted or saturated or starved:
				worker["worksite_idle_time"] = float(worker.get("worksite_idle_time", 0.0)) + delta
				var idle_limit: float = 3.0 if starved else 10.0
				if worker["worksite_idle_time"] >= idle_limit:
					worker["worksite_idle_time"] = 0.0
					worker["preferred_worksite_id"] = -1
					_worksite_auto_assign_cooldowns[worksite_id] = _elapsed + 15.0
					needs_reassignment = true
					var bubble_text := "产出堆满了，先回广场咯。" if saturated else ("缺少原料，先去干别的活咯。" if starved else "岗位没活，回广场咯。")
					_show_chat_bubble(worker["sprite"], bubble_text)
			else:
				worker["worksite_idle_time"] = 0.0
		else:
			worker["worksite_idle_time"] = 0.0
		_workers[worker_id] = worker

		_advance_kitchen_task(worker_id)
		_advance_marked_resource_task(worker_id)
		_advance_construction_task(worker_id, delta)
		
		var active_sprite: Sprite2D = worker["sprite"]
		if is_instance_valid(active_sprite):
			_update_chat_bubble(active_sprite, delta)
			
		worker = _workers[worker_id]
		var route: Array = worker["route"]
		var route_index: int = worker["route_index"]
		if route_index >= route.size():
			if worker.get("task_state", "") == "idle_wander":
				worker["task_state"] = "worksite"
				_workers[worker_id] = worker
				mark_dispatch_pending()
			# Unloading finishes on its own timer after the last route cell.
			elif worker.get("task_state", "") not in ["worksite", "gathering", "gathering_marked_resource", "constructing_building", "unloading"]:
				# Target unreachable or route exhausted prematurely. Abort task gracefully.
				var state: String = worker.get("task_state", "")
				if state in ["to_material_pickup", "to_construction_delivery"]:
					_finish_material_hauling(worker_id)
				elif state == "to_marked_resource":
					_finish_marked_resource_task(worker_id)
				elif state == "to_resource":
					_finish_kitchen_task(worker_id)
				elif state == "to_construction":
					_finish_construction_task(worker_id)
				elif state == "returning":
					_cancel_kitchen_task(int(worker.get("kitchen_id", -1)))
				elif state == "returning_marked_resource":
					_unload_marked_resource(worker_id)
				else:
					worker["task_state"] = "worksite"
					_workers[worker_id] = worker
			worker = _workers[worker_id]
			if int(worker.get("route_index", 0)) >= (worker.get("route", []) as Array).size():
				_update_resting_visual_position(worker_id, worker, delta)
			continue
		var next_cell: Vector2i = route[route_index]
		if not _can_enter_cell(worker_id, next_cell):
			_set_standing_frame(worker)
			continue
		var target: Vector2 = _grid.cell_to_world_center(next_cell)
		var sprite: Sprite2D = worker["sprite"]
		
		# 出发格的成熟度只决定原有移动速度；画面根据工人脚下的路面切换。
		var departure_cell: Vector2i = worker["cell"]
		var walk_multiplier: float = 1.0 + _road_network.get_road_maturity(departure_cell)
		_move_worker_toward(worker, target, WALK_SPEED_PIXELS_PER_SECOND * walk_multiplier * delta)
		_workers[worker_id] = worker
		if sprite.position == target:
			worker["cell"] = next_cell
			worker["route_index"] = route_index + 1
			_workers[worker_id] = worker
			_apply_worker_render_depth(sprite, next_cell)
			if next_cell != departure_cell:
				_record_road_step(worker_id, next_cell)
			
			if worker.get("task_state", "worksite") == "to_resource" and next_cell == worker["target_cell"]:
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
			elif worker.get("task_state", "worksite") in ["to_material_pickup", "to_construction_delivery", "to_construction", "constructing_building"] and next_cell == worker["target_cell"]:
				_advance_construction_task(worker_id, 0.0)
				
	if needs_reassignment:
		_refresh_assignments()
		
	# 每 5 秒抽取一名空闲工人游走 1~3 格，并冒出聊天气泡
	_idle_wander_timer += delta
	if _idle_wander_timer >= IDLE_WANDER_INTERVAL:
		_idle_wander_timer = 0.0
		_trigger_random_idle_wander_and_chat()
		
	_sync_all_worksite_presence()
	_publish_worker_cells_if_changed()


func _record_road_step(worker_id: String, cell: Vector2i) -> void:
	var is_empty: bool = _grid.can_place(cell, Vector2i.ONE)
	var traffic: int = _traffic_tracker.record_arrival(worker_id, cell, _elapsed, is_empty)
	if not is_empty:
		return
	if traffic < RoadTrafficTrackerClass.TARGET_TRAFFIC:
		_road_network.update_road_overlay(cell, traffic)
	elif _road_network.place_road(cell):
		_traffic_tracker.clear_cell_traffic(cell)
		road_built.emit(cell)


## Refresh only cells with live road traffic, including when workers stop moving.
func _refresh_road_traffic() -> void:
	for cell in _traffic_tracker.get_traffic_cells():
		if not _grid.can_place(cell, Vector2i.ONE):
			_traffic_tracker.clear_cell_traffic(cell)
			_road_network.remove_road_overlay(cell)
		else:
			_road_network.update_road_overlay(cell, _traffic_tracker.get_traffic_in_window(cell, _elapsed))

func _sync_all_worksite_presence() -> void:
	for placement_id in _worksites:
		var worksite: Dictionary = _worksites[placement_id]
		var assigned := 0
		var present := 0
		var entry_cell: Vector2i = worksite["entry_cell"]
		for worker_id in _workers:
			var w: Dictionary = _workers[worker_id]
			if w.get("worksite_id", -1) == placement_id:
				assigned += 1
				if w["cell"] == entry_cell:
					present += 1
		var state_vec := Vector2i(assigned, present)
		if _last_synced_presence.get(placement_id, Vector2i(-1, -1)) != state_vec:
			_last_synced_presence[placement_id] = state_vec
			_economy.set_assigned_workers(placement_id, assigned, present)

## 路线移动、工位贴近和归位共用脚下地块；正式道路及仍有效的泥径都跑步。
func _move_worker_toward(worker: Dictionary, target: Vector2, max_distance: float) -> void:
	var sprite: Sprite2D = worker["sprite"]
	var previous := sprite.position
	sprite.position = previous.move_toward(target, max_distance)
	var direction := sprite.position - previous
	var distance := direction.length()
	if distance == 0.0:
		_set_standing_frame(worker)
		return
	# 用实际位移折算基准速度下的动画时间，短尾段按实走距离累计。
	worker["last_move_direction"] = direction
	var cell: Vector2i = _grid.world_to_cell(sprite.position)
	if sprite.has_meta("run_frame") and (_road_network.has_road(cell) or _road_network.get_road_maturity(cell) > 0.0):
		var run_time: float = worker.get("run_animation_time", 0.0) + distance / RUN_REFERENCE_SPEED
		worker["run_animation_time"] = run_time
		_update_run_animation(sprite, direction, run_time)
	else:
		var walk_time: float = worker.get("walk_animation_time", 0.0) + distance / WALK_SPEED_PIXELS_PER_SECOND
		worker["walk_animation_time"] = walk_time
		_update_walk_animation(sprite, direction, walk_time)


## 站定时用最后移动方向的第一张走路帧；新工人默认朝前。
func _set_standing_frame(worker: Dictionary) -> void:
	_update_walk_animation(worker["sprite"], worker.get("last_move_direction", Vector2.DOWN))


## 图集由屏幕正下方起，每 45 度一行；换向时沿用当前步相和固定地面脚点。
func _update_run_animation(sprite: Sprite2D, move_direction: Vector2, run_time: float) -> void:
	var row := posmod(roundi(atan2(move_direction.x, move_direction.y) / (PI / 4.0)), 8)
	var column := int(run_time * RUN_ANIM_FPS) % RUN_FRAME_COUNT
	var frame: AtlasTexture = sprite.get_meta("run_frame")
	frame.region = Rect2(Vector2(column, row) * RUN_FRAME_SIZE, RUN_FRAME_SIZE)
	sprite.texture = frame
	sprite.flip_h = false
	sprite.offset = RUN_FRAME_SIZE * 0.5 - RUN_PIVOT


## 移动时按方向切换 front/back 帧序列。
## 等距 2:1 视角：向右下/左下走用正面帧，向左上/右上走用背面帧。
## 源图朝左，故向右（含右下/右上，x > 0）时水平翻转，向左时保持原向。
func _update_walk_animation(sprite: Sprite2D, move_direction: Vector2, walk_time: float = 0.0) -> void:
	var frames: Array
	if move_direction.y < 0.0:
		frames = sprite.get_meta("walk_frames_back", [])
		sprite.flip_h = move_direction.x > 0.0
	else:
		frames = sprite.get_meta("walk_frames_front", [])
		sprite.flip_h = move_direction.x < 0.0
		
	# Each mirrored direction has its own lighting bake. Keep the existing pre-flipped texture convention.
	if sprite.flip_h and sprite.has_meta("prerender_offset"):
		frames = sprite.get_meta("walk_frames_back_flipped" if move_direction.y < 0.0 else "walk_frames_front_flipped")
	if frames.is_empty():
		return
	var frame_index := int(walk_time * WALK_ANIM_FPS) % frames.size()
	sprite.texture = frames[frame_index]
	_align_animation_frame_foot(sprite)


## Scan prepared animation art once during worker registration; all workers share these textures.
func _cache_animation_frame_foot_offsets(sprite: Sprite2D) -> void:
	for metadata_key in ["walk_frames_front", "walk_frames_back"]:
		for texture: Texture2D in sprite.get_meta(metadata_key, []):
			if _animation_foot_offsets.has(texture.resource_path):
				continue
			var used_rect := texture.get_image().get_used_rect()
			var transparent_bottom := float(texture.get_height() - used_rect.end.y)
			_animation_foot_offsets[texture.resource_path] = Vector2(0.0, -texture.get_height() * 0.5 + transparent_bottom)


## Keep each cached frame's opaque bottom at the worker visual anchor without changing scale or position.
func _align_animation_frame_foot(sprite: Sprite2D) -> void:
	if sprite.has_meta("prerender_offset"):
		sprite.offset = sprite.get_meta("prerender_offset")
		return
	sprite.offset = _animation_foot_offsets[sprite.texture.resource_path]


## 在主广场半径内寻找 1~3 格随机可走路径；BFS 路径本身也不会越界。
func _find_random_wander_route(start_cell: Vector2i, plaza_center: Vector2i, min_steps: int = 1, max_steps: int = 3) -> Array[Vector2i]:
	if _grid == null or not _is_in_idle_wander_radius(start_cell, plaza_center):
		return [start_cell]
	var reachable: Array[Vector2i] = []
	var visited := {start_cell: 0}
	var previous := {}
	var queue: Array[Vector2i] = [start_cell]
	var directions: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	
	while not queue.is_empty():
		var curr: Vector2i = queue.pop_front()
		var dist: int = int(visited[curr])
		if dist >= max_steps:
			continue
		for dir in directions:
			var nxt: Vector2i = curr + dir
			if not visited.has(nxt) and _is_in_idle_wander_radius(nxt, plaza_center) \
					and _grid.is_footprint_in_bounds(nxt, Vector2i.ONE) and is_walkable_cell(nxt):
				visited[nxt] = dist + 1
				previous[nxt] = curr
				queue.append(nxt)
				if dist + 1 >= min_steps:
					reachable.append(nxt)
					
	if reachable.is_empty():
		return [start_cell]
	var target: Vector2i = reachable[randi() % reachable.size()]
	var route: Array[Vector2i] = [target]
	var step: Vector2i = target
	while step != start_cell:
		step = previous[step]
		route.push_front(step)
	return route


func _is_in_idle_wander_radius(cell: Vector2i, plaza_center: Vector2i) -> bool:
	return abs(cell.x - plaza_center.x) + abs(cell.y - plaza_center.y) <= IDLE_WANDER_RADIUS_CELLS


## 每5秒随机抽取一个空闲工人，触发 1~3 格移动和气泡闲话
func _trigger_random_idle_wander_and_chat() -> void:
	if not _town_square_center_provider.is_valid():
		return
	var candidate_ids: Array[String] = []
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker["dragging"]:
			continue
		# 严格过滤：必须是无岗位在身(worksite_id == -1)的广场空闲工人，在岗值守工人绝不游走脱岗
		if int(worker.get("worksite_id", -1)) != -1:
			continue
		if str(worker.get("task_state", "worksite")) != "worksite":
			continue
		if not (worker.get("cargo", {}) as Dictionary).is_empty():
			continue
		candidate_ids.append(worker_id)
		
	if candidate_ids.is_empty():
		return
		
	var chosen_id: String = candidate_ids[randi() % candidate_ids.size()]
	var worker: Dictionary = _workers[chosen_id]
	var current_cell: Vector2i = worker["cell"]
	var wander_center: Vector2i = _target_cell(worker)
	
	# 直接使用受限 BFS 路径，避免通用寻路绕出广场半径。
	var route: Array[Vector2i] = _find_random_wander_route(current_cell, wander_center, 1, 3)
	if route.size() > 1:
		worker["task_state"] = "idle_wander"
		worker["target_cell"] = route.back()
		worker["route"] = route
		worker["route_index"] = 1
		
	_workers[chosen_id] = worker
	
	# 随机抽取一句闲话，并在贴图右上角显示聊天框
	var text: String = CHATTER_MESSAGES[randi() % CHATTER_MESSAGES.size()]
	_show_chat_bubble(worker["sprite"], text)


## 在角色贴图右上角创建/更新聊天框
func _show_chat_bubble(sprite: Sprite2D, text: String) -> void:
	if not is_instance_valid(sprite):
		return
	var old_bubble = sprite.get_node_or_null("ChatBubble")
	if old_bubble != null:
		old_bubble.queue_free()
		
	var bubble := Node2D.new()
	bubble.name = "ChatBubble"
	bubble.z_index = 20
	
	var tex_h: float = sprite.texture.get_height() if sprite.texture else 100.0
	bubble.position = Vector2(15.0, -tex_h - 25.0)
	
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.98, 0.97, 0.92, 0.96) # 温暖小镇羊皮纸风格
	style.border_color = Color(0.45, 0.35, 0.25, 0.85) # 细微木纹/石材边框
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_right = 10
	style.corner_radius_bottom_left = 3 # 左下角小圆角朝向角色头部
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.18)
	style.shadow_size = 4
	style.shadow_offset = Vector2(1, 2)
	
	panel.add_theme_stylebox_override("panel", style)
	
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(0.18, 0.14, 0.10, 1.0))
	label.add_theme_font_size_override("font_size", 14)
	panel.add_child(label)
	
	bubble.add_child(panel)
	sprite.add_child(bubble)
	
	bubble.set_meta("lifetime", 3.5)


## 更新聊天框的生命周期与淡出动画
func _update_chat_bubble(sprite: Sprite2D, delta: float) -> void:
	if not is_instance_valid(sprite):
		return
	var bubble = sprite.get_node_or_null("ChatBubble")
	if bubble == null:
		return
	var lifetime: float = float(bubble.get_meta("lifetime", 0.0)) - delta
	if lifetime <= 0.0:
		bubble.queue_free()
	else:
		bubble.set_meta("lifetime", lifetime)
		var panel = bubble.get_child(0) as PanelContainer
		if panel != null:
			if lifetime < 0.6:
				panel.modulate.a = lifetime / 0.6
			else:
				panel.modulate.a = 1.0


func get_highlight_cells() -> Array[Vector2i]:
	return _last_highlight_cells.duplicate()


## Use the live sprite position: a moving role lights the diamond it currently occupies.
func _publish_worker_cells_if_changed() -> void:
	var unique_cells := {}
	for worker_id in _workers:
		# Foot anchors lie on diamond boundaries; the logical cell remains stable until arrival.
		unique_cells[_workers[worker_id]["cell"]] = true
	var cells: Array[Vector2i] = []
	for cell in unique_cells:
		cells.append(cell)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	if cells == _last_highlight_cells:
		return
	_last_highlight_cells = cells
	worker_cells_changed.emit(_last_highlight_cells)


## 资源饱和滞回：库存 >= HIGH 置饱和，< LOW 解除，区间内保持原态。返回状态是否有变化。
func _update_resource_saturation() -> bool:
	var changed := false
	var snapshot: Dictionary = _economy.get_snapshot()
	for resource in snapshot:
		var stock := int(snapshot[resource])
		if _saturated_resources.has(resource):
			if stock < PRODUCTION_SATURATION_LOW:
				_saturated_resources.erase(resource)
				changed = true
		elif stock >= PRODUCTION_SATURATION_HIGH:
			_saturated_resources[resource] = true
			changed = true
	return changed


## 建筑任一产出资源饱和即视为产出饱和：暂停自动补员，在岗工人白站后自行离岗。
func _is_output_saturated(building_snapshot: Dictionary) -> bool:
	if _saturated_resources.is_empty():
		return false
	for resource in building_snapshot.get("output_per_second", {}):
		if _saturated_resources.has(resource):
			return true
	return false


## 补员优先级键：工位产出资源中最稀缺者的当前库存，越小越优先。
func _scarcest_output_stock(placement_id: int, resource_snapshot: Dictionary) -> int:
	var building: Dictionary = _economy.get_building_snapshot(placement_id)
	var scarcest := 1 << 30
	for resource in building.get("output_per_second", {}):
		scarcest = mini(scarcest, int(resource_snapshot.get(resource, 0)))
	return scarcest


## 建筑原料短缺判断：非厨房且输入原料在建筑和全局库存均不足以支撑消耗时，判定为缺料停产
func _is_worksite_input_starved(placement_id: int, building_snapshot: Dictionary, resource_snapshot: Dictionary) -> bool:
	if building_snapshot.is_empty():
		return false
	# 厨房通过专属 supply 任务采野果，不视为原料死锁
	if building_snapshot.get("id", "") == "kitchen" or _kitchen_tasks.has(placement_id):
		return false
	var upkeep: Dictionary = building_snapshot.get("upkeep_per_second", {})
	if upkeep.is_empty():
		return false
	if building_snapshot.get("is_operational", false):
		return false
	var input_inv: Dictionary = building_snapshot.get("input_inventory", {})
	for res in upkeep:
		var cost := float(upkeep[res])
		var available := float(input_inv.get(res, 0.0)) + float(resource_snapshot.get(res, 0))
		if available < cost:
			return true
	return false


## 周期检查缺料工位状态变化：用于在材料新进账时自动唤醒补员
func _update_input_starvation() -> bool:
	var changed := false
	var resource_snapshot: Dictionary = _economy.get_snapshot()
	for placement_id in _worksites:
		var snapshot: Dictionary = _economy.get_building_snapshot(placement_id)
		var starved: bool = _is_worksite_input_starved(placement_id, snapshot, resource_snapshot)
		var was_starved: bool = _starved_worksites.has(placement_id)
		if starved != was_starved:
			if starved:
				_starved_worksites[placement_id] = true
			else:
				_starved_worksites.erase(placement_id)
			changed = true
	return changed


func _is_finished_kitchen(building: Dictionary) -> bool:
	return building.get("id", "") == "kitchen" and not building.get("is_constructing", false) and building.get("production_enabled", true)


func _can_start_task(worker: Dictionary) -> bool:
	return not worker["dragging"] and worker["task_state"] == "worksite" and worker["cargo"].is_empty()


## Fill only vacant kitchen slots, using idle workers before borrowing from less scarce production.
func _staff_priority_kitchens(resource_snapshot: Dictionary) -> Dictionary:
	var moved := {}
	if int(resource_snapshot.get("food", 0)) >= FOOD_PRIORITY_STOCK:
		return moved
	var kitchens := {}
	for placement_id in _worksites:
		var building: Dictionary = _economy.get_building_snapshot(placement_id)
		if _is_finished_kitchen(building):
			kitchens[placement_id] = 0
	if kitchens.is_empty():
		return moved
	for worker in _workers.values():
		var placement_id: int = worker["worksite_id"]
		if kitchens.has(placement_id):
			kitchens[placement_id] += 1
	var kitchen_ids: Array = kitchens.keys()
	kitchen_ids.sort()
	for placement_id in kitchen_ids:
		var worksite: Dictionary = _worksites[placement_id]
		var entry: Vector2i = worksite["entry_cell"]
		var vacancies: int = worksite["required_workers"] - kitchens[placement_id]
		if vacancies <= 0 or not is_walkable_cell(entry) or _elapsed < _worksite_auto_assign_cooldowns.get(placement_id, 0.0):
			continue
		var candidates := {}
		for worker_id in _workers:
			var worker: Dictionary = _workers[worker_id]
			var current_site: int = worker["worksite_id"]
			if not _can_start_task(worker) or int(worker.get("preferred_worksite_id", -1)) >= 0 or kitchens.has(current_site):
				continue
			# Idle workers sort first. Among staffed workers, borrow from the least scarce output.
			candidates[worker_id] = (1 << 31) if current_site == -1 else _scarcest_output_stock(current_site, resource_snapshot)
		var worker_ids: Array = candidates.keys()
		worker_ids.sort_custom(func(a, b): return candidates[a] > candidates[b] if candidates[a] != candidates[b] else a < b)
		for worker_id in worker_ids:
			var worker: Dictionary = _workers[worker_id]
			var route := _find_route(worker["cell"], entry)
			if worker["cell"] != entry and route.size() <= 1:
				continue
			worker["worksite_id"] = placement_id
			worker["worksite_idle_time"] = 0.0
			worker["target_cell"] = entry
			worker["route"] = route
			worker["route_index"] = 1
			moved[worker_id] = placement_id
			vacancies -= 1
			if vacancies == 0:
				break
	return moved


func _refresh_assignments() -> void:
	var available_workers: Array = []
	var retained_workers := {}
	_update_resource_saturation()
	_update_input_starvation()
	var resource_snapshot: Dictionary = _economy.get_snapshot()

	# 1. 优先保留正在执行临时任务的工人以及已在有效岗位的在岗工人（避免每次重排导致全城洗牌震荡）
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		var kitchen_id: int = int(worker.get("kitchen_id", -1))
		if worker.get("task_state", "worksite") != "worksite":
			if worker["worksite_id"] == kitchen_id and _worksites.has(kitchen_id):
				retained_workers[worker_id] = kitchen_id
			else:
				worker["worksite_id"] = -1
				_workers[worker_id] = worker
		else:
			var pref_id: int = int(worker.get("preferred_worksite_id", -1))
			var curr_id: int = int(worker.get("worksite_id", -1))
			if pref_id >= 0 and _worksites.has(pref_id):
				retained_workers[worker_id] = pref_id
			elif curr_id >= 0 and _worksites.has(curr_id):
				# 当前在岗工人：若工位入口可走、未在冷却期、未饱和且未缺料，保留原工位
				var worksite: Dictionary = _worksites[curr_id]
				var b_snap: Dictionary = _economy.get_building_snapshot(curr_id)
				var walkable: bool = is_walkable_cell(worksite["entry_cell"])
				var on_cooldown: bool = _elapsed < _worksite_auto_assign_cooldowns.get(curr_id, 0.0)
				var saturated: bool = _is_output_saturated(b_snap)
				var starved: bool = _is_worksite_input_starved(curr_id, b_snap, resource_snapshot)
				var current_retained := 0
				for wid in retained_workers:
					if retained_workers[wid] == curr_id:
						current_retained += 1
				if walkable and not on_cooldown and not saturated and not starved and current_retained < int(worksite["required_workers"]):
					retained_workers[worker_id] = curr_id
				else:
					worker["worksite_id"] = -1
					_workers[worker_id] = worker
					if _can_start_task(worker):
						available_workers.append(worker_id)
			else:
				worker["worksite_id"] = -1
				_workers[worker_id] = worker
				if _can_start_task(worker):
					available_workers.append(worker_id)

	var priority_staff := _staff_priority_kitchens(resource_snapshot)
	for worker_id in priority_staff:
		retained_workers[worker_id] = priority_staff[worker_id]
		available_workers.erase(worker_id)

	# 2. 补员顺序：产出最稀缺（库存最低）的工位优先，同级按 placement_id 稳定排序
	var sorted_worksite_ids: Array = _worksites.keys()
	sorted_worksite_ids.sort_custom(func(a, b):
		var stock_a := _scarcest_output_stock(int(a), resource_snapshot)
		var stock_b := _scarcest_output_stock(int(b), resource_snapshot)
		if stock_a != stock_b:
			return stock_a < stock_b
		return int(a) < int(b))

	for placement_id in sorted_worksite_ids:
		var worksite: Dictionary = _worksites[placement_id]
		if not is_walkable_cell(worksite["entry_cell"]):
			_economy.set_assigned_workers(placement_id, 0)
			continue
		var assigned := 0
		for worker_id in retained_workers:
			if retained_workers[worker_id] == placement_id:
				var retained_worker: Dictionary = _workers[worker_id]
				retained_worker["worksite_id"] = placement_id
				_workers[worker_id] = retained_worker
				_rebuild_route(worker_id)
				assigned += 1
		# 产出饱和或原料死锁：保留现有人手，不再自动回填
		var building_snapshot: Dictionary = _economy.get_building_snapshot(placement_id)
		if building_snapshot.get("id", "") == "kitchen" and (not _is_finished_kitchen(building_snapshot) or int(resource_snapshot.get("food", 0)) < FOOD_PRIORITY_STOCK):
			continue # 低粮厨房只使用已验证可达的优先补员。
		if _is_output_saturated(building_snapshot) or _is_worksite_input_starved(placement_id, building_snapshot, resource_snapshot):
			continue
		for _slot in int(worksite["required_workers"]):
			if assigned >= int(worksite["required_workers"]) or available_workers.is_empty():
				break
			if _elapsed < _worksite_auto_assign_cooldowns.get(placement_id, 0.0):
				break
			var worker_id: String = available_workers.pop_front()
			_workers[worker_id]["worksite_id"] = placement_id
			_rebuild_route(worker_id)
			assigned += 1

	for worker_id in available_workers:
		_workers[worker_id]["worksite_id"] = -1
	for worker_id in _workers:
		_rebuild_route(worker_id)
	assignments_changed.emit()
	mark_dispatch_pending()


func get_construction_entry_cell(origin: Vector2i, size: Vector2i) -> Vector2i:
	var candidates: Array[Vector2i] = []
	var min_x := origin.x - 1
	var max_x := origin.x + size.x
	var min_y := origin.y - 1
	var max_y := origin.y + size.y
	# 顺时针四周外围遍历：顶边(向右) -> 右边(向下) -> 底边(向左) -> 左边(向上)
	for x in range(min_x, max_x + 1):
		candidates.append(Vector2i(x, min_y))
	for y in range(min_y + 1, max_y + 1):
		candidates.append(Vector2i(max_x, y))
	for x in range(max_x - 1, min_x - 1, -1):
		candidates.append(Vector2i(x, max_y))
	for y in range(max_y - 1, min_y, -1):
		candidates.append(Vector2i(min_x, y))
	for cell in candidates:
		if _grid != null and _grid.is_footprint_in_bounds(cell, Vector2i.ONE) and is_walkable_cell(cell):
			return cell
	return origin + size


func _target_cell(worker: Dictionary) -> Vector2i:
	if worker.get("task_state", "worksite") == "to_resource" or worker.get("task_state", "worksite") == "gathering":
		return worker["fruit_tree_cell"]
	if worker.get("task_state", "worksite") == "to_marked_resource" or worker.get("task_state", "worksite") == "gathering_marked_resource":
		return worker["resource_node_cell"]
	var plaza_target: Vector2i = _town_square_center_provider.call() if _town_square_center_provider.is_valid() else worker["plaza_cell"]
	if worker.get("task_state", "worksite") == "returning":
		var kitchen_id: int = int(worker.get("kitchen_id", -1))
		return _worksites[kitchen_id]["entry_cell"] if _worksites.has(kitchen_id) else plaza_target
	if worker.get("task_state", "worksite") == "to_material_pickup":
		return plaza_target
	if worker.get("task_state", "worksite") in ["to_construction_delivery", "to_construction", "constructing_building"]:
		return worker.get("construction_site_cell", plaza_target)
	if worker.get("task_state", "worksite") == "returning_marked_resource":
		return plaza_target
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


## Dijkstra 加权寻路：道路格代价=1，空地格代价=8，严格优先沿已有道路行走。
func _find_route(current: Vector2i, target: Vector2i) -> Array[Vector2i]:
	if current == target or not _grid.is_footprint_in_bounds(target, Vector2i.ONE) or not is_walkable_cell(target):
		return [current]
	var navigation_revision: int = _grid.get_navigation_revision()
	if navigation_revision != _route_cache_revision:
		_route_cache.clear()
		_route_cache_revision = navigation_revision
	var cache_key := Vector4i(current.x, current.y, target.x, target.y)
	if _route_cache.has(cache_key):
		return (_route_cache[cache_key] as Array).duplicate()
	const ROAD_COST := 1
	const OPEN_COST := 8 # 走空地代价远高于道路，自然收敛到已有路网
	var directions: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	# Binary min-heap keeps each frontier update logarithmic; sorting the full queue per cell caused dispatch spikes.
	var dist: Dictionary = {current: 0}
	var previous: Dictionary = {}
	# queue entries: [estimated_total, travelled_cost, cell]; Manhattan * minimum step cost remains admissible.
	var queue: Array = []
	_route_heap_push(queue, [_route_manhattan(current, target), 0, current])
	while not queue.is_empty():
		var entry: Array = _route_heap_pop(queue)
		var cost: int = int(entry[1])
		var cell: Vector2i = entry[2]
		if cell == target:
			var route: Array[Vector2i] = [target]
			var step: Vector2i = target
			while step != current:
				step = previous[step]
				route.push_front(step)
			_cache_route_pair(current, target, route)
			return route
		if dist.has(cell) and cost > dist[cell]:
			continue
		for direction in directions:
			var next := cell + direction
			if not _grid.is_footprint_in_bounds(next, Vector2i.ONE):
				continue
			if not is_walkable_cell(next):
				continue
			var step_cost: int = ROAD_COST if _road_network.has_road(next) else OPEN_COST
			var new_cost: int = cost + step_cost
			if not dist.has(next) or new_cost < dist[next]:
				dist[next] = new_cost
				previous[next] = cell
				_route_heap_push(queue, [new_cost + _route_manhattan(next, target), new_cost, next])
	return [current]


## Enter-cell weights differ only by the two endpoints, so reversing an optimal route remains optimal.
func _cache_route_pair(current: Vector2i, target: Vector2i, route: Array[Vector2i]) -> void:
	_route_cache[Vector4i(current.x, current.y, target.x, target.y)] = route.duplicate()
	var reversed: Array = route.duplicate()
	reversed.reverse()
	_route_cache[Vector4i(target.x, target.y, current.x, current.y)] = reversed


func _route_manhattan(from: Vector2i, to: Vector2i) -> int:
	return absi(from.x - to.x) + absi(from.y - to.y)


func _route_heap_push(heap: Array, entry: Array) -> void:
	heap.append(entry)
	var index := heap.size() - 1
	while index > 0:
		var parent := (index - 1) / 2
		if int(heap[parent][0]) <= int(entry[0]):
			break
		heap[index] = heap[parent]
		index = parent
	heap[index] = entry


func _route_heap_pop(heap: Array) -> Array:
	var root: Array = heap[0]
	var tail: Array = heap.pop_back()
	if heap.is_empty():
		return root
	var index := 0
	while true:
		var left := index * 2 + 1
		if left >= heap.size():
			break
		var right := left + 1
		var child := right if right < heap.size() and int(heap[right][0]) < int(heap[left][0]) else left
		if int(tail[0]) <= int(heap[child][0]):
			break
		heap[index] = heap[child]
		index = child
	heap[index] = tail
	return root


func _available_kitchen_worker(kitchen_id: int) -> String:
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker["worksite_id"] == kitchen_id and _can_start_task(worker):
			return worker_id
	return ""


func _available_resource_worker() -> String:
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker["worksite_id"] == -1 and not worker["dragging"] \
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
		if worker["cell"] == worker["target_cell"]:
			_unload_kitchen_crop(worker_id)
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


func _advance_construction_task(worker_id: String, delta: float) -> void:
	var worker: Dictionary = _workers[worker_id]
	var state: String = worker.get("task_state", "worksite")
	var target_cell: Vector2i = worker.get("construction_site_cell", worker["plaza_cell"])
	var placement_id: int = int(worker.get("construction_placement_id", -1))
	var provider: Object = worker.get("construction_provider")
	
	# Material Pickup at Plaza/Warehouse
	if state == "to_material_pickup" and worker["cell"] == worker["target_cell"]:
		if is_instance_valid(provider) and provider.has_method("pickup_construction_material"):
			var cargo: Dictionary = provider.pickup_construction_material(placement_id, CARGO_CAPACITY)
			if cargo.is_empty():
				_construction_material_cooldowns[placement_id] = _elapsed + 3.0
				_finish_material_hauling(worker_id)
				return
			worker["cargo"] = cargo
			worker["task_state"] = "to_construction_delivery"
			_workers[worker_id] = worker
			_rebuild_route(worker_id)
			return
		else:
			_finish_material_hauling(worker_id)
			return

	# Material Delivery at Construction Site
	if state == "to_construction_delivery" and worker["cell"] == target_cell:
		if is_instance_valid(provider) and provider.has_method("deliver_construction_material"):
			provider.deliver_construction_material(placement_id, worker.get("cargo", {}))
		worker["cargo"] = {}
		_finish_material_hauling(worker_id)
		return

	# Active Construction at Site
	if state == "to_construction" and worker["cell"] == target_cell:
		worker["task_state"] = "constructing_building"
		_workers[worker_id] = worker
		state = "constructing_building"
		
	if state == "constructing_building":
		var finished := false
		if is_instance_valid(provider) and provider.has_method("advance_building_construction"):
			finished = provider.advance_building_construction(placement_id, delta)
		if finished:
			_finish_construction_task(worker_id)


func _finish_material_hauling(worker_id: String) -> void:
	if not _workers.has(worker_id):
		return
	var worker: Dictionary = _workers[worker_id]
	var placement_id: int = int(worker.get("construction_placement_id", -1))
	if placement_id >= 0:
		_claimed_material_haulers.erase(placement_id)
		
	var provider: Object = worker.get("construction_provider")
	var cargo: Dictionary = worker.get("cargo", {})
	if not cargo.is_empty() and is_instance_valid(provider) and provider.has_method("refund_construction_material"):
		provider.refund_construction_material(cargo)
		
	worker["task_state"] = "worksite"
	worker["cargo"].clear()
	worker["construction_placement_id"] = -1
	worker["construction_provider"] = null
	_workers[worker_id] = worker
	if placement_id >= 0:
		_task_scheduler.unassign_worker("construct_" + str(placement_id), worker_id)
	_rebuild_route(worker_id)
	mark_dispatch_pending()


func _finish_construction_task(worker_id: String) -> void:
	if not _workers.has(worker_id):
		return
	var worker: Dictionary = _workers[worker_id]
	var placement_id: int = int(worker.get("construction_placement_id", -1))
	var provider: Object = worker.get("construction_provider")
	if placement_id >= 0:
		_claimed_construction_sites.erase(placement_id)
		# 仅在工地完工或不存在时才彻底移除任务，未完工单人退出仅 unassign_worker
		var status: Dictionary = provider.get_construction_status(placement_id) if is_instance_valid(provider) and provider.has_method("get_construction_status") else {}
		if status.is_empty() or not status.get("is_constructing", false):
			_pending_construction_tasks.erase(placement_id)
			_task_scheduler.cancel_task("construct_" + str(placement_id))
		else:
			_task_scheduler.unassign_worker("construct_" + str(placement_id), worker_id)
	worker["task_state"] = "worksite"
	worker["construction_placement_id"] = -1
	worker["construction_provider"] = null
	_workers[worker_id] = worker
	_rebuild_route(worker_id)
	mark_dispatch_pending()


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


## 自动采集在上限取消标记时中止在途任务：已载货照常入库（货物计入库存、回 plaza），未载货直接清任务。
func cancel_marked_resource_task(resource_node_id: String) -> void:
	_task_scheduler.cancel_task("gather_" + resource_node_id)
	if not _claimed_resource_nodes.has(resource_node_id):
		return
	var raw = _claimed_resource_nodes[resource_node_id]
	var worker_ids: Array = (raw as Array).duplicate()
	_claimed_resource_nodes.erase(resource_node_id)
	for worker_id in worker_ids:
		if not _workers.has(worker_id):
			continue
		var worker: Dictionary = _workers[worker_id]
		if not (worker.get("cargo", {}) as Dictionary).is_empty():
			worker["task_state"] = "returning_marked_resource"
			worker["resource_node_id"] = ""
		else:
			worker["task_state"] = "worksite"
			worker["resource_node_id"] = ""
			worker["cargo"] = {}
		worker["task_ready_at"] = 0.0
		_workers[worker_id] = worker
		_rebuild_route(worker_id)
	mark_dispatch_pending()


func _finish_marked_resource_task(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	var resource_node_id := str(worker.get("resource_node_id", ""))
	if not resource_node_id.is_empty() and _claimed_resource_nodes.has(resource_node_id):
		var list: Array = _claimed_resource_nodes[resource_node_id]
		list.erase(worker_id)
		if list.is_empty():
			_claimed_resource_nodes.erase(resource_node_id)
	worker["task_state"] = "worksite"
	worker["cargo"] = {}
	worker["resource_node_id"] = ""
	worker["task_ready_at"] = 0.0
	_workers[worker_id] = worker
	if not resource_node_id.is_empty():
		_task_scheduler.unassign_worker("gather_" + resource_node_id, worker_id)
	_rebuild_route(worker_id)
	mark_dispatch_pending()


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
	if kitchen_id >= 0:
		_task_scheduler.cancel_task("supply_" + str(kitchen_id))
	_rebuild_route(worker_id)
	mark_dispatch_pending()


func _cancel_kitchen_task(kitchen_id: int) -> void:
	var worker_id: String = str(_kitchen_tasks.get(kitchen_id, ""))
	if worker_id.is_empty() or not _workers.has(worker_id):
		_kitchen_tasks.erase(kitchen_id)
		_task_scheduler.cancel_task("supply_" + str(kitchen_id))
		return
	var worker: Dictionary = _workers[worker_id]
	var cargo: int = int(worker.get("cargo", {}).get("crop", 0))
	if cargo > 0:
		if not _fruit_tree_provider.return_fruit_crop(str(worker["fruit_tree_id"]), cargo):
			# Cancellation after the source has been cleared must preserve harvested crop.
			# Normal gathering, transport, and unloading never use the global ledger.
			_economy.refund({"crop": cargo})
	_finish_kitchen_task(worker_id)


## 显式派遣指定工人到指定岗位（若仍有空位）
func assign_worker_to_worksite(worker_id: String, placement_id: int) -> bool:
	if not _workers.has(worker_id) or not _worksites.has(placement_id):
		return false
	var worksite: Dictionary = _worksites[placement_id]
	var required_workers: int = int(worksite.get("required_workers", 0))
	if required_workers <= 0:
		return false
		
	# 计算当前此岗位已分配的人数
	var current_assigned := 0
	for wid in _workers:
		var w: Dictionary = _workers[wid]
		if int(w.get("worksite_id", -1)) == placement_id:
			current_assigned += 1
			
	if current_assigned >= required_workers:
		return false
		
	var worker: Dictionary = _workers[worker_id]
	# 若该工人正在进行临时采集/运输/建筑任务，先妥善中断清理，避免槽位永久泄漏
	var kitchen_id: int = int(worker.get("kitchen_id", -1))
	if kitchen_id >= 0:
		_cancel_kitchen_task(kitchen_id)
	if not str(worker.get("resource_node_id", "")).is_empty():
		_finish_marked_resource_task(worker_id)
	var const_id: int = int(worker.get("construction_placement_id", -1))
	if const_id >= 0:
		var state_str: String = str(worker.get("task_state", ""))
		if state_str in ["to_material_pickup", "to_construction_delivery"]:
			_finish_material_hauling(worker_id)
		else:
			_finish_construction_task(worker_id)
		
	var ghost: Sprite2D = worker.get("drag_ghost")
	if is_instance_valid(ghost):
		ghost.queue_free()
	worker.erase("drag_ghost")
	worker["preferred_worksite_id"] = placement_id
	worker["worksite_id"] = placement_id
	worker["task_state"] = "worksite"
	worker["cargo"] = {}
	worker["dragging"] = false
	
	_workers[worker_id] = worker
	_refresh_assignments()
	return true


func _run_task_scheduler() -> void:
	var resource_snapshot: Dictionary = _economy.get_snapshot()
	if not _staff_priority_kitchens(resource_snapshot).is_empty():
		assignments_changed.emit()

	for task_id in _unreachable_target_cooldowns.keys():
		if _elapsed >= float(_unreachable_target_cooldowns[task_id]):
			_unreachable_target_cooldowns.erase(task_id)

	if is_instance_valid(_fruit_tree_provider) and _fruit_tree_provider.has_method("marked_ids"):
		var marked := {}
		var anchor: Vector2i = _town_square_center_provider.call() if _town_square_center_provider.is_valid() else Vector2i.ZERO
		for node_id in _fruit_tree_provider.marked_ids():
			var node: Dictionary = _fruit_tree_provider.get_resource_node(node_id)
			if node.is_empty() or int(node["remaining"]) <= 0:
				continue
			marked[node_id] = true
			var resource_key: String = node["resource_key"]
			var stock := int(resource_snapshot.get(resource_key, 0))
			var goal := _auto_gather.get_stock_target(resource_key) if _auto_gather != null else 0
			var task_id := "gather_" + str(node_id)
			_task_scheduler.queue_task(task_id, "gather", node_id)
			var task: Dictionary = _task_scheduler.get_task(task_id)
			# Recompute priority and capacity from live stock and cooldowns for both kinds of mark.
			task["max_workers"] = 0 if _unreachable_target_cooldowns.has(task_id) else TaskScheduler.UNLIMITED_GATHER_WORKERS
			task["extra"] = {"negative_shortfall": -maxi(goal - stock, 0), "stock": stock, "base_distance": _route_manhattan(anchor, node["cell"]), "cell": node["cell"]}

		# 清理已经不存在的标记资源的采集任务，避免永远滞留在队列中
		for t in _task_scheduler.get_all_tasks():
			if t["type"] == "gather" and not marked.has(t["target_id"]):
				cancel_marked_resource_task(t["target_id"])

	for kitchen_id in _kitchen_tasks.keys():
		var task_id := "supply_" + str(kitchen_id)
		if not _worksites.has(kitchen_id) or not _is_finished_kitchen(_economy.get_building_snapshot(kitchen_id)):
			_cancel_kitchen_task(kitchen_id)
		else:
			var task: Dictionary = _task_scheduler.get_task(task_id)
			task["max_workers"] = 0 if _unreachable_target_cooldowns.has(task_id) or not is_walkable_cell(_worksites[kitchen_id]["entry_cell"]) else 1

	for placement_id in _pending_construction_tasks.keys():
		var task: Dictionary = _pending_construction_tasks[placement_id]
		var provider: Object = task["provider"]
		var task_id := "construct_" + str(placement_id)
		
		if not is_instance_valid(provider) or not provider.has_method("get_construction_status"):
			_task_scheduler.cancel_task(task_id)
			_pending_construction_tasks.erase(placement_id)
			continue
			
		var status: Dictionary = provider.get_construction_status(placement_id)
		if status.is_empty() or not status.get("is_constructing", false):
			_task_scheduler.cancel_task(task_id)
			_pending_construction_tasks.erase(placement_id)
			continue
			
		var materials_needed: Dictionary = status.get("materials_needed", {})
		var materials_complete: bool = status.get("materials_complete", false)
		
		var t = _task_scheduler.get_task(task_id)
		if not t.is_empty():
			if _unreachable_target_cooldowns.has(task_id):
				t["max_workers"] = 0
			elif materials_complete:
				t["type"] = "construct_build"
				t["max_workers"] = 2
			elif materials_needed.is_empty():
				t["max_workers"] = 0 # 暂停派人
			else:
				# 检查仓库中是否有任何所需材料可用，且未在材料冷却期且入口可达
				var has_stock := false
				for mat in materials_needed:
					if int(resource_snapshot.get(mat, 0)) > 0:
						has_stock = true
						break
				var on_cooldown: bool = _elapsed < _construction_material_cooldowns.get(placement_id, 0.0)
				var entry_cell: Vector2i = _worksites[placement_id]["entry_cell"] if _worksites.has(placement_id) else get_construction_entry_cell(task["cell"], task.get("size", Vector2i.ONE))
				var reachable: bool = is_walkable_cell(entry_cell)
				if has_stock and not on_cooldown and reachable:
					t["type"] = "construct_haul"
					t["max_workers"] = 2
				else:
					t["max_workers"] = 0 # 暂无建材或冷却中，暂停派搬运工，空闲工人让渡给采集任务
				
	var idle_workers: Array[String] = []
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker["worksite_id"] == -1 and _can_start_task(worker):
			idle_workers.append(worker_id)

	if not idle_workers.is_empty():
		_task_scheduler.assign_tasks(idle_workers, _execute_task_assignment)
	else:
		# A staffed kitchen can send its own cook for fruit if the town has no idle worker.
		for kitchen_id in _kitchen_tasks.keys():
			if _kitchen_tasks[kitchen_id] != "":
				continue
			var worker_id := _available_kitchen_worker(kitchen_id)
			if not worker_id.is_empty():
				_task_scheduler.assign_tasks([worker_id], _execute_task_assignment, "supply_" + str(kitchen_id))


func _pause_unreachable_task(task_id: String, worker_id: String) -> void:
	_unreachable_target_cooldowns[task_id] = _elapsed + UNREACHABLE_TASK_SECONDS
	_task_scheduler.get_task(task_id)["max_workers"] = 0
	_task_scheduler.unassign_worker(task_id, worker_id)


func _execute_task_assignment(worker_id: String, task_id: String, type: String, target_id: String, extra: Dictionary) -> void:
	var worker: Dictionary = _workers[worker_id]
	if type == "supply":
		var kitchen_id := int(target_id)
		var source: Dictionary = _fruit_tree_provider.find_nearest_fruit_tree(worker["cell"], FRUIT_SEARCH_RANGE_CELLS, _claimed_fruit_trees)
		if source.is_empty():
			_task_scheduler.unassign_worker(task_id, worker_id)
			_task_scheduler.cancel_task(task_id) # 取消任务，防止死循环尝试
			_kitchen_tasks.erase(kitchen_id) # 释放厨房锁定，允许未来重新请求
			return
		var target_cell := get_construction_entry_cell(source["cell"], Vector2i.ONE)
		var route := _find_route(worker["cell"], target_cell)
		if worker["cell"] != target_cell and route.size() <= 1:
			_pause_unreachable_task(task_id, worker_id)
			return
		worker["task_state"] = "gathering" if worker["cell"] == target_cell else "to_resource"
		worker["kitchen_id"] = kitchen_id
		worker["fruit_tree_id"] = source["id"]
		worker["fruit_tree_cell"] = target_cell
		worker["task_ready_at"] = _elapsed + GATHER_SECONDS
		worker["target_cell"] = target_cell
		worker["route"] = route
		worker["route_index"] = 1
		_workers[worker_id] = worker
		_kitchen_tasks[kitchen_id] = worker_id
		_claimed_fruit_trees[source["id"]] = worker_id
		
	elif type == "gather":
		var target_cell := get_construction_entry_cell(extra["cell"], Vector2i.ONE)
		var route := _find_route(worker["cell"], target_cell)
		if worker["cell"] != target_cell and route.size() <= 1:
			_pause_unreachable_task(task_id, worker_id)
			return
		worker["task_state"] = "gathering_marked_resource" if worker["cell"] == target_cell else "to_marked_resource"
		worker["resource_node_id"] = target_id
		worker["resource_node_cell"] = target_cell
		worker["task_ready_at"] = _elapsed + GATHER_SECONDS
		worker["target_cell"] = target_cell
		worker["route"] = route
		worker["route_index"] = 1
		_workers[worker_id] = worker
		if not _claimed_resource_nodes.has(target_id):
			_claimed_resource_nodes[target_id] = []
		_claimed_resource_nodes[target_id].append(worker_id)
		
	elif type == "construct_haul":
		var placement_id := int(target_id)
		if _elapsed < _construction_material_cooldowns.get(placement_id, 0.0):
			_task_scheduler.get_task(task_id)["max_workers"] = 0
			_task_scheduler.unassign_worker(task_id, worker_id)
			return
		var pickup_cell: Vector2i = _town_square_center_provider.call() if _town_square_center_provider.is_valid() else worker["plaza_cell"]
		var site_cell: Vector2i = _worksites[placement_id]["entry_cell"] if _worksites.has(placement_id) else get_construction_entry_cell(extra["cell"], extra.get("size", Vector2i.ONE))
		worker["construction_placement_id"] = placement_id
		worker["construction_site_cell"] = site_cell
		worker["construction_provider"] = extra["provider"]

		if worker["cell"] == pickup_cell:
			# 原地取料
			var cargo: Dictionary = extra["provider"].pickup_construction_material(placement_id, CARGO_CAPACITY)
			if not cargo.is_empty():
				worker["cargo"] = cargo
				worker["task_state"] = "to_construction_delivery"
				worker["target_cell"] = site_cell
				var route := _find_route(worker["cell"], site_cell)
				if worker["cell"] != site_cell and route.size() <= 1:
					_pause_unreachable_task(task_id, worker_id)
					extra["provider"].refund_construction_material(cargo)
					worker["cargo"] = {}
					worker["task_state"] = "worksite"
					worker["construction_placement_id"] = -1
					worker["construction_provider"] = null
					_workers[worker_id] = worker
					_rebuild_route(worker_id)
					return
				worker["route"] = route
				worker["route_index"] = 1
				_workers[worker_id] = worker
				_claimed_material_haulers[placement_id] = worker_id
				return
			else:
				# 取料失败（无料或断料）：冷却 3 秒并立即释放工人与任务槽位
				_construction_material_cooldowns[placement_id] = _elapsed + 3.0
				_task_scheduler.get_task(task_id)["max_workers"] = 0
				worker["task_state"] = "worksite"
				worker["construction_placement_id"] = -1
				worker["construction_provider"] = null
				_task_scheduler.unassign_worker(task_id, worker_id)
				_workers[worker_id] = worker
				_rebuild_route(worker_id)
				return
		else:
			# 前往取货点
			var route := _find_route(worker["cell"], pickup_cell)
			if worker["cell"] != pickup_cell and route.size() <= 1:
				_pause_unreachable_task(task_id, worker_id)
				worker["task_state"] = "worksite"
				worker["construction_placement_id"] = -1
				worker["construction_provider"] = null
				_workers[worker_id] = worker
				_rebuild_route(worker_id)
				return
			worker["task_state"] = "to_material_pickup"
			worker["target_cell"] = pickup_cell
			worker["route"] = route
			worker["route_index"] = 1
			_workers[worker_id] = worker
			_claimed_material_haulers[placement_id] = worker_id
		
	elif type == "construct_build":
		var placement_id := int(target_id)
		var site_cell: Vector2i = _worksites[placement_id]["entry_cell"] if _worksites.has(placement_id) else get_construction_entry_cell(extra["cell"], extra.get("size", Vector2i.ONE))
		var route := _find_route(worker["cell"], site_cell)
		if worker["cell"] != site_cell and route.size() <= 1:
			_pause_unreachable_task(task_id, worker_id)
			return
		worker["task_state"] = "to_construction"
		worker["construction_placement_id"] = placement_id
		worker["construction_site_cell"] = site_cell
		worker["construction_provider"] = extra["provider"]
		worker["target_cell"] = site_cell
		worker["route"] = route
		worker["route_index"] = 1
		_workers[worker_id] = worker
		_claimed_construction_sites[placement_id] = worker_id

## 查找目标建筑精灵（带 placement_id 元数据缓存）
func _find_building_sprite(placement_id: int) -> Sprite2D:
	if placement_id < 0:
		return null
	var cached = _building_sprite_cache.get(placement_id)
	if is_instance_valid(cached) and cached.is_inside_tree() and int(cached.get_meta("placement_id", -1)) == placement_id:
		return cached
	var parent_node = get_parent()
	if parent_node == null:
		return null
	var layer = parent_node.get_node_or_null("World/Buildings")
	if layer == null:
		return null
	for child in layer.get_children():
		if child is Sprite2D and int(child.get_meta("placement_id", -1)) == placement_id:
			_building_sprite_cache[placement_id] = child
			return child
	return null


## 查找目标装饰物/资源点精灵（带 registry_id 元数据缓存）
func _find_decoration_sprite(registry_id: String) -> Sprite2D:
	if registry_id.is_empty():
		return null
	var cached = _decoration_sprite_cache.get(registry_id)
	if is_instance_valid(cached) and cached.is_inside_tree() and str(cached.get_meta("registry_id", "")) == registry_id:
		return cached
	var parent_node = get_parent()
	if parent_node == null:
		return null
	var layer = parent_node.get_node_or_null("World/Decorations")
	if layer == null:
		return null
	for child in layer.get_children():
		if child is Sprite2D and str(child.get_meta("registry_id", "")) == registry_id:
			_decoration_sprite_cache[registry_id] = child
			return child
	return null


## 零 get_image 回读计算贴图中心靠下 2/3 视觉站位与渲染深度
func _compute_sprite_work_anchor(target_sprite: Sprite2D, slot_index: int, slot_count: int, worker_sprite: Sprite2D) -> Dictionary:
	if not is_instance_valid(target_sprite) or not target_sprite.is_inside_tree() or target_sprite.texture == null:
		return {}
	var rect := target_sprite.get_rect()
	var top_local: float = rect.position.y
	if target_sprite.has_method("get_frame_visible_top"):
		top_local = rect.position.y + float(target_sprite.call("get_frame_visible_top"))

	var bottom_local: float = rect.end.y
	if target_sprite.has_method("get_frame_visible_top"):
		var adj = target_sprite.get("_y_adjustment")
		bottom_local = float(adj) if adj != null else 0.0
	elif target_sprite.offset.y < 0.0 and rect.end.y >= 0.0:
		bottom_local = 0.0

	var center_x := rect.position.x + rect.size.x * 0.5
	var work_y := lerpf(top_local, bottom_local, WORK_SPOT_VERTICAL_RATIO)

	# 多人同目标微分散：贴图可见宽度内围绕中心水平对称微错开，绝不越出贴图
	if slot_count > 1:
		var sprite_scale_x: float = absf(target_sprite.global_scale.x) if target_sprite.global_scale.x != 0.0 else 1.0
		var sprite_scale_y: float = absf(target_sprite.global_scale.y) if target_sprite.global_scale.y != 0.0 else 1.0
		var visual_width := rect.size.x * sprite_scale_x
		var span_half := clampf(visual_width * 0.25, 10.0, 36.0)
		var step := (span_half * 2.0) / float(slot_count - 1)
		if step > 18.0:
			step = 18.0
			span_half = step * float(slot_count - 1) * 0.5
		var offset_x := -span_half + float(slot_index) * step
		var offset_y := ((slot_index % 2) * 4.0 - 2.0) if slot_count > 2 else 0.0
		center_x += offset_x / sprite_scale_x
		work_y += offset_y / sprite_scale_y

	var world_pos: Vector2 = target_sprite.to_global(Vector2(center_x, work_y))
	var target_pos := world_pos
	if is_instance_valid(worker_sprite) and is_instance_valid(worker_sprite.get_parent()):
		target_pos = worker_sprite.get_parent().to_local(world_pos)

	return {
		"position": target_pos,
		"z_index": target_sprite.z_index + 1
	}


## 查询工人当前工作态的视觉站位，非工作态或找不到目标精灵返回空字典
func _get_work_visual_spot(worker_id: String, worker: Dictionary) -> Dictionary:
	var task_state: String = worker.get("task_state", "")
	var target_sprite: Sprite2D = null
	var target_type := ""
	var target_key := ""

	var worksite_id: int = int(worker.get("worksite_id", -1))
	if worksite_id >= 0 and task_state == "worksite":
		var standing_cell: Vector2i = worker.get("worksite_standing_cell", _worksites[worksite_id]["entry_cell"] if _worksites.has(worksite_id) else worker["cell"])
		if worker["cell"] == standing_cell:
			target_sprite = _find_building_sprite(worksite_id)
			target_type = "worksite"
			target_key = str(worksite_id)
	elif task_state == "constructing_building":
		var const_id: int = int(worker.get("construction_placement_id", -1))
		if const_id >= 0:
			var site_cell: Vector2i = worker.get("construction_site_cell", worker["cell"])
			if worker["cell"] == site_cell:
				target_sprite = _find_building_sprite(const_id)
				target_type = "construction"
				target_key = str(const_id)
	elif task_state == "gathering_marked_resource":
		var node_id: String = str(worker.get("resource_node_id", ""))
		if not node_id.is_empty():
			var node_cell: Vector2i = worker.get("resource_node_cell", worker["cell"])
			if worker["cell"] == node_cell:
				target_sprite = _find_decoration_sprite(node_id)
				target_type = "resource_node"
				target_key = node_id
	elif task_state == "gathering":
		var tree_id: String = str(worker.get("fruit_tree_id", ""))
		if not tree_id.is_empty():
			var tree_cell: Vector2i = worker.get("fruit_tree_cell", worker["cell"])
			if worker["cell"] == tree_cell:
				target_sprite = _find_decoration_sprite(tree_id)
				target_type = "fruit_tree"
				target_key = tree_id
	elif task_state == "unloading":
		var kitchen_id: int = int(worker.get("kitchen_id", -1))
		if kitchen_id >= 0:
			target_sprite = _find_building_sprite(kitchen_id)
			target_type = "kitchen"
			target_key = str(kitchen_id)

	if not is_instance_valid(target_sprite):
		return {}

	var peers: Array[String] = []
	for other_id in _workers:
		var other: Dictionary = _workers[other_id]
		var other_state: String = other.get("task_state", "")
		var other_standing: Vector2i = other.get("worksite_standing_cell", _worksites[worksite_id]["entry_cell"] if _worksites.has(worksite_id) else other["cell"])
		if target_type == "worksite" and other_state == "worksite" and int(other.get("worksite_id", -1)) == worksite_id and other["cell"] == other_standing:
			peers.append(other_id)
		elif target_type == "construction" and other_state == "constructing_building" and int(other.get("construction_placement_id", -1)) == int(target_key):
			peers.append(other_id)
		elif target_type == "resource_node" and other_state == "gathering_marked_resource" and str(other.get("resource_node_id", "")) == target_key:
			peers.append(other_id)
		elif target_type == "fruit_tree" and other_state == "gathering" and str(other.get("fruit_tree_id", "")) == target_key:
			peers.append(other_id)
		elif target_type == "kitchen" and other_state == "unloading" and int(other.get("kitchen_id", -1)) == int(target_key):
			peers.append(other_id)

	peers.sort()
	var slot_index := maxi(peers.find(worker_id), 0)
	var slot_count := maxi(peers.size(), 1)

	return _compute_sprite_work_anchor(target_sprite, slot_index, slot_count, worker.get("sprite"))


## 驻留时视觉位置与层级平滑更新：工作时进站位不挡路，离岗平滑回网格
func _update_resting_visual_position(worker_id: String, worker: Dictionary, delta: float) -> void:
	var sprite: Sprite2D = worker.get("sprite")
	if not is_instance_valid(sprite):
		return

	var work_spot := _get_work_visual_spot(worker_id, worker)
	if not work_spot.is_empty():
		var target_pos: Vector2 = work_spot["position"]
		var target_z: int = int(work_spot["z_index"])
		var dist := sprite.position.distance_to(target_pos)
		if dist > 0.5:
			_move_worker_toward(worker, target_pos, WALK_SPEED_PIXELS_PER_SECOND * delta)
			_workers[worker_id] = worker
			var logical_depth: int = int(_worker_render_z_index_provider.call(worker["cell"])) if _worker_render_z_index_provider.is_valid() else 0
			sprite.z_index = maxi(logical_depth, target_z)
			if sprite.position.distance_to(target_pos) <= 0.5:
				sprite.position = target_pos
				sprite.z_index = target_z
				_set_standing_frame(worker)
		else:
			sprite.position = target_pos
			sprite.z_index = target_z
			_set_standing_frame(worker)
	else:
		var rest_pos: Vector2 = _grid.cell_to_world_center(worker["cell"])
		var dist := sprite.position.distance_to(rest_pos)
		if dist > 0.5:
			_move_worker_toward(worker, rest_pos, WALK_SPEED_PIXELS_PER_SECOND * delta)
			_workers[worker_id] = worker
			if sprite.position.distance_to(rest_pos) <= 0.5:
				sprite.position = rest_pos
				_apply_worker_render_depth(sprite, worker["cell"])
				_set_standing_frame(worker)
		else:
			sprite.position = rest_pos
			_apply_worker_render_depth(sprite, worker["cell"])
			_set_standing_frame(worker)
