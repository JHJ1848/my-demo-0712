extends Node

## Five autonomous workers take staffed worksites, otherwise return to their plaza cells.
const WALK_SPEED_PIXELS_PER_SECOND := 80.0
const WALK_ANIM_FPS := 8.0
const WALK_ANIM_IDLE_FRAME := 0
const CARGO_CAPACITY := 20
const FRUIT_SEARCH_RANGE_CELLS := 48
const GATHER_SECONDS := 0.35
const UNLOAD_SECONDS := 0.1

signal assignments_changed
signal worker_cells_changed(cells: Array)
signal road_built(cell: Vector2i) # 工人修路落成后广播，供 main 侧登记世界元素注册表

var _grid
var _economy
var _traffic_tracker
var _road_network
var _fruit_tree_provider
var _workers: Dictionary = {}
var _worksites: Dictionary = {}
var _kitchen_tasks: Dictionary = {} # kitchen placement id -> worker id
var _claimed_fruit_trees: Dictionary = {} # registry id -> worker id
var _claimed_resource_nodes: Dictionary = {} # registry id -> Array[worker_id]
var _pending_construction_tasks: Dictionary = {} # placement_id -> {placement_id, cell, provider}
var _claimed_construction_sites: Dictionary = {} # placement_id -> worker_id
var _claimed_material_haulers: Dictionary = {} # placement_id -> worker_id
var _elapsed := 0.0
var _last_road_build_time := -1.0
var _last_highlight_cells: Array[Vector2i] = []
# 延迟派遣：标记变化只设脏位，由 _process 定时轮询实际派遣，避免单帧大量计算导致卡顿
var _dispatch_pending: bool = false
var _dispatch_timer: float = 0.0
const DISPATCH_INTERVAL: float = 0.5 # 每 0.5 秒尝试派遣一名工人
const IDLE_WANDER_INTERVAL: float = 5.0 # 每 5 秒选取一名空闲工人游走与发言
var _idle_wander_timer: float = 0.0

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


func configure(grid, economy, traffic_tracker, road_network, fruit_tree_provider) -> void:
	_grid = grid
	_economy = economy
	_traffic_tracker = traffic_tracker
	_road_network = road_network
	_fruit_tree_provider = fruit_tree_provider


func register_worker(worker_id: String, sprite: Sprite2D, plaza_cell: Vector2i, display_name: String = "") -> void:
	_workers[worker_id] = {"sprite": sprite, "plaza_cell": plaza_cell, "cell": plaza_cell, "worksite_id": -1, "dragging": false, "drag_origin_cell": plaza_cell, "route": [plaza_cell], "route_index": 1, "target_cell": plaza_cell, "task_state": "worksite", "cargo": {}, "kitchen_id": -1, "fruit_tree_id": "", "fruit_tree_cell": plaza_cell, "resource_node_id": "", "resource_node_cell": plaza_cell, "construction_placement_id": -1, "construction_site_cell": plaza_cell, "construction_provider": null, "task_ready_at": 0.0, "display_name": display_name}
	sprite.position = _grid.footprint_anchor(plaza_cell, Vector2i.ONE)
	_traffic_tracker.register_worker(worker_id, plaza_cell, _elapsed)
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
	_publish_worker_cells_if_changed()


func remove_worksite(placement_id: int) -> void:
	if _kitchen_tasks.has(placement_id):
		_cancel_kitchen_task(placement_id)
	_worksites.erase(placement_id)
	_refresh_assignments()


## 全部工人 id 枚举（存档导出用）。
func get_worker_ids() -> Array:
	return _workers.keys()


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
	sprite.position = _grid.footprint_anchor(settled_cell, Vector2i.ONE)
	_set_idle_frame(sprite)
	_workers[worker_id] = worker
	_traffic_tracker.set_worker_cell(worker_id, settled_cell)
	_rebuild_route(worker_id)
	_publish_worker_cells_if_changed()
	_request_dispatch()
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


## Marking a source or finishing a delivery invokes this discrete assignment pass.
## Each call assigns at most ONE worker to avoid per-frame spike; timer polling handles the rest.
func assign_marked_resource_tasks() -> int:
	var worker_id := _available_resource_worker()
	if worker_id.is_empty():
		_dispatch_pending = false
		return 0
	var worker: Dictionary = _workers[worker_id]
	# Pass empty dict: multiple workers allowed on the same node simultaneously
	var source: Dictionary = _fruit_tree_provider.find_nearest_marked_resource(worker["cell"], {})
	if source.is_empty():
		_dispatch_pending = false
		return 0
	worker["task_state"] = "to_marked_resource"
	worker["resource_node_id"] = source["id"]
	worker["resource_node_cell"] = source["cell"]
	worker["task_ready_at"] = 0.0
	_workers[worker_id] = worker
	# Register worker under this node (supports multiple)
	if not _claimed_resource_nodes.has(source["id"]):
		_claimed_resource_nodes[source["id"]] = []
	var node_list: Array = _claimed_resource_nodes[source["id"]]
	node_list.append(worker_id)
	_rebuild_route(worker_id)
	# 如果还有空闲工人，保持脏位以便下次轮询继续派遣
	_dispatch_pending = not _available_resource_worker().is_empty()
	return 1


