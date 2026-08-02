extends SceneTree

const MainScene := preload("res://src/main.tscn")
const SAVE_PATH := "user://profile-resource-loop.json"


func _init() -> void:
	_delete_save()
	var main = MainScene.instantiate()
	main.save_path = SAVE_PATH
	main.generation_seed = 9173
	root.add_child(main)
	await process_frame
	main.set_process(false)
	main._worker_manager.set_process(false)
	main._worker_manager._idle_wander_timer = -1000000.0
	var manager = main._worker_manager
	var worker_id: String = manager.get_worker_ids()[0]
	var origin: Vector2i = manager.get_worker_snapshot(worker_id)["cell"]
	var candidates := _resource_candidates(main, origin)
	for target_distance in [10, 25, 50]:
		var candidate: Dictionary = _closest_distance(candidates, target_distance)
		manager._route_cache.clear()
		var started := Time.get_ticks_usec()
		var route: Array = manager._find_route(origin, candidate["cell"])
		var first_us := Time.get_ticks_usec() - started
		started = Time.get_ticks_usec()
		manager._find_route(candidate["cell"], origin)
		print("PROFILE route target=%d actual=%d route=%d first_us=%d reverse_cache_us=%d" % [target_distance, candidate["distance"], route.size(), first_us, Time.get_ticks_usec() - started])
	var source: Dictionary = _closest_distance(candidates, 25)
	var source_id: String = source["id"]
	manager._route_cache.clear()
	var started := Time.get_ticks_usec()
	var marked: bool = main.toggle_resource_collection(source_id)
	print("PROFILE mark ok=%s us=%d" % [marked, Time.get_ticks_usec() - started])
	started = Time.get_ticks_usec()
	var assigned: int = manager.assign_marked_resource_tasks()
	print("PROFILE dispatch assigned=%d us=%d" % [assigned, Time.get_ticks_usec() - started])
	worker_id = _assigned_worker_id(manager)
	var worker: Dictionary = manager._workers[worker_id]
	worker["cell"] = source["cell"]
	worker["sprite"].position = main.grid.cell_to_world_center(source["cell"])
	worker["task_state"] = "gathering_marked_resource"
	worker["task_ready_at"] = manager._elapsed
	manager._workers[worker_id] = worker
	var save_before := FileAccess.get_file_as_string(SAVE_PATH)
	started = Time.get_ticks_usec()
	manager._advance_marked_resource_task(worker_id)
	print("PROFILE gather_return_route us=%d synchronous_save=%s" % [Time.get_ticks_usec() - started, FileAccess.get_file_as_string(SAVE_PATH) != save_before])
	worker = manager._workers[worker_id]
	worker["cell"] = worker["plaza_cell"]
	worker["sprite"].position = main.grid.cell_to_world_center(worker["plaza_cell"])
	manager._workers[worker_id] = worker
	started = Time.get_ticks_usec()
	manager._unload_marked_resource(worker_id)
	print("PROFILE unload_signal_fanout us=%d" % (Time.get_ticks_usec() - started))
	var call_times: Array[int] = []
	var frame_times: Array[int] = []
	main._selected_resource_element_id = source_id
	for _iteration in 12:
		started = Time.get_ticks_usec()
		main.harvest_marked_resource(source_id, 1)
		call_times.append(Time.get_ticks_usec() - started)
		started = Time.get_ticks_usec()
		await process_frame
		frame_times.append(Time.get_ticks_usec() - started)
	print("PROFILE selected_partial call=%s next_frame=%s" % [_summary(call_times), _summary(frame_times)])
	main._selected_resource_element_id = ""
	call_times.clear()
	frame_times.clear()
	for _iteration in 12:
		started = Time.get_ticks_usec()
		main.harvest_marked_resource(source_id, 1)
		call_times.append(Time.get_ticks_usec() - started)
		started = Time.get_ticks_usec()
		await process_frame
		frame_times.append(Time.get_ticks_usec() - started)
	print("PROFILE unselected_partial call=%s next_frame=%s" % [_summary(call_times), _summary(frame_times)])
	var fanout_times: Array[int] = []
	for _iteration in 20:
		started = Time.get_ticks_usec()
		main._economy.refund({"wood": 1})
		fanout_times.append(Time.get_ticks_usec() - started)
	print("PROFILE economy_refund_fanout %s" % _summary(fanout_times))
	main.queue_free()
	await process_frame
	_delete_save()
	quit()


func _resource_candidates(main, origin: Vector2i) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for node_id in main._resource_nodes._nodes_by_id:
		var node: Dictionary = main._resource_nodes._nodes_by_id[node_id]
		if node["remaining"] <= 100:
			continue
		var distance := absi(node["cell"].x - origin.x) + absi(node["cell"].y - origin.y)
		result.append({"id": node_id, "cell": node["cell"], "distance": distance})
	return result


func _closest_distance(candidates: Array[Dictionary], target: int) -> Dictionary:
	var closest: Dictionary = candidates[0]
	for candidate in candidates:
		if absi(candidate["distance"] - target) < absi(closest["distance"] - target):
			closest = candidate
	return closest


func _assigned_worker_id(manager) -> String:
	for worker_id in manager.get_worker_ids():
		if manager.get_worker_snapshot(worker_id)["task_state"] == "to_marked_resource":
			return worker_id
	return ""


func _summary(values: Array[int]) -> String:
	values.sort()
	var total := 0
	for value in values:
		total += value
	return "avg=%dus p50=%dus max=%dus" % [total / values.size(), values[values.size() / 2], values.back()]


func _delete_save() -> void:
	for path in [SAVE_PATH, SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
