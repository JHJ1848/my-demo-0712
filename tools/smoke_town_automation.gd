extends SceneTree

const MainScene := preload("res://src/main.tscn")
const Registry := preload("res://src/world/world_element_registry.gd")
const SEED := 9173
const KITCHEN := 2
const WORKER_ID := "automation-worker"
const MANUAL_ORIGIN := Vector2i(8, 8)

var _save_path := "user://smoke-town-automation-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(20.0).timeout.connect(func() -> void:
		printerr("TOWN_AUTOMATION_SMOKE timed out")
		quit(1)
	)
	var main := _load_world(_save_path, SEED)
	current_scene = main
	var generated := _check_generated_map(main)
	var repeat := _load_world(_save_path + ".repeat", SEED)
	_expect(_resource_geometry(repeat.get_decoration_snapshot()) == generated, "separate new games with the same seed reproduce coordinates and stock")
	repeat.free()

	_check_gather_switch(main)
	await _check_manual_suggestion(main)
	var kitchen := await _check_automatic_placement(main)
	if kitchen > 0:
		await _check_workers(main, kitchen)
	await _check_saves(main)

	print("TOWN_AUTOMATION_SMOKE %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(0 if _failures == 0 else 1)


func _load_world(path: String, seed_value: int) -> Node:
	var main := MainScene.instantiate()
	main.save_path = path
	main.generation_seed = seed_value
	root.add_child(main)
	_freeze(main)
	return main


func _freeze(main: Node) -> void:
	main.set_process(false)
	main.camera.set_process(false)
	main._economy.set_process(false)
	main._worker_manager.set_process(false)


func _check_generated_map(main: Node) -> Dictionary:
	var points: Array = main.get_decoration_snapshot()
	var geometry := _resource_geometry(points)
	var cells := {}
	var clusters := {}
	var near_count := 0
	var legal := true
	for element in points:
		var cell := _element_cell(element)
		legal = legal and main.is_valid_decoration_cell(cell) and not cells.has(cell)
		cells[cell] = true
		var near := maxi(absi(cell.x), absi(cell.y)) < 60
		var cluster: Vector2i
		if near:
			near_count += 1
			cluster = Vector2i(signi(cell.x), 0) if absi(cell.x) > absi(cell.y) else Vector2i(0, signi(cell.y))
		else:
			cluster = (cell + Vector2i(150, 150)) / 30 + Vector2i(2, 2)
		if not clusters.has(cluster):
			clusters[cluster] = []
		clusters[cluster].append(cell)
	_expect(points.size() == 480 and legal, "480 unique resource cells leave the starting area clear")
	var near_area := 119 * 119 - 25 * 25
	var far_area: int = main.get_effective_land_area_sqm() - near_area
	_expect(near_count > 0 and float(near_count) / near_area < float(points.size() - near_count) / far_area,
		"nearby resource density per usable area is lower than distant density")
	var clustered := clusters.size() == 88
	for cluster: Array in clusters.values():
		var bounds := Rect2i(cluster[0], Vector2i.ZERO)
		for cell: Vector2i in cluster:
			bounds = bounds.expand(cell)
		clustered = clustered and cluster.size() >= 3 and cluster.size() <= 7 and bounds.size.x <= 6 and bounds.size.y <= 6
	_expect(clustered, "each of 88 local clusters contains 3–7 nearby resources")
	var kinds: Dictionary = main.get_decoration_kind_counts()
	_expect(kinds["tree"] > 0 and kinds["stone"] > 0 and kinds["grass"] > 0, "all existing resource types are represented")
	var anchor: Vector2i = main._town_square_center_cell()
	var fruit: Dictionary = main.find_nearest_fruit_tree(anchor, 48)
	var wood: Dictionary = main._resource_nodes.find_nearest_available("wood", anchor)
	var manager = main._worker_manager
	_expect(not fruit.is_empty() and not wood.is_empty()
		and manager._route_manhattan(anchor, wood["cell"]) <= 48
		and manager._find_route(anchor, manager.get_construction_entry_cell(fruit["cell"], Vector2i.ONE)).size() > 1
		and manager._find_route(anchor, manager.get_construction_entry_cell(wood["cell"], Vector2i.ONE)).size() > 1,
		"reachable wood and fruit are within the kitchen search range")
	return geometry


func _check_gather_switch(main: Node) -> void:
	var state: Dictionary = main.get_town_automation_state()
	_expect(state == {"auto_gather_enabled": true, "auto_build_enabled": false, "suggestions": []},
		"new game starts with gathering enabled, building disabled and no shortage")
	var stone_marks: Array = main._resource_nodes.auto_marked_ids("stone")
	_expect(stone_marks.size() == 1 and main._worker_manager._auto_gather == main._auto_gather,
		"initial ledger marks a scarce resource before a production tick and shares the coordinator with workers")
	var tree_id := _unmarked_tree(main)
	_expect(main.toggle_resource_collection(tree_id), "player can add a manual mark")
	main.handle_ui_action("toggle_auto_gather", {"enabled": false})
	_expect(not main.get_town_automation_state()["auto_gather_enabled"] and main._resource_nodes.auto_marked_ids("stone").is_empty()
		and main.get_resource_node(tree_id)["marked"], "switching gathering off clears automatic marks and preserves the manual mark")
	_expect(not main.mark_auto_resource_collection(_unmarked_tree(main)), "disabled gathering rejects direct automatic marking")
	main.cancel_resource_collection(tree_id)


func _check_manual_suggestion(main: Node) -> void:
	main._economy.charge({"food": 170})
	await process_frame
	_expect(main.get_town_automation_state()["suggestions"].is_empty(), "food stock 30 needs no kitchen suggestion")
	main._economy.charge({"food": 1})
	await process_frame
	var suggestion := _suggestion(main)
	_expect(suggestion.get("id") == "build_kitchen" and suggestion.get("definition_index") == KITCHEN
		and suggestion.get("title") == "建造厨房" and "29" in suggestion.get("reason", "")
		and suggestion.get("status") == "缺建材" and main.get_building_count() == 1,
		"food stock 29 creates one reasoned suggestion without placing a building")
	var rows: Array = main.get_town_automation_state()["suggestions"]
	if not rows.is_empty():
		rows[0]["title"] = "修改副本"
	_expect(_suggestion(main).get("title") == "建造厨房", "HUD suggestions are read-only copies")
	var wood: int = main._economy.get_snapshot()["wood"]
	var needed: int = main._building_definitions[KITCHEN]["cost"]["wood"] - wood
	main._economy.refund({"wood": needed})
	await process_frame
	_expect(_suggestion(main).get("status") == "待放置" and main.get_building_count() == 1,
		"affordable suggestion waits for manual placement while automatic building is off")
	main._economy.charge({"wood": needed})
	await process_frame
	main.handle_ui_action("build_suggestion", {"definition_index": KITCHEN})
	_expect(main._preview_enabled and main._selected_index == KITCHEN and main.get_building_count() == 1,
		"suggestion enters the normal kitchen placement preview even while materials are short")
	var size: Vector2i = main._building_definitions[KITCHEN]["size"]
	var cursor_cell := MANUAL_ORIGIN + size / 2
	main._place_selected(main.camera.world_to_screen(main.grid.cell_to_world_center(cursor_cell)))
	await process_frame
	var site: Dictionary = main.grid.get_placement_at(MANUAL_ORIGIN)
	if not _expect(site.get("metadata", {}).get("is_constructing", false) and _suggestion(main).get("status") == "已有工地",
			"manual preview creates a regular kitchen site and suppresses duplicate suggestions"):
		return
	var site_id: int = site["id"]
	_expect(main._economy.get_snapshot()["wood"] == wood and main.pickup_construction_material(site_id, 20) == {"wood": 20},
		"manual placement leaves the ledger intact until worker material pickup")
	main.deliver_construction_material(site_id, {"wood": 20})
	_expect(main._economy.get_snapshot()["wood"] == wood - 20 and main.get_construction_status(site_id)["materials_needed"]["wood"] == 120,
		"manual construction uses the catalog ledger and tracks delivered stock")
	main._exit_build_mode()
	main._remove_placed_building(site_id)
	await process_frame
	_expect(main._economy.get_snapshot()["wood"] == wood, "canceling the manual site refunds delivered materials")


func _check_automatic_placement(main: Node) -> int:
	main._worker_manager.remove_all_workers()
	main._spawn_worker(WORKER_ID, 15, Vector2i(5, 2), "林九")
	main._spawn_worker("automation-helper", 3, Vector2i(5, 3), "江禾")
	main.handle_ui_action("toggle_auto_build", {"enabled": true})
	await process_frame
	var cost: Dictionary = main._building_definitions[KITCHEN]["cost"]
	var size: Vector2i = main._building_definitions[KITCHEN]["size"]
	_expect(main.get_town_automation_state()["auto_build_enabled"] and not main.get_town_automation_state()["auto_gather_enabled"]
		and _suggestion(main).get("status") == "缺建材" and main._auto_gather.get_stock_target("wood") == cost["wood"]
		and main._resource_nodes.auto_marked_ids("wood").is_empty(), "automatic building publishes the catalog goal independently of gathering")
	main._economy.refund({"food": 1})
	await process_frame
	_expect(_suggestion(main).is_empty() and main._auto_gather.get_stock_target("wood") == 120,
		"recovering food stock clears the pending kitchen goal")
	main._economy.charge({"food": 1})
	await process_frame
	main.handle_ui_action("toggle_auto_gather", {"enabled": true})
	_expect(main._resource_nodes.auto_marked_ids("wood").size() == 1, "enabling gathering immediately turns the wood goal into a mark")

	var blockers := {
		Vector2i(-28, -28): Vector2i(23, 56), Vector2i(5, -28): Vector2i(23, 56),
		Vector2i(-5, -28): Vector2i(10, 23), Vector2i(-5, 5): Vector2i(10, 23),
	}
	for origin: Vector2i in blockers:
		main.grid.place(origin, blockers[origin])
	var before: int = main.get_building_count()
	var reentrant_counts: Array[int] = []
	main._economy.resources_changed.connect(func(_stock: Dictionary) -> void:
		reentrant_counts.append(main.get_building_count())
	, CONNECT_ONE_SHOT)
	main._economy.refund({"wood": cost["wood"] - int(main._economy.get_snapshot()["wood"])})
	_expect(reentrant_counts == [before], "economy notification completes before any automatic placement")
	await process_frame
	_expect(_suggestion(main).get("status") == "找不到合法位置" and main.get_building_count() == before,
		"full local occupancy reports that there is no legal site")
	for origin: Vector2i in blockers:
		main.grid.remove_at(origin)

	var road_cell: Vector2i = main._find_auto_kitchen_origin(size)
	_expect(main._road_network.place_road(road_cell), "placed a mature road on the first available candidate")
	main._on_worker_road_built(road_cell)
	var marked_cell: Vector2i = main._find_auto_kitchen_origin(size)
	var marked_id := "automation.protected-tree"
	main._registry.register({
		"id": marked_id, "scenario": "main", "kind": "decoration", "cell": marked_cell,
		"asset_id": "res://assets/processed/main/decoration/item-005.png",
		"metadata": {"display_kind": "tree", "resource_key": "wood", "resource_remaining": 200, "crop_remaining": 200},
	})
	_expect(main.toggle_resource_collection(marked_id), "marked resource occupies the next candidate")
	main._select_building_for_inspection(main._town_square_placement_id)
	main.handle_ui_action("tab_base", {"building_index": 0})
	var selected: int = main._selected_placed_id
	var preview_texture: Texture2D = main.preview.texture
	main.handle_ui_action("toggle_auto_gather", {"enabled": false})
	main._economy.refund({"wood": 1})
	await process_frame
	var site: Dictionary = main._kitchen_placement()
	if not _expect(not site.is_empty() and main.get_building_count() == before + 1, "sufficient stock creates exactly one automatic kitchen site"):
		return -1
	var id: int = site["id"]
	var bounds := Rect2i(site["origin"], site["size"])
	_expect(absi(bounds.position.x) + absi(bounds.position.y) <= 24 and not bounds.has_point(road_cell)
		and not bounds.has_point(marked_cell) and main._road_network.has_road(road_cell) and main.get_resource_node(marked_id)["marked"]
		and main._worker_manager.is_walkable_cell(bounds.end), "automatic placement preserves road and marked cells and leaves a nearby entrance")
	_expect(main._preview_enabled and main.preview.texture == preview_texture and main._selected_index == 0 and main._selected_placed_id == selected,
		"automatic placement preserves the player's selection and preview")
	_expect(main._economy.get_snapshot()["wood"] == cost["wood"] + 1 and main._worker_manager._pending_construction_tasks.has(id)
		and _suggestion(main).get("status") == "已有工地" and main._auto_gather.get_stock_target("wood") == 120,
		"the saved site uses normal worker dispatch and clears the special wood target")
	main.cancel_resource_collection(marked_id)
	main._registry.remove(marked_id)
	main._exit_build_mode()
	return id


func _check_workers(main: Node, kitchen: int) -> void:
	var rows: Array = main.get_worker_monitor_rows()
	_expect(rows.size() == 2 and rows[0]["id"] == "automation-helper" and rows[1] == {
		"id": WORKER_ID, "display_name": "林九", "avatar_index": 15, "task": "待命",
	}, "resident rows are stable, contain saved names and retain the zero-based role index")
	var tasks := {}
	var manager = main._worker_manager
	for step in 2500:
		manager._process(0.1)
		if step % 10 == 0 and not main.get_construction_status(kitchen).get("is_constructing", false):
			main._economy.run_production_tick()
		if step % 2 == 0:
			for row in main.get_worker_monitor_rows():
				tasks[row["task"]] = true
		if tasks.has("生产 · 厨房"):
			break
	_expect(tasks.has("运送建材 · 厨房") and tasks.has("施工 · 厨房") and main._economy.get_snapshot()["wood"] == 1
		and not main._economy.get_building_snapshot(kitchen)["is_constructing"],
		"real workers haul catalog materials and complete the kitchen (wood %d, tasks %s)" % [main._economy.get_snapshot()["wood"], tasks.keys()])
	_expect(tasks.has("前往岗位 · 厨房") and tasks.has("运送果实 · 厨房") and tasks.has("生产 · 厨房"),
		"worker rows follow live worksite travel, fruit delivery and production")
	await process_frame
	_expect(main.get_town_automation_state()["suggestions"].is_empty(), "completion removes the construction suggestion")
	main._toggle_building_active_state(kitchen)
	main._economy.charge({"food": int(main._economy.get_snapshot()["food"]) - 28})
	await process_frame
	_expect(main.get_building_count() == 2 and main.get_town_automation_state()["suggestions"].is_empty()
		and main._economy.get_snapshot()["food"] == 28 and not manager._worksites.has(kitchen),
		"paused kitchen is respected while food remains below 30")


func _check_saves(main: Node) -> void:
	var manual_id := _unmarked_tree(main)
	main.toggle_resource_collection(manual_id)
	var auto_id := _unmarked_tree(main)
	var node: Dictionary = main._registry.get_element(auto_id)
	var attributes: Dictionary = node["metadata"]
	attributes["gather_marked"] = true
	attributes["gather_mark_auto"] = true
	attributes["resource_remaining"] = 20
	attributes["crop_remaining"] = 20
	main._registry.update(auto_id, {"metadata": attributes})
	var geometry := _resource_geometry(main.get_decoration_snapshot())
	var slot_path: String = main._save_slot_path(1)
	_expect(main.save_game_slot(1)["ok"], "manual slot records both switches and resource stocks")
	current_scene = null
	main.free()
	main = _load_world(_save_path, SEED + 1)
	current_scene = main
	await _settle_scene()
	_expect(_saved_disabled_state(main, geometry, auto_id, manual_id), "active save restores switches, avatar and stock, cleaning only the stale automatic mark")
	main.handle_ui_action("toggle_auto_gather", {"enabled": true})
	main.handle_ui_action("toggle_auto_build", {"enabled": false})
	if not _expect(main.load_game_slot(1)["ok"], "manual slot loads through Main"):
		return
	await scene_changed
	main = current_scene
	_freeze(main)
	await _settle_scene()
	_expect(_saved_disabled_state(main, geometry, auto_id, manual_id), "manual slot installs the saved switches and leaves its map geometry unchanged")

	var legacy := Registry.new()
	if not _expect(legacy.load(slot_path)["ok"], "read the manual slot to construct a legacy fixture"):
		return
	var meta_id: String = main._game_meta_slot()
	var metadata: Dictionary = legacy.get_element(meta_id)["metadata"]
	for key in ["auto_gather_enabled", "auto_build_enabled", "first_built_ids"]:
		metadata.erase(key)
	for worker in metadata["workers"].values():
		worker.erase("avatar_index")
	legacy.update(meta_id, {"metadata": metadata})
	var legacy_points: Array = legacy.elements_by_kind("decoration", "main")
	var kept := 0
	for element in legacy_points:
		if element["id"] in [auto_id, manual_id] or kept < 221:
			kept += 1 if element["id"] not in [auto_id, manual_id] else 0
		else:
			legacy.remove(element["id"])
	var legacy_geometry := _resource_geometry(legacy.elements_by_kind("decoration", "main"))
	if not _expect(legacy.save_snapshot(main._save_slot_path(2))["ok"] and main.load_game_slot(2)["ok"], "legacy manual slot loads without new metadata"):
		return
	await scene_changed
	main = current_scene
	_freeze(main)
	await _settle_scene()
	var state: Dictionary = main.get_town_automation_state()
	_expect(state["auto_gather_enabled"] and not state["auto_build_enabled"] and legacy_geometry.size() == 223
		and _resource_geometry(main.get_decoration_snapshot()) == legacy_geometry, "legacy defaults and all old positions and remaining amounts are retained")
	main.handle_ui_action("toggle_auto_gather", {"enabled": false})
	main.handle_ui_action("toggle_auto_build", {"enabled": true})
	main.handle_ui_action("restart")
	await scene_changed
	main = current_scene
	_freeze(main)
	await _settle_scene()
	_expect(main.get_town_automation_state() == {"auto_gather_enabled": true, "auto_build_enabled": false, "suggestions": []}
		and main.get_building_count() == 1 and main.get_decoration_count() == 480 and main.get_save_slots()[0]["valid"],
		"restart uses fresh defaults and terrain and keeps manual slots")


func _saved_disabled_state(main: Node, geometry: Dictionary, auto_id: String, manual_id: String) -> bool:
	var state: Dictionary = main.get_town_automation_state()
	var rows: Array = main.get_worker_monitor_rows()
	return not state["auto_gather_enabled"] and state["auto_build_enabled"] and not main.get_resource_node(auto_id)["marked"] \
		and main.get_resource_node(manual_id)["marked"] and _resource_geometry(main.get_decoration_snapshot()) == geometry \
		and rows.size() == 2 and rows[1]["display_name"] == "林九" and rows[1]["avatar_index"] == 15


func _settle_scene() -> void:
	for _frame in 4:
		await process_frame


func _suggestion(main: Node) -> Dictionary:
	var rows: Array = main.get_town_automation_state()["suggestions"]
	return rows[0] if rows.size() == 1 else {}


func _unmarked_tree(main: Node) -> String:
	for element in main.get_decoration_snapshot():
		var node: Dictionary = main.get_resource_node(element["id"])
		if node.get("display_kind") == "tree" and not node["marked"]:
			return element["id"]
	return ""


func _element_cell(element: Dictionary) -> Vector2i:
	var cell: Array = element["cell"]
	return Vector2i(int(cell[0]), int(cell[1]))


func _resource_geometry(points: Array) -> Dictionary:
	var geometry := {}
	for element in points:
		var attributes: Dictionary = element["metadata"]
		geometry[element["id"]] = [_element_cell(element), element["asset_id"],
			int(attributes["resource_remaining"]), int(attributes["crop_remaining"])]
	return geometry


func _expect(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		printerr("FAIL: ", message)
	return condition
