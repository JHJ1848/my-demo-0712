extends SceneTree

const SaveFixture := preload("res://tools/smoke_game_save.gd")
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
	node_added.connect(SaveFixture.silence_fixture_music)
	paused = true
	create_timer(110.0).timeout.connect(func() -> void:
		printerr("TOWN_AUTOMATION_SMOKE timed out")
		quit(1)
	)
	var main := _load_world(_save_path, SEED)
	current_scene = main
	_expect(main.get_town_automation_state().auto_gather_enabled, "new towns collect autonomously")
	var generated := _check_generated_map(main)
	var repeat := _load_world(_save_path + ".repeat", SEED)
	_expect(_resource_geometry(repeat.get_decoration_snapshot()) == generated, "separate new games with the same seed reproduce coordinates and stock")
	repeat.free()

	_check_autonomous_marks(main)
	_check_placement_boundaries(main)
	_check_workers(main)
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
	main._economy._timer.stop()
	main._worker_manager.set_dispatch_seed(SEED)
	main._worker_manager.set_process(false)


func _check_generated_map(main: Node) -> Dictionary:
	var points: Array = main.get_decoration_snapshot()
	var geometry := _resource_geometry(points)
	var cells := {}
	var clusters := {}
	var near_count := 0
	var legal := true
	var sizes := {}
	var near_large := {}
	for element in points:
		var cell := _element_cell(element)
		var size := Vector2i(int(element.footprint[0]), int(element.footprint[1]))
		legal = legal and main.is_valid_decoration_footprint(cell, size)
		sizes[size.x] = int(sizes.get(size.x, 0)) + 1
		for dx in size.x:
			for dy in size.y:
				var covered := cell + Vector2i(dx, dy)
				legal = legal and not cells.has(covered) and not main.grid.water_cells.has(covered)
				cells[covered] = true
		if cell in [Vector2i(18, -6), Vector2i(-18, 6)]:
			near_large[cell] = [size.x, element.metadata.resource_key, int(element.metadata.resource_remaining)]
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
	for water_cell: Vector2i in main.grid.water_cells:
		if maxi(absi(water_cell.x), absi(water_cell.y)) < 60:
			near_area -= 1
	var far_area: int = main.get_effective_land_area_sqm() - near_area
	_expect(near_count > 0 and float(near_count) / near_area < float(points.size() - near_count) / far_area,
		"nearby resource density per usable area is lower than distant density")
	# 固定种子 9173 避水重排后，有三个分区包含跨界或分散的资源。
	var compact := 0
	for cluster: Array in clusters.values():
		var bounds := Rect2i(cluster.front(), Vector2i.ZERO)
		for cell: Vector2i in cluster:
			bounds = bounds.expand(cell)
		if cluster.size() <= 7 and maxi(bounds.size.x, bounds.size.y) <= 12:
			compact += 1
	_expect(clusters.size() == 88 and compact == 85 and near_count == 15, "the river map spans 88 regions, with 85 compact clusters and 15 nearby nodes")
	_expect(sizes == {1: 76, 2: 178, 4: 226}, "the fixed river map retains all 480 footprints at their three sizes")
	_expect(near_large.get(Vector2i(18, -6)) == [4, "wood", 50000] and near_large.get(Vector2i(-18, 6)) == [4, "stone", 20000], "both guaranteed near-town 4×4 sources have exact positions and stocks")
	var kinds: Dictionary = main.get_decoration_kind_counts()
	_expect(kinds.get("tree", 0) > 0 and kinds.get("stone", 0) > 0 and kinds.get("tree", 0) + kinds.get("stone", 0) == 480, "all 480 sources belong to the current wood and stone catalog")
	var anchor: Vector2i = main._town_square_center_cell()
	for key in ["wood", "stone"]:
		var node: Dictionary = main._resource_nodes.find_nearest_available(key, anchor)
		var manager = main._worker_manager
		_expect(not node.is_empty() and manager._route_manhattan(anchor, node.cell) <= 48 and manager._find_route(anchor, manager.get_construction_entry_cell(node.cell, node.footprint)).size() > 1, "nearby reachable source of " + key)
	return geometry


func _check_autonomous_marks(main: Node) -> void:
	var automatic: Array = main._resource_nodes.auto_marked_ids("wood")
	var manual_id := _unmarked_tree(main)
	_expect(automatic.size() == 1 and main._resource_nodes.auto_marked_ids("stone").size() == 1, "intrinsic gathering selects one wood and one stone source at startup")
	_expect(main.toggle_resource_collection(manual_id) and main.get_resource_node(manual_id).marked and not main.get_resource_node(manual_id).automatic, "a manual mark joins existing autonomous offers")
	_expect(main.cancel_resource_collection(manual_id) and not main.get_resource_node(manual_id).marked and main._resource_nodes.auto_marked_ids("wood") == automatic, "canceling a manual mark leaves the autonomous source active")


