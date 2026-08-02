class_name TaskScheduler
extends RefCounted

const STRATEGY_PRIORITY = "priority"
const STRATEGY_RANDOM = "random"

var strategy: String = STRATEGY_PRIORITY:
	set(val):
		strategy = val
		_update_strategy_impl()

var _tasks: Dictionary = {}
var _strategy_impl: TaskStrategy


func _init() -> void:
	_update_strategy_impl()


func _update_strategy_impl() -> void:
	if strategy == STRATEGY_PRIORITY:
		_strategy_impl = load("res://src/world/task_strategy_priority.gd").new()
	elif strategy == STRATEGY_RANDOM:
		_strategy_impl = load("res://src/world/task_strategy_random.gd").new()
	else:
		_strategy_impl = load("res://src/world/task_strategy_priority.gd").new()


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


func assign_tasks(idle_workers: Array) -> Array:
	var assignments: Array = []
	if idle_workers.is_empty() or _tasks.is_empty():
		return assignments
		
	var workers := idle_workers.duplicate()
	var available_tasks: Array = []
	for task_id in _tasks:
		var task: Dictionary = _tasks[task_id]
		if task["max_workers"] <= 0 or task["assigned_workers"].size() < task["max_workers"]:
			available_tasks.append(task)
			
	if available_tasks.is_empty():
		return assignments
		
	if is_instance_valid(_strategy_impl):
		_strategy_impl.sort_tasks(available_tasks)
	
	for worker_id in workers:
		for task in available_tasks:
			if task["max_workers"] <= 0 or task["assigned_workers"].size() < task["max_workers"]:
				if not task["assigned_workers"].has(worker_id):
					task["assigned_workers"].append(worker_id)
					assignments.append({
						"worker_id": worker_id, 
						"task_id": task["id"], 
						"type": task["type"], 
						"target_id": task["target_id"], 
						"extra": task["extra"]
					})
					break
				
	return assignments