## 只标记需要派遣，不立即执行，由 _process 定时消费
func _request_dispatch() -> void:
	_dispatch_pending = true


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
	assign_construction_tasks()


func assign_construction_tasks() -> int:
	var assigned := 0
	for placement_id in _pending_construction_tasks.duplicate():
		var task: Dictionary = _pending_construction_tasks[placement_id]
		var provider: Object = task["provider"]
		if not is_instance_valid(provider) or not provider.has_method("get_construction_status"):
			_pending_construction_tasks.erase(placement_id)
			continue
			
		var status: Dictionary = provider.get_construction_status(placement_id)
		if status.is_empty() or not status.get("is_constructing", false):
			_pending_construction_tasks.erase(placement_id)
			continue

		var materials_needed: Dictionary = status.get("materials_needed", {})
		var materials_complete: bool = status.get("materials_complete", false)
		
		# Phase 1: Material Hauling
		if not materials_complete and not materials_needed.is_empty():
			if not _claimed_material_haulers.has(placement_id):
				var worker_id := _available_resource_worker()
				if not worker_id.is_empty():
					var worker: Dictionary = _workers[worker_id]
					worker["task_state"] = "to_material_pickup"
					worker["construction_placement_id"] = placement_id
					worker["construction_site_cell"] = _worksites[placement_id]["entry_cell"] if _worksites.has(placement_id) else get_construction_entry_cell(task["cell"], task.get("size", Vector2i.ONE))
					worker["construction_provider"] = provider
					_workers[worker_id] = worker
					_claimed_material_haulers[placement_id] = worker_id
					
					if worker["cell"] == worker["plaza_cell"]:
						var cargo: Dictionary = provider.pickup_construction_material(placement_id, CARGO_CAPACITY)
						if not cargo.is_empty():
							worker["cargo"] = cargo
							worker["task_state"] = "to_construction_delivery"
						else:
							_claimed_material_haulers.erase(placement_id)
							worker["task_state"] = "worksite"
					_workers[worker_id] = worker
					_rebuild_route(worker_id)
					assigned += 1
			continue
			
		# Phase 2: Active Construction
		if materials_complete:
			if not _claimed_construction_sites.has(placement_id):
				var worker_id := _available_resource_worker()
				if not worker_id.is_empty():
					var worker: Dictionary = _workers[worker_id]
					worker["task_state"] = "to_construction"
					worker["construction_placement_id"] = placement_id
					worker["construction_site_cell"] = _worksites[placement_id]["entry_cell"] if _worksites.has(placement_id) else get_construction_entry_cell(task["cell"], task.get("size", Vector2i.ONE))
					worker["construction_provider"] = provider
					_workers[worker_id] = worker
					_claimed_construction_sites[placement_id] = worker_id
					_rebuild_route(worker_id)
					assigned += 1
	return assigned


func _process(delta: float) -> void:
	_elapsed += delta
	# 定时轮询派遣：每 DISPATCH_INTERVAL 秒尝试为待采集标记派遣一名工人
	_dispatch_timer += delta
	if _dispatch_pending and _dispatch_timer >= DISPATCH_INTERVAL:
		_dispatch_timer = 0.0
		assign_marked_resource_tasks()
	if not _pending_construction_tasks.is_empty():
		assign_construction_tasks()
		
	# 每 5 秒抽取一名空闲工人游走 1~3 格，东张西望并冒出聊天气泡
	_idle_wander_timer += delta
	if _idle_wander_timer >= IDLE_WANDER_INTERVAL:
		_idle_wander_timer = 0.0
		_trigger_random_idle_wander_and_chat()

	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker["dragging"]:
			continue
		_advance_kitchen_task(worker_id)
		_advance_marked_resource_task(worker_id)
		_advance_construction_task(worker_id, delta)
		
		_update_idle_look_around(worker_id, worker, delta)
		var active_sprite: Sprite2D = worker["sprite"]
		if is_instance_valid(active_sprite):
			_update_chat_bubble(active_sprite, delta)
			
		worker = _workers[worker_id]
		var route: Array = worker["route"]
		var route_index: int = worker["route_index"]
		if route_index >= route.size():
			_set_idle_frame(worker["sprite"], worker)
			continue
		var next_cell: Vector2i = route[route_index]
		var target: Vector2 = _grid.footprint_anchor(next_cell, Vector2i.ONE)
		var sprite: Sprite2D = worker["sprite"]
		var move_direction: Vector2 = target - sprite.position
		
		var speed_multiplier := 1.0
		if _road_network.has_road(worker["cell"]):
			speed_multiplier = 1.2
			
		sprite.position = sprite.position.move_toward(target, WALK_SPEED_PIXELS_PER_SECOND * speed_multiplier * delta)
		_update_walk_animation(sprite, move_direction)
		if sprite.position == target:
			worker["cell"] = next_cell
			worker["route_index"] = route_index + 1
			_workers[worker_id] = worker
			var traffic = _traffic_tracker.record_arrival(worker_id, next_cell, _elapsed, _grid.can_place(next_cell, Vector2i.ONE))
			if _grid.can_place(next_cell, Vector2i.ONE) and not _road_network.has_road(next_cell):
				if traffic >= 10:
					_road_network.place_road(next_cell)
					_road_network.remove_road_overlay(next_cell)
					road_built.emit(next_cell)
				elif traffic >= 1:
					_road_network.update_road_overlay(next_cell, traffic)
				else:
					_road_network.remove_road_overlay(next_cell)
			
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
	_publish_worker_cells_if_changed()