func _check_placement_boundaries(main: Node) -> void:
	# 复用旧选址规则的占地、道路、已标资源和入口约束；基础局不再自动放厨房。
	var size: Vector2i = main.BUILDING_FOOTPRINTS[KITCHEN]
	# 跨河矩形会被整体拒绝。逐格封住候选原点，只移除测试实际放下的障碍。
	var blockers: Array[Vector2i] = []
	var square: Dictionary = main.get_town_square_placement()
	var center: Vector2i = square.origin + square.size / 2
	var radius: int = main.KITCHEN_SITE_RADIUS
	for y in range(-radius, radius + 1):
		for x in range(-radius + absi(y), radius - absi(y) + 1):
			var cell := center + Vector2i(x, y)
			if main.grid.place(cell, Vector2i.ONE) > 0:
				blockers.append(cell)
	_expect(main._find_auto_kitchen_origin(size) == null, "fully obstructed area has no legal candidate")
	for origin: Vector2i in blockers:
		main.grid.remove_at(origin)
	var road: Vector2i = main._find_auto_kitchen_origin(size)
	_expect(main._road_network.place_road(road), "reserve the first candidate with a mature road")
	main._on_worker_road_built(road)
	var marked: Vector2i = main._find_auto_kitchen_origin(size)
	var id := "automation.protected-tree"
	main._registry.register({"id": id, "scenario": "main", "kind": "decoration", "cell": marked, "asset_id": main.DECORATION_ASSETS.tree[0], "metadata": {"display_kind": "tree", "resource_key": "wood", "resource_remaining": 20, "crop_remaining": 0}})
	_expect(main.toggle_resource_collection(id), "protect the next candidate with a manual mark")
	var candidate: Vector2i = main._find_auto_kitchen_origin(size)
	var bounds := Rect2i(candidate, size)
	_expect(not bounds.has_point(road) and not bounds.has_point(marked) and main._worker_manager.is_walkable_cell(bounds.end), "candidate excludes the road and marked tree and has a reachable entrance")
	main._select_building_for_inspection(main._town_square_placement_id)
	main.handle_ui_action("tab_base", {"building_index": 0})
	var selected: int = main._selected_placed_id
	var texture: Texture2D = main.preview.texture
	main.handle_ui_action("toggle_auto_build", {"enabled": true})
	main.handle_ui_action("build_suggestion", {"definition_index": KITCHEN})
	_expect(main.get_town_automation_state().suggestions.is_empty() and main.get_building_count() == 1 and main._selected_index == 0 and main._selected_placed_id == selected and main.preview.texture == texture, "legacy kitchen commands preserve selection, preview and foundation-only town")
	main.cancel_resource_collection(id)
	main._registry.remove(id)
	main._exit_build_mode()


func _check_workers(main: Node) -> void:
	var manager = main._worker_manager
	manager.remove_all_workers()
	var plaza: Vector2i = main._town_square_center_cell()
	main._spawn_worker(WORKER_ID, 15, plaza, "林九")
	main._spawn_worker("automation-helper", 3, plaza, "江禾")
	var rows: Array = main.get_worker_monitor_rows()
	_expect(rows.size() == 2 and rows[0].id == "automation-helper" and rows[1] == {"id": WORKER_ID, "display_name": "林九", "avatar_index": 15, "task": "待命"}, "monitor keeps stable worker IDs, names and avatar indices")
	main._select_building(0)
	var size: Vector2i = main.BUILDING_FOOTPRINTS[0]
	main._place_selected(main.camera.world_to_screen(main.grid.cell_to_world_center(MANUAL_ORIGIN + size / 2)))
	var site: int = main._selected_placed_id
	if not _expect(main.get_construction_status(site).get("materials_needed") == {"wood": 20} and not main._economy.validate_building_unlock(13).ok, "normal manual placement publishes a 20-wood order; sawmill remains locked"):
		return
	var before: Dictionary = main._economy.get_resource_flow_snapshot().wood
	var tasks := {}
	for step in 1800:
		manager._process(0.2)
		for row in main.get_worker_monitor_rows():
			tasks[row.task] = true
		if not main._economy.get_building_snapshot(site).is_constructing:
			break
	var after: Dictionary = main._economy.get_resource_flow_snapshot().wood
	_expect(tasks.has("运送资源 · 木材") and tasks.has("运送建材 · 居民房") and tasks.has("施工 · 居民房"), "monitor reports real collection, material delivery and building work: %s" % [tasks.keys()])
	_expect(main._economy.get_building_snapshot(site).level == 1 and main._economy.validate_building_unlock(13).ok and int(after.spent_total) - int(before.spent_total) == 20 and main._economy.get_total_stock().wood == int(after.gained_total) - int(after.spent_total), "workers gather and spend exactly 20 wood finishing the first residence")


