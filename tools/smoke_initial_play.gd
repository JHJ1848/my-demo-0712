extends SceneTree

const MainScene = preload("res://src/main.tscn")
const EconomyClass = preload("res://src/economy/economy.gd")
const TrafficTrackerClass = preload("res://src/world/road_traffic_tracker.gd")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var square: Dictionary = main.get_town_square_placement()
	_expect(square["size"] == Vector2i(8, 8) and main.get_role_count() == 5, "main starts with an 8x8 town square and five workers")
	var square_info: Dictionary = main._building_inspection_snapshot(square)
	var rows: Dictionary = {}
	for row in square_info["rows"]:
		rows[row[0]] = row[1]
	_expect(rows["工人"] == "不需要" and rows.has("每秒消耗") and rows.has("每秒产出") and rows.has("运行状态"), "building snapshots expose per-second staff fields")
	main._selected_placed_id = square["id"]
	main._begin_selected_building_move()
	_expect(main._moving_placement_id == -1 and not square_info["actions"][1]["enabled"], "town square cannot move")
	var resources_before: Dictionary = main.get_node("Economy").get_snapshot()
	_expect(main.get_road_network().place_road(Vector2i(-6, -4)), "empty traffic cell accepts an autonomous road")
	_expect(main.get_node("Economy").get_snapshot() == resources_before, "autonomous road placement keeps resources unchanged")
	var manager = main.get_node("WorkerManager")
	_expect(manager.is_walkable_cell(Vector2i(-6, -4)), "existing road cells remain walkable")
	var role: Sprite2D = main.get_node("World/Roles").get_child(0)
	var worker_id: String = role.get_meta("worker_id")
	var drag_target := Vector2i(-6, -4)
	var traffic_before_drag: Dictionary = main._road_traffic_tracker.get_snapshot()
	var roads_before_drag: int = main.get_road_count()
	_expect(manager.begin_drag(worker_id), "worker starts a long-press drag through its stable id")
	manager.update_drag(worker_id, main.grid.cell_to_world_center(drag_target) + Vector2(3, -2))
	var drag_result: Dictionary = manager.end_drag(worker_id, drag_target)
	var dragged: Dictionary = manager.get_worker_snapshot(worker_id)
	_expect(drag_result["ok"] and dragged["cell"] == drag_target and role.position == main.grid.cell_to_world_center(drag_target), "valid road or empty-cell drop snaps the worker to its cell centre")
	_expect(main._road_traffic_tracker.get_snapshot()["total_steps"] == traffic_before_drag["total_steps"] and main.get_road_count() == roads_before_drag, "manual worker drops do not add traffic or build roads")
	_expect(manager.begin_drag(worker_id), "worker can start another drag after a valid drop")
	var rejected_drag: Dictionary = manager.end_drag(worker_id, Vector2i(-4, -4))
	_expect(not rejected_drag["ok"] and rejected_drag["cell"] == drag_target, "building and town-square cells reject worker drops and restore the press cell")
	var before_auto_resume := role.position
	manager._process(0.1)
	_expect(role.position.distance_to(before_auto_resume) > 0.0, "worker resumes autonomous cell-to-cell movement after drag release")
	var claimed_candidate := Vector2i(-8, -4)
	for index in 3:
		main._road_traffic_tracker.record_arrival("drag-claim-%d" % index, claimed_candidate, 0.0, true)
	manager._process(0.1)
	var road_builder_id := ""
	for index in 5:
		var candidate_worker_id := "worker-%d" % (index + 1)
		if manager.get_worker_snapshot(candidate_worker_id)["road_build_cell"] == claimed_candidate:
			road_builder_id = candidate_worker_id
			break
	if road_builder_id.is_empty():
		_expect(false, "idle worker claims a ready road candidate")
	else:
		_expect(main._road_traffic_tracker.get_snapshot()["claimed_candidate_count"] == 1, "idle worker claims a ready road candidate")
		_expect(manager.begin_drag(road_builder_id), "dragging an assigned road builder starts safely")
		_expect(main._road_traffic_tracker.get_snapshot()["claimed_candidate_count"] == 0 and main._road_traffic_tracker.get_snapshot()["candidate_count"] > 0, "dragging a road builder releases its unbuilt candidate back to the queue")
		var builder_cell: Vector2i = manager.get_worker_snapshot(road_builder_id)["cell"]
		manager.end_drag(road_builder_id, builder_cell)
	var before_motion := role.position
	main.get_node("Economy").place_building(900, 2)
	manager.add_worksite(900, Vector2i(-5, 1), 1)
	manager._process(0.4)
	var travelled := role.position.distance_to(before_motion)
	_expect(travelled > 0.0 and travelled <= 16.1, "worker motion advances one adjacent cell without teleporting")
	manager.remove_worksite(900)
	var candidate := Vector2i(-7, -3)
	var tracker = main._road_traffic_tracker
	tracker.record_arrival("traffic-1", candidate, 0.0, true)
	tracker.record_arrival("traffic-2", candidate, 0.0, true)
	tracker.record_arrival("traffic-3", candidate, 0.0, true)
	manager._process(0.1)
	_expect(not main.get_road_network().has_road(candidate), "road waits for its assigned worker to arrive")
	for _step in 20:
		manager._process(0.1)
	_expect(main.get_road_network().has_road(candidate), "assigned worker builds the reached road candidate")
	var move_definition_index := 2
	var move_definition: Dictionary = main._building_definitions[move_definition_index]
	var move_size: Vector2i = move_definition["size"]
	var move_origin := Vector2i(18, 18)
	var move_id: int = main.grid.place(move_origin, move_size, {"definition_index": move_definition_index, "name": move_definition["name"], "cost": move_definition["cost"], "production": move_definition["production"]})
	_expect(move_id > 0 and main.get_node("Economy").place_building(move_id, move_definition_index)["ok"], "player building registers before long-press move")
	var move_sprite: Sprite2D = main._add_building(move_definition["texture"], main.grid.footprint_anchor(move_origin, move_size), move_size)
	move_sprite.set_meta("placement_id", move_id)
	main._placed_buildings[move_id] = move_sprite
	main._register_new_worksite(move_id, move_origin, move_size, move_definition_index)
	var move_resources: Dictionary = main.get_node("Economy").get_snapshot()
	var move_state: Dictionary = main.get_node("Economy").get_building_snapshot(move_id)
	main._selected_placed_id = move_id
	main._begin_selected_building_move()
	_expect(main._moving_placement_id == move_id and not move_sprite.visible, "long-press move API hides a selected player building and enters footprint preview")
	var move_destination := Vector2i(28, 18)
	main._complete_building_move(move_destination)
	var moved_id: int = main._selected_placed_id
	var moved_state: Dictionary = main.get_node("Economy").get_building_snapshot(moved_id)
	_expect(moved_id > 0 and moved_id != move_id and main.get_node("Economy").get_snapshot() == move_resources, "building relocation uses the existing transaction without an extra cost")
	_expect(moved_state["definition_index"] == move_state["definition_index"] and moved_state["level"] == move_state["level"] and moved_state["assigned_workers"] == move_state["assigned_workers"], "building relocation preserves economy state and worker assignment")
	_expect(main.grid.get_placement(move_id).is_empty() and main.grid.get_placement(moved_id)["origin"] == move_destination, "building relocation replaces the placement id only through the grid and economy move transaction")
	main.queue_free()
	await process_frame

	var economy: EconomyClass = EconomyClass.new()
	root.add_child(economy)
	var catalog := economy.get_catalog_entry(2)
	_expect(catalog["build_cost"] == {"wood": 300} and catalog["output_per_second"] == {"wood": 2}, "workshop exposes build and output metadata")
	_expect(economy.place_starter_building(99, 4)["ok"], "zero-cost town square registers")
	_expect(economy.remove_building(99)["refund"].is_empty(), "town square cannot mint a refund")
	_expect(economy.place_building(1, 5)["ok"], "market placement succeeds")
	economy.set_assigned_workers(1, 1)
	var before_upkeep := economy.get_snapshot()
	economy.run_production_tick()
	_expect(economy.get_snapshot() == before_upkeep, "unpayable maintenance leaves resources unchanged")
	var traffic: TrafficTrackerClass = TrafficTrackerClass.new()
	traffic.register_worker("worker-1", Vector2i(2, 0), 0.0)
	traffic.record_arrival("worker-2", Vector2i(2, 0), 5.0, true)
	traffic.record_arrival("worker-3", Vector2i(2, 0), 10.0, true)
	traffic.record_arrival("worker-4", Vector2i(2, 0), 15.0, true)
	_expect(traffic.get_ready_candidate(15.0)["ready"], "three empty-cell arrivals inside twenty seconds produce a road claim")
	_finish()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_initial_play: all checks passed")
		quit(0)
	else:
		printerr("smoke_initial_play: %d check(s) failed" % _failures)
		quit(1)
