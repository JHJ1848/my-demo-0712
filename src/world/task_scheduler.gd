class_name TaskScheduler
extends RefCounted

const GameOptions := preload("res://src/world/town_game_options.gd")
const UNLIMITED_GATHER_WORKERS := -1
const QUEUE_KINDS := {"supply": "gather", "construct_build": "build", "construct_haul": "haul"}

var _rng := RandomNumberGenerator.new()
var _tasks: Dictionary = {}


func set_dispatch_seed(value: int) -> void:
	_rng.seed = value


func _resource_weight(resource: String, pressure: float) -> float:
	var preference := GameOptions.get_value("resource_priority_" + resource) if not resource.is_empty() else 1.0
	return preference * (1.0 + GameOptions.get_value("scarcity_bonus") * pressure)


## 联产工位只抽一次，按各产物中最高的偏好与缺料组合权重参与。
func apply_resource_pressure(job: Dictionary, scarcity: Dictionary) -> void:
	job["pressure"] = scarcity.get(job.output_resource, {}).get("pressure", 0.0)
	var products: Array = job.get("target_resources", [])
	if products.size() < 2:
		return
	var best := _resource_weight(job.output_resource, job.pressure)
	for resource: String in products:
		var pressure: float = scarcity.get(resource, {}).get("pressure", 0.0)
		var weight := _resource_weight(resource, pressure)
		if weight > best:
			best = weight
			job.output_resource = resource
			job.pressure = pressure


## 路线格数来自实际可走路径。用对数归一化，长距离候选也可单独获选。
func candidate_log_weight(job: Dictionary, previous_kind: String) -> float:
	var kind: String = job.kind
	var resource: String = job.get("output_resource", "")
	var weight := GameOptions.get_value("priority_" + kind) * _resource_weight(resource, job.get("pressure", 0.0))
	if previous_kind == kind:
		weight *= 1.0 + GameOptions.get_value("continue_bonus")
	var wait: float = job.get("waiting", 0.0)
	weight *= 1.0 + GameOptions.get_value("wait_bonus") * wait / (wait + GameOptions.get_value("wait_half_s"))
	weight /= 1.0 + GameOptions.get_value("crowding_weight") * job.get("crowding", 0)
	return log(weight) - log(2.0) * job.get("distance", 0) / GameOptions.get_value("distance_half_cells")


## 全部工种共用一次比例抽样。调用方只提交能立即认领的任务。
func choose_candidate(candidates: Array, previous_kind: String = "") -> Dictionary:
	if candidates.is_empty():
		return {}
	var weights := PackedFloat64Array()
	var largest := -INF
	for job: Dictionary in candidates:
		var weight := candidate_log_weight(job, previous_kind)
		weights.append(weight)
		largest = maxf(largest, weight)
	var total := 0.0
	for i in weights.size():
		weights[i] = exp(weights[i] - largest)
		total += weights[i]
	var draw := _rng.randf() * total
	for i in weights.size() - 1:
		draw -= weights[i]
		if draw < 0.0:
			return candidates[i]
	return candidates.back()


func queue_task(task_id: String, type: String, target_id: String, max_workers: int = 1, extra: Dictionary = {}) -> void:
	if not _tasks.has(task_id):
		_tasks[task_id] = {
			"id": task_id,
			"type": type,
			"target_id": target_id,
			"max_workers": max_workers,
			"assigned_workers": [],
			"extra": extra,
			"queued_at": Time.get_ticks_msec()
		}


func cancel_task(task_id: String) -> void:
	_tasks.erase(task_id)


func unassign_worker(task_id: String, worker_id: String) -> void:
	if _tasks.has(task_id):
		var assigned: Array = _tasks[task_id]["assigned_workers"]
		if assigned.has(worker_id):
			assigned.erase(worker_id)


func unassign_worker_from_all(worker_id: String) -> void:
	for task_id in _tasks:
		unassign_worker(task_id, worker_id)


func get_task(task_id: String) -> Dictionary:
	return _tasks.get(task_id, {})


func get_all_tasks() -> Array:
	return _tasks.values()


func has_task(task_id: String) -> bool:
	return _tasks.has(task_id)


func _has_slot(task: Dictionary) -> bool:
	var limit: int = task["max_workers"]
	return (task["type"] == "gather" and limit == UNLIMITED_GATHER_WORKERS) or (limit > 0 and task["assigned_workers"].size() < limit)


## 保留独立队列调用接口。失败的认领可尝试本轮其余候选，同样只用比例抽样。
func assign_tasks(idle_workers: Array, dispatch: Callable = Callable(), only_task_id: String = "") -> Array:
	var assignments: Array = []
	for worker_id in idle_workers:
		if _tasks.values().any(func(task): return task.assigned_workers.has(worker_id)):
			continue
		var rejected := {}
		while true:
			var candidates: Array = []
			for task: Dictionary in _tasks.values():
				if rejected.has(task.id) or not _has_slot(task) or task.assigned_workers.has(worker_id):
					continue
				if not only_task_id.is_empty() and task.id != only_task_id:
					continue
				candidates.append({"id": task.id, "kind": QUEUE_KINDS.get(task.type, task.type), "crowding": task.assigned_workers.size()})
			var chosen := choose_candidate(candidates)
			if chosen.is_empty():
				break
			var task: Dictionary = _tasks[chosen.id]
			task.assigned_workers.append(worker_id)
			if dispatch.is_valid():
				dispatch.call(worker_id, task.id, task.type, task.target_id, task.extra)
			if _tasks.has(task.id) and task.assigned_workers.has(worker_id):
				assignments.append({"worker_id": worker_id, "task_id": task.id, "type": task.type, "target_id": task.target_id, "extra": task.extra})
				break
			rejected[task.id] = true
	return assignments
