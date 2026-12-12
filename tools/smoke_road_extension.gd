extends SceneTree

## 在隔离的 user:// 中跑。通过视口派发输入，覆盖过去直接调拖路函数漏掉的拾取分支。
const MainScene := preload("res://src/main.tscn")
const SaveFixture := preload("res://tools/smoke_game_save.gd")
const Grid := preload("res://src/world/build_grid.gd")
const Roads := preload("res://src/world/road_network.gd")
const Waterworks := preload("res://src/world/waterworks_network.gd")
const START := Vector2i(10, -7)
# 正常交互限定在开局清空区内，避免把种子生成的资源当成可铺路终点。
const END := START + Vector2i(-5, 0)

var main
var save_path := "user://road-extension-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_road_costs()
	_check_long_routes()
	_check_grid()
	for side in [1, 2, 4]:
		_check_resource_footprint(side)
	node_added.connect(SaveFixture.silence_fixture_music)
	root.size = Vector2i(1980, 1080)
	root.content_scale_size = root.size
	root.notify_mouse_entered()
	await _load_main()
	var net = main.get_road_network()
	var start := _screen(START)
	var end := _screen(END)
	_button(start, true)
	_motion(end)
	_button(end, false)
	_expect(not net.has_road(START) and not net.has_road(END), "空地拖动不修路")
	for i in 3:
		main._worker_manager._record_road_step("fixture", START)
	_expect(is_equal_approx(net.get_road_maturity(START), 0.3), "工人踩出可见路径")
	_button(start, true)
	_expect(main._road_drag_mode == "build" and main.camera.is_input_blocked(), "未成熟路截获左键")
	_button(start, false)
	_expect(not net.has_road(START), "单击不升级")
	_check_cancel(start, end)
	_button(start, true)
	_motion(end)
	net.remove_road_overlay(START)
	_button(end, false)
	_expect(not net.has_road(START) and not net.has_road(END), "失去起点不修路")
	net.update_road_overlay(START, 3)
	var obstacle := START + Vector2i(-2, 0)
	_button(start, true)
	_motion(end)
	_expect(main._road_drag_route.has(obstacle), "初次预览穿过尚未占用的空格")
	main.grid.place(obstacle, Vector2i.ONE, {"kind": "building"})
	_motion(end)
	var route: Array = main._road_drag_route.duplicate()
	_expect(route.size() == 8 and route.front() == START and route.back() == END and not route.has(obstacle), "原终点新增障碍后预览仅多走两步")
	_expect(main.road_layer.has_node("RoutePreviewLayer"), "路径预览已挂载")
	_button(end, false)
	_expect(not main.road_layer.has_node("RoutePreviewLayer"), "松键移除预览")
	_expect(net._road_cells.size() == route.size() and _registered(route), "只铺设预览路径并登记")
	_expect(not main._road_traffic_tracker.get_traffic_cells().has(START) and not net._overlay_cells.has(START), "升级起点清除临时样本与透明层")
	main.grid.remove_at(obstacle)
	var extra := START + Vector2i(0, -3)
	_button(start, true)
	_expect(main._road_drag_mode == "build" and main._pressed_building_id < 0, "实体路未被误判为建筑")
	_button(_screen(extra), false)
	_expect(net.has_road(extra), "快速拖动按松键格延伸")
	_check_delete(extra)
	# 模拟旧版本已在一棵存活小树下登记道路的存档。只写本测试的临时注册表。
	var tree := _small_tree_cell()
	for i in 10:
		main._worker_manager._record_road_step("fixture", tree)
		if i == 2:
			_expect(not net._overlay_cells.has(tree), "真实小树下不出现工人踩踏层")
	_expect(not net.has_road(tree), "十次抵达不在小树下生成实体路")
	_expect(net.find_build_route(START, tree).is_empty(), "场景中的单格小树不能作为扩路终点")
	main._register_world_element("main.road.%d_%d" % [tree.x, tree.y], "road", tree, main.grid.cell_to_world_center(tree))
	main._save_world_if_dirty()
	main._registry.flush_async_saves()
	main.free()
	await _load_main()
	_expect(_registered(route) and not main.get_road_network().has_road(extra), "重载恢复已建路径与已确认的删除")
	_expect(main.grid.is_resource_cell(tree) and _registered([tree]) and not main.get_road_network().can_start_extension(tree), "旧档重合时保留原路且小树仍阻挡扩路")
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	print("road extension: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _small_tree_cell() -> Vector2i:
	for element in main.get_decoration_snapshot():
		var meta: Dictionary = element.metadata
		if meta.get("display_kind") == "tree" and meta.get("resource_remaining", 0) > 0 and main._decoration_footprint(element) == Vector2i.ONE:
			return Vector2i(element.cell[0], element.cell[1])
	_expect(false, "场景中应有存活的单格小树")
	return Vector2i.ZERO


func _check_resource_footprint(side: int) -> void:
	var grid := Grid.new()
	var layer := Node2D.new()
	var net := Roads.new(layer, grid)
	var origin := Vector2i(2, 0)
	var size := Vector2i.ONE * side
	var corner := origin + size - Vector2i.ONE
	var start := Vector2i(0, corner.y)
	var target := Vector2i(corner.x + 2, corner.y)
	net.place_road(start)
	var direct := net.find_build_route(start, target)
	net.update_road_overlay(corner, 3)
	grid.set_resource_hotspots([{"id": "tree", "origin": origin, "size": size}])
	_expect(not net.can_start_extension(corner) and net.find_build_route(start, corner).is_empty(), "资源占地角格不能作起终点 %d" % side)
	_expect(net.build_route(direct).is_empty() and net._road_cells.size() == 1, "旧预览通过资源格时整条拒绝 %d" % side)
	net.update_road_overlay(corner, 3)
	_expect(not net._overlay_cells.has(corner) and not net.place_road(corner), "禁止踩踏层和单格铺路 %d" % side)
	var detour := net.find_build_route(start, target)
	var clear := detour.size() == direct.size() + 2
	for cell in detour:
		clear = clear and not Rect2i(origin, size).has_point(cell)
	_expect(clear and grid.can_place(origin, size), "绕开完整占地，保留建筑清场 %d" % side)
	grid.remove_resource_hotspot("tree", origin, size)
	_expect(net.find_build_route(start, target) == direct and net.place_road(corner), "采空后直线和单格铺路恢复 %d" % side)
	grid.set_resource_hotspots([{"id": "tree", "origin": origin, "size": size}])
	_expect(net.get_road_maturity(corner) == 0.0 and net.find_build_route(start, target) == detour, "有旧路也不能穿过存活资源 %d" % side)
	grid.remove_resource_hotspot("tree", origin, size)
	_expect(net.get_road_maturity(corner) == 1.0 and net.find_build_route(start, target) == direct, "移除资源后原路重新生效 %d" % side)
	layer.free()
	grid.free()


## U 形旧路两端相隔 8 步，沿旧路要走 14 步。中途交叉的旧路也不能改变直线。
func _check_road_costs() -> void:
	var grid := Grid.new()
	var layer := Node2D.new()
	var net := Roads.new(layer, grid)
	var target := Vector2i(8, 0)
	var direct: Array[Vector2i] = []
	for x in 9:
		direct.append(Vector2i(x, 0))
		net.place_road(Vector2i(x, 3))
	for y in 3:
		net.place_road(Vector2i(0, y))
		net.place_road(Vector2i(8, y))
	for y in range(-1, 2):
		net.place_road(Vector2i(4, y))
	var crossing := net.get_road_sprite(Vector2i(4, 0))
	var worker := grid.find_worker_path(Vector2i.ZERO, target)
	var route := net.find_build_route(Vector2i.ZERO, target)
	print("U road steps: build=%d worker=%d" % [route.size() - 1, worker.size() - 1])
	_expect(worker.size() == 15 and worker.has(Vector2i(4, 3)), "工人仍沿代价较低的 U 形旧路绕行")
	_expect(route == direct, "扩路穿过旧路走直线")
	_expect(grid.find_worker_path(Vector2i.ZERO, target) == worker, "预览不改变工人导航")
	_expect(net.build_route(route).size() == 6 and net.get_road_sprite(Vector2i(4, 0)) == crossing, "只补六格空地，交叉口沿用原路")
	layer.free()
	grid.free()


## 跨图连续改变终点，记录首次建图及后续查询的耗时，不用机器相关的耗时阈值判定结果。
func _check_long_routes() -> void:
	var grid := Grid.new()
	var layer := Node2D.new()
	var net := Roads.new(layer, grid)
	net.place_road(Grid.MIN_CELL)
	grid.place(Vector2i(0, Grid.MIN_CELL.y), Vector2i(1, Grid.WORLD_ROWS - 40), {"kind": "building"})
	var started := Time.get_ticks_usec()
	var path := net.find_build_route(Grid.MIN_CELL, Grid.MAX_CELL)
	var cold := Time.get_ticks_usec() - started
	var length := Grid.WORLD_COLUMNS + Grid.WORLD_ROWS - 1
	var valid := path.size() == length
	for cell in path:
		valid = valid and grid.can_place(cell, Vector2i.ONE, true)
	var samples: Array[int] = []
	for i in 100:
		var offset := i % 32
		started = Time.get_ticks_usec()
		path = net.find_build_route(Grid.MIN_CELL, Grid.MAX_CELL - Vector2i(0, offset))
		samples.append(Time.get_ticks_usec() - started)
		valid = valid and path.size() == length - offset
	samples.sort()
	print("long route usec: cold=%d p50=%d p95=%d max=%d" % [cold, samples[49], samples[94], samples.back()])
	_expect(valid, "跨图长路径绕开长墙，连续变更终点仍取最短路")
	layer.free()
	grid.free()


func _check_grid() -> void:
	var grid := Grid.new()
	var layer := Node2D.new()
	var net := Roads.new(layer, grid)
	grid.water_cells[Vector2i.RIGHT] = true
	net.place_road(Vector2i.ZERO)
	var target := Vector2i(3, 0)
	var path := net.find_build_route(Vector2i.ZERO, target)
	_expect(path.size() == 6 and not path.has(Vector2i.RIGHT), "扩路沿最短路径绕过水面")
	var bridge := Waterworks.plan(grid, "wood_bridge", Vector2i.RIGHT, Rect2i(), {})
	bridge.merge({"id": 1, "complete": true, "progress": 1.0})
	_expect(grid.install_waterwork(bridge) and grid.find_worker_path(Vector2i.ZERO, target).has(Vector2i.RIGHT), "工人能过已通行的桥")
	_expect(net.find_build_route(Vector2i.ZERO, target) == path, "通桥不开放河床铺路")
	grid.remove_waterwork(1)
	for invalid in [Vector2i.ZERO, Vector2i.RIGHT, Grid.MAX_CELL + Vector2i.ONE]:
		_expect(net.find_build_route(Vector2i.ZERO, invalid).is_empty(), "不接受同格、水面或界外终点 %s" % invalid)
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT]:
		grid.place(target + direction, Vector2i.ONE, {"kind": "building"})
	_expect(net.find_build_route(Vector2i.ZERO, target).is_empty(), "无法到达封闭终点")
	_expect(net.build_route(path).is_empty() and net._road_cells.size() == 1, "旧预览已阻断时整条拒绝")
	grid.remove_at(target + Vector2i.LEFT)
	_expect(net.find_build_route(Vector2i.ZERO, target).size() == 6, "移除障碍后恢复通路")
	layer.free()
	grid.free()