## 移动时按方向切换 front/back 帧序列；停止后回到 idle 帧。
## 等距 2:1 视角：向右下/左下走用正面帧，向左上/右上走用背面帧。
## 源图朝左，故向右（含右下/右上，x > 0）时水平翻转，向左时保持原向。
func _update_walk_animation(sprite: Sprite2D, move_direction: Vector2) -> void:
	var frames: Array
	if move_direction.y < 0.0:
		frames = sprite.get_meta("walk_frames_back", [])
		sprite.flip_h = move_direction.x > 0.0
	else:
		frames = sprite.get_meta("walk_frames_front", [])
		sprite.flip_h = move_direction.x < 0.0
		
	if frames.is_empty():
		return
	var frame_index := int((_elapsed * WALK_ANIM_FPS)) % frames.size()
	sprite.texture = frames[frame_index]
	if _grid != null and sprite.scale.y > 0.0 and sprite.scale.x > 0.0:
		sprite.offset.x = 0.0
		sprite.offset.y = -sprite.texture.get_height() * 0.5


## 恢复 idle 帧（第 0 帧），避免停止时停在中间帧；支持东张西望保持最后一次随机朝向。
func _set_idle_frame(sprite: Sprite2D, worker: Dictionary = {}) -> void:
	var is_back: bool = bool(worker.get("is_back_facing", false))
	var frames: Array
	if is_back:
		frames = sprite.get_meta("walk_frames_back", [])
	else:
		frames = sprite.get_meta("walk_frames_front", [])
	if frames.size() > WALK_ANIM_IDLE_FRAME:
		sprite.texture = frames[WALK_ANIM_IDLE_FRAME]
		if worker.has("is_flipped_h"):
			sprite.flip_h = bool(worker["is_flipped_h"])
		if _grid != null and sprite.scale.y > 0.0 and sprite.scale.x > 0.0:
			sprite.offset.x = 0.0
			sprite.offset.y = -sprite.texture.get_height() * 0.5


## 寻找距离 start_cell 在 1~3 格范围内随机可走行的格子
func _find_random_wander_cell(start_cell: Vector2i, min_steps: int = 1, max_steps: int = 3) -> Vector2i:
	if _grid == null:
		return start_cell
	var reachable: Array[Vector2i] = []
	var visited := {start_cell: 0}
	var queue: Array[Vector2i] = [start_cell]
	var directions: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	
	while not queue.is_empty():
		var curr: Vector2i = queue.pop_front()
		var dist: int = int(visited[curr])
		if dist >= max_steps:
			continue
		for dir in directions:
			var nxt: Vector2i = curr + dir
			if not visited.has(nxt) and _grid.is_footprint_in_bounds(nxt, Vector2i.ONE) and is_walkable_cell(nxt):
				visited[nxt] = dist + 1
				queue.append(nxt)
				if dist + 1 >= min_steps:
					reachable.append(nxt)
					
	if reachable.is_empty():
		return start_cell
	return reachable[randi() % reachable.size()]


## 每5秒随机抽取一个空闲工人，触发 1~3 格移动、东张西望和气泡闲话
func _trigger_random_idle_wander_and_chat() -> void:
	var candidate_ids: Array[String] = []
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker["dragging"]:
			continue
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
	
	# 移动 1~3 个格子
	var target_cell: Vector2i = _find_random_wander_cell(current_cell, 1, 3)
	if target_cell != current_cell:
		worker["target_cell"] = target_cell
		worker["route"] = _find_route(current_cell, target_cell)
		worker["route_index"] = 1
		
	# 设置“东张西望”状态（触发 2~4 次随机转向）
	worker["look_around_count"] = randi_range(2, 4)
	worker["look_around_timer"] = randf_range(0.4, 0.7)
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


