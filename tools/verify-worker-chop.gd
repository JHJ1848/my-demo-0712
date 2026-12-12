extends SceneTree

const MainScene := preload("res://src/main.tscn")
const SaveFixture := preload("res://tools/smoke_game_save.gd")
const IDS := ["worker-1", "worker-2"]
const TREE := "main.decoration.901"
const STONE := "main.decoration.902"
var main
var manager
var failures := 0
var gathered := {"wood": 0, "stone": 0}


func _initialize() -> void:
	call_deferred("_verify")


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _using_tool(worker: Dictionary, action: String) -> bool:
	var sprite: Sprite2D = worker.sprite
	var key := action + "_frame"
	return sprite.has_meta(key) and sprite.texture == sprite.get_meta(key)


func _verify() -> void:
	node_added.connect(SaveFixture.silence_fixture_music)
	main = MainScene.instantiate()
	main.save_path = "user://worker-chop-%d.json" % Time.get_ticks_usec()
	main.generation_seed = 23
	root.add_child(main)
	await process_frame
	manager = main._worker_manager
	manager.set_process(false)
	main._automation_ready = false
	for node_id in main.marked_ids():
		main.cancel_resource_collection(node_id)
	manager.set_dispatch_seed(23)
	manager._idle_wander_timer = -1e6
	manager.resource_gathered.connect(func(_position: Vector2, key: String):
		if gathered.has(key):
			gathered[key] += 1)
	for id in manager.get_worker_ids():
		if id not in IDS:
			manager.begin_drag(id)
	# 双人作业使用中型点，砍树站位需要有树干的松树。
	main._register_decoration(900, "tree", main.DECORATION_ASSETS.tree[1], Vector2i(6, 6), Vector2i(2, 2))
	main._register_decoration(901, "stone", main.DECORATION_ASSETS.stone[0], Vector2i(8, 6), Vector2i(2, 2))
	_expect(main._decoration_sprites[TREE].texture.resource_path.ends_with("item-002.png"), "chopping uses a pine with a trunk")
	for node in [TREE, STONE, TREE]:
		var action := "chop" if node == TREE else "mine"
		if _arrive(node, action):
			_check_loop(action, "wood" if node == TREE else "stone")
			_check_interruptions(node, action)
			_check_directions(manager._workers[IDS[0]], node, action)
	_check_target_types()
	_check_fruit(manager._workers[IDS[0]])
	_check_tree_stations()
	main.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	print("worker-chop: %d failure(s)" % failures)
	quit(1 if failures else 0)


func _arrive(node: String, action: String) -> bool:
	_expect(main.toggle_resource_collection(node), "mark " + node)
	manager._run_task_scheduler()
	var arrived := false
	for tick in 1500:
		manager._process(1.0 / 32)
		arrived = true
		for id in IDS:
			var worker: Dictionary = manager._workers[id]
			if _using_tool(worker, action):
				_expect(worker.resource_node_id == node and worker.cell == worker.resource_node_cell and worker.task_state == "gathering_marked_resource", "only work at the assigned entry")
			else:
				arrived = false
		if arrived:
			break
	_expect(arrived, "both workers reach target and " + action)
	return arrived


func _check_loop(action: String, resource: String) -> void:
	var origins := {}
	var columns := {}
	var before: int = gathered[resource]
	for i in 2:
		var worker: Dictionary = manager._workers[IDS[i]]
		var sprite: Sprite2D = worker.sprite
		var atlas: AtlasTexture = sprite.texture
		var expected := "male" if i == 0 else "female"
		_expect(atlas.atlas.resource_path.get_file() == expected + "-worker-" + action + "-8way.png", "appearance " + expected)
		origins[IDS[i]] = sprite.position
		columns[IDS[i]] = int(atlas.region.position.x / 136)
	_expect(origins[IDS[0]] != origins[IDS[1]], "same-target workers stand apart")
	for step in 17:
		if step:
			manager._process(1.0 / 16)
		for id in IDS:
			var worker: Dictionary = manager._workers[id]
			var sprite: Sprite2D = worker.sprite
			var region: Rect2 = sprite.texture.region
			_expect(_using_tool(worker, action) and region.size == Vector2(136, 128), "worker stays on the correct tool frame")
			_expect(int(region.position.x / 136) == (columns[id] + step) % 16, "16 unique steps then wrap")
			_expect(sprite.position == origins[id] and not sprite.flip_h and sprite.offset.is_equal_approx(Vector2(0, -44.07)), "fixed ground and lit facing")
	_expect(gathered[resource] - before == 8, "two workers still emit four successful units per second each")
	print("one simulated second, initial columns ", columns, ", ", resource, " signals ", gathered[resource] - before, ", anchors ", origins)
	var first: Dictionary = manager._workers[IDS[0]]
	var frozen: Rect2 = first.sprite.texture.region
	manager._process(0.0)
	_expect(first.sprite.texture.region == frozen, "pause freezes pose")
	manager._process(0.375)
	_expect(int(first.sprite.texture.region.position.x / 136) == (columns[IDS[0]] + 6) % 16, "a combined simulation delta advances six frames")


