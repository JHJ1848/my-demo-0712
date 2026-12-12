extends SceneTree

## 只在隔离的 user:// 下运行。按钮与鼠标走正式场景，地图另用独立网格验证投影和失效。
const Fixture = preload("res://tools/smoke_game_save.gd")
const Grid = preload("res://src/world/build_grid.gd")
const Network = preload("res://src/world/waterworks_network.gd")
const View = preload("res://src/world/waterworks_view.gd")
const Assets = preload("res://src/ui/panel_assets.gd")
const NARROW := Vector2i(-9, 16)
const WIDE := Vector2i(-22, 11)
const WHEEL := Vector2i(-6, 18)
var failures := 0
var main: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1980, 1080)
	root.notify_mouse_entered()
	node_added.connect(Fixture.silence_fixture_music)
	main = Fixture.MainScene.instantiate()
	var path := "user://waterworks-ui-%s-%s.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	main.save_path = path
	main.generation_seed = 712
	root.add_child(main)
	main._simulation_speed.select(0)
	await _frames(8)
	for key in ["ui.waterworks.wheel", "ui.waterworks.wood_bridge", "ui.waterworks.stone_bridge"]:
		var texture := Assets.texture(key)
		_check(texture != null and texture.get_size() == Vector2(100, 92) and texture.get_image().has_mipmaps(), key)
	_check(Assets.size("ui.panel-kit-v2.build-tray") == Vector2(1075, 182)
		and Assets.categoryIcon("base") != null and Assets.workerPortrait(0) != null
		and Assets.townIcon("upgrade") != null and not Assets.skinLayer("guild-teal").is_empty(), "原五种清单前缀可用")
	var hud := main.get_node("HUD")
	var tray := hud.get_node("BottomPanel") as Control
	var tab := hud.get_node("Backdrop/BuildTabs/BuildTab_waterworks") as Button
	var rail := tab.get_node("../BuildTabRail") as VBoxContainer
	var wrapper := tray.get_node("Margin/Content/ItemBarScrollerWrapper") as Control
	var menu := tray.get_node("Margin/Content/WaterworksMenu") as Control
	var size := tray.size
	_key(KEY_F1)
	_click(tab.get_global_rect().get_center())
	await _frames(4)
	_check(menu.visible and not wrapper.visible and main.waterwork_status().kind == "wheel"
		and not main._preview_enabled, "水利与基础建造预览互斥")
	for resolution in [Vector2i(1980, 1080), Vector2i(1280, 720), Vector2i(640, 360)]:
		root.size = resolution
		await _frames(4)
		print("LAYOUT ", resolution, " ", tray.get_global_rect(), " ", menu.get_global_rect(), " ", tab.get_global_rect())
		_check(root.get_visible_rect().encloses(tray.get_global_rect()) and tray.size == size
			and tray.get_global_rect().encloses(menu.get_global_rect())
			and tray.get_global_rect().encloses(tab.get_global_rect())
			and not tab.get_global_rect().intersects(rail.get_global_rect())
			and not menu.get_global_rect().intersects(tab.get_global_rect()), "水利、纵轨与卡片不溢出 %s" % resolution)
	# 再缩小逻辑画布，覆盖托盘本身缩放及独立 Backdrop 的点击坐标。
	root.content_scale_size = root.size
	await _frames(4)
	var stone := menu.get_node("stone_bridge") as Button
	_click(stone.get_global_rect().get_center())
	await _frames(3)
	print("COMPACT ", tray.scale, " ", tray.get_global_rect(), " ", menu.get_global_rect(), " ", tab.get_global_rect())
	_check(tray.scale.x < 1.0 and tray.get_global_rect().encloses(menu.get_global_rect())
		and tray.get_global_rect().encloses(tab.get_global_rect()) and main.waterwork_status().kind == "stone_bridge",
		"640 逻辑宽度的缩放托盘点选石桥")
	_click(tab.get_global_rect().get_center())
	await _frames(2)
	_check(not menu.visible and main.waterwork_status().kind.is_empty(), "缩放页签取消水利")
	_click(tab.get_global_rect().get_center())
	root.size = Vector2i(1980, 1080)
	root.content_scale_size = root.size
	await _frames(4)
	for row in [["wheel", WHEEL, "14"], ["wood_bridge", NARROW, "16"], ["wood_bridge", WIDE, "8"], ["stone_bridge", WIDE, "27"]]:
		var kind: String = row[0]
		var card := menu.get_node(kind) as Button
		var icon := card.get_node("Body/Heading/Artwork") as TextureRect
		_click(card.get_global_rect().get_center())
		var world: Vector2 = main.grid.cell_to_world_center(row[1])
		main.camera.focus_world_position(world)
		# 无窗口模式的系统指针停在原点，按正式相机投影直接更新预览，按钮仍走视口。
		main.set_process(false)
		main._waterworks.update_preview(main.camera.world_to_screen(world))
		await _frames(3)
		var status: Dictionary = main.waterwork_status()
		main.set_process(true)
		print("QUOTE ", status)
		_check(status.kind == kind and icon.texture != null and icon.texture == Assets.texture("ui.waterworks." + kind)
			and card.get_theme_stylebox("normal").material == "teal", "图标与所选设施一致 " + kind)
		_check(menu._message.text == status.message and status.message.contains(row[2])
			and menu._message.get_line_count() <= 3 and tray.size == size, "当前报价或不可建原因可见 " + kind)
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(not menu.visible and wrapper.visible and main.waterwork_status().kind.is_empty(), "Esc 还原建造栏")
	for key in [KEY_F2, KEY_B, KEY_F10]:
		_click(tab.get_global_rect().get_center())
		await _frames(2)
		_key(key)
		await _frames(2)
		_check(main.waterwork_status().kind.is_empty() and not menu.visible and wrapper.visible, "快捷键取消水利 %s" % OS.get_keycode_string(key))
		if key == KEY_F10:
			hud._layout_editor.reset_to_defaults()
		if key != KEY_F2:
			_key(key)
			await _frames(2)
	_click(tab.get_global_rect().get_center())
	await _frames(2)
	_check(menu._title.text.contains("引渠") and menu._message.text == main.waterwork_status().message, "F10 重置后重新显示报价")
	_click(rail.get_child(0).get_global_rect().get_center())
	await _frames(3)
	_check(not menu.visible and main.waterwork_status().kind.is_empty() and main._preview_enabled, "普通页签恢复原建造输入")
	_click(tab.get_global_rect().get_center())
	hud.open_town_map()
	await _frames(3)
	_check(hud.is_town_map_open() and not menu.visible and main.waterwork_status().kind.is_empty(), "全图取消水利")
	await _map(hud._minimap)
	main.queue_free()
	await _frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("smoke_waterworks_ui: %d failure(s)" % failures)
	quit(int(failures > 0))