## 更新“东张西望”（随机改变朝向）
func _update_idle_look_around(worker_id: String, worker: Dictionary, delta: float) -> void:
	var count: int = int(worker.get("look_around_count", 0))
	if count <= 0:
		return
	var timer: float = float(worker.get("look_around_timer", 0.0)) - delta
	if timer <= 0.0:
		count -= 1
		worker["look_around_count"] = count
		worker["look_around_timer"] = randf_range(0.6, 1.0)
		worker["is_back_facing"] = randf() > 0.5
		worker["is_flipped_h"] = randf() > 0.5
		_workers[worker_id] = worker
		var sprite: Sprite2D = worker["sprite"]
		if is_instance_valid(sprite):
			_set_idle_frame(sprite, worker)
	else:
		worker["look_around_timer"] = timer
		_workers[worker_id] = worker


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
	_request_dispatch()


func get_construction_entry_cell(origin: Vector2i, size: Vector2i) -> Vector2i:
	var candidates: Array[Vector2i] = [
		origin + size,
		Vector2i(origin.x + size.x, origin.y),
		Vector2i(origin.x, origin.y + size.y),
		Vector2i(origin.x - 1, origin.y),
		Vector2i(origin.x, origin.y - 1),
		Vector2i(origin.x - 1, origin.y - 1),
	]
	for cell in candidates:
		if is_walkable_cell(cell):
			return cell
	return origin + size


func _target_cell(worker: Dictionary) -> Vector2i:
	if worker.get("task_state", "worksite") == "to_resource" or worker.get("task_state", "worksite") == "gathering":
		return worker["fruit_tree_cell"]
	if worker.get("task_state", "worksite") == "to_marked_resource" or worker.get("task_state", "worksite") == "gathering_marked_resource":
		return worker["resource_node_cell"]
	if worker.get("task_state", "worksite") == "to_material_pickup":
		return worker["plaza_cell"]
	if worker.get("task_state", "worksite") in ["to_construction_delivery", "to_construction", "constructing_building"]:
		return worker.get("construction_site_cell", worker["plaza_cell"])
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


## Dijkstra 加权寻路：道路格代价=1，空地格代价=8，严格优先沿已有道路行走。
func _find_route(current: Vector2i, target: Vector2i) -> Array[Vector2i]:
	if current == target or not _grid.is_footprint_in_bounds(target, Vector2i.ONE) or not is_walkable_cell(target):
		return [current]
	const ROAD_COST := 1
	const OPEN_COST := 8 # 走空地代价远高于道路，自然收敛到已有路网
	var directions: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	# Dijkstra: 用 Array 模拟最小堆（规模通常 <200 格，性能可接受）
	var dist: Dictionary = {current: 0}
	var previous: Dictionary = {}
	# queue 元素: [cost, cell]
	var queue: Array = [[0, current]]
	while not queue.is_empty():
		queue.sort_custom(func(a, b): return a[0] < b[0])
		var entry: Array = queue.pop_front()
		var cost: int = int(entry[0])
		var cell: Vector2i = entry[1]
		if cell == target:
			var route: Array[Vector2i] = [target]
			var step: Vector2i = target
			while step != current:
				step = previous[step]
				route.push_front(step)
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
				queue.append([new_cost, next])
	return [current]


func _available_kitchen_worker(kitchen_id: int) -> String:
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker["worksite_id"] == kitchen_id and not worker["dragging"] \
				and worker.get("task_state", "worksite") == "worksite" and worker.get("cargo", {}).is_empty():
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
	if state == "to_material_pickup" and worker["cell"] == worker["plaza_cell"]:
		if is_instance_valid(provider) and provider.has_method("pickup_construction_material"):
			var cargo: Dictionary = provider.pickup_construction_material(placement_id, CARGO_CAPACITY)
			if cargo.is_empty():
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
	worker["task_state"] = "worksite"
	worker["construction_placement_id"] = -1
	worker["construction_provider"] = null
	_workers[worker_id] = worker
	_rebuild_route(worker_id)
	assign_construction_tasks()
	_request_dispatch()


func _finish_construction_task(worker_id: String) -> void:
	if not _workers.has(worker_id):
		return
	var worker: Dictionary = _workers[worker_id]
	var placement_id: int = int(worker.get("construction_placement_id", -1))
	if placement_id >= 0:
		_claimed_construction_sites.erase(placement_id)
		_pending_construction_tasks.erase(placement_id)
	worker["task_state"] = "worksite"
	worker["construction_placement_id"] = -1
	worker["construction_provider"] = null
	_workers[worker_id] = worker
	_rebuild_route(worker_id)
	assign_construction_tasks()
	_request_dispatch()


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
	_request_dispatch()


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
	_rebuild_route(worker_id)
	_request_dispatch()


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