func _check_interruptions(node: String, action: String) -> void:
	var first: Dictionary = manager._workers[IDS[0]]
	var second: Dictionary = manager._workers[IDS[1]]
	manager.begin_drag(IDS[0])
	_expect(not _using_tool(first, action) and first.drag_ghost.texture == first.sprite.get_meta("idle_frame"), "lifting removes the tool and uses an idle ghost")
	manager.cancel_drag(IDS[0])
	_expect(main.cancel_resource_collection(node), "cancel " + action)
	_expect(not _using_tool(second, action) and not second.has("tool_started_at"), "cancel immediately clears the second worker even before the next tick")
	_await_returns(first, second)
	_expect(main.toggle_resource_collection(node), "restart " + action)
	manager._run_task_scheduler()
	for tick in 1200:
		manager._process(0.0625)
		if first.task_state == "returning_marked_resource":
			break
	var resource := "wood" if node == TREE else "stone"
	_expect(first.cargo.get(resource) == 20 and not _using_tool(first, action) and not first.has("tool_started_at"), "a full backpack immediately clears the tool")
	main.cancel_resource_collection(node)
	_await_returns(first, second)


func _await_returns(first: Dictionary, second: Dictionary) -> void:
	for tick in 1200:
		manager._process(0.0625)
		if first.task_state == "worksite" and second.task_state == "worksite":
			return
	_expect(false, "both workers deliver their loads")


## 在相同入口的八个方向放置实际资源精灵，逐帧走正式站位、取帧与像素拾取。
func _check_directions(worker: Dictionary, node: String, action: String) -> void:
	var target: Sprite2D = main._decoration_sprites[node]
	var original := target.position
	var origin: Vector2 = main.grid.cell_to_world_center(worker.cell)
	worker.resource_node_id = node
	worker.resource_node_cell = worker.cell
	var sprite: Sprite2D = worker.sprite
	for row in 8:
		var ray := Vector2.DOWN.rotated(-row * PI / 4.0)
		var root_offset := target.get_rect().size.x * target.scale.x * (0.22 if action == "chop" else 0.285)
		target.position = origin + ray * Vector2(64, 36.95) + Vector2(0, root_offset)
		manager._begin_gathering(worker, false)
		var spot: Dictionary = manager._get_work_visual_spot(IDS[0], worker)
		sprite.position = spot.position
		manager._update_resting_visual_position(IDS[0], worker, 0.0)
		var frame: AtlasTexture = sprite.texture
		_expect(frame.region.position.y == row * 128, "face actual target row %d" % row)
		_expect((sprite.z_index < target.z_index) == (row in [0, 1, 7]), "rear workers render behind target, row %d" % row)
		_expect(main._sprite_hit_at(sprite, sprite.to_global(Vector2(0, -32))), "select opaque torso row %d" % row)
		_expect(not main._sprite_hit_at(sprite, sprite.to_global(sprite.get_rect().position + Vector2.ONE)), "transparent padding ignores clicks")
	print(action, " checked all eight target headings and atlas hit masks")
	target.position = original
	manager._finish_marked_resource_task(IDS[0])


