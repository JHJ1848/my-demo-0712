extends SceneTree

## 正式场景地图检查。与存档烟测相同，运行前必须隔离 user://。
const MainScene = preload("res://src/main.tscn")
const Fixture = preload("res://tools/smoke_game_save.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	node_added.connect(Fixture.silence_fixture_music)
	root.size = Vector2i(1980, 1080)
	root.notify_mouse_entered()
	var main := MainScene.instantiate()
	main.save_path = "user://minimap-town-smoke-%s.json" % Time.get_ticks_usec()
	main.generation_seed = 1
	root.add_child(main)
	await _frames(8)
	var hud := main.get_node("HUD")
	var map: MinimapControl = hud._minimap
	var art := map._art
	var stats := map.get_map_stats()
	print("STATS initial ", stats)
	_check(map._world_rect == main.grid.get_world_bounds(), "使用生成后的实际地图范围")
	_check(stats.resources == main.get_decoration_count() and stats.resources > 0, "资源精灵与当前地图一致")
	_check(stats.buildings == main.get_building_count() and stats.buildings > 0, "含位于角色图层的广场")
	_check(stats.workers == main._worker_manager.get_worker_count() and stats.workers > 0, "工人未按占地格合并")
	var frames := {}
	for worker in art.groups[art.workers]:
		frames[worker.get_meta("walk_frames_front")[0]] = true
	_check(frames.has(main._assets.role_walk_front[0]) and frames.has(main._assets.female_walk_front[0]), "两套工人正面贴图均已取到")
	_check(art.terrain.texture == main.background.texture and art.terrain.has_node("Current")
		and art.terrain.has_node("Tributary") and art.terrain.has_node("RiverBank"), "地表、主支流与河岸实例已加载")
	_check(art.terrain.get_node("Current").mesh == main.get_node("World/WestRiver/Current").mesh, "河流复用真实网格")
	# 暂停模拟时逐帧移动相机，隔离工人自动铺路产生的有效地物变化。
	main._simulation_speed.select(0)
	for i in 24:
		main.camera.focus_world_position(Vector2(10 * i, 6 * i))
		await process_frame
	await _frames(2)
	var moved := map.get_map_stats()
	print("STATS moved ", moved)
	_check(moved.camera_redraws > stats.camera_redraws and moved.static_redraws == stats.static_redraws
		and moved.layer_scans == stats.layer_scans and moved.building_redraws == stats.building_redraws
		and moved.road_redraws == stats.road_redraws, "1× 平移不刷地物")
	var wideFrame := map._cameraFrameRect()
	_check(wideFrame.get_center().is_equal_approx(map._mapClip.size * 0.5 + main.camera.position * art.scale)
		and wideFrame.size.is_equal_approx(root.get_visible_rect().size * art.scale / main.camera.zoom), "1× 视口框与实际相机位置和视野一致")
	main._registry.update("role_0", {"world_position": Vector2(88, 42)})
	await _frames(2)
	var role := map.get_map_stats()
	_check(role.worker_redraws > moved.worker_redraws and role.static_redraws == moved.static_redraws
		and role.layer_scans == moved.layer_scans, "角色事件只更新人物层")
	var item: Dictionary = main.get_decoration_snapshot()[0]
	var meta: Dictionary = item.metadata.duplicate()
	meta.gather_marked = not meta.gather_marked
	main._registry.update(item.id, {"metadata": meta})
	await _frames(2)
	_check(map.get_map_stats().static_redraws > moved.static_redraws and map._cached_elements[item.id].marked == meta.gather_marked, "采集标记增量刷新")
	var roadCell := Vector2i(12, 0)
	var roads = main.get_road_network()
	_check(roads.place_road(roadCell), "添加道路")
	await _frames(2)
	_check(map.get_map_stats().roads == stats.roads + 1, "跟踪道路容器中的精灵")
	roads.remove_road(roadCell)
	await _frames(3)
	_check(map.get_map_stats().roads == stats.roads, "删除道路及时失效")
	var site: Dictionary = main._commit_building_placement(0, Vector2i(15, 0), true)
	await _frames(3)
	_check(site.ok and map.get_map_stats().buildings == stats.buildings + 1, "工地加入建筑层")
	if site.ok:
		var sprite: Sprite2D = main._placed_buildings[site.placement_id]
		_check(sprite in art.groups[art.buildings] and sprite is MinimapControl.TownMapArt.Construction, "工地使用现场施工贴图")
		main._remove_placed_building(site.placement_id)
		await _frames(3)
		_check(map.get_map_stats().buildings == stats.buildings, "拆除工地后清理地图")
	var scans: int = map.get_map_stats().layer_scans
	main._registry.registry_reloaded.emit()
	await _frames(3)
	_check(map.get_map_stats().layer_scans == scans + 1 and map.get_map_stats().resources == main.get_decoration_count(), "重载通知合并刷新世界图层")
	var tray := hud.get_node("BottomPanel") as Control
	hud.set_construction_tray_visible(false)
	var monitor := hud.get_node("WorkerMonitor") as Control
	var monitorWasVisible := monitor.visible
	var events: Array[bool] = []
	hud.town_map_visibility_changed.connect(func(active: bool): events.append(active))
	_click(map.get_node("MinimapTopBar/ZoomToggle").get_global_rect().get_center())
	await _frames(2)
	_check(map._zoom_level == 2.0, "缩略按钮 2×")
	var before := map.get_map_stats()
	var priorPosition := map._mapContent.position
	main.camera.focus_world_position(Vector2(700, 200))
	await _frames(2)
	_check(map._mapContent.position != priorPosition and map.get_map_stats().static_redraws == before.static_redraws, "2× 平移复用地图绘制缓存")
	_check(map._cameraFrameRect().get_center().is_equal_approx(map._mapClip.size * 0.5)
		and map._cameraFrameRect().size.is_equal_approx(wideFrame.size * 2.0), "2× 视口框居中，宽高各加倍")
	_click(map.get_node("MinimapTopBar/ExpandMap").get_global_rect().get_center())
	await _frames(4)
	_check(hud.is_town_map_open() and map.is_visible_in_tree() and not hud.visible and not paused, "全屏可见且 HUD 隐藏，不暂停")
	_check(not hud.get_node("SimulationSpeedBar").is_visible_in_tree(), "速度条随 HUD 隐藏")
	_check(map._legend.is_visible_in_tree() and map._legend.get_child_count() == 18, "九项图例")
	var legendKeys := {2: "ui.build-tray.category.base.map", 10: "ui.worker-portrait.0.map", 12: "ui.worker-portrait.1.map"}
	for index in legendKeys:
		var icon: TextureRect = map._legend.get_child(index)
		_check(icon.texture != null and icon.texture == MinimapControl.PanelAssets.texture(legendKeys[index])
			and not icon.texture.resource_path.is_empty(), "图例 %d 直接复用已导入的地图贴图" % index)
		if not icon.texture:
			continue
		var image := icon.texture.get_image()
		print("LEGEND ", index, " ", image.get_size(), " mipmaps=", image.get_mipmap_count())
		_check(image.get_width() >= 48 and image.has_mipmaps() and image.get_used_rect().has_area(), "图例 %d 使用带 mipmap 的离线裁图" % index)
	_check(map._legend.size.x <= map.size.x and map._top_bar.size.x <= map.size.x, "图例与工具栏没有溢出")
	_key(KEY_B)
	_key(KEY_F10)
	_check(not tray.visible and not hud._layout_editor.is_editing_mode(), "全屏拦截建造与编辑快捷键")
	var center := map._mapClip.get_global_rect().get_center()
	var oldCamera: Vector2 = main.camera.position
	var initial := map._mapContent.position
	_drag(center, center + Vector2(42, 14))
	_check(initial != map._mapContent.position and map._zoom_level == 1.0, "全屏 1× 支持平移")
	var anchor := map._panCenter
	_mouse(MOUSE_BUTTON_WHEEL_UP, center, true)
	_mouse(MOUSE_BUTTON_WHEEL_UP, center, false)
	_check(map._zoom_level == 2.0 and main.camera.zoom == Vector2.ONE and anchor.distance_to(map._panCenter) < 1.0, "滚轮以光标为中心只缩放地图")
	initial = map._mapContent.position
	_drag(center, center + Vector2(90, 35))
	_check(initial != map._mapContent.position and main.camera.position == oldCamera, "全屏拖动平移，不触发点击定位")
	_click(center)
	await _frames(2)
	_check(main.camera.position.distance_to(map._panCenter) <= 20 and main.camera.position != oldCamera, "全屏点击到达对应世界格")
	_click(map._zoomIn.get_global_rect().get_center())
	_click(map._zoomIn.get_global_rect().get_center())
	_check(map._zoom_level == 8.0 and map._zoomIn.disabled, "放大至 8× 后停止")
	_click(map._zoomOut.get_global_rect().get_center())
	_click(map.get_node("MinimapTopBar/Locate").get_global_rect().get_center())
	_check(map._zoom_level == 4.0 and map._panCenter.is_equal_approx(main.camera.position), "缩小与重新定位到当前视野")
	_key(KEY_ESCAPE)
	await _frames(3)
	_check(events == [true, false] and hud.visible and map._zoom_level == 2.0 and main.camera.is_processing(), "Esc 恢复原地图倍率与相机控制")
	_check(not tray.visible and not hud.get_node("Backdrop").visible and monitor.visible == monitorWasVisible, "退出保留原隐藏状态")
	_check(main._simulation_speed.rate == 0 and not main.camera.is_input_blocked(), "打开和关闭均保留模拟暂停档")
	paused = true
	hud.open_town_map()
	root.size = Vector2i(640, 360)
	await _frames(4)
	_check(map.is_visible_in_tree() and map._top_bar.size.x <= map.size.x and map._legend.size.x <= map.size.x, "窄窗全屏工具栏与图例可见")
	_click(map.get_node("MinimapTopBar/Close").get_global_rect().get_center())
	await _frames(2)
	_check(not hud.is_town_map_open() and paused and events == [true, false, true, false], "关闭按钮保留已暂停状态")
	paused = false
	# 保存真实道路和工地，重建正式场景，检查缓存只引用新世界。
	roads.place_road(roadCell)
	main._on_worker_road_built(roadCell)
	var savedSite: Dictionary = main._commit_building_placement(0, Vector2i(15, 0), true)
	var path: String = main.save_path
	main.queue_free()
	await _frames(3)
	main = MainScene.instantiate()
	main.save_path = path
	root.add_child(main)
	main._simulation_speed.select(0)
	await _frames(6)
	map = main.hud._minimap
	var restored := map.get_map_stats()
	print("STATS restored ", restored)
	_check(savedSite.ok and restored.buildings == stats.buildings + 1 and restored.roads >= 1, "同档恢复已建道路和工地")
	var belongs := true
	for group in map._art.groups.values():
		for itemInGroup in group:
			belongs = belongs and is_instance_valid(itemInGroup) and main.is_ancestor_of(itemInGroup)
	_check(belongs and restored.resources == main.get_decoration_count() and restored.workers == stats.workers, "读档后所有图层只引用当前场景")
	main.queue_free()
	await _frames(3)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("smoke_minimap_town: %d failure(s)" % failures)
	quit(1 if failures else 0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok:
		failures += 1


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _click(point: Vector2) -> void:
	_mouse(MOUSE_BUTTON_LEFT, point, true)
	_mouse(MOUSE_BUTTON_LEFT, point, false)


func _drag(start: Vector2, end: Vector2) -> void:
	_mouse(MOUSE_BUTTON_LEFT, start, true)
	var drag := InputEventMouseMotion.new()
	drag.position = end
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag, true)
	_mouse(MOUSE_BUTTON_LEFT, end, false)


func _mouse(button: MouseButton, point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)