func _check_saves(main: Node) -> void:
	var manual_id := _unmarked_tree(main)
	main.toggle_resource_collection(manual_id)
	var auto_id: String = main._resource_nodes.auto_marked_ids("wood").front()
	var geometry := _resource_geometry(main.get_decoration_snapshot())
	var slot_path: String = main._save_slot_path(1)
	_expect(main.save_game_slot(1)["ok"], "manual slot records workers, marks, stocks and geometry")
	current_scene = null
	main.free()
	main = _load_world(_save_path, SEED + 1)
	current_scene = main
	await _settle_scene()
	_expect(_saved_state(main, geometry, auto_id, manual_id), "active save restores autonomous and manual marks, avatar, stock and geometry")
	_expect(main.cancel_resource_collection(manual_id), "change active manual marker before reinstalling the slot")
	if not _expect(main.load_game_slot(1)["ok"], "manual slot loads through Main"):
		return
	await scene_changed
	main = current_scene
	_freeze(main)
	await _settle_scene()
	_expect(_saved_state(main, geometry, auto_id, manual_id), "manual slot restores marks and leaves its map geometry unchanged")

	var legacy := Registry.new()
	if not _expect(legacy.load(slot_path)["ok"], "read the manual slot to construct a legacy fixture"):
		return
	var meta_id: String = main._game_meta_slot()
	var metadata: Dictionary = legacy.get_element(meta_id)["metadata"]
	metadata["auto_gather_enabled"] = false
	metadata["auto_build_enabled"] = true
	metadata.erase("first_built_ids")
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
	_expect(not state.auto_gather_enabled and main._resource_nodes.auto_marked_ids("wood").is_empty()
		and main.get_resource_node(manual_id).marked and not state.auto_build_enabled and legacy_geometry.size() == 223
		and _resource_geometry(main.get_decoration_snapshot()) == legacy_geometry, "legacy defaults and all old positions and remaining amounts are retained")
	main._save_world_if_dirty()
	_expect(main._registry.get_element(main._game_meta_slot()).metadata.get("auto_gather_enabled") == false, "explicitly disabled gathering persists")
	metadata.erase("auto_gather_enabled")
	legacy.update(meta_id, {"metadata": metadata})
	if not _expect(legacy.save_snapshot(main._save_slot_path(3)).ok and main.load_game_slot(3).ok, "load older save without gathering preference"):
		return
	await scene_changed
	main = current_scene
	_freeze(main)
	await _settle_scene()
	_expect(main.get_town_automation_state().auto_gather_enabled and not main._resource_nodes.auto_marked_ids("wood").is_empty()
		and main.get_resource_node(manual_id).marked, "missing preference defaults on without discarding manual marks")
	main.handle_ui_action("toggle_auto_gather", {"enabled": false})
	_expect(main._resource_nodes.auto_marked_ids("wood").is_empty() and main.get_resource_node(manual_id).marked,
		"turning off removes only automatic marks")
	main.handle_ui_action("restart")
	await scene_changed
	main = current_scene
	_freeze(main)
	await _settle_scene()
	_expect(not main._resource_nodes.auto_marked_ids("wood").is_empty() and not main.get_town_automation_state().auto_build_enabled and main.get_town_automation_state().suggestions.is_empty()
		and main.get_building_count() == 1 and main.get_decoration_count() == 480 and main.get_save_slots()[0]["valid"],
		"restart uses fresh defaults and terrain and keeps manual slots")
	_check_delivery_after_toggle(main)


func _check_delivery_after_toggle(main: Node) -> void:
	var workers: Node = main._worker_manager
	var carried := func() -> int:
		var amount := 0
		for id in workers.get_worker_ids():
			amount += int(workers.get_worker_snapshot(id, false).cargo.get("wood", 0))
		return amount
	if not _expect(SaveFixture.step_until(main, func(): return carried.call() > 0), "automatic collection has wood in transit"):
		return
	var load: int = carried.call()
	var stock: int = main._economy.get_snapshot().wood
	main.handle_ui_action("toggle_auto_gather", {"enabled": false})
	_expect(carried.call() == load and main._economy.get_snapshot().wood == stock, "turning off neither drops nor refunds carried wood")
	_expect(SaveFixture.step_until(main, func(): return carried.call() == 0) and main._economy.get_snapshot().wood == stock + load
		and main._resource_nodes.auto_marked_ids("wood").is_empty(), "all carried wood delivered once without new automatic jobs")


func _saved_state(main: Node, geometry: Dictionary, auto_id: String, manual_id: String) -> bool:
	var state: Dictionary = main.get_town_automation_state()
	var rows: Array = main.get_worker_monitor_rows()
	return not state.auto_build_enabled and main.get_resource_node(auto_id).get("automatic", false) \
		and main.get_resource_node(manual_id)["marked"] and _resource_geometry(main.get_decoration_snapshot()) == geometry \
		and rows.size() == 2 and rows[1]["display_name"] == "林九" and rows[1]["avatar_index"] == 15


func _settle_scene() -> void:
	for _frame in 4:
		await process_frame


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
		geometry[element["id"]] = [_element_cell(element), element["asset_id"], element.footprint,
			int(attributes["resource_remaining"]), int(attributes["crop_remaining"])]
	return geometry


func _expect(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		printerr("FAIL: ", message)
	return condition
