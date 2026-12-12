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
const CHOP_SHEETS := [
	preload("res://assets/processed/main/role_anim/male-worker-chop-8way.png"),
	preload("res://assets/processed/main/role_anim/female-worker-chop-8way.png"),
]
const MINE_SHEETS := [
	preload("res://assets/processed/main/role_anim/male-worker-mine-8way.png"),
	preload("res://assets/processed/main/role_anim/female-worker-mine-8way.png"),
]
const TOOL_FRAME_SIZE := Vector2(136, 128)
const TOOL_PIVOT := Vector2(68, 108.07)
const TOOL_FRAMES_PER_SECOND := 16
const CHOP_IMPACT_FRAME := 10 # 男女横斧共用第 11 张，见 render-worker-chop.py 的 tips[10]。
const ResourceArt := preload("res://src/world/resource_art.gd")
# 斧击高度处的树干半径除以各自源图宽度，排除地皮、侧枝和无树冠的树桩。
const TRUNK_RADIUS := {
	ResourceArt.ROOT + "item-002.png": 11.0 / 256.0,
	ResourceArt.ROOT + "item-003.png": 7.0 / 256.0,
	ResourceArt.ROOT + "item-004.png": 18.0 / 384.0,
	ResourceArt.ROOT + "item-005.png": 13.0 / 384.0,
}
const CHOP := &"chop_frame"
const MINE := &"mine_frame"
const GROUND_PROJECTION := Vector2(1.0, 0.5773502692)
const Facing := preload("res://src/world/building_facing.gd")
const FixedWorksites := preload("res://src/world/fixed_worksites.gd")
const ConstructionStages := preload("res://src/world/construction_stages.gd")
const Feedback := preload("res://src/world/map_item_click_feedback.gd")
const WorkerOcclusion := preload("res://src/world/worker_occlusion.gd")
const RoadTrafficTrackerClass := preload("res://src/world/road_traffic_tracker.gd")
const CARGO_CAPACITY := 20
const PARTIAL_PLAZA_BATCH_WAIT := 1.0 # 广场货少于一趟所需时，留一个游戏秒并单。
const STALLED_BATCH_WAIT := 8.0 # 常规补料或成品的同一尾量连续未增长时也能送达。
const FRUIT_SEARCH_RANGE_CELLS := 48
const GameOptions := preload("res://src/world/town_game_options.gd")
const UNLOAD_SECONDS := 0.1

signal assignments_changed
signal plaza_material_picked(at: Vector2, amount: int, capacity: int)
signal resource_gathered(at: Vector2, resource: String)
signal tree_chop_impact(resource_node_id: String)
signal chatter(at: Vector2, female: bool)
signal worker_cells_changed(cells: Array)
signal road_built(cell: Vector2i) # 工人修路落成后广播，供 main 侧登记世界元素注册表

var _grid
var _economy
var _traffic_tracker
var _road_network
var _fruit_tree_provider
var _occlusion_world
var _auto_gather: AutoGatherCoordinator
var _task_scheduler
var _workers: Dictionary = {}
var _worksites: Dictionary = {}
var _fixed := FixedWorksites.new()
var _kitchen_tasks: Dictionary = {} # kitchen placement id -> worker id
var _claimed_fruit_trees: Dictionary = {} # registry id -> worker id
var _claimed_resource_nodes: Dictionary = {} # registry id -> Array[worker_id]
var _pending_construction_tasks: Dictionary = {} # placement_id -> {placement_id, cell, provider}
var _animation_foot_offsets: Dictionary = {} # texture resource path -> cached bottom-foot offset
var _route_cache: Dictionary = {} # Vector4i(start, target) -> route
var _route_cache_revision := -1
var _elapsed := 0.0
var _last_road_build_time := -1.0
var _last_highlight_cells: Array[Vector2i] = []
var _waiting_since: Dictionary = {} # 连续可派任务上次认领的模拟时间
var _batch_waits: Dictionary = {} # job id -> {amount, delay, ready_at}，只记录尚在凑批的余量
var _last_synced_presence: Dictionary = {} # placement_id -> Vector2i(assigned, present)，工位在岗状态缓存降耗

# 延迟派遣：标记变化只设脏位，由 _process 定时轮询实际派遣，避免单帧大量计算导致卡顿
var _dispatch_pending: bool = false
var _dispatch_timer: float = 0.0
const DISPATCH_INTERVAL: float = 0.5 # 每 0.5 秒处理一轮派遣
# 工人工作站位垂直比例：贴图可见区域中心靠下，整体自顶向下 2/3 处（距底边 1/3）
const WORK_SPOT_VERTICAL_RATIO := 2.0 / 3.0
var _building_sprite_cache: Dictionary = {} # placement_id -> Sprite2D
var _decoration_sprite_cache: Dictionary = {} # registry_id -> Sprite2D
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
	# 行走、跑步和待机由 Main 预热，工具图集也只在初始化时建立透明遮罩。
	_occlusion_world = fruit_tree_provider if fruit_tree_provider != null and "_decoration_hit_index" in fruit_tree_provider else null
	if _occlusion_world != null:
		for sheet in CHOP_SHEETS + MINE_SHEETS:
			_occlusion_world._texture_metrics.register_texture(sheet)


## 协调器更换时按新标记重新派工。标记的内容由 Main 写入资源注册表。
func set_auto_gather_coordinator(coordinator: AutoGatherCoordinator) -> void:
	_auto_gather = coordinator
	if coordinator != null:
		coordinator.set_entry_provider(_resource_entry)
	mark_dispatch_pending()


## Main owns the universal grid-depth policy; visual anchoring never changes this logical-cell decision.
func _apply_worker_render_depth(sprite: Sprite2D, cell: Vector2i) -> void:
	sprite.z_index = int(_worker_render_z_index_provider.call(cell)) if _worker_render_z_index_provider.is_valid() else 0


func register_worker(worker_id: String, sprite: Sprite2D, plaza_cell: Vector2i, display_name: String = "", initial_cell: Vector2i = Vector2i(999999, 999999), facing_row: int = 0) -> void:
	_cache_animation_frame_foot_offsets(sprite)
	# 预留协作坐标：若传入有效初始坐标则使用 initial_cell，未传入则保持原行为使用 plaza_cell
	var spawn_cell: Vector2i = initial_cell if initial_cell != Vector2i(999999, 999999) else plaza_cell
	_workers[worker_id] = {"sprite": sprite, "plaza_cell": plaza_cell, "cell": spawn_cell, "worksite_id": -1, "worksite_standing_cell": spawn_cell, "dragging": false, "drag_origin_cell": spawn_cell, "route": [spawn_cell], "route_index": 1, "target_cell": spawn_cell, "task_state": "worksite", "cargo": {}, "kitchen_id": -1, "fruit_tree_id": "", "fruit_tree_cell": plaza_cell, "resource_node_id": "", "resource_node_cell": plaza_cell, "construction_placement_id": -1, "construction_site_cell": plaza_cell, "construction_provider": null, "task_ready_at": 0.0, "display_name": display_name}
	_workers[worker_id]["facing_row"] = facing_row
	if _occlusion_world != null:
		sprite.add_child(WorkerOcclusion.new(_occlusion_world, _workers[worker_id]))
	_set_standing_frame(_workers[worker_id])
	sprite.position = _grid.cell_to_world_center(spawn_cell)
	_apply_worker_render_depth(sprite, spawn_cell)
	_traffic_tracker.register_worker(worker_id, spawn_cell, _elapsed)
	var placement: Dictionary = _grid.get_placement_at(spawn_cell)
	if _door_anchor_for_placement(placement, Vector2i.MAX, true) == spawn_cell:
		# Main 恢复建筑后才生成工人。门内存档仍能从原门正常走出。
		_workers[worker_id]["work_exit"] = _door_anchor_for_placement(placement, Vector2i.MAX)
		_workers[worker_id]["work_building"] = placement.id
		_rebuild_route(worker_id)
	_refresh_assignments()
	_publish_worker_cells_if_changed()


func add_worksite(placement_id: int, entry_cell: Vector2i, required_workers: int) -> void:
	var is_new := not _worksites.has(placement_id)
	var site: Dictionary = _worksites.get_or_add(placement_id, {})
	site["entry_cell"] = entry_cell
	site["required_workers"] = required_workers
	if is_new:
		# 新登记及旧档恢复都由工人实际抵达后确认在岗。
		_economy.set_assigned_workers(placement_id, 0, 0)
	_refresh_assignments()


## 工位几何与交通单独保存，运单和实际货物随各自工人保存。
func export_state() -> Dictionary:
	var worksites: Dictionary = {}
	for placement_id in _worksites:
		var worksite: Dictionary = _worksites[placement_id]
		worksites[str(placement_id)] = {
			"entry_cell": [worksite["entry_cell"].x, worksite["entry_cell"].y],
			"required_workers": worksite["required_workers"],
			"fixed_workers": _fixed.ids_at(placement_id),
		}
	return {"worksites": worksites, "traffic": _traffic_tracker.export_state()}


## 按稳定的 worker_id 导出独立存档记录，区分广场归属格、实时逻辑格和在途货物。
func export_workers_for_save() -> Dictionary:
	var workers: Dictionary = {}
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		var sprite: Sprite2D = worker["sprite"]
		var plaza: Vector2i = worker["plaza_cell"]
		var cell: Vector2i = worker["cell"]
		workers[worker_id] = {
			"plaza_cell": [plaza.x, plaza.y],
			"cell": [cell.x, cell.y],
			"display_name": str(worker.get("display_name", "")),
			"avatar_index": int(sprite.get_meta("avatar_index", 0)),
			"facing_row": int(worker.get("facing_row", 0)),
			"cargo": worker.get("cargo", {}).duplicate(true),
			"logistics": export_worker_logistics(worker_id).duplicate(true),
			"fruit_cargo": worker.get("task_state") == "returning",
			"marked_cargo": worker.get("task_state") == "returning_marked_resource",
		}
		if worker.has("work_exit"):
			var outside: Vector2i = worker.work_exit
			workers[worker_id]["work_door"] = {"building": worker.work_building, "outside": [outside.x, outside.y]}
	return workers


## 轮换门的位置后，恢复时仍须区分原门和新门，避免在撤离途中读档被计为已到岗。
func restore_worker_door(worker_id: String, state: Dictionary) -> void:
	if state.is_empty():
		return
	var worker: Dictionary = _workers[worker_id]
	var placement_id: int = state.building
	if _grid.get_placement(placement_id).is_empty():
		return
	var outside: Array = state.outside
	worker["work_exit"] = Vector2i(int(outside[0]), int(outside[1]))
	worker["work_building"] = placement_id
	_rebuild_route(worker_id)


## 存档导入：建筑与道路恢复完成后调用，placement id 与落盘时一致（main 侧 place_with_id 保证）。
func import_state(state: Dictionary) -> void:
	restore_state(state)


func restore_state(state: Dictionary) -> void:
	_fixed.by_worker.clear()
	for id_key in state.get("worksites", {}):
		var worksite: Dictionary = state["worksites"][id_key]
		var entry: Array = worksite["entry_cell"]
		_worksites[int(id_key)] = {"entry_cell": Vector2i(int(entry[0]), int(entry[1])), "required_workers": int(worksite["required_workers"])}
		for id: String in worksite.get("fixed_workers", []):
			_fixed.by_worker[id] = int(id_key)
	_traffic_tracker.import_state(state.get("traffic", {}))
	_sync_all_worksite_presence()
	_refresh_assignments()


## 读档端已恢复经济的期初在途余额；此处只恢复背包和返程。
func restore_marked_delivery(worker_id: String, cargo: Dictionary) -> void:
	_return_gathered_cargo(worker_id, cargo)


func _return_gathered_cargo(worker_id: String, cargo: Dictionary) -> void:
	var worker: Dictionary = _workers[worker_id]
	worker["worksite_id"] = -1
	worker["task_state"] = "returning_marked_resource"
	worker["cargo"] = cargo.duplicate()
	_rebuild_route(worker_id)
	mark_dispatch_pending()


## 在途货物与尚未取货的预约都写入工人记录，仅保存可序列化的稳定端点。
func _haul_record(job: Dictionary) -> Dictionary:
	var record := {"id": str(job.id), "source": int(job.source), "destination": int(job.destination),
		"resource": str(job.resource), "output_resource": str(job.output_resource),
		"amount": int(job.amount), "construction": bool(job.get("construction", false)),
		"market_sale": bool(job.get("market_sale", false))}
	for key in ["source_cell", "destination_cell"]:
		if job.has(key):
			var cell: Vector2i = job[key]
			record[key] = [cell.x, cell.y]
	return record