func _map(map) -> void:
	# 独立地图夹具只测试占格与绘制，不调用经济、派工或存档接口。
	var grid := Grid.new()
	grid.world_origin = Vector2.ZERO
	grid.water_cells = main.grid.water_cells.duplicate()
	var art = map._art
	var view := View.new()
	main.get_node("World").add_child(view)
	view.configure(grid)
	art._waterView = view
	art._grid = grid
	var square: Dictionary = main.get_town_square_placement()
	var plaza := Rect2i(square.origin, square.size)
	var id := 1000000000
	for row in [["wood_bridge", NARROW], ["stone_bridge", WIDE], ["wheel", WHEEL]]:
		var plan := Network.plan(grid, row[0], row[1], plaza, {})
		plan.merge({"id": id, "complete": false, "progress": 0.0})
		_check(plan.ok and grid.install_waterwork(plan), "地图占格夹具 " + row[0])
		id += 1
	view.sync(grid.waterworks)
	await _frames(3)
	var before: Dictionary = map.get_map_stats()
	print("MAP ", before)
	_check(before.waterworks == 3 and before.bridge_cells == 17 and before.channel_cells > 0, "两桥、水车与水渠按真实格数入图")
	for key in grid.waterworks:
		grid.finish_waterwork(key)
	view.sync(grid.waterworks)
	await _frames(3)
	var built: Dictionary = map.get_map_stats()
	_check(built.water_redraws == before.water_redraws + 1 and built.static_redraws == before.static_redraws, "完工合并重画水利层")
	var point := grid.cell_to_world_center(WHEEL)
	var local: Vector2 = map._world_to_minimap_point(point, map._mapProjection(map._map_rect()))
	_click(map.get_global_transform() * local)
	await _frames(2)
	_check(main.camera.position.distance_to(point) < 20 and map.get_map_stats().water_redraws == built.water_redraws, "点击水车定位不重画水利层")
	await _nearMap(map, view)
	main.hud.close_town_map()
	await _frames(3)
	var mini: Dictionary = map.get_map_stats()
	_check(mini.waterworks == 3 and mini.bridge_cells == 17 and mini.channel_cells == before.channel_cells
		and art._decks.get_child_count() + art._channels.get_child_count() + art._wheels.get_child_count() == 0, "退出近景释放贴图节点，小地图与全图水利一致")
	for zoom in [1.0, 2.0]:
		if zoom == 2.0:
			_click(map.get_node("MinimapTopBar/ZoomToggle").get_global_rect().get_center())
			await _frames(3)
		point = grid.cell_to_world_center(NARROW if zoom == 1.0 else WIDE)
		local = map._world_to_minimap_point(point, map._mapProjection(map._map_rect()))
		var count: int = map.get_map_stats().water_redraws
		_click(map.get_global_transform() * local)
		await _frames(3)
		print("FOCUS ", zoom, " ", point, " ", main.camera.position, " ", count)
		_check(map._zoom_level == zoom and main.camera.position.distance_to(point) < 20
			and map.get_map_stats().water_redraws == count, "%d× 小地图点桥定位不重画水利层" % zoom)
	for key in grid.waterworks.keys():
		grid.remove_waterwork(key)
	view.sync(grid.waterworks)
	await _frames(3)
	_check(map.get_map_stats().waterworks == 0, "拆除后清除水利层")
	art._grid = main.grid
	art._waterView = main.get_node("World/Waterworks")
	view.free()
	grid.free()