func _check_cancel(start: Vector2, end: Vector2) -> void:
	var panel: Control = main.get_node("HUD/BottomPanel")
	var ui := panel.get_global_rect().get_center()
	_expect(main._is_pointer_over_ui(ui) and root.get_visible_rect().has_point(ui), "实际 UI 松键位置")
	for action in ["esc", "right", "right_ui", "ui", "outside", "focus", "canceled"]:
		_button(start, true)
		_motion(end)
		_expect(not main._road_drag_route.is_empty(), "取消前有预览 " + action)
		var release := end
		match action:
			"esc":
				var key := InputEventKey.new()
				key.keycode = KEY_ESCAPE
				key.pressed = true
				root.push_input(key, true)
			"right", "right_ui":
				var cancel_pos := ui if action == "right_ui" else end
				_button(cancel_pos, true, MOUSE_BUTTON_RIGHT)
				_button(cancel_pos, false, MOUSE_BUTTON_RIGHT)
			"ui":
				release = ui
			"outside":
				release = Vector2(-1, 400)
			"focus":
				main.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		_button(release, false, MOUSE_BUTTON_LEFT, action == "canceled")
		_expect(main._road_drag_mode.is_empty() and not main.camera.is_input_blocked()
			and not main.road_layer.has_node("RoutePreviewLayer")
			and main.get_road_network()._road_cells.is_empty(), "取消后未铺路且解锁 " + action)


