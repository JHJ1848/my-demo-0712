extends SceneTree

const MainScene := preload("res://src/main.tscn")
const COMPACT_STATUS_PLATE_WIDTH := 194

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var manager = main.get_node("WorkerManager")
	var production_origin := Vector2i(8, 2)
	var production_index := 1 # 农场，目录分类为“生产”。
	var production_size: Vector2i = main.BUILDING_FOOTPRINTS[production_index]
	var production_id := _place(main, production_origin, production_index)
	var target := production_origin + production_size
	_expect(production_id > 0 and manager._worksites.has(production_id), "only a production catalog building becomes a worksite")
	var worker: Dictionary = manager.get_worker_snapshot("worker-1")
	_expect(worker["target_cell"] == target, "assigned worker targets the exact lower-right exterior cell origin + footprint")
	var route: Array = worker["route"]
	_expect(route.size() > 1 and route.front() == worker["cell"] and route.back() == target, "worker snapshot exposes its complete ordered grid route ending at the worksite")
	_expect(_is_adjacent_route(route), "every route step is orthogonally adjacent")
	var before_motion: Vector2 = worker["sprite"].position
	manager._process(0.1)
	var moved: float = worker["sprite"].position.distance_to(before_motion)
	_expect(moved > 0.0 and moved < 4.1, "worker advances smoothly toward the next grid cell without teleporting")
	var road_start := Vector2i(20, 19)
	var road_middle := Vector2i(20, 20)
	var road_target := Vector2i(20, 21)
	_expect(main.get_road_network().place_road(road_middle), "road-priority route fixture places its existing road")
	var road_route: Array = manager._find_route(road_start, road_target)
	_expect(road_route.has(road_middle), "routing prefers an existing road before empty walkable cells")
	var basic_id := _place(main, Vector2i(20, 4), 2)
	_expect(basic_id > 0 and not manager._worksites.has(basic_id) and main.get_worksite_status_plate(basic_id) == null, "non-production catalog buildings do not register work or status plates")
	var plate = main.get_worksite_status_plate(production_id)
	_expect(is_instance_valid(plate) and plate.get_resource_icon_count() == 1 and plate.get_worker_text() == "工 1/1", "production plate uses the HUD resource icon and assigned/required worker count")
	var blacksmith_id := _place(main, Vector2i(24, 2), 3)
	main._selected_placed_id = blacksmith_id
	var blacksmith_plate = main.get_worksite_status_plate(blacksmith_id)
	var blacksmith_workers = blacksmith_plate.get_node_or_null("Workers") if is_instance_valid(blacksmith_plate) else null
	_expect(blacksmith_workers != null and blacksmith_workers.position.x == COMPACT_STATUS_PLATE_WIDTH * 0.5 - 35.0, "selected blacksmith plate uses the compact 194px frame width")
	_expect(blacksmith_plate.get_resource_icon_count() == 2 and is_instance_valid(blacksmith_plate.get_node_or_null("coalIcon")) and is_instance_valid(blacksmith_plate.get_node_or_null("goldIcon")), "selected blacksmith plate renders explicit coal and gold resource icon nodes")
	main._selected_placed_id = production_id
	await process_frame
	var before_tick: Dictionary = main._economy.get_snapshot()
	main._economy.run_production_tick()
	_expect(main._economy.get_snapshot()["wood"] == before_tick["wood"] + 2, "staffed production worksite drives the real economy tick")
	main._selected_placed_id = production_id
	main._upgrade_selected_building()
	plate = main.get_worksite_status_plate(production_id)
	_expect(plate.get_node("woodAmount").text == "4", "status plate refreshes production output after an upgrade")
	main._begin_selected_building_move()
	var moved_origin := Vector2i(14, 2)
	main._complete_building_move(moved_origin)
	var moved_id: int = main._selected_placed_id
	var moved_plate = main.get_worksite_status_plate(moved_id)
	var moved_worker: Dictionary = manager.get_worker_snapshot("worker-1")
	_expect(moved_id != production_id and main.get_worksite_status_plate(production_id) == null and is_instance_valid(moved_plate) and moved_worker["target_cell"] == moved_origin + production_size, "moving a production building replaces its plate and exact worker target")
	main._remove_placed_building(moved_id)
	_expect(main.get_worksite_status_plate(moved_id) == null, "removing a production building removes its status plate")
	var blocked_origin := Vector2i(30, 2)
	var blocked_id := _place(main, blocked_origin, production_index)
	var blocked_target := blocked_origin + production_size
	var blocker_id := _place(main, blocked_target, 0)
	var blocked_worker: Dictionary = manager.get_worker_snapshot("worker-1")
	var blocked_building: Dictionary = main._economy.get_building_snapshot(blocked_id)
	_expect(blocked_id > 0 and blocker_id > 0 and blocked_worker["worksite_id"] == -1 and blocked_worker["target_cell"] != blocked_target and blocked_building["assigned_workers"] == 0, "a later building on the exact entry leaves the production worksite unrouted and unstaffed")
	main.queue_free()
	await process_frame
	_finish()


func _place(main, origin: Vector2i, definition_index: int) -> int:
	var definition: Dictionary = main._building_definitions[definition_index]
	var placement_id: int = main.grid.place(origin, definition["size"], {
		"definition_index": definition_index,
		"name": definition["name"],
		"cost": definition["cost"],
		"production": definition["production"],
	})
	if placement_id < 0 or not main._economy.place_building(placement_id, definition_index)["ok"]:
		return -1
	var sprite: Sprite2D = main._add_building(definition["texture"], main.grid.footprint_anchor(origin, definition["size"]), definition["size"])
	sprite.set_meta("placement_id", placement_id)
	main._placed_buildings[placement_id] = sprite
	main._register_new_worksite(placement_id, origin, definition["size"], definition_index)
	return placement_id


func _is_adjacent_route(route: Array) -> bool:
	for index in range(1, route.size()):
		var previous: Vector2i = route[index - 1]
		var next: Vector2i = route[index]
		if absi(next.x - previous.x) + absi(next.y - previous.y) != 1:
			return false
	return true


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_worker_worksites: all checks passed")
		quit(0)
	else:
		printerr("smoke_worker_worksites: %d check(s) failed" % _failures)
		quit(1)