func _nearMap(map, view) -> void:
	var art = map._art
	for level in [2, 4, 8]:
		_click(map._zoomIn.get_global_rect().get_center())
		await _frames(3)
		_check(map._zoom_level == level and art._decks.get_child_count() == (0 if level == 2 else 21),
			"%d× 远景标记与近景两桥 17 段桥面、4 端接岸切换" % level)
	var ordered := true
	var index := 0
	for site in view.get_children():
		for part in site.get_children():
			if not part is Sprite2D or part == site.wheel:
				continue
			var deck := art._decks.get_child(index) as Sprite2D
			ordered = ordered and deck.texture == part.texture and deck.transform == part.global_transform
			index += 1
	_check(index == 21 and ordered and art._decks.y_sort_enabled and art._channels.get_index() < art.roads.get_index()
		and art._decks.get_index() < art._wheels.get_index() and art._wheels.get_index() < art.workers.get_index(), "沿用桥面朝向与远近顺序，渠在路下，人在桥上")
	var wheel := art._wheels.get_child(0) as Sprite2D
	var channel := art._channels.get_child(0) as MeshInstance2D
	var source: Node = view.get_node("Waterwork1000000002")
	var before: Dictionary = map.get_map_stats()
	source.wheel.frame = 7
	view.set_rate(0)
	var center: Vector2 = map._mapClip.get_global_rect().get_center()
	var initial: Vector2 = map._mapContent.position
	_mouse(center, true)
	var drag := InputEventMouseMotion.new()
	drag.position = center + Vector2(42, 14)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag, true)
	_mouse(drag.position, false)
	await _frames(5)
	var after: Dictionary = map.get_map_stats()
	_check(wheel.frame == 0 and wheel.texture == source.wheel.texture and wheel.get_rect() == source.wheel.get_rect()
		and wheel.transform == source.wheel.global_transform, "水车保留实景轴向、足点、静态首帧")
	_check(channel.mesh == source.trough.mesh and channel.material == source.trough.material
		and channel.transform == source.trough.global_transform, "渠道共享实景岸线与水色")
	_check(after.water_redraws == before.water_redraws and after.layer_scans == before.layer_scans
		and initial != map._mapContent.position and art._wheels.get_child(0) == wheel, "8× 拖动与水车转动不重建图层")


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _click(point: Vector2) -> void:
	_mouse(point, true)
	_mouse(point, false)


func _mouse(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	root.push_input(event, true)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func _check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok:
		failures += 1