func _check_delete(cell: Vector2i) -> void:
	var dialog: ConfirmationDialog = main._road_removal_dialog
	for confirm in [false, true]:
		_button(_screen(cell), true, MOUSE_BUTTON_RIGHT)
		_button(_screen(cell), false, MOUSE_BUTTON_RIGHT)
		_expect(dialog.visible and main.get_road_network().has_road(cell), "删除前等待确认")
		dialog.hide()
		if confirm:
			dialog.confirmed.emit()
		else:
			dialog.canceled.emit()
		_expect(main.get_road_network().has_road(cell) != confirm, "遵循删除确认结果")


func _registered(route: Array) -> bool:
	for cell in route:
		if not main.get_road_network().has_road(cell) or not main._registry.has_element("main.road.%d_%d" % [cell.x, cell.y]):
			return false
	return not route.is_empty()


func _load_main() -> void:
	main = MainScene.instantiate()
	main.generation_seed = 23
	main.save_path = save_path
	root.add_child(main)
	await process_frame
	main._worker_manager.set_process(false)
	main._economy._timer.stop()


func _screen(cell: Vector2i) -> Vector2:
	return main.camera.world_to_screen(main.grid.cell_to_world_center(cell))


func _button(pos: Vector2, pressed: bool, button: MouseButton = MOUSE_BUTTON_LEFT, canceled := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = pos
	event.button_index = button
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)


func _motion(pos: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)


func _expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)