## 用开局地图的真实岩石复核旧档字段冲突。只在隔离测试里改元数据，结束时还原。
func _check_target_types() -> void:
	var rocks := {}
	for element in main.get_decoration_snapshot():
		if element.metadata.display_kind == "stone" and element.id != STONE:
			rocks[element.asset_id] = element.id
	_expect(rocks.size() == main.DECORATION_ASSETS.stone.size(), "cover all generated rock appearances")
	for node in rocks.values():
		var original: Dictionary = main._registry.get_element(node).metadata.duplicate()
		for resource in ["stone", "iron_ore", "copper_ore", "coal", "wood"]:
			var metadata := original.duplicate()
			metadata.resource_key = resource
			_expect(main._registry.update(node, {"metadata": metadata}).ok, "set test resource")
			for id in IDS:
				var worker: Dictionary = manager._workers[id]
				worker.resource_node_id = node
				worker.resource_node_cell = worker.cell
				manager._begin_gathering(worker, false)
				var spot: Dictionary = manager._get_work_visual_spot(id, worker)
				worker.sprite.position = spot.position
				manager._update_resting_visual_position(id, worker, 0.0)
				_expect(_using_tool(worker, "mine") and not _using_tool(worker, "chop"), "%s rock %s with %s must use pickaxe" % [id, node, resource])
				manager._finish_marked_resource_task(id)
		main._registry.update(node, {"metadata": original})
	print("checked generated rock variants ", rocks.keys())


func _check_fruit(worker: Dictionary) -> void:
	worker.fruit_tree_id = TREE
	worker.fruit_tree_cell = worker.cell
	manager._begin_gathering(worker, true)
	manager._update_resting_visual_position(IDS[0], worker, 1.0)
	_expect(not _using_tool(worker, "chop") and not _using_tool(worker, "mine"), "fruit collection never selects a tool")


## 只模拟已认领名单，独立检查站位，不在这里规定调度器的人数上限。
func _check_tree_stations() -> void:
	var trees := {}
	for element in main.get_decoration_snapshot():
		if element.metadata.display_kind == "tree" and not element.asset_id.ends_with("item-001.png"):
			trees[main.get_resource_node(element.id).footprint.x] = element.id
	var ids: Array = manager.get_worker_ids().slice(0, 8)
	for size in [1, 2, 4]:
		_expect(trees.has(size), "generated tree size %d" % size)
		if not trees.has(size):
			continue
		var node: String = trees[size]
		var tree: Sprite2D = main._decoration_sprites[node]
		var asset := tree.texture.resource_path.get_file()
		_expect(asset != "item-001.png", "tree stations use a standing tree, size %d" % size)
		manager._claimed_resource_nodes[node] = ids.duplicate()
		var positions := {}
		var rows := {}
		for id in ids:
			var worker: Dictionary = manager._workers[id]
			worker.resource_node_id = node
			worker.resource_node_cell = worker.cell
			manager._begin_gathering(worker, false)
			var spot: Dictionary = manager._get_work_visual_spot(id, worker)
			var center: Vector2 = spot.center
			var sprite: Sprite2D = worker.sprite
			sprite.position = center + Vector2(0, -60)
			for tick in 180:
				manager._update_resting_visual_position(id, worker, 1.0 / 60)
				_expect(sprite.position.distance_to(center) > 10, "approach avoids the trunk")
				_expect((sprite.z_index < tree.z_index) == (sprite.position.y < center.y - 0.01), "depth follows the feet")
				if sprite.position == spot.position:
					break
			_expect(sprite.position == spot.position and _using_tool(worker, "chop"), "settled at tree")
			var inward := (center - sprite.position) / Vector2(1, 0.5773502692)
			_expect(manager._direction_row(inward) == worker.facing_row, "axe points at the root")
			_expect(inward.length() > 26.4, "worker stands outside the root")
			for previous in positions.values():
				_expect(sprite.position.distance_to(previous) > 14, "separate work positions")
			positions[id] = sprite.position
			rows[worker.facing_row] = true
		_expect(rows.size() == 8, "eight independent headings")
		manager._claimed_resource_nodes[node].erase(ids[0])
		for id in ids.slice(1):
			var spot: Dictionary = manager._get_work_visual_spot(id, manager._workers[id])
			_expect(spot.position == positions[id], "departure does not move peers")
		manager._claimed_resource_nodes.erase(node)
		print("tree size ", size, " ", asset, " headings ", rows.keys(), " stable after departure")