func export_worker_logistics(worker_id: String) -> Dictionary:
	var worker: Dictionary = _workers[worker_id]
	var record: Dictionary = worker.get("logistics", {}).duplicate()
	if record.is_empty():
		if worker.cargo.is_empty():
			return {}
		var resource: String = worker.cargo.keys()[0]
		var destination: int = worker.kitchen_id if worker.kitchen_id >= 0 else 0
		record = {"id": "gathered_" + worker_id, "source": -1, "destination": destination,
			"resource": resource, "output_resource": resource, "amount": int(worker.cargo[resource]), "construction": false,
			"source_node": worker.get("cargo_source_node", worker.resource_node_id), "gathered": true}
	record.erase("_pickup_revision")
	record.erase("_pickup_cell")
	record["phase"] = "pickup" if worker.cargo.is_empty() else "delivery"
	if worker.task_state == "loading_at_plaza":
		record.phase = "loading_at_plaza"
		record["loading_elapsed"] = clampf(_elapsed - float(record._loading_started_at), 0.0, float(record.amount) / CARGO_CAPACITY)
		record.erase("_loading_started_at")
	record["cargo"] = worker.cargo.duplicate()
	return record


func restore_worker_logistics(worker_id: String, state: Dictionary) -> void:
	if state.is_empty():
		return
	var worker: Dictionary = _workers[worker_id]
	worker.worksite_id = -1
	worker["last_job_kind"] = "gather" if state.get("gathered", false) else "haul"
	if state.get("gathered", false) and int(state.destination) == 0:
		worker["cargo_source_node"] = state.get("source_node", "")
		_return_gathered_cargo(worker_id, state.cargo)
		return
	var record := state.duplicate()
	worker.cargo = record.cargo.duplicate()
	if state.get("phase") == "loading_at_plaza":
		record["_loading_started_at"] = _elapsed - float(record.loading_elapsed)
		record.erase("loading_elapsed")
	record.erase("cargo")
	record.erase("phase")
	worker["logistics"] = record
	_set_haul_state(worker)
	_rebuild_route(worker_id)
	mark_dispatch_pending()


func _set_haul_state(worker: Dictionary) -> void:
	var construction: bool = worker.logistics.get("construction", false)
	worker.construction_placement_id = worker.logistics.destination if construction else -1
	if worker.logistics.has("_loading_started_at"):
		worker.task_state = "loading_at_plaza"
	elif worker.cargo.is_empty():
		worker.task_state = "to_material_pickup" if construction else "to_logistics_pickup"
	else:
		worker.task_state = "to_construction_delivery" if construction else "to_logistics_delivery"


