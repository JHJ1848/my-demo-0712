extends SceneTree

const Scene := preload("res://src/main.tscn")
const Fixture := preload("res://tools/smoke_game_save.gd")
const Metrics := preload("res://src/world/texture_metrics_cache.gd")
const TREE := "main.decoration.901"
const ROCK := "main.decoration.902"
var main
var manager
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	node_added.connect(Fixture.silence_fixture_music)
	_check_routes()
	main = Scene.instantiate()
	main.save_path = "user://occlusion-%d.json" % Time.get_ticks_usec()
	main.generation_seed = 23
	root.add_child(main)
	manager = main._worker_manager
	manager.set_process(false)
	main._economy._timer.stop()
	main._register_decoration(900, "tree", main.DECORATION_ASSETS.tree[1], Vector2i(6, 6), Vector2i(4, 4))
	main._register_decoration(901, "stone", main.DECORATION_ASSETS.stone[0], Vector2i(15, 6), Vector2i(4, 4))
	main._sync_resource_hotspots()
	var a: Dictionary = manager._workers["worker-1"]
	var b: Dictionary = manager._workers["worker-2"]
	_check(a.sprite.has_node("WorkerOcclusion"), "workers carry a depth-aware marker")
	if a.sprite.has_node("WorkerOcclusion"):
		var reads := Metrics.get_image_calls
		_check_crossing(a, main._decoration_sprites[TREE])
		_check_crossing(b, main._decoration_sprites[ROCK])
		_check_modes(a)
		_check_work(a, TREE, manager.CHOP)
		_check_work(b, ROCK, manager.MINE)
		await process_frame
		await process_frame
		var marker: Node2D = a.sprite.get_node("WorkerOcclusion")
		var second: Node2D = b.sprite.get_node("WorkerOcclusion")
		_check(marker.visible and second.visible, "tree and stone can hide workers at the same time")
		var outline := marker.get_node_or_null("Outline") as Sprite2D
		var other := second.get_node_or_null("Outline") as Sprite2D
		_check(outline != null and other != null and outline != other and outline.material == other.material, "workers share the shader but keep independent frame regions")
		var continuous := true
		for frame in 16:
			manager._elapsed += 1.0 / 16
			for worker in [a, b]:
				var target: Sprite2D = main._decoration_sprites[worker.resource_node_id]
				manager._set_work_frame(worker, manager._tool_work_spot(worker, target))
				var ring: Node2D = worker.sprite.get_node("WorkerOcclusion")
				ring._process(0.0)
				continuous = continuous and ring.visible and _matches_frame(worker.sprite)
		_check(continuous, "both occluded workers stay marked through a complete tool loop")
		_profile()
		_check(Metrics.get_image_calls == reads, "no texture readback while moving or working")
		main._remove_resource_visual(TREE)
		marker._process(0.0)
		_check(not marker.visible and second.visible, "queued removal only clears the affected worker")
		manager.begin_drag("worker-2")
		await process_frame
		_check(not marker.visible and not second.visible, "lifting a worker hides the marker")
		manager.cancel_drag("worker-2")
		second._process(0.0)
		_check(_matches_frame(b.sprite) and second.get_child_count() == 1, "drop restores one outline and its original ring")
		_check_idle_behind_rock()
	main.queue_free()
	await process_frame
	print("worker-occlusion: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _check_idle_behind_rock() -> void:
	# 09 前台 XR2。石顶挡到女工腰际，朝前站立时两腿中间透明。
	var origin := Vector2i(13, -1)
	main._register_decoration(902, "stone", main.DECORATION_ASSETS.stone[0], origin, Vector2i(4, 4))
	main._sync_resource_hotspots()
	var rock: Sprite2D = main._decoration_sprites["main.decoration.903"]
	manager._elapsed = 0.0
	main._spawn_worker("qa1", 1, origin - Vector2i.ONE)
	var worker: Dictionary = manager._workers.qa1
	var sprite: Sprite2D = worker.sprite
	var marker = sprite.get_node("WorkerOcclusion")
	_check(worker.task_state == "worksite" and sprite.z_index < rock.z_index and sprite.texture.region.position == Vector2(72, 0), "XR2 female behind rock")
	var reads := Metrics.get_image_calls
	for column in 8:
		manager._elapsed = column * 0.25
		manager._set_standing_frame(worker)
		marker._process(0.0)
		_check(_matches_frame(sprite) and marker.z_index == rock.z_index + 1, "lower body covered in idle frame %d" % column)
	_check(Metrics.get_image_calls == reads, "idle partial occlusion reuses masks")
	manager.begin_drag("qa1")
	manager.end_drag("qa1", origin + Vector2i(4, 3))
	marker._process(0.0)
	_check(sprite.z_index > rock.z_index and not marker.visible, "XR2 front clears both indicators")


func _matches_frame(sprite: Sprite2D) -> bool:
	var outline := sprite.get_node_or_null("WorkerOcclusion/Outline") as Sprite2D
	if outline == null or not outline.is_visible_in_tree():
		return false
	var frame := sprite.texture as AtlasTexture
	var matches := outline.texture == frame.atlas and outline.region_rect == frame.region if frame else (
		outline.texture == sprite.texture and outline.region_rect == Rect2(Vector2.ZERO, sprite.texture.get_size()))
	return matches and outline.material is ShaderMaterial and outline.material.shader.resource_path.ends_with("worker_occlusion.gdshader") \
		and outline.region_filter_clip_enabled and outline.region_enabled and outline.get_rect() == sprite.get_rect() \
		and outline.global_transform == sprite.global_transform and outline.flip_h == sprite.flip_h and outline.flip_v == sprite.flip_v


func _check_modes(worker: Dictionary) -> void:
	var sprite: Sprite2D = worker.sprite
	var marker: Node2D = sprite.get_node("WorkerOcclusion")
	var tree: Sprite2D = main._decoration_sprites[TREE]
	sprite.position = main.grid.cell_to_world_center(tree.get_meta("grid_cell") - Vector2i.ONE)
	sprite.z_index = tree.z_index - 1
	manager._set_standing_frame(worker)
	marker._process(0.0)
	_check(_matches_frame(sprite), "occluded idle worker shows the current idle frame")
	manager._update_walk_animation(sprite, Vector2.LEFT, 0.2)
	marker._process(0.0)
	_check(sprite.flip_h and _matches_frame(sprite), "leftward walk mirrors the outline with the worker")
	var hover := sprite.get_node("MapItemHoverGlow") as Sprite2D
	main.MapItemClickFeedbackClass.set_hovered(sprite, true)
	for direction in [Vector2.UP, Vector2.DOWN]:
		manager._update_run_animation(sprite, direction, 0.35)
		marker._process(0.0)
		_check(_matches_frame(sprite) and hover.visible, "run direction changes preserve hover and outline")
	main.MapItemClickFeedbackClass.set_hovered(sprite, false)
	sprite.z_index = tree.z_index + 1
	manager._set_standing_frame(worker)
	marker._process(0.0)
	_check(not marker.visible and not hover.visible, "uncovered idle has no ring or silhouette")
	worker.fruit_tree_id = TREE
	worker.fruit_tree_cell = worker.cell
	manager._begin_gathering(worker, true)
	marker._process(0.0)
	_check(_matches_frame(sprite), "kitchen fruit collection is highlighted even in front")
	sprite.flip_v = true
	marker._process(0.0)
	_check(_matches_frame(sprite), "the outline follows vertical flip independently")
	sprite.flip_v = false
	worker.fruit_tree_id = ""
	worker.resource_node_id = TREE
	worker.task_state = "gathering_marked_resource"
	marker._process(0.0)
	_check(_matches_frame(sprite) and not worker.has("tool_action"), "ordinary collection does not require a tool")
	for state in ["returning_marked_resource", "to_marked_resource", "constructing_building", "worksite"]:
		worker.task_state = state
		marker._process(0.0)
		_check(not marker.visible, "uncovered %s is not gathering" % state)
	sprite.z_index = tree.z_index - 1
	marker._process(0.0)
	_check(_matches_frame(sprite), "a stopped worker behind the tree stays outlined by occlusion alone")


func _check_crossing(worker: Dictionary, item: Sprite2D) -> void:
	var sprite: Sprite2D = worker.sprite
	var marker: Node2D = sprite.get_node("WorkerOcclusion")
	var origin: Vector2i = item.get_meta("grid_cell")
	# 穿过树冠或石块的投影，整段脚点都在资源占地后方。
	var center: Vector2 = main.grid.cell_to_world_center(origin - Vector2i.ONE)
	var z: int = main._worker_render_z_index(origin - Vector2i.ONE)
	sprite.z_index = z
	sprite.position = center - Vector2(100, 0)
	var hits := 0
	var outside := true
	var area := Rect2i(origin, item.get_meta("footprint"))
	for step in 50:
		manager._move_worker_toward(worker, center + Vector2(100, 0), 4)
		outside = outside and not area.has_point(main.grid.world_to_cell(sprite.position))
		marker._process(0.0)
		if marker.visible:
			hits += 1
			_check(marker.z_index == item.z_index + 1 and marker.global_position == sprite.global_position, "marker follows the feet above the obstruction")
			_check(_matches_frame(sprite), "walking silhouette follows this frame and flip")
	_check(outside and hits > 0 and not marker.visible and sprite.z_index == z, "crossing behind a resource reveals and clears the ring")
	sprite.position = center
	sprite.z_index = item.z_index + 1
	marker._process(0.0)
	_check(not marker.visible, "in front of the resource there is no marker")
	sprite.z_index = z
	item.modulate.a = 0
	marker._process(0.0)
	_check(not marker.visible, "fully faded resources do not hide a worker")
	item.modulate.a = 1
	# 透明角处仍有同一索引候选，矩形命中不能单独触发脚圈。
	sprite.position = item.to_global(item.get_rect().position) + Vector2(1, 25)
	var cell: Vector2i = main.grid.world_to_cell(sprite.to_global(Vector2(0, -32)))
	marker._process(0.0)
	_check(main._decoration_hit_index.candidates(cell).has(item) and not marker.visible, "transparent padding ignores the worker")
	print(item.get_meta("display_kind"), " crossing: ", hits, " of 50 samples highlighted")


func _check_work(worker: Dictionary, id: String, action: StringName) -> void:
	var item: Sprite2D = main._decoration_sprites[id]
	var origin: Vector2i = item.get_meta("grid_cell")
	worker.cell = origin - Vector2i.ONE
	worker.resource_node_cell = worker.cell
	worker.resource_node_id = id
	manager._begin_gathering(worker, false)
	var center: Vector2 = (main.grid.cell_to_world_center(origin) + main.grid.cell_to_world_center(origin + Vector2i(3, 3))) / 2
	_check(item.get_meta("ground_center", Vector2.INF).is_equal_approx(center), "the real resource art supplies the base")
	for row in 8:
		worker.erase("tool_slot")
		var ray := Vector2.DOWN.rotated(-row * PI / 4)
		var base: Vector2 = main.grid.cell_to_world_center(worker.cell) + ray * Vector2(64, 36.95)
		item.set_meta("ground_center", base)
		var directed: Dictionary = manager._tool_work_spot(worker, item)
		worker.sprite.position = directed.position
		worker.sprite.z_index = directed.z_index
		manager._set_work_frame(worker, directed)
		var marker: Node2D = worker.sprite.get_node("WorkerOcclusion")
		marker._process(0.0)
		_check(_matches_frame(worker.sprite) and marker.z_index > item.z_index and worker.sprite.z_index == directed.z_index, "gatherer outlined without changing body depth in row %d" % row)
		_check(directed.center.is_equal_approx(base) and worker.sprite.texture.region.position.y == row * 128, "tool faces calibrated base in row %d" % row)
		_check((directed.z_index < item.z_index) == (row in [0, 1, 7]), "tool stands on the correct side in row %d" % row)
	worker.erase("tool_slot")
	item.set_meta("ground_center", center)
	var spot: Dictionary = manager._tool_work_spot(worker, item)
	_check(spot.center.is_equal_approx(center) and spot.tool_row == 0 and spot.position.y < center.y, "face the calibrated ground center from behind")
	worker.sprite.position = spot.position
	worker.sprite.z_index = spot.z_index
	manager._set_work_frame(worker, spot)
	_check(worker.sprite.texture == worker.sprite.get_meta(action), "the worker keeps the correct tool")
	item.remove_meta("ground_center")
	var legacy: Dictionary = manager._tool_work_spot(worker, item)
	var ratio := 0.22 if action == manager.CHOP else 0.285
	_check(is_equal_approx(legacy.center.y, item.position.y - item.get_rect().size.x * item.scale.x * ratio), "old assets retain their root offset")
	item.set_meta("ground_center", center)


func _profile() -> void:
	var markers := []
	for worker in manager._workers.values():
		markers.append(worker.sprite.get_node("WorkerOcclusion"))
	var times := []
	for frame in 300:
		var start := Time.get_ticks_usec()
		for marker in markers:
			marker._process(0.0)
		times.append(Time.get_ticks_usec() - start)
	times.sort()
	print("occlusion: %d workers, %d resources, 300 steps, p50/p95 %d/%d us" % [markers.size(), main._decoration_sprites.size(), times[150], times[285]])


func _open_town(path: String) -> void:
	main = Scene.instantiate()
	main.save_path = path
	main.generation_seed = 23
	root.add_child(main)
	manager = main._worker_manager
	manager.set_process(false)
	main._economy._timer.stop()
	main._automation_ready = false
	for id in main.marked_ids():
		main.cancel_resource_collection(id)
	for id in manager.get_worker_ids():
		if id != "worker-1":
			manager.begin_drag(id)
	manager._idle_wander_timer = -1e6


func _check_routes() -> void:
	var path := "user://worker-paths-%d.json" % Time.get_ticks_usec()
	_open_town(path)
	# 存档要求装饰总数不超上限，且避开广场净空区。
	for node in main.get_decoration_snapshot().slice(0, 2):
		main._registry.remove(node.id)
		main._remove_resource_visual(node.id)
	var cell := Vector2i(14, 6)
	var tree := cell - Vector2i.ONE
	var start := cell + Vector2i.LEFT
	var goal := cell + Vector2i.RIGHT
	# 先建旧路和路线缓存，再覆盖一格矿石。旁边的小树占住默认采集入口。
	_check(main.get_road_network().place_road(cell), "old road fixture")
	main._register_world_element("main.road.14_6", "road", cell, main.grid.cell_to_world_center(cell))
	_check(manager._find_route(start, goal) == [start, cell, goal], "route initially follows the road")
	main._register_decoration(900, "tree", main.DECORATION_ASSETS.tree[1], tree)
	main._register_decoration(901, "stone", main.DECORATION_ASSETS.stone[0], cell)
	for id in [TREE, ROCK]:
		var meta: Dictionary = main._registry.get_element(id).metadata
		meta.resource_remaining = 2
		main._registry.update(id, {"metadata": meta})
	main._sync_resource_hotspots()
	_check(not manager.is_walkable_cell(tree) and not manager.is_walkable_cell(cell), "resource blocks open terrain and legacy road")
	var entry: Vector2i = manager._resource_entry(main.get_resource_node(ROCK))
	_check(entry != tree and manager.is_walkable_cell(entry), "a neighboring tree cannot be the work entry")
	var route: Array = manager._find_route(start, goal)
	_check(route.back() == goal and not route.has(cell) and not route.has(tree), "cached route detours around both resources")
	for i in range(1, route.size()):
		_check(manager._route_manhattan(route[i - 1], route[i]) == 1, "detour uses orthogonal steps")
	for bad in [tree, cell]:
		manager.begin_drag("worker-1")
		_check(not manager.end_drag("worker-1", bad).ok, "drag rejects resource cell")
	manager.begin_drag("worker-1")
	manager.end_drag("worker-1", start)
	var worker: Dictionary = manager._workers["worker-1"]
	var plaza: Vector2i = worker.plaza_cell
	worker.plaza_cell = goal
	worker.route = [start, cell, goal]
	worker.route_index = 1
	manager._process(0.1)
	_check(worker.cell == start and worker.route == route, "in-flight stale path recalculates before entering the resource")
	worker.plaza_cell = plaza
	manager._rebuild_route("worker-1")
	_collect(TREE, tree)
	_check(main._saved_elements_are_valid(main._registry), "fixture meets the regular save constraints")
	_check(main._save_world_if_dirty(), "save a town with a road underneath stone")
	main.free()
	_open_town(path)
	_check(main.get_road_network().has_road(cell) and not manager.is_walkable_cell(cell), "restored road stays blocked")
	if main.get_resource_node(ROCK).is_empty():
		_check(false, "restored mine exists")
	else:
		_collect(ROCK, cell)
	_check(manager._find_route(start, goal) == [start, cell, goal], "depletion restores the old road and invalidates detours")
	main.free()


func _collect(id: String, cell: Vector2i) -> void:
	var key: String = main.get_resource_node(id).resource_key
	var before: int = main._economy.get_snapshot()[key]
	_check(main.toggle_resource_collection(id), "mark " + id)
	manager._run_task_scheduler()
	var worker: Dictionary = manager._workers["worker-1"]
	var gathered := false
	var outlined := true
	var crossed := false
	for tick in 500:
		manager._process(0.1)
		crossed = crossed or main.grid.is_resource_cell(worker.cell)
		if worker.task_state == "gathering_marked_resource":
			gathered = worker.cell == worker.resource_node_cell and worker.cell != cell
			worker.sprite.get_node("WorkerOcclusion")._process(0.0)
			outlined = outlined and _matches_frame(worker.sprite)
		if gathered and worker.cargo.is_empty() and main._economy.get_snapshot()[key] == before + 2:
			break
	_check(gathered and not crossed, "collect at the edge without walking over a live resource")
	_check(gathered and outlined, "the scheduled worker shows an outline for the entire gathering state")
	_check(manager.is_walkable_cell(cell) and main._economy.get_snapshot()[key] == before + 2, "depleted source becomes walkable and goods reach the plaza")
