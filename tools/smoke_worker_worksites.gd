extends SceneTree

const MainScene := preload("res://src/main.tscn")
const SaveFixture := preload("res://tools/smoke_game_save.gd")
const COMPACT_STATUS_PLATE_WIDTH := 194

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	node_added.connect(SaveFixture.silence_fixture_music)
	var main := MainScene.instantiate()
	main.save_path = "user://worker-worksites-check.json"
	main.generation_seed = 23
	for player: AudioStreamPlayer in main.get_node("UiSoundEffects").get_children():
		player.stream = null
	root.add_child(main)
	await process_frame
	var manager = main.get_node("WorkerManager")
	manager.set_process(false)
	main._economy._timer.stop()
	main._registry.clear()
	manager.remove_all_workers()
	var plaza: Vector2i = main._town_square_center_cell()
	main._spawn_worker("worker-1", 0, plaza, "", plaza)
	var production_origin := Vector2i(8, 2)
	var production_index := 1 # 农场，目录分类为“生产”。
	var production_size: Vector2i = main.BUILDING_FOOTPRINTS[production_index]
	var production_id := _place(main, production_origin, production_index)
	var target := production_origin + Vector2i(production_size.x - 1, production_size.y / 2)
	manager._run_task_scheduler()
	_expect(production_id > 0 and manager._worksites.has(production_id), "only a production catalog building becomes a worksite")
	var worker: Dictionary = manager.get_worker_snapshot("worker-1")
	_expect(worker["target_cell"] == target, "assigned worker targets the first cell inside the +X farm door")
	var route: Array = worker["route"]
	_expect(route.size() > 1 and route.front() == worker["cell"] and route.slice(-2) == [target + Vector2i.RIGHT, target], "route ends by crossing from the approach to the inside worksite")
	_expect(_is_adjacent_route(route), "every route step is orthogonally adjacent")
	var before_motion: Vector2 = worker["sprite"].position
	manager._process(0.1)
	var moved: float = worker["sprite"].position.distance_to(before_motion)
	_expect(moved > 0.0 and moved <= 8.01, "worker advances smoothly toward the next grid cell without teleporting")
	var road_start := Vector2i(20, 19)
	var road_middle := Vector2i(20, 20)
	var road_target := Vector2i(20, 21)
	_expect(main.get_road_network().place_road(road_middle), "road-priority route fixture places its existing road")
	var road_route: Array = manager._find_route(road_start, road_target)
	_expect(road_route.has(road_middle), "routing prefers an existing road before empty walkable cells")
	var basic_id := _place(main, Vector2i(20, 4), 5)
	_expect(basic_id > 0 and not manager._worksites.has(basic_id) and main.get_worksite_status_plate(basic_id) == null, "non-production catalog buildings do not register work or status plates")
	main._selected_placed_id = production_id
	main._refresh_worksite_status_plates()
	var plate = main.get_worksite_status_plate(production_id)
	_expect(is_instance_valid(plate) and plate.get_resource_icon_count() == 1 and plate.get_worker_text() == "1/1", "production plate uses the HUD resource icon and assigned/required worker count")
	var blacksmith_id := _place(main, Vector2i(24, 2), 3)
	main._selected_placed_id = blacksmith_id
	main._refresh_worksite_status_plates()
	var blacksmith_plate = main.get_worksite_status_plate(blacksmith_id)
	var blacksmith_workers = blacksmith_plate.get_node_or_null("Workers") if is_instance_valid(blacksmith_plate) else null
	_expect(blacksmith_workers != null and blacksmith_workers.position.x == COMPACT_STATUS_PLATE_WIDTH * 0.5 - 35.0, "selected blacksmith plate uses the compact 194px frame width")
	_expect(blacksmith_plate.get_resource_icon_count() == 2 and is_instance_valid(blacksmith_plate.get_node_or_null("coalIcon")) and is_instance_valid(blacksmith_plate.get_node_or_null("goldIcon")), "selected blacksmith plate renders explicit coal and gold resource icon nodes")
	main._selected_placed_id = production_id
	main._refresh_worksite_status_plates()
	for i in 600:
		if manager.get_worker_snapshot("worker-1", false).at_worksite:
			break
		manager._process(0.1)
	main._economy.run_production_tick()
	# 按本厂独立货仓（0/20）新规，农场物理产出直接存入本建筑自带 storage_inventory，output_inventory 为 0。
	var farm_storage_crop: int = main._economy.get_building_snapshot(production_id).storage_inventory.get("crop", 0)
	var farm_output_crop: int = main._economy.get_building_snapshot(production_id).output_inventory.get("crop", 0)
	_expect(farm_storage_crop == 2 and farm_output_crop == 0 and manager.get_worker_snapshot("worker-1", false).at_worksite, "staffed farm produces two crop into its own building storage_inventory")
	for level in range(1, 4):
		main._economy.add_town_exp(main._economy.TOWN_LEVEL_EXP_THRESHOLDS[level], "smoke")
	main._upgrade_selected_building()
	var upgrade: Dictionary = main._economy.get_building_snapshot(production_id)
	for resource in upgrade.upgrade_cost:
		var amount: int = upgrade.upgrade_cost[resource]
		main._economy.register_collected_cargo(resource, amount)
		main._economy.put_logistics_goods(production_id, resource, amount)
	plate.refresh()
	var upgraded: Dictionary = main._economy.get_building_snapshot(production_id)
	_expect(upgraded.level == 2, "delivered materials finish the upgrade (ordered %s, level %s)" % [upgrade.upgrade_pending, upgraded.level])
	_expect(plate.get_node("cropAmount").text == str(upgraded.production.crop), "the selected plate shows the upgraded farm output")
	main._begin_selected_building_move()
	var moved_origin := Vector2i(14, 2)
	main._complete_building_move(moved_origin)
	var moved_id: int = main._selected_placed_id
	var moved_plate = main.get_worksite_status_plate(moved_id)
	var moved_worker: Dictionary = manager.get_worker_snapshot("worker-1")
	var moved_station := moved_origin + Vector2i(production_size.x - 1, production_size.y / 2)
	_expect(moved_id == production_id and moved_plate == plate and moved_worker["target_cell"] == moved_station, "moving a production building retains its plate and retargets the inside door")
	main._remove_placed_building(moved_id)
	_expect(main.get_worksite_status_plate(moved_id) == null, "removing a production building removes its status plate")
	var blocked_origin := Vector2i(30, 2)
	var blocked_id := _place(main, blocked_origin, production_index)
	var blocked_target := blocked_origin + Vector2i(production_size.x, production_size.y / 2)
	var blocked_station := blocked_target + Vector2i.LEFT
	# 固定待封门的工位，避免刚拆除的农场散料参与抽签。
	var assigned: bool = manager.assign_worker_to_worksite("worker-1", blocked_id)
	_expect(assigned and manager.get_worker_snapshot("worker-1").target_cell == blocked_station, "farm initially uses the inside of its open door")
	# 通过正式放置事务封住门口。运货可以改道，生产必须停工。
	var blocker: Dictionary = main._commit_building_placement(0, blocked_target, true)
	var alternate: Vector2i = main._economy.get_logistics_cell(blocked_id)
	var blocked_worker: Dictionary = manager.get_worker_snapshot("worker-1")
	_expect(blocker.ok and alternate != blocked_target and manager.is_walkable_cell(alternate) and alternate.distance_squared_to(blocked_target) == 1, "blocked door redirects to an adjacent open cell")
	_expect(blocked_worker.worksite_id == -1 and not blocked_worker.at_worksite and not manager.assign_worker_to_worksite("worker-1", blocked_id), "blocked work door has no substitute even with another transfer cell")
	main._remove_placed_building(blocker.placement_id)
	_expect(manager.assign_worker_to_worksite("worker-1", blocked_id) and manager.get_worker_snapshot("worker-1").target_cell == blocked_station, "removing the obstruction restores work at the original inside station")
	main.queue_free()
	await process_frame
	_finish()


func _place(main, origin: Vector2i, definition_index: int) -> int:
	var definition: Dictionary = main._building_definitions[definition_index]
	var placement_id: int = main.grid.place(origin, definition["size"], {
		"definition_index": definition_index,
		"quarter_turns": 0,
		"mirrored": false,
		"name": definition["name"],
		"cost": definition["cost"],
		"production": definition["production"],
	})
	if placement_id < 0:
		return -1
	main._economy.register_building(placement_id, definition_index)
	main._economy.set_logistics_cell(placement_id, main._worker_manager.get_construction_entry_cell(origin, definition["size"]))
	var sprite: Sprite2D = main._add_building(definition["texture"], origin, definition["size"], false)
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