func _release_haul(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	worker.erase("logistics")
	worker.task_state = "worksite"
	worker.construction_placement_id = -1
	if _fixed.by_worker.has(worker_id):
		_return_to_factory(worker_id)
	else:
		_rebuild_route(worker_id)
	mark_dispatch_pending()


func _cancel_haul(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	if worker.cargo.is_empty():
		_release_haul(worker_id)
	else:
		# 目的地已消失，工人带着实物改送广场；不会在原坐标退款。
		worker.logistics.destination = 0
		worker.logistics.erase("destination_cell")
		worker.logistics.construction = false
		_set_haul_state(worker)
		_rebuild_route(worker_id)


func _validate_haul(worker_id: String, live_jobs: Dictionary) -> void:
	var worker: Dictionary = _workers[worker_id]
	var claim: Dictionary = worker.logistics
	var square := _square_cell(worker)
	var destination := _haul_entry(claim, "destination", square, worker.cell)
	if destination == Vector2i.MAX:
		_cancel_haul(worker_id)
		return
	if worker.cargo.is_empty():
		var offered: Dictionary = live_jobs.get(claim.id, {})
		var source := _haul_entry(claim, "source", square, worker.cell)
		if offered.is_empty() or not _can_fetch(worker_id, offered) or _travel_steps(_worker_exit_approach(worker), source) < 0 or _travel_steps(source, destination) < 0:
			_release_haul(worker_id)
			return
		# 同一市场同种材料可能从待售改作升级建材，端点和运单 id 都相同。
		claim.market_sale = offered.get("market_sale", false)
		var available: int = _haul_remainder(offered, worker_id).amount
		# 去取货途中可扩单。广场已在装的批次只随有效货量缩小。
		claim.amount = mini(claim.amount, available) if worker.task_state == "loading_at_plaza" else available
		if claim.amount <= 0:
			_release_haul(worker_id)
			return
	if worker.target_cell != _target_cell(worker) or (worker.route_index >= worker.route.size() and worker.cell != worker.target_cell):
		_rebuild_route(worker_id)


## 只有脚下命中端点才取送。返回本帧装货后剩余的行走时间。
func _advance_logistics(worker_id: String, delta: float) -> float:
	var worker: Dictionary = _workers[worker_id]
	if not worker.has("logistics"):
		return delta
	if worker.cell != worker.target_cell:
		return delta
	var target := _target_cell(worker)
	if not _at_transfer_point(worker, target):
		return delta
	var claim: Dictionary = worker.logistics
	var resource: String = claim.resource
	if worker.cargo.is_empty():
		# 装货期间由派工轮次复核、缩单。只在抵达和实际扣货时查一次实时供需。
		if worker.task_state == "loading_at_plaza" and _elapsed + 0.0000001 < float(claim._loading_started_at) + float(claim.amount) / CARGO_CAPACITY:
			return 0.0
		# 走到取货点时再次核实订单。期间被撤销的需求不会触发取货。
		var offered := 0
		for job: Dictionary in _economy.get_logistics_jobs():
			if job.id == claim.id and _can_fetch(worker_id, job):
				offered = _haul_remainder(job, worker_id).amount
				break
		if offered <= 0:
			_release_haul(worker_id)
			return delta
		if claim.source == 0:
			if worker.task_state != "loading_at_plaza":
				_begin_plaza_loading(worker, _elapsed - delta)
			else:
				offered = mini(offered, int(claim.amount))
			claim.amount = offered
			var ready_at: float = claim._loading_started_at + float(offered) / CARGO_CAPACITY
			if _elapsed + 0.0000001 < ready_at:
				return 0.0
			delta = clampf(_elapsed - ready_at, 0.0, delta)
			claim.erase("_loading_started_at")
		# 仓库扣账会同步发出资源信号。回调读取背包时，这批货物已在工人身上。
		claim.amount = offered
		worker.cargo = {resource: offered}
		_set_haul_state(worker)
		# 市场在实际提货时按目的地重算可售余量，保护途中新增的生产和建造需求。
		var taken: int = _economy.take_logistics_goods(claim.source, resource, offered, claim.destination)
		if taken <= 0:
			worker.cargo = {}
			_release_haul(worker_id)
			return delta
		claim.amount = taken
		worker.cargo[resource] = taken
		_rebuild_route(worker_id)
		if claim.source == 0:
			plaza_material_picked.emit(worker.sprite.global_position, taken, CARGO_CAPACITY)
		return delta
	var cargo: Dictionary = worker.cargo
	var amount: int = cargo[resource]
	# 入库信号可能同步触发保存。账本持有物品时背包和预约必须已清空。
	worker.cargo = {}
	worker.erase("logistics")
	if not _economy.put_logistics_goods(claim.destination, resource, amount):
		worker.cargo = cargo
		worker["logistics"] = claim
		_cancel_haul(worker_id)
		return delta
	if claim.get("gathered", false) and resource == "crop" and claim.destination != 0:
		_economy.record_gather_exp(amount)
	_release_haul(worker_id)
	return delta


func _begin_plaza_loading(worker: Dictionary, at: float) -> void:
	worker.logistics["_loading_started_at"] = at
	worker.task_state = "loading_at_plaza"


## 恢复流程重建世界前清空全部工人（含精灵）；新开局不受调用。
func remove_all_workers() -> void:
	for worker_id in _workers:
		var sprite: Sprite2D = _workers[worker_id]["sprite"]
		if is_instance_valid(sprite):
			sprite.queue_free()
	_workers.clear()
	_fixed.by_worker.clear()
	_last_synced_presence.clear()
	_waiting_since.clear()
	_batch_waits.clear()
	_pending_construction_tasks.clear()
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
	for id in _fixed.ids_at(placement_id):
		_fixed.by_worker.erase(id)
	for id in _workers:
		var worker: Dictionary = _workers[id]
		if worker.worksite_id == placement_id:
			_leave_worksite(id)
		elif worker.has("logistics") and worker.logistics.destination == placement_id:
			_cancel_haul(id)
	_building_sprite_cache.erase(placement_id)
	_last_synced_presence.erase(placement_id)
	cancel_construction_task(placement_id)
	_refresh_assignments()


## 工位位置迁移接口：原地更新入口与人数需求，重构关联工人路径
func relocate_worksite(placement_id: int, new_entry_cell: Vector2i, required_workers: int = -1) -> void:
	# 工地、升级中的住宅和暂停工厂也可能有在途工人。
	if _worksites.has(placement_id):
		_worksites[placement_id]["entry_cell"] = new_entry_cell
		if required_workers > 0:
			_worksites[placement_id]["required_workers"] = required_workers
	if _pending_construction_tasks.has(placement_id):
		_pending_construction_tasks[placement_id]["entry_cell"] = new_entry_cell
	var changed := false
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker.construction_placement_id == placement_id and worker.task_state in ["to_construction", "constructing_building"]:
			_retarget_construction(worker_id)
		elif worker.worksite_id == placement_id and _worksites.has(placement_id):
			_retarget_worksite(worker_id)
			changed = true
		elif worker.kitchen_id == placement_id or (worker.has("logistics") and placement_id in [worker.logistics.source, worker.logistics.destination]):
			_rebuild_route(worker_id)
	if changed:
		_sync_all_worksite_presence()
		assignments_changed.emit()
	mark_dispatch_pending()


func cancel_construction_task(placement_id: int) -> void:
	_pending_construction_tasks.erase(placement_id)
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker.has("logistics") and worker.logistics.get("construction", false) and worker.logistics.destination == placement_id:
			_cancel_haul(worker_id)
		elif worker.construction_placement_id == placement_id:
			_finish_construction_task(worker_id)


## 按登记顺序返回工人 ID，可供存档及监视面板遍历。
func get_worker_ids() -> Array:
	return _workers.keys()


func get_worker_count() -> int:
	return _workers.size()


func has_worker(worker_id: String) -> bool:
	return _workers.has(worker_id)


## 已登记工人的详情只在货物变化或重新打开时取快照，位置读取绑定当前实例。
func get_worker_detail(worker_id: String, previous_cargo: Dictionary, include_unchanged: bool) -> Dictionary:
	var worker: Dictionary = _workers[worker_id]
	var cargo: Dictionary = worker["cargo"]
	if not include_unchanged and cargo == previous_cargo:
		return {}
	# 待释放的头像仍可读取这名工人的最后一格，避免读到重建后的同名工人。
	return {
		"cargo": cargo.duplicate(),
		"read_worker_cell": func() -> Vector2i: return worker["cell"],
	}


func get_worker_snapshot(worker_id: String, include_route: bool = true) -> Dictionary:
	var worker: Dictionary = _workers.get(worker_id, {})
	if worker.is_empty():
		return {}
	var snapshot := worker.duplicate()
	snapshot["fixed_worksite_id"] = _fixed.by_worker.get(worker_id, -1)
	if not include_route:
		snapshot.erase("route")
	snapshot["at_worksite"] = worker.worksite_id >= 0 and _is_at_worksite(worker, _worksite_door(worker.worksite_id))
	return snapshot.duplicate(true)


func get_cargo_capacity() -> int:
	return CARGO_CAPACITY


func begin_drag(worker_id: String) -> bool:
	if not _workers.has(worker_id):
		return false
	var worker: Dictionary = _workers[worker_id]
	if worker["dragging"]:
		return false
	if worker.task_state == "loading_at_plaza":
		worker.logistics.erase("_loading_started_at")
		_set_haul_state(worker)
	worker["drag_origin_cell"] = worker["cell"]
	worker["dragging"] = true
	_clear_builder_pair(worker)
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
	var accepted: bool = not _grid.is_resource_cell(target_cell) and (_road_network.has_road(target_cell) or _grid.can_place(target_cell, Vector2i.ONE))
	var settled_cell: Vector2i = target_cell if accepted else worker["drag_origin_cell"]
	worker["cell"] = settled_cell
	worker.erase("threshold_step")
	if settled_cell != worker.drag_origin_cell:
		worker.erase("work_exit")
		worker.erase("work_building")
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
	if worker.task_state == "constructing_building" and _at_work_door(worker, worker.construction_placement_id, worker.construction_site_cell):
		_pair_builders(worker_id, worker)
	_publish_worker_cells_if_changed()
	mark_dispatch_pending()
	return {"ok": accepted, "cell": settled_cell}


func cancel_drag(worker_id: String) -> Dictionary:
	if not _workers.has(worker_id):
		return {"ok": false, "cell": Vector2i.ZERO}
	var worker: Dictionary = _workers[worker_id]
	return end_drag(worker_id, worker["drag_origin_cell"])


func refresh_assignments() -> void:
	_refresh_work_standing_workers()
	_refresh_assignments()


func is_walkable_cell(cell: Vector2i) -> bool:
	# 资源禁止穿行，旧档中重叠的道路也只有采空后才能重新通行。
	if _grid.is_resource_cell(cell):
		return false
	# 成桥只开放步行。踩踏成路仍以 can_place 判断，水面始终不能铺路。
	return _road_network.has_road(cell) or _grid.can_place(cell, Vector2i.ONE) or _grid.is_bridge_cell(cell)


func can_remove_waterwork(record: Dictionary) -> bool:
	if record.kind == "wheel" or not record.complete:
		return true
	var deck: Array = record.cells
	for worker: Dictionary in _workers.values():
		# 脚点与逻辑格在跨格途中不同，改派撤回时旧的下一步也可能已被替换。
		if worker.cell in deck or _grid.world_to_cell(worker.sprite.position) in deck:
			return false
		if worker.route_index < worker.route.size() and worker.route[worker.route_index] in deck:
			return false
	return true


## 工作站位判定：禁止站在道路上，必须为地图内空闲可站立格。
func _is_nonroad_standing_cell(cell: Vector2i) -> bool:
	return not _grid.is_resource_cell(cell) and not _road_network.has_road(cell) and _grid.can_place(cell, Vector2i.ONE)


## 根据建筑占格与朝向元数据，计算紧贴正对出口立面外侧 1 格宽的整条前缘格带，按距 Facing.door() 曼哈顿距离由近到远排序。
func _delivery_front_cells(placement: Dictionary) -> Array[Vector2i]:
	if placement.is_empty():
		return []
	var meta: Dictionary = placement.get("metadata", {})
	if not meta.has("definition_index") or not meta.has("quarter_turns"):
		return []
	var origin: Vector2i = placement["origin"]
	var size: Vector2i = placement["size"]
	var def_index: int = int(meta["definition_index"])
	var turns: int = int(meta["quarter_turns"])
	var mirrored: bool = bool(meta.get("mirrored", false))
	var door_cell: Vector2i = Facing.door(origin, size, def_index, turns, mirrored)
	var dir: Vector2i = Facing.direction(def_index, turns, mirrored)
	var cells: Array[Vector2i] = []
	if dir == Vector2i.RIGHT:
		for y in range(origin.y, origin.y + size.y):
			cells.append(Vector2i(origin.x + size.x, y))
	elif dir == Vector2i.LEFT:
		for y in range(origin.y, origin.y + size.y):
			cells.append(Vector2i(origin.x - 1, y))
	elif dir == Vector2i.DOWN:
		for x in range(origin.x, origin.x + size.x):
			cells.append(Vector2i(x, origin.y + size.y))
	elif dir == Vector2i.UP:
		for x in range(origin.x, origin.x + size.x):
			cells.append(Vector2i(x, origin.y - 1))
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := _route_manhattan(a, door_cell)
		var db := _route_manhattan(b, door_cell)
		if da != db:
			return da < db
		return a.x < b.x or (a.x == b.x and a.y < b.y)
	)
	return cells


func _perimeter_cells(origin: Vector2i, size: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var min_x := origin.x - 1
	var max_x := origin.x + size.x
	var min_y := origin.y - 1
	var max_y := origin.y + size.y
	for x in range(min_x, max_x + 1):
		cells.append(Vector2i(x, min_y))
	for y in range(min_y + 1, max_y + 1):
		cells.append(Vector2i(max_x, y))
	for x in range(max_x - 1, min_x - 1, -1):
		cells.append(Vector2i(x, max_y))
	for y in range(max_y - 1, min_y, -1):
		cells.append(Vector2i(min_x, y))
	return cells


## Facing.door 返回门外格，门内站位向建筑内收一格。
func _door_anchor_for_placement(placement: Dictionary, fallback: Vector2i, inside: bool = false) -> Vector2i:
	if placement.is_empty():
		return fallback
	var meta: Dictionary = placement.get("metadata", {})
	if meta.has("definition_index") and meta.has("quarter_turns"):
		var index: int = meta.definition_index
		var turns: int = meta.quarter_turns
		var mirrored: bool = meta.get("mirrored", false)
		var outside := Facing.door(placement.origin, placement.size, index, turns, mirrored)
		return outside - Facing.direction(index, turns, mirrored) if inside else outside
	return fallback


func _worksite_door(placement_id: int) -> Vector2i:
	if not _worksites.has(placement_id):
		return Vector2i.MAX
	return _door_anchor_for_placement(_grid.get_placement(placement_id), _worksites[placement_id].entry_cell, true)


func _construction_door(placement_id: int) -> Vector2i:
	if not _pending_construction_tasks.has(placement_id):
		return Vector2i.MAX
	return _door_anchor_for_placement(_grid.get_placement(placement_id), _pending_construction_tasks[placement_id].entry_cell, true)


func _work_approach(placement_id: int, door: Vector2i) -> Vector2i:
	return _door_anchor_for_placement(_grid.get_placement(placement_id), door)


func _work_door_open(placement_id: int, door: Vector2i) -> bool:
	if door == Vector2i.MAX:
		return false
	if _is_waterwork_task(placement_id):
		return not _grid.is_resource_cell(door) and _grid.can_place(door, Vector2i.ONE, true)
	var approach := _work_approach(placement_id, door)
	return _is_nonroad_standing_cell(door) if approach == door else is_walkable_cell(approach)


## 室内工作点只作为员工路线最后一格，地图导航始终以门外为终点。
func _work_travel_steps(worker: Dictionary, placement_id: int, door: Vector2i) -> int:
	if not _work_door_open(placement_id, door):
		return -1
	var approach := _work_approach(placement_id, door)
	var start := _worker_exit_approach(worker)
	if worker.cell == door and worker.get("work_exit", worker.cell) == approach:
		return 0
	if start != worker.cell and not is_walkable_cell(start):
		return -1
	var steps := _travel_steps(start, approach)
	if steps < 0:
		return -1
	return steps + _route_manhattan(worker.cell, start) + int(approach != door)


## 一栋建筑只允许在门内第一格工作。旧工位使用明确登记的入口。
func _worksite_standing_cell(worker_id: String, placement_id: int) -> Vector2i:
	var door := _worksite_door(placement_id)
	if _work_travel_steps(_workers[worker_id], placement_id, door) < 0:
		return Vector2i.MAX
	for other_id in _workers:
		var other: Dictionary = _workers[other_id]
		if other_id != worker_id and other.worksite_id >= 0 and other.worksite_id != placement_id and other.worksite_standing_cell == door:
			return Vector2i.MAX
	return door


func _construction_standing_cell(worker_id: String, placement_id: int) -> Vector2i:
	var door := _construction_door(placement_id)
	return door if _work_travel_steps(_workers[worker_id], placement_id, door) >= 0 else Vector2i.MAX


func _is_at_worksite(worker: Dictionary, door: Vector2i) -> bool:
	return not worker.dragging and worker.task_state == "worksite" and worker.worksite_standing_cell == door and _at_work_door(worker, worker.worksite_id, door)


func _at_work_door(worker: Dictionary, placement_id: int, door: Vector2i) -> bool:
	if worker.cell != door or not _work_door_open(placement_id, door):
		return false
	if _is_waterwork_task(placement_id):
		return worker.sprite.position == _grid.cell_to_world_center(door)
	var approach := _work_approach(placement_id, door)
	return approach == door or (worker.get("work_exit", Vector2i.MAX) == approach and worker.sprite.position == _grid.cell_to_world_center(door))


## 门口变更或被封时立刻校正旧预约，不能继续在已经失效的站位工作。
func _refresh_work_standing_workers(emit_change: bool = true) -> bool:
	var changed := false
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker.dragging:
			continue
		if worker.worksite_id >= 0 and worker.task_state == "worksite" and _worksites.has(worker.worksite_id):
			var door := _worksite_door(worker.worksite_id)
			if worker.worksite_standing_cell != door or not _work_door_open(worker.worksite_id, door):
				_retarget_worksite(worker_id)
				changed = true
		elif worker.task_state in ["to_construction", "constructing_building"]:
			var door := _construction_door(worker.construction_placement_id)
			if worker.construction_site_cell != door or not _work_door_open(worker.construction_placement_id, door):
				_retarget_construction(worker_id)
				changed = true
	if changed and emit_change:
		_sync_all_worksite_presence()
		assignments_changed.emit()
	return changed


func _retarget_worksite(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	var door := _worksite_standing_cell(worker_id, worker.worksite_id)
	worker.erase("process_tick")
	if door == Vector2i.MAX:
		worker.worksite_id = -1
	else:
		worker.worksite_standing_cell = door
	_rebuild_route(worker_id)


func _retarget_construction(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	_clear_builder_pair(worker)
	var door := _construction_standing_cell(worker_id, worker.construction_placement_id)
	if door == Vector2i.MAX:
		_finish_construction_task(worker_id)
	else:
		worker.construction_site_cell = door
		worker.task_state = "to_construction"
		_rebuild_route(worker_id)


## 朝向建筑的门外按普通道路处理。仅旧档登记的露天站位仍禁止自动成路。
func _is_legacy_work_cell(cell: Vector2i) -> bool:
	for jobs: Dictionary in [_worksites, _pending_construction_tasks]:
		for site in jobs:
			if jobs[site].entry_cell != cell or jobs[site].has("waterwork"):
				continue
			if _door_anchor_for_placement(_grid.get_placement(site), Vector2i.MAX) == Vector2i.MAX:
				return true
	return false


## 只对移动的下一格排队。停车或卸货可共享入口，正式工位保留独立站位。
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
		if stopping_at_worksite and not other_has_next and other["cell"] == next_cell and other["task_state"] == "worksite" and other["worksite_id"] >= 0 and other.worksite_id != worker.worksite_id:
			return false
	return true


func request_kitchen_supply(kitchen_id: int) -> bool:
	if _kitchen_tasks.has(kitchen_id) or not _worksites.has(kitchen_id) or not _is_finished_kitchen(_economy.get_building_snapshot(kitchen_id)):
		return false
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
		"entry_cell": get_construction_entry_cell(cell, size),
		"provider": provider
	}
	# 新工地可能占住邻居的工作门格，即使其物流交接格没有变化。
	refresh_assignments()


## 水利放置时已扣料，直接在可铺路的干岸施工，不生成建筑或运单。
func add_waterwork_task(id: int, entry: Vector2i, provider: Object) -> void:
	_pending_construction_tasks[id] = {"entry_cell": entry, "provider": provider, "waterwork": true}
	mark_dispatch_pending()


func _is_waterwork_task(id: int) -> bool:
	return _pending_construction_tasks.has(id) and _pending_construction_tasks[id].has("waterwork")


func _process(delta: float) -> void:
	_elapsed += delta
	_dispatch_timer += delta
	if _dispatch_timer >= DISPATCH_INTERVAL:
		# 合并帧跨过派工时刻时，已经站在资源点的工人应从该时刻起累计采集。
		var dispatch_at := _elapsed - (_dispatch_timer - DISPATCH_INTERVAL)
		_dispatch_timer = fmod(_dispatch_timer, DISPATCH_INTERVAL)
		_refresh_road_traffic()
		_retry_marked_deliveries()
		if _dispatch_pending or _workers.values().any(func(w): return _can_start_task(w) or w.worksite_id >= 0 or w.has("logistics")):
			_run_task_scheduler(dispatch_at)

	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker.dragging:
			continue
		_advance_kitchen_task(worker_id)
		_advance_marked_resource_task(worker_id)
		_advance_construction_task(worker_id, delta)
		var movement_delta := _advance_logistics(worker_id, delta)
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
			# 采集返程由周期派遣泵重试，厨房卸货由自己的计时器收尾。
			elif not worker.has("logistics") and worker.task_state not in ["worksite", "gathering", "gathering_marked_resource", "constructing_building", "unloading", "returning_marked_resource", "returning"]:
				# Target unreachable or route exhausted prematurely. Abort task gracefully.
				var state: String = worker.get("task_state", "")
				if state == "to_marked_resource":
					_finish_marked_resource_task(worker_id)
				elif state == "to_resource":
					_finish_kitchen_task(worker_id)
				elif state == "to_construction":
					_finish_construction_task(worker_id)
				else:
					worker["task_state"] = "worksite"
					_workers[worker_id] = worker
			worker = _workers[worker_id]
			if int(worker.get("route_index", 0)) >= (worker.get("route", []) as Array).size():
				_update_resting_visual_position(worker_id, worker, delta)
			continue
		var next_cell: Vector2i = route[route_index]
		var changing_cell: bool = next_cell != worker.cell
		var entering_work_door := false
		var interior_exit_step := false
		if changing_cell and not is_walkable_cell(next_cell):
			entering_work_door = next_cell == worker.target_cell and _worker_work_approach(worker, next_cell) == worker.cell and is_walkable_cell(worker.cell)
			interior_exit_step = _can_follow_interrupted_exit(worker, next_cell)
			if _grid.is_resource_cell(next_cell) or (not entering_work_door and not interior_exit_step):
				_set_standing_frame(worker)
				_rebuild_route(worker_id)
				continue
		if changing_cell and not _can_enter_cell(worker_id, next_cell):
			_set_standing_frame(worker)
			continue
		if entering_work_door or (changing_cell and worker.has("work_exit")):
			worker["threshold_step"] = next_cell
		var target: Vector2 = _grid.cell_to_world_center(next_cell)
		var sprite: Sprite2D = worker["sprite"]
		
		# 出发格的成熟度只决定原有移动速度；画面根据工人脚下的路面切换。
		var departure_cell: Vector2i = worker["cell"]
		var walk_multiplier: float = 1.0 + _road_network.get_road_maturity(departure_cell)
		var speed := WALK_SPEED_PIXELS_PER_SECOND * walk_multiplier
		var previous_position := sprite.position
		_move_worker_toward(worker, target, speed * movement_delta)
		_workers[worker_id] = worker
		if sprite.position == target:
			worker["cell"] = next_cell
			worker["route_index"] = route_index + 1
			worker.erase("threshold_step")
			if entering_work_door:
				worker["work_exit"] = departure_cell
				worker["work_building"] = _grid.get_placement_at(next_cell).id
			elif changing_cell and not interior_exit_step and worker.has("work_exit"):
				worker.erase("work_exit")
				worker.erase("work_building")
			_workers[worker_id] = worker
			_apply_worker_render_depth(sprite, next_cell)
			if next_cell != departure_cell:
				_record_road_step(worker_id, next_cell)
			
			if worker.get("task_state", "worksite") == "to_resource" and next_cell == worker["target_cell"]:
				worker = _workers[worker_id]
				_begin_gathering(worker, true)
				_workers[worker_id] = worker
			elif worker.get("task_state", "worksite") == "to_marked_resource" and next_cell == worker["target_cell"]:
				worker = _workers[worker_id]
				_begin_gathering(worker, false)
				_workers[worker_id] = worker
			elif worker.get("task_state", "worksite") == "returning" and next_cell == worker["target_cell"]:
				_unload_kitchen_crop(worker_id)
			elif worker.get("task_state", "worksite") == "returning_marked_resource" and next_cell == worker["target_cell"]:
				_unload_marked_resource(worker_id)
			elif worker.has("logistics") and next_cell == worker.target_cell:
				var travel_time := previous_position.distance_to(target) / speed
				_advance_logistics(worker_id, maxf(0.0, movement_delta - travel_time))
			elif worker.task_state == "to_construction" and next_cell == worker.target_cell:
				_advance_construction_task(worker_id, 0.0)
				
	# 每 5 秒抽取一名空闲工人游走 1~3 格，并冒出聊天气泡
	_idle_wander_timer += delta
	if _idle_wander_timer >= IDLE_WANDER_INTERVAL:
		_idle_wander_timer = 0.0
		_trigger_random_idle_wander_and_chat()
		
	_sync_all_worksite_presence()
	_publish_worker_cells_if_changed()


func _record_road_step(worker_id: String, cell: Vector2i) -> void:
	var is_empty := _is_nonroad_standing_cell(cell)
	var traffic: int = _traffic_tracker.record_arrival(worker_id, cell, _elapsed, is_empty)
	if not is_empty:
		return
	if traffic < RoadTrafficTrackerClass.TARGET_TRAFFIC:
		_road_network.update_road_overlay(cell, traffic)
	elif _is_legacy_work_cell(cell):
		_road_network.remove_road_overlay(cell)
	elif _road_network.place_road(cell):
		_traffic_tracker.clear_cell_traffic(cell)
		road_built.emit(cell)


## Refresh only cells with live road traffic, including when workers stop moving.
func _refresh_road_traffic() -> void:
	for cell in _traffic_tracker.get_traffic_cells():
		if not _is_nonroad_standing_cell(cell):
			_traffic_tracker.clear_cell_traffic(cell)
			_road_network.remove_road_overlay(cell)
		else:
			_road_network.update_road_overlay(cell, _traffic_tracker.get_traffic_in_window(cell, _elapsed))

func _sync_all_worksite_presence() -> void:
	for placement_id in _worksites:
		var assigned := 0
		var present := 0
		var door := _worksite_door(placement_id)
		for worker_id in _workers:
			var w: Dictionary = _workers[worker_id]
			if _fixed.by_worker.get(worker_id, w.worksite_id) == placement_id:
				assigned += 1
				if w.worksite_id == placement_id and _is_at_worksite(w, door):
					present += 1
					if not w.has("process_tick"):
						w["process_tick"] = _economy.get_tick_count()
		var state_vec := Vector2i(assigned, present)
		if _last_synced_presence.get(placement_id, Vector2i(-1, -1)) != state_vec:
			_last_synced_presence[placement_id] = state_vec
			_economy.set_assigned_workers(placement_id, assigned, present)

## 路线移动与视觉归位共用脚下地块的步态判定，实际速度仍取决于出发格。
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
	var cell: Vector2i = _grid.world_to_cell(sprite.position)
	if sprite.has_meta("run_frame") and _can_run_on_cell(worker, cell):
		worker["facing_row"] = _direction_row(direction)
		var run_time := float(worker.get("run_animation_time", 0.0)) + distance / RUN_REFERENCE_SPEED
		worker["run_animation_time"] = run_time
		_update_run_animation(sprite, direction, run_time)
	else:
		var walk_time := float(worker.get("walk_animation_time", 0.0)) + distance / WALK_SPEED_PIXELS_PER_SECOND
		worker["walk_animation_time"] = walk_time
		_update_walk_animation(sprite, direction, walk_time)
		# 停步朝向与实际显示的四向行走帧一致。
		worker["facing_row"] = (3 if sprite.flip_h else 5) if direction.y < 0.0 else (7 if sprite.flip_h else 1)


## 脚下形成的浅脚印不触发跑步。连续计数只在进入不同的相邻合格格子时递增。
func _can_run_on_cell(worker: Dictionary, cell: Vector2i) -> bool:
	var maturity: float = _road_network.get_road_maturity(cell)
	if maturity <= 0.0 or maturity < GameOptions.get_value("run_path_maturity"):
		worker.erase("run_surface_cell")
		worker["run_surface_count"] = 0
		return false
	if not worker.has("run_surface_cell") or worker.run_surface_cell != cell:
		var contiguous: bool = worker.has("run_surface_cell") and _route_manhattan(worker.run_surface_cell, cell) == 1
		worker["run_surface_count"] = int(worker.get("run_surface_count", 0)) + 1 if contiguous else 1
		worker["run_surface_cell"] = cell
	return worker.run_surface_count >= int(GameOptions.get_value("run_entry_cells"))


## 使用固定地面脚点；错开各工人的呼吸相位，站住只播放其最后可见朝向。
func _set_standing_frame(worker: Dictionary) -> void:
	worker.erase("run_surface_cell")
	worker["run_surface_count"] = 0
	var sprite: Sprite2D = worker["sprite"]
	if not sprite.has_meta("idle_frame"):
		return
	var row: int = worker.get("facing_row", 0)
	var column := (floori(_elapsed * 4.0) + int(sprite.get_meta("avatar_index"))) % 8
	var frame: AtlasTexture = sprite.get_meta("idle_frame")
	var region := Rect2(Vector2(column, row) * RUN_FRAME_SIZE, RUN_FRAME_SIZE)
	if frame.region != region:
		frame.region = region
	sprite.texture = frame
	sprite.flip_h = false
	sprite.offset = sprite.get_meta("prerender_offset") + worker.get("builder_offset", Vector2.ZERO)


func _direction_row(direction: Vector2) -> int:
	return posmod(roundi(atan2(direction.x, direction.y) / (PI / 4.0)), 8)


## 挥斧和挖掘各一秒一轮。使用采集开始时刻，不随每件入包清零，也不重复应用游戏倍速。
func _set_work_frame(worker: Dictionary, spot: Dictionary) -> void:
	if not spot.has("tool_row"):
		_set_standing_frame(worker)
		return
	var sprite: Sprite2D = worker.sprite
	var frame: AtlasTexture = sprite.get_meta(worker.tool_action)
	var continuing := sprite.texture == frame
	var seconds := _elapsed - float(worker.tool_started_at)
	var tick := floori(seconds * TOOL_FRAMES_PER_SECOND + 0.0000001)
	var column := tick % TOOL_FRAMES_PER_SECOND
	worker.facing_row = spot.tool_row
	var region := Rect2(Vector2(column, spot.tool_row) * TOOL_FRAME_SIZE, TOOL_FRAME_SIZE)
	if frame.region != region:
		frame.region = region
	sprite.texture = frame
	sprite.flip_h = false
	sprite.offset = TOOL_FRAME_SIZE * 0.5 - TOOL_PIVOT
	if worker.tool_action == CHOP:
		_emit_chop_impacts(worker, spot.target, tick, continuing)


## 用绝对接触轮次去重。连续挥斧允许跨帧，刚到位或提起放回时不补发先前的斧击。
func _emit_chop_impacts(worker: Dictionary, target: Sprite2D, tick: int, continuing: bool) -> void:
	var cycle := floori(float(tick - CHOP_IMPACT_FRAME) / TOOL_FRAMES_PER_SECOND)
	var previous: int = worker.get("chop_cycle", -1)
	if cycle <= previous:
		return
	worker["chop_cycle"] = cycle
	if not continuing:
		if tick % TOOL_FRAMES_PER_SECOND != CHOP_IMPACT_FRAME:
			return
		previous = cycle - 1
	if target.is_queued_for_deletion() or target.texture.resource_path not in TRUNK_RADIUS:
		return
	# 木材耗尽但仍有果实时树会留在场景中。
	var node: Dictionary = _fruit_tree_provider.get_resource_node(worker.resource_node_id)
	if node.get("remaining", 0) > 0:
		for _impact in range(previous + 1, cycle + 1):
			tree_chop_impact.emit(worker.resource_node_id)


## 图集由屏幕正下方起，每 45 度一行；换向时沿用当前步相和固定地面脚点。
func _update_run_animation(sprite: Sprite2D, move_direction: Vector2, run_time: float) -> void:
	var row := _direction_row(move_direction)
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
		if worker["dragging"] or worker.has("work_exit") or _fixed.by_worker.has(worker_id):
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
	chatter.emit(sprite.global_position, int(sprite.get_meta("avatar_index", 0)) % 2 == 1)
	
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


func _is_finished_kitchen(building: Dictionary) -> bool:
	return building.get("id", "") == "kitchen" and not building.get("is_constructing", false) and building.get("production_enabled", true)


func _can_start_task(worker: Dictionary) -> bool:
	return not worker.dragging and worker.worksite_id < 0 and worker.task_state in ["worksite", "idle_wander"] and worker.cargo.is_empty()


func _refresh_assignments() -> void:
	# 登记、读档及库存通知只唤醒正常调度，避免逐个生成工人时提前占位。
	mark_dispatch_pending()


## 选取建筑/工地/资源点的物流交接格：有朝向元数据时优先出口立面 1 格内非道路空闲格，
## 其次外围距门最近的非道路空闲格；若整圈无非道路格则回退至可走格保障物流交接。
func get_construction_entry_cell(origin: Vector2i, size: Vector2i) -> Vector2i:
	var preferred := Vector2i.MAX
	var placement: Dictionary = _grid.get_placement_at(origin)
	if not placement.is_empty() and placement.origin == origin and placement.size == size and placement.metadata.has("quarter_turns") and placement.metadata.has("definition_index"):
		var meta: Dictionary = placement.metadata
		preferred = Facing.door(origin, size, int(meta.definition_index), int(meta.quarter_turns), bool(meta.get("mirrored", false)))
		for cell in _delivery_front_cells(placement):
			if _is_nonroad_standing_cell(cell):
				return cell
	var candidates := _perimeter_cells(origin, size)
	# 优先外围距门最近的非道路空闲格
	var best_nonroad := Vector2i.MAX
	var best_nonroad_dist := 2147483647
	for cell in candidates:
		if not _is_nonroad_standing_cell(cell):
			continue
		if preferred == Vector2i.MAX:
			return cell
		var steps := _route_manhattan(preferred, cell)
		if steps < best_nonroad_dist:
			best_nonroad_dist = steps
			best_nonroad = cell
	if best_nonroad != Vector2i.MAX:
		return best_nonroad
	# 整圈无非道路空闲格时，回退至可走格（兼容物流交接与整圈铺路场景）
	if preferred != Vector2i.MAX and is_walkable_cell(preferred):
		return preferred
	var best := origin + size
	var distance := 2147483647
	for cell in candidates:
		if not is_walkable_cell(cell):
			continue
		if preferred == Vector2i.MAX:
			return cell
		var steps := _route_manhattan(preferred, cell)
		if steps < distance:
			distance = steps
			best = cell
	return best


func _target_cell(worker: Dictionary) -> Vector2i:
	if worker.get("task_state", "worksite") == "to_resource" or worker.get("task_state", "worksite") == "gathering":
		return worker["fruit_tree_cell"]
	if worker.get("task_state", "worksite") == "to_marked_resource" or worker.get("task_state", "worksite") == "gathering_marked_resource":
		return worker["resource_node_cell"]
	var plaza_target: Vector2i = _town_square_center_provider.call() if _town_square_center_provider.is_valid() else worker["plaza_cell"]
	if worker.get("task_state", "worksite") == "returning":
		var kitchen_id: int = int(worker.get("kitchen_id", -1))
		return _worksites[kitchen_id]["entry_cell"] if _worksites.has(kitchen_id) else plaza_target
	if worker.has("logistics"):
		return _haul_entry(worker.logistics, "source" if worker.cargo.is_empty() else "destination", plaza_target, worker.cell)
	if worker.get("task_state", "worksite") in ["to_construction_delivery", "to_construction", "constructing_building"]:
		return worker.get("construction_site_cell", plaza_target)
	if worker.get("task_state", "worksite") == "returning_marked_resource":
		return plaza_target
	var worksite_id: int = worker["worksite_id"]
	if worksite_id >= 0 and _worksites.has(worksite_id):
		return worker.get("worksite_standing_cell", _worksites[worksite_id]["entry_cell"])
	return worker["plaza_cell"]


func _worker_work_approach(worker: Dictionary, target: Vector2i) -> Vector2i:
	if worker.task_state == "worksite" and worker.worksite_id >= 0 and target == _worksite_door(worker.worksite_id):
		return _work_approach(worker.worksite_id, target)
	if worker.task_state in ["to_construction", "constructing_building"] and target == _construction_door(worker.construction_placement_id):
		return _work_approach(worker.construction_placement_id, target)
	return target


## 重叠搬迁可能把原门外也围入同一栋建筑。只给这栋建筑里原有的工人改用新门撤离。
func _worker_exit_approach(worker: Dictionary) -> Vector2i:
	if not worker.has("work_exit"):
		return worker.cell
	var old_exit: Vector2i = worker.work_exit
	if is_walkable_cell(old_exit):
		return old_exit
	if is_walkable_cell(worker.cell):
		# 搬迁后原站位已在室外，原门外即使被新占地覆盖，也可从脚下直接改道。
		return worker.cell
	var placement: Dictionary = _grid.get_placement(worker.work_building)
	if not placement.is_empty():
		var occupied := Rect2i(placement.origin, placement.size)
		if occupied.has_point(worker.cell) and occupied.has_point(old_exit):
			return _door_anchor_for_placement(placement, old_exit)
	return old_exit


func _can_follow_interrupted_exit(worker: Dictionary, next_cell: Vector2i) -> bool:
	if not worker.has("work_exit"):
		return false
	var outside := _worker_exit_approach(worker)
	if outside == worker.work_exit or outside == worker.cell or not is_walkable_cell(outside):
		return false
	var placement: Dictionary = _grid.get_placement(worker.work_building)
	var inside := _door_anchor_for_placement(placement, Vector2i.MAX, true)
	return Rect2i(placement.origin, placement.size).has_point(next_cell) and _route_manhattan(next_cell, inside) < _route_manhattan(worker.cell, inside)


func _rebuild_route(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	# 取消、采尽、装满和受阻都经此处改道，立即撤下工具，包括暂停中的取消。
	var leaving_tool: bool = worker.task_state != "gathering_marked_resource" and worker.has("tool_action")
	if leaving_tool:
		_clear_tool_action(worker)
	var target: Vector2i = _target_cell(worker)
	if worker.task_state == "loading_at_plaza" and not _at_transfer_point(worker, target):
		worker.logistics.erase("_loading_started_at")
		_set_haul_state(worker)
	worker["target_cell"] = target
	var current: Vector2i = worker.cell
	var approach := _worker_work_approach(worker, target)
	var start := _worker_exit_approach(worker)
	if start == current and worker.has("work_exit"):
		worker.erase("work_exit")
		worker.erase("work_building")
	var route: Array[Vector2i] = [current]
	# 门内格从不送入寻路。只有此员工的路线可拼接从门内走出的首步或走入的末步。
	if current != target or (approach != target and worker.get("work_exit", current) != approach):
		if start == current or is_walkable_cell(start):
			route = _find_route(start, approach)
			if route.back() == approach and approach != target and is_walkable_cell(approach):
				route.append(target)
			if start != current:
				var exit_path: Array[Vector2i] = [current]
				if start != worker.work_exit:
					var inside := _door_anchor_for_placement(_grid.get_placement(worker.work_building), Vector2i.MAX, true)
					var cell := current
					while cell != inside:
						if cell.x != inside.x:
							cell.x += signi(inside.x - cell.x)
						else:
							cell.y += signi(inside.y - cell.y)
						exit_path.append(cell)
				exit_path.append_array(route)
				route = exit_path
	# 在岸边半步改派时，先走回站位中心才能开工。
	elif _is_waterwork_task(worker.construction_placement_id) and worker.sprite.position != _grid.cell_to_world_center(current):
		route.append(current)
	# 工具站位可能偏离入口，离开时先退回边格，再走四邻路线，避免斜切相邻资源。
	if leaving_tool and route.size() > 1 and worker.sprite.position != _grid.cell_to_world_center(current):
		route.insert(1, current)
	# 门槛跨到一半时若改道，先走回逻辑格中心，再沿新路线前进。
	if worker.has("threshold_step") and (route.size() < 2 or route[1] != worker.threshold_step):
		if worker.sprite.position != _grid.cell_to_world_center(current):
			route.insert(1, current)
			worker["threshold_step"] = current
		else:
			worker.erase("threshold_step")
	worker["route"] = route
	worker["route_index"] = 1
	_workers[worker_id] = worker


## 建筑或道路变更后重新查图；同一版本的查询共用正反路线。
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
	var route: Array[Vector2i] = _grid.find_worker_path(current, target)
	if not route.is_empty():
		_cache_route_pair(current, target, route)
		return route
	# 网格不变时，等待返程的工人不必在每轮派遣重复搜索同一条断路。
	var blocked_route: Array[Vector2i] = [current]
	_route_cache[cache_key] = blocked_route
	if is_walkable_cell(current):
		var blocked_reverse: Array[Vector2i] = [target]
		_route_cache[Vector4i(target.x, target.y, current.x, current.y)] = blocked_reverse
	return blocked_route.duplicate()


## Enter-cell weights differ only by the two endpoints, so reversing an optimal route remains optimal.
func _cache_route_pair(current: Vector2i, target: Vector2i, route: Array[Vector2i]) -> void:
	_route_cache[Vector4i(current.x, current.y, target.x, target.y)] = route.duplicate()
	var reversed: Array = route.duplicate()
	reversed.reverse()
	_route_cache[Vector4i(target.x, target.y, current.x, current.y)] = reversed


func _route_manhattan(from: Vector2i, to: Vector2i) -> int:
	return absi(from.x - to.x) + absi(from.y - to.y)


func _advance_kitchen_task(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	if worker.task_state == "gathering":
		_gather_units(worker_id, true)
	elif worker.task_state == "unloading" and _elapsed >= worker.task_ready_at:
		_finish_kitchen_task(worker_id)


func _advance_marked_resource_task(worker_id: String) -> void:
	if _workers[worker_id].task_state == "gathering_marked_resource":
		_gather_units(worker_id, false)


## 按实际作业对象选工具。旧档可能保留与外观不一致的产出，动画不改库存或结算。
func _gather_action(node: Dictionary) -> StringName:
	var resource: String = node.get("resource_key", "")
	match node.get("display_kind", ""):
		"stone":
			return MINE
		"tree":
			return CHOP if resource == "wood" else &""
		"": # 仅有资源键的旧节点
			if resource == "wood":
				return CHOP
			if resource in ["stone", "coal", "iron_ore", "copper_ore"]:
				return MINE
	return &""


func _clear_tool_action(worker: Dictionary) -> void:
	worker.erase("tool_action")
	worker.erase("tool_started_at")
	worker.erase("chop_cycle")
	worker.erase("tool_slot")
	_set_standing_frame(worker)


func _begin_gathering(worker: Dictionary, kitchen: bool, started_at: float = -1.0) -> void:
	if worker.has("tool_action"):
		_clear_tool_action(worker)
	worker.task_state = "gathering" if kitchen else "gathering_marked_resource"
	worker["gather_progress"] = 0.0
	worker["gather_clock"] = _elapsed if started_at < 0.0 else started_at
	if not kitchen and worker.sprite.has_meta("idle_frame"):
		var node: Dictionary = _fruit_tree_provider.get_resource_node(worker.resource_node_id)
		var action := _gather_action(node)
		if action == &"":
			return
		# 每人每套动作只创建一个裁区。石材与旧档的露天矿石使用同一套铁镐。
		var sprite: Sprite2D = worker.sprite
		if not sprite.has_meta(action):
			var frame := AtlasTexture.new()
			var bank := CHOP_SHEETS if action == CHOP else MINE_SHEETS
			frame.atlas = bank[int(sprite.get_meta("avatar_index")) % 2]
			frame.filter_clip = true
			sprite.set_meta(action, frame)
		worker["tool_action"] = action
		worker["tool_started_at"] = worker.gather_clock


## 累计模拟时间的零头，每个事件只取一件。资源点耗尽时 Main 会同步撤销认领。
func _gather_units(worker_id: String, kitchen: bool) -> void:
	var worker: Dictionary = _workers[worker_id]
	var source_id: String = worker.fruit_tree_id if kitchen else worker.resource_node_id
	var entry: Vector2i = worker.fruit_tree_cell if kitchen else worker.resource_node_cell
	if worker.cell != entry or not is_walkable_cell(entry):
		if worker.cargo.is_empty():
			_release_empty_task(worker_id)
		else:
			_leave_source(worker_id, kitchen)
		return
	var elapsed: float = _elapsed - float(worker.gather_clock)
	worker.gather_clock = _elapsed
	worker.gather_progress += elapsed * GameOptions.get_value("gather_rate")
	while worker.gather_progress + 0.0000001 >= 1.0:
		worker.gather_progress -= 1.0
		var unit: Dictionary = _fruit_tree_provider.harvest_fruit_crop(source_id, 1) if kitchen else _fruit_tree_provider.harvest_marked_resource(source_id, 1)
		var resource: String = "crop" if kitchen else str(unit.get("resource_key", ""))
		if int(unit.get("amount", 0)) > 0:
			worker.cargo[resource] = int(worker.cargo.get(resource, 0)) + 1
			worker["cargo_source_node"] = source_id
			_economy.register_collected_cargo(resource, 1)
			if not kitchen:
				resource_gathered.emit(worker.sprite.global_position, resource)
		var empty: bool = int(unit.get("remaining_crop" if kitchen else "remaining", -1)) == 0 or int(unit.get("amount", 0)) == 0
		var limit: int = worker.fruit_reservation if kitchen else CARGO_CAPACITY
		if empty or worker.task_state not in ["gathering", "gathering_marked_resource"] or int(worker.cargo.get(resource, 0)) >= limit:
			if worker.cargo.is_empty():
				if kitchen:
					_finish_kitchen_task(worker_id)
				else:
					_finish_marked_resource_task(worker_id)
			else:
				_leave_source(worker_id, kitchen)
			return


func _advance_construction_task(worker_id: String, delta: float) -> void:
	var worker: Dictionary = _workers[worker_id]
	if worker.task_state not in ["to_construction", "constructing_building"]:
		return
	var door := _construction_door(worker.construction_placement_id)
	if worker.construction_site_cell != door or not _work_door_open(worker.construction_placement_id, door):
		_retarget_construction(worker_id)
		return
	if _at_work_door(worker, worker.construction_placement_id, door):
		worker.task_state = "constructing_building"
		if worker.construction_provider.advance_building_construction(worker.construction_placement_id, delta):
			_finish_construction_task(worker_id)
		elif not worker.has("builder_offset"):
			_pair_builders(worker_id, worker)


## 只改变绘制偏移。门内中心、门外路线和计时判定共用原坐标。
func _pair_builders(worker_id: String, worker: Dictionary) -> void:
	var site: int = worker.construction_placement_id
	if not worker.has("work_exit") or _is_waterwork_task(site):
		return
	var meta: Dictionary = _grid.get_placement(site).metadata
	if not ConstructionStages.is_staged(meta.definition_index):
		return
	for id in _workers:
		var peer: Dictionary = _workers[id]
		if id == worker_id or peer.dragging or peer.task_state != "constructing_building" or peer.construction_placement_id != site:
			continue
		var door: Vector2i = worker.cell
		if peer.construction_site_cell != door or not _at_work_door(peer, site, door):
			continue
		var building := _find_building_sprite(site)
		if not is_instance_valid(building):
			return
		# 由实际出入口推导墙面切线，旋转及镜像均用网格投影，按工号稳定分侧。
		var normal: Vector2i = worker.work_exit - door
		var side := Vector2i(-normal.y, normal.x) * (1 if worker_id < id else -1)
		var shift: Vector2 = _grid.cell_to_world_center(door + side) - _grid.cell_to_world_center(door)
		# 刚跨门的当帧尚未走驻留分支，后向门也要立即显示在施工层上方。
		worker.sprite.z_index = building.z_index + 1
		peer.sprite.z_index = building.z_index + 1
		_set_builder_shift(worker, shift)
		_set_builder_shift(peer, -shift)
		return


func _set_builder_shift(worker: Dictionary, shift: Vector2) -> void:
	var sprite: Sprite2D = worker.sprite
	if shift == Vector2.ZERO:
		worker.erase("builder_offset")
	else:
		worker["builder_offset"] = shift / Vector2(sprite.get_meta(Feedback.BASE_SCALE_META))
	_set_standing_frame(worker)
	Feedback.sync_hover_glow(sprite)


func _clear_builder_pair(worker: Dictionary) -> void:
	if not worker.has("builder_offset"):
		return
	for other: Dictionary in _workers.values():
		if other.construction_placement_id == worker.construction_placement_id and other.has("builder_offset"):
			_set_builder_shift(other, Vector2.ZERO)


func _finish_construction_task(worker_id: String) -> void:
	if not _workers.has(worker_id):
		return
	var worker: Dictionary = _workers[worker_id]
	_clear_builder_pair(worker)
	var placement_id: int = int(worker.get("construction_placement_id", -1))
	var provider: Object = worker.get("construction_provider")
	if placement_id >= 0:
		var status: Dictionary = provider.get_construction_status(placement_id) if is_instance_valid(provider) else {}
		if not status.get("is_constructing", false):
			_pending_construction_tasks.erase(placement_id)
	worker["task_state"] = "worksite"
	worker["construction_placement_id"] = -1
	worker["construction_provider"] = null
	_workers[worker_id] = worker
	_rebuild_route(worker_id)
	mark_dispatch_pending()


func _unload_kitchen_crop(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	if not _at_transfer_point(worker, _target_cell(worker)):
		return
	var amount: int = int(worker.get("cargo", {}).get("crop", 0))
	worker["cargo"] = {}
	if not _economy.put_logistics_goods(int(worker.kitchen_id), "crop", amount):
		worker.cargo = {"crop": amount}
		_cancel_kitchen_task(worker.kitchen_id)
		return
	_economy.record_gather_exp(amount)
	worker["task_state"] = "unloading"
	worker["task_ready_at"] = _elapsed + UNLOAD_SECONDS
	_workers[worker_id] = worker


## 寻路只在到达格中心时更新逻辑格。任务切换时精灵也可能还在上一岗位的工作站位。
func _at_transfer_point(worker: Dictionary, entry: Vector2i) -> bool:
	return worker.cell == entry and is_walkable_cell(entry) and worker.sprite.position.is_equal_approx(_grid.cell_to_world_center(entry))


func _retry_marked_deliveries() -> void:
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker.task_state not in ["returning_marked_resource", "returning"] or worker.dragging:
			continue
		var entry := _target_cell(worker)
		if _at_transfer_point(worker, entry):
			if worker.task_state == "returning":
				_unload_kitchen_crop(worker_id)
			else:
				_unload_marked_resource(worker_id)
		elif worker.target_cell != entry or (worker.cell != entry and worker.route_index >= worker.route.size()):
			_rebuild_route(worker_id)


func _unload_marked_resource(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	if not _at_transfer_point(worker, _target_cell(worker)):
		return
	# 每个资源入库时信号可能同步触发快照。未交付的其它货物仍保留在背包。
	for resource in worker.cargo.keys():
		var amount: int = worker.cargo[resource]
		worker.cargo.erase(resource)
		if not _economy.put_logistics_goods(0, resource, amount):
			worker.cargo[resource] = amount
	if worker.cargo.is_empty():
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
	mark_dispatch_pending()


## 返程只保留货物和交付目标，卸货不再持有采集名额。
func _leave_source(worker_id: String, kitchen: bool) -> void:
	var worker: Dictionary = _workers[worker_id]
	if kitchen:
		_claimed_fruit_trees.erase(worker.fruit_tree_id)
	else:
		_release_marked_slot(worker_id)
	worker.task_state = "returning" if kitchen else "returning_marked_resource"
	_rebuild_route(worker_id)


func _release_marked_slot(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	var resource_node_id := str(worker.get("resource_node_id", ""))
	if not resource_node_id.is_empty() and _claimed_resource_nodes.has(resource_node_id):
		var list: Array = _claimed_resource_nodes[resource_node_id]
		list.erase(worker_id)
		if list.is_empty():
			_claimed_resource_nodes.erase(resource_node_id)
	worker.resource_node_id = ""


func _finish_marked_resource_task(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	_release_marked_slot(worker_id)
	worker["task_state"] = "worksite"
	worker["cargo"] = {}
	worker["task_ready_at"] = 0.0
	_workers[worker_id] = worker
	_rebuild_route(worker_id)
	mark_dispatch_pending()


func _finish_kitchen_task(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	var kitchen_id: int = int(worker.get("kitchen_id", -1))
	var tree_id: String = str(worker.get("fruit_tree_id", ""))
	if kitchen_id >= 0:
		_kitchen_tasks.erase(kitchen_id)
	if _claimed_fruit_trees.get(tree_id) == worker_id:
		_claimed_fruit_trees.erase(tree_id)
	worker["task_state"] = "worksite"
	worker["cargo"] = {}
	worker["kitchen_id"] = -1
	worker["fruit_tree_id"] = ""
	worker["task_ready_at"] = 0.0
	_workers[worker_id] = worker
	_rebuild_route(worker_id)
	mark_dispatch_pending()


func _cancel_kitchen_task(kitchen_id: int) -> void:
	var worker_id: String = str(_kitchen_tasks.get(kitchen_id, ""))
	if worker_id.is_empty() or not _workers.has(worker_id):
		_kitchen_tasks.erase(kitchen_id)
		return
	var worker: Dictionary = _workers[worker_id]
	if not worker.cargo.is_empty():
		var cargo: Dictionary = worker.cargo.duplicate()
		_finish_kitchen_task(worker_id)
		_return_gathered_cargo(worker_id, cargo)
	else:
		_finish_kitchen_task(worker_id)


## 手动驻厂不依赖即时生产单，带货的工人先交货。
func assign_worker_to_worksite(worker_id: String, placement_id: int) -> bool:
	if not _workers.has(worker_id) or not _worksites.has(placement_id):
		return false
	var worker: Dictionary = _workers[worker_id]
	if not worker.cargo.is_empty():
		return false
	if _fixed.other_count(_workers, placement_id, worker_id) >= _worksites[placement_id].required_workers:
		return false
	if _worksite_standing_cell(worker_id, placement_id) == Vector2i.MAX:
		return false
	# 先验新岗，再释放原任务。缺料时也可驻厂，满员或不可达不改变原有预约。
	_release_empty_task(worker_id)
	if worker.dragging:
		cancel_drag(worker_id)
	_fixed.by_worker[worker_id] = placement_id
	_return_to_factory(worker_id)
	mark_dispatch_pending()
	_sync_all_worksite_presence()
	assignments_changed.emit()
	return true


func _return_to_factory(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	worker.task_state = "worksite"
	worker.worksite_id = _fixed.by_worker[worker_id]
	worker.last_job_kind = "process"
	_retarget_worksite(worker_id)


func _leave_worksite(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	worker.worksite_id = -1
	worker.erase("process_tick")
	_rebuild_route(worker_id)


func get_worksite_staff(placement_id: int) -> Array[Dictionary]:
	if not _worksites.has(placement_id):
		return []
	return _fixed.staff(_workers, placement_id)


func release_fixed_worker(worker_id: String) -> bool:
	if not _workers.has(worker_id) or not _fixed.by_worker.has(worker_id):
		return false
	_fixed.by_worker.erase(worker_id)
	var worker: Dictionary = _workers[worker_id]
	if worker.has("logistics"):
		# 已提货按原单交付，空手则立即腾出两端预约。
		if worker.cargo.is_empty():
			_release_haul(worker_id)
	else:
		_leave_worksite(worker_id)
	mark_dispatch_pending()
	_sync_all_worksite_presence()
	assignments_changed.emit()
	return true


func set_recruitment_enabled(placement_id: int, enabled: bool) -> void:
	if not _worksites.has(placement_id):
		return
	_worksites[placement_id]["recruitment_enabled"] = enabled
	if not enabled:
		for id in _workers:
			if _workers[id].worksite_id == placement_id and not _fixed.by_worker.has(id):
				_leave_worksite(id)
		_sync_all_worksite_presence()
		assignments_changed.emit()
	mark_dispatch_pending()


func set_dispatch_seed(value: int) -> void:
	_task_scheduler.set_dispatch_seed(value)


func _process_job(site: int, building: Dictionary) -> Dictionary:
	return {"id": "process_%d" % site, "kind": "process", "site": site,
		"output_resource": building.target_resource, "target_resources": building.target_resources}


func _gather_job(node_id: String, resource_node: Dictionary) -> Dictionary:
	return {"id": "gather_" + node_id, "kind": "gather", "node": node_id, "remaining": resource_node.remaining,
		"resource_node": resource_node, "entry": _resource_entry(resource_node), "output_resource": resource_node.resource_key}


## 每轮从世界状态重建同一批机会。目的地未到货的需求和来源尚未取出的库存分别扣除预约。
func _collect_jobs(fixed_inputs: Dictionary = {}) -> Array:
	var jobs: Array = []
	var marked := {}
	for node_id in _fruit_tree_provider.marked_ids():
		var resource_node: Dictionary = _fruit_tree_provider.get_resource_node(node_id)
		if resource_node.is_empty() or resource_node.remaining <= 0:
			continue
		marked[node_id] = true
		jobs.append(_gather_job(node_id, resource_node))
	for node_id in _claimed_resource_nodes.keys():
		if not marked.has(node_id):
			cancel_marked_resource_task(node_id)
			continue
		# 直接移除的工人不会再经过任务收尾，先清掉已离职的预约。
		var claims: Array = _claimed_resource_nodes[node_id]
		for i in range(claims.size() - 1, -1, -1):
			if not _workers.has(claims[i]):
				claims.remove_at(i)
		if claims.is_empty():
			_claimed_resource_nodes.erase(node_id)
	for tree_id in _claimed_fruit_trees.keys():
		if not _workers.has(_claimed_fruit_trees[tree_id]):
			_claimed_fruit_trees.erase(tree_id)
	var hungry := {}
	for site in _worksites:
		var building: Dictionary = _economy.get_building_snapshot(site)
		if building.get("can_staff_production", false):
			jobs.append(_process_job(site, building))
		elif fixed_inputs.has(site):
			hungry[site] = building
	for site in _kitchen_tasks.keys():
		if not _worksites.has(site):
			_cancel_kitchen_task(site)
		elif _kitchen_tasks[site] == "":
			var kitchen: Dictionary = _economy.get_building_snapshot(site)
			var needed: int = kitchen.upkeep_per_second.get("crop", 0) * _economy.INPUT_BUFFER_CYCLES - kitchen.input_inventory.get("crop", 0)
			if needed > 0 and _is_finished_kitchen(kitchen):
				jobs.append({"id": "supply_%d" % site, "kind": "gather", "kitchen": site, "needed": needed, "output_resource": "food"})
			else:
				_kitchen_tasks.erase(site)
	for raw_job: Dictionary in _economy.get_logistics_jobs():
		var job := raw_job.duplicate()
		job["kind"] = "haul"
		job["construction"] = _pending_construction_tasks.has(job.destination)
		jobs.append(job)
		if hungry.has(job.destination) and FixedWorksites.is_input(job, hungry[job.destination], _economy.INPUT_BUFFER_CYCLES):
			fixed_inputs[job.destination].append(job)
	for site in _pending_construction_tasks.keys():
		var task: Dictionary = _pending_construction_tasks[site]
		var status: Dictionary = task.provider.get_construction_status(site)
		if not status.get("is_constructing", false):
			cancel_construction_task(site)
		elif status.materials_complete:
			jobs.append({"id": "build_%d" % site, "kind": "build", "site": site, "output_resource": ""})
	return jobs


func _resource_entry(node: Dictionary, from: Vector2i = Vector2i.MAX) -> Vector2i:
	var footprint = node.get("footprint", Vector2i.ONE)
	if footprint is Array:
		footprint = Vector2i(footprint[0], footprint[1])
	var usual := get_construction_entry_cell(node.cell, footprint)
	if from == Vector2i.MAX:
		return usual if is_walkable_cell(usual) else Vector2i.MAX
	if _travel_steps(from, usual) >= 0:
		return usual
	return _reachable_edge(Rect2i(node.cell, footprint).grow(1), from)


func _logistics_entry(site: int, square: Vector2i) -> Vector2i:
	if site == 0:
		return square
	if _worksites.has(site):
		return _worksites[site].entry_cell
	if _pending_construction_tasks.has(site):
		var task: Dictionary = _pending_construction_tasks[site]
		return get_construction_entry_cell(task.cell, task.size)
	return Vector2i.MAX


## 散料堆使用经济层提供的地面格；居民房升级等无生产工位的建筑使用其实际入口。
func _haul_entry(job: Dictionary, end: String, square: Vector2i, from: Vector2i) -> Vector2i:
	var site: int = job[end]
	if site == 0:
		return square
	var cell = job.get(end + "_cell", Vector2i.MAX)
	var location: Vector2i = Vector2i(cell[0], cell[1]) if cell is Array else cell
	if site > 0:
		if not _economy.has_building(site):
			return Vector2i.MAX
		var placement: Dictionary = _grid.get_placement(site)
		if not placement.is_empty():
			# 原地转向后，旧运单中的坐标仍可能处于外围。实际交接始终跟随当前入口。
			if placement.metadata.has("quarter_turns"):
				return _economy.get_logistics_cell(site)
			var perimeter := Rect2i(placement.origin, placement.size).grow(1)
			if perimeter.has_point(location) and is_walkable_cell(location):
				return location
			return get_construction_entry_cell(placement.origin, placement.size)
		return location if location != Vector2i.MAX else _logistics_entry(site, square)
	if location == Vector2i.MAX or is_walkable_cell(location):
		return location
	# 清场木石可能埋在新建筑占地内，工人从占地周围真实可达的格子取件。
	var revision: int = _grid.get_navigation_revision()
	if job.get("_pickup_revision", -1) == revision:
		return job._pickup_cell
	var placement: Dictionary = _grid.get_placement_at(location)
	var area := Rect2i(location, Vector2i.ONE).grow(1) if placement.is_empty() else Rect2i(placement.origin, placement.size).grow(1)
	var best := _reachable_edge(area, from)
	job["_pickup_revision"] = revision
	job["_pickup_cell"] = best
	return best


## 资源点或散料被挡时从可达的外围选取站位；比较的是实际路线步数。
func _reachable_edge(area: Rect2i, from: Vector2i) -> Vector2i:
	var best := Vector2i.MAX
	var steps := 2147483647
	# 外部起点投影到最近的外围格；若路线达到几何下界，其余格不可能更近。
	if not area.has_point(from):
		var nearest := from.clamp(area.position, area.end - Vector2i.ONE)
		var distance := _travel_steps(from, nearest)
		if distance >= 0:
			if distance == _route_manhattan(from, nearest):
				return nearest
			best = nearest
			steps = distance
	for x in range(area.position.x, area.end.x):
		for y in range(area.position.y, area.end.y):
			if x != area.position.x and x != area.end.x - 1 and y != area.position.y and y != area.end.y - 1:
				continue
			var candidate := Vector2i(x, y)
			if _route_manhattan(from, candidate) >= steps or not is_walkable_cell(candidate):
				continue
			var distance := _travel_steps(from, candidate)
			if distance >= 0 and distance < steps:
				steps = distance
				best = candidate
	return best


func _travel_steps(start: Vector2i, target: Vector2i) -> int:
	if start == Vector2i.MAX or target == Vector2i.MAX or not is_walkable_cell(target):
		return -1
	if start == target:
		return 0
	var route := _find_route(start, target)
	return route.size() - 1 if route.size() > 1 else -1


func _square_cell(worker: Dictionary) -> Vector2i:
	return _town_square_center_provider.call() if _town_square_center_provider.is_valid() else worker.plaza_cell


## 果树直供和仓库来货共占一个缺口；已取货只占目的地，不再占来源库存。
func _reserved_delivery(worker: Dictionary, site: int, resource: String) -> int:
	var claim: Dictionary = worker.get("logistics", {})
	if claim.get("destination") == site and claim.get("resource") == resource:
		return int(claim.amount)
	if resource == "crop" and worker.kitchen_id == site:
		if worker.task_state in ["to_resource", "gathering"]:
			return worker.fruit_reservation
		return int(worker.cargo.get(resource, 0))
	return 0


## 一次扫描算出本趟目标和实际可取量。复核已有预约时排除本人，查询不改运单或计时。
func _haul_remainder(job: Dictionary, exclude_worker: String = "") -> Dictionary:
	var supply: int = job.available
	var demand: int = job.needed
	for worker_id in _workers:
		if worker_id == exclude_worker:
			continue
		var worker: Dictionary = _workers[worker_id]
		var claim: Dictionary = worker.get("logistics", {})
		if claim.get("source") == job.source and claim.get("resource") == job.resource and worker.cargo.is_empty():
			# 可售余量已扣除生产、建造和存仓需求，只再扣其他市场的未提货预约。
			if not job.get("market_sale", false) or claim.get("market_sale", false):
				supply -= int(claim.amount)
		if job.destination != 0:
			demand -= _reserved_delivery(worker, job.destination, job.resource)
	var target := mini(CARGO_CAPACITY, demand)
	return {"target": target, "amount": mini(target, mini(job.amount, supply))}


## 仅新单推进合批等待，更新运单放行时间并返回当前可派件数。
func _update_batch_wait(job: Dictionary) -> int:
	var remaining := _haul_remainder(job)
	var amount: int = remaining.amount
	var delay := 0.0
	if not job.get("batch_ready", true) or amount < int(job.get("batch_min_amount", 1)):
		delay = STALLED_BATCH_WAIT
	elif job.source == 0 and amount < remaining.target:
		delay = PARTIAL_PLAZA_BATCH_WAIT
	if amount <= 0 or delay == 0.0:
		_batch_waits.erase(job.id)
		job.erase("batch_available_at")
		return amount
	var waiting: Dictionary = _batch_waits.get(job.id, {})
	if waiting.get("amount") != amount or waiting.get("delay") != delay:
		waiting = {"amount": amount, "delay": delay, "ready_at": _elapsed + delay}
		_batch_waits[job.id] = waiting
	job["batch_available_at"] = waiting.ready_at
	return amount if _elapsed + 0.0000001 >= waiting.ready_at else 0


## 同轮前一人可能刚领走一批。逐人重看余量并更新等待，仍在可达性筛选前观察。
func _observe_job_candidate(worker_id: String, raw: Dictionary) -> Dictionary:
	var worker: Dictionary = _workers[worker_id]
	var job := raw.duplicate()
	var start := _worker_exit_approach(worker)
	if start != worker.cell and not is_walkable_cell(start):
		return {}
	var entry: Vector2i
	var distance := -1
	var extra_steps := 0
	var crowd := 0
	match job.kind:
		"haul":
			var amount := _update_batch_wait(job)
			if amount <= 0:
				return {}
			job.amount = amount
			var square := _square_cell(worker)
			entry = _haul_entry(job, "source", square, start)
			var destination := _haul_entry(job, "destination", square, entry)
			if entry == Vector2i.MAX or not is_walkable_cell(entry):
				return {}
			extra_steps = _travel_steps(entry, destination)
			for other: Dictionary in _workers.values():
				if other.get("logistics", {}).get("id", "") == job.id:
					crowd += 1
		"process":
			if not _worksites[job.site].get("recruitment_enabled", true):
				return {}
			crowd = _fixed.other_count(_workers, job.site, worker_id)
			if crowd >= _worksites[job.site].required_workers:
				return {}
			entry = _worksite_standing_cell(worker_id, job.site)
			distance = _work_travel_steps(worker, job.site, entry)
		"build":
			for other: Dictionary in _workers.values():
				if other.construction_placement_id == job.site and other.task_state in ["to_construction", "constructing_building"]:
					crowd += 1
			if crowd >= 2:
				return {}
			entry = _construction_standing_cell(worker_id, job.site)
			distance = _work_travel_steps(worker, job.site, entry)
		"gather":
			if job.has("kitchen"):
				if _kitchen_tasks.get(job.kitchen, "") != "":
					return {}
				var excluded := _claimed_fruit_trees.duplicate()
				var tree: Dictionary
				while true:
					tree = _fruit_tree_provider.find_nearest_fruit_tree(start, FRUIT_SEARCH_RANGE_CELLS, excluded)
					if tree.is_empty():
						return {}
					if _claimed_resource_nodes.get(tree.id, []).size() >= ResourceNodeService.gather_limit(_fruit_tree_provider.get_resource_node(tree.id)):
						excluded[tree.id] = true
						continue
					entry = _resource_entry(tree, start)
					if entry != Vector2i.MAX:
						break
					excluded[tree.id] = true
				var needed: int = job.needed
				for other: Dictionary in _workers.values():
					needed -= _reserved_delivery(other, job.kitchen, "crop")
				if needed <= 0:
					return {}
				job["amount"] = mini(needed, mini(CARGO_CAPACITY, int(tree.get("remaining_crop", CARGO_CAPACITY))))
				job["node"] = tree.id
				extra_steps = _travel_steps(entry, _worksites[job.kitchen].entry_cell)
			else:
				var remaining: int = job.remaining
				# 同一点的采果、手动与自动采集共用名额。出发时占用，离开时释放。
				crowd = int(_claimed_fruit_trees.has(job.node))
				for id in _claimed_resource_nodes.get(job.node, []):
					var gatherer: Dictionary = _workers[id]
					if gatherer.task_state in ["to_marked_resource", "gathering_marked_resource"]:
						crowd += 1
						remaining -= CARGO_CAPACITY - int(gatherer.cargo.get(job.output_resource, 0))
				if remaining <= 0 or crowd >= ResourceNodeService.gather_limit(job.get("resource_node", {})):
					return {}
				entry = job.entry
			if job.has("resource_node") and _travel_steps(start, entry) < 0:
				entry = _resource_entry(job.resource_node, start)
				if entry == Vector2i.MAX or not is_walkable_cell(entry):
					return {}
				extra_steps = _travel_steps(entry, _square_cell(worker))
	if extra_steps < 0:
		return {}
	if job.kind not in ["process", "build"]:
		distance = _travel_steps(start, entry)
		if distance >= 0:
			distance += _route_manhattan(start, worker.cell)
	if distance < 0:
		return {}
	job["entry"] = entry
	job["distance"] = distance + extra_steps
	job["crowding"] = crowd
	return job


func _choose_worker_job(worker_id: String, jobs: Array, scarcity: Dictionary) -> Dictionary:
	var candidates: Array = []
	for raw: Dictionary in jobs:
		var job := _observe_job_candidate(worker_id, raw)
		if job.is_empty():
			continue
		_task_scheduler.apply_resource_pressure(job, scarcity)
		job["waiting"] = _elapsed - float(_waiting_since.get(job.id, _elapsed))
		candidates.append(job)
	return _task_scheduler.choose_candidate(candidates, _workers[worker_id].get("last_job_kind", ""))


func _start_job(worker_id: String, job: Dictionary, dispatch_at: float = -1.0) -> void:
	var worker: Dictionary = _workers[worker_id]
	worker["last_job_kind"] = job.kind
	_waiting_since[job.id] = _elapsed
	match job.kind:
		"process":
			worker.task_state = "worksite"
			worker.worksite_id = job.site
			worker.worksite_standing_cell = job.entry
			worker.erase("process_tick")
		"gather":
			var kitchen := job.has("kitchen")
			if kitchen:
				_kitchen_tasks[job.kitchen] = worker_id
				_claimed_fruit_trees[job.node] = worker_id
				worker.kitchen_id = job.kitchen
				worker.fruit_tree_id = job.node
				worker.fruit_tree_cell = job.entry
				worker["fruit_reservation"] = job.amount
				worker.task_state = "to_resource"
			else:
				if not _claimed_resource_nodes.has(job.node):
					_claimed_resource_nodes[job.node] = []
				_claimed_resource_nodes[job.node].append(worker_id)
				worker.resource_node_id = job.node
				worker.resource_node_cell = job.entry
				worker.task_state = "to_marked_resource"
			if worker.cell == job.entry:
				_begin_gathering(worker, kitchen, dispatch_at)
		"build":
			worker.task_state = "to_construction"
			worker.construction_site_cell = job.entry
			worker.construction_placement_id = job.site
			worker.construction_provider = _pending_construction_tasks[job.site].provider
		"haul":
			_batch_waits.erase(job.id)
			worker["logistics"] = _haul_record(job)
			worker.task_state = "to_material_pickup" if job.get("construction", false) else "to_logistics_pickup"
			worker.construction_placement_id = job.destination if job.get("construction", false) else -1
			if job.source == 0 and _at_transfer_point(worker, job.entry):
				var assigned_at := _elapsed if dispatch_at < 0.0 else dispatch_at
				_begin_plaza_loading(worker, maxf(assigned_at, float(job.get("batch_available_at", assigned_at))))
	_rebuild_route(worker_id)


func _can_fetch(worker_id: String, job: Dictionary) -> bool:
	if not _fixed.by_worker.has(worker_id):
		return true
	var site := _fixed.by_worker[worker_id]
	return job.destination == site and FixedWorksites.is_input(
		job, _economy.get_building_snapshot(site), _economy.INPUT_BUFFER_CYCLES)


## 先复用已预约的货物，再让缺料的固定工竞争本厂原料。回厂和在途都保留岗位。
func _dispatch_fixed(deliveries: Dictionary, scarcity: Dictionary, dispatch_at: float) -> bool:
	var changed := false
	for id in _fixed.by_worker:
		var worker: Dictionary = _workers.get(id, {})
		if worker.is_empty() or worker.dragging or worker.has("logistics"):
			continue
		var site := _fixed.by_worker[id]
		if worker.worksite_id != site or (worker.cell != worker.target_cell and worker.route_index >= worker.route.size()):
			_return_to_factory(id)
			changed = true
		if worker.worksite_id < 0 or deliveries[site].is_empty():
			continue
		var choice := _choose_worker_job(id, deliveries[site], scarcity)
		if not choice.is_empty():
			worker.worksite_id = -1
			worker.erase("process_tick")
			_start_job(id, choice, dispatch_at)
			changed = true
	return changed


func _run_task_scheduler(dispatch_at: float = -1.0) -> void:
	var fixed_inputs := {}
	for site in _fixed.by_worker.values():
		fixed_inputs[site] = []
	var jobs := _collect_jobs(fixed_inputs)
	var live_jobs := {}
	for job: Dictionary in jobs:
		live_jobs[job.id] = job
		if not _waiting_since.has(job.id):
			_waiting_since[job.id] = _elapsed if dispatch_at < 0.0 else dispatch_at
	for id in _waiting_since.keys():
		if not live_jobs.has(id):
			_waiting_since.erase(id)
			_batch_waits.erase(id)
	var changed := _refresh_work_standing_workers(false)
	var scarcity: Dictionary = _economy.get_scarcity_snapshot()
	# 先把所有既有运单按两端实物补足，再让空手工人竞争余量，与工人登记顺序无关。
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if not worker.dragging and worker.has("logistics"):
			_validate_haul(worker_id, live_jobs)
	# 即使工人都在忙也观察实际尾量；运单已覆盖的需求清掉原来的等待时间。
	for job: Dictionary in jobs:
		if job.kind == "haul":
			_update_batch_wait(job)
	if _dispatch_fixed(fixed_inputs, scarcity, dispatch_at):
		changed = true
	var can_expand := _auto_gather != null
	for worker_id in _workers:
		var worker: Dictionary = _workers[worker_id]
		if worker.dragging or _fixed.by_worker.has(worker_id):
			continue
		if worker.worksite_id >= 0 and worker.task_state == "worksite":
			var site: int = worker.worksite_id
			# 在岗完成一个真实生产周期或岗位失效才重新抽样，途中保留可达的站位。
			if not live_jobs.has("process_%d" % site) or _work_travel_steps(worker, site, worker.worksite_standing_cell) < 0 or (worker.has("process_tick") and worker.process_tick != _economy.get_tick_count()):
				_leave_worksite(worker_id)
				changed = true
		if _can_start_task(worker):
			var choice := _choose_worker_job(worker_id, jobs, scarcity)
			if choice.is_empty() and can_expand and _travel_steps(_worker_exit_approach(worker), _square_cell(worker)) >= 0:
				var extra := _auto_gather.expand_for_idle(jobs, _claimed_fruit_trees)
				# 所有工人共用广场和本轮资源索引，无可补标的点时只查一次。
				can_expand = not extra.is_empty()
				if can_expand:
					jobs.append(_gather_job(extra.id, extra))
					choice = _choose_worker_job(worker_id, [jobs.back()], scarcity)
			if not choice.is_empty():
				_start_job(worker_id, choice, dispatch_at)
				changed = true
		if worker.has("work_exit") and worker.cell != worker.target_cell and worker.route_index >= worker.route.size():
			_rebuild_route(worker_id)
	_dispatch_pending = false
	if changed:
		_sync_all_worksite_presence()
		assignments_changed.emit()


func _release_empty_task(worker_id: String) -> void:
	var worker: Dictionary = _workers[worker_id]
	if worker.has("logistics"):
		_cancel_haul(worker_id)
	elif worker.kitchen_id >= 0:
		_finish_kitchen_task(worker_id)
	elif not worker.resource_node_id.is_empty():
		_finish_marked_resource_task(worker_id)
	elif worker.construction_placement_id >= 0:
		_finish_construction_task(worker_id)
	worker.worksite_id = -1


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


## 派工认领决定谁能采集。到位时只分配一次视觉站位，同伴增减不挪动已站定的人。
func _reserve_tool_slot(worker: Dictionary, approach: Vector2) -> int:
	var occupied := {}
	for id in _claimed_resource_nodes.get(worker.resource_node_id, []):
		var other: Dictionary = _workers[id]
		if other.has("tool_slot"):
			occupied[other.tool_slot] = true
	var preferred := _direction_row(approach / GROUND_PROJECTION)
	# 先隔开四分之一圈，再填间隙。多人超出一圈时向外错开，不改变认领人数。
	const ORDER := [0, 2, -2, 4, 1, -1, 3, -3]
	var index := 0
	var slot := preferred
	while occupied.has(slot):
		index += 1
		slot = index - index % 8 + posmod(preferred + ORDER[index % 8], 8)
	return slot


func _tool_depth(target_z: int, center_y: float, feet_y: float) -> int:
	return target_z + (-1 if feet_y < center_y - 0.01 else 1)


## 站位、工具朝向和前后层级共用底座中心。未校准的旧图仍按原脚点估算。
func _tool_work_spot(worker: Dictionary, target: Sprite2D) -> Dictionary:
	var chopping: bool = worker.tool_action == CHOP
	var width := target.get_rect().size.x * target.scale.x
	var ground := target.global_position
	var calibrated_tree := chopping and target.has_meta("tree_root") and target.texture.resource_path in TRUNK_RADIUS
	var pivot := &"tree_root" if calibrated_tree else &"ground_center"
	if target.has_meta(pivot):
		# 校准点对应登记时的占地锚点。精灵单独平移时底座随图移动，不能留在原格。
		var anchor: Vector2 = _grid.footprint_anchor(target.get_meta("grid_cell"), target.get_meta("footprint"))
		ground += target.get_meta(pivot) - anchor
	else:
		ground.y -= width * (0.22 if chopping else 0.285)
	var center: Vector2 = worker.sprite.get_parent().to_local(ground)
	if not worker.has("tool_slot"):
		worker["tool_slot"] = _reserve_tool_slot(worker, center - _grid.cell_to_world_center(worker.cell))
	var slot: int = worker.tool_slot
	var row := slot % 8
	var ring := floori(slot / 8.0)
	# 工具命中帧的水平伸长量加上树干或岩体的半径，斧刃朝向树根，脚留在外面。
	var trunk: float = TRUNK_RADIUS[target.texture.resource_path] if calibrated_tree else 0.065
	var radius := (26.4 + width * trunk if chopping else 18.4 + width * 0.22) + ring * 20.0
	var inward := Vector2.DOWN.rotated(-(row + 0.5 * (ring % 2)) * PI / 4.0)
	var feet := center - inward * radius * GROUND_PROJECTION
	var depth := _tool_depth(target.z_index, center.y, feet.y)
	return {"position": feet, "z_index": depth, "tool_row": row, "center": center, "target_z": target.z_index, "target": target}


## 到对侧站位时沿外围移动，避免直接穿过树心。仅作用于画面，不改入口格或采集时钟。
func _approach_tool_spot(sprite: Sprite2D, spot: Dictionary, distance: float) -> void:
	var center: Vector2 = spot.center
	var current := (sprite.position - center) / GROUND_PROJECTION
	var goal: Vector2 = (spot.position - center) / GROUND_PROJECTION
	var turn := current.angle_to(goal)
	var waypoint: Vector2 = spot.position
	if absf(turn) > PI / 3.0:
		waypoint = center + current.normalized().rotated(signf(turn) * PI / 3.0) * goal.length() * GROUND_PROJECTION
	sprite.position = sprite.position.move_toward(waypoint, distance)


## 查询工人当前工作态的视觉站位，非工作态或找不到目标精灵返回空字典
func _get_work_visual_spot(worker_id: String, worker: Dictionary) -> Dictionary:
	var task_state: String = worker.get("task_state", "")
	var target_sprite: Sprite2D = null
	var target_type := ""
	var target_key := ""

	var worksite_id: int = int(worker.get("worksite_id", -1))
	if worksite_id >= 0 and task_state == "worksite":
		if _is_at_worksite(worker, _worksite_door(worksite_id)):
			target_sprite = _find_building_sprite(worksite_id)
			target_type = "worksite"
			target_key = str(worksite_id)
	elif task_state == "constructing_building":
		var const_id: int = int(worker.get("construction_placement_id", -1))
		if _is_waterwork_task(const_id):
			return {}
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

	if target_type == "resource_node" and worker.has("tool_action"):
		return _tool_work_spot(worker, target_sprite)

	# 门内驻留点固定，有朝向的建筑无需再枚举同岗工人。
	if target_type in ["worksite", "construction"] and worker.has("work_exit"):
		return {"position": _grid.cell_to_world_center(worker.cell), "z_index": target_sprite.z_index + 1}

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
			if work_spot.has("tool_row"):
				_approach_tool_spot(sprite, work_spot, WALK_SPEED_PIXELS_PER_SECOND * delta)
				_set_standing_frame(worker)
			elif worker.task_state in ["gathering", "gathering_marked_resource"]:
				sprite.position = sprite.position.move_toward(target_pos, WALK_SPEED_PIXELS_PER_SECOND * delta)
				_set_standing_frame(worker)
			else:
				_move_worker_toward(worker, target_pos, WALK_SPEED_PIXELS_PER_SECOND * delta)
			_workers[worker_id] = worker
			if work_spot.has("tool_row"):
				# 接近过程也按实际脚点切层，避免从背后越过树冠时突然浮到最前。
				sprite.z_index = _tool_depth(work_spot.target_z, work_spot.center.y, sprite.position.y)
			else:
				var logical_depth: int = int(_worker_render_z_index_provider.call(worker["cell"])) if _worker_render_z_index_provider.is_valid() else 0
				sprite.z_index = maxi(logical_depth, target_z)
			if sprite.position.distance_to(target_pos) <= 0.5:
				sprite.position = target_pos
				sprite.z_index = target_z
				_set_work_frame(worker, work_spot)
		else:
			sprite.position = target_pos
			sprite.z_index = target_z
			_set_work_frame(worker, work_spot)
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
