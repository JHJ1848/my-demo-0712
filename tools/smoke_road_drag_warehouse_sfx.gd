extends SceneTree

## 端到端专项烟测：覆盖左/右键拖路修删与弹窗、工人出口非道路站位及避让、
## 独立货仓停产预警、18 种建筑工作音效与详情试听、静态建筑贴图顶边透明留白扣除、
## 以及建造选址与升级悬浮右上角资源双色高亮。
const MainScene := preload("res://src/main.tscn")
const SaveFixture := preload("res://tools/smoke_game_save.gd")
const EconomyClass := preload("res://src/economy/economy.gd")
const BuildingSoundsClass := preload("res://src/audio/building_sounds.gd")
const AnimSprite := preload("res://src/world/animated_building_sprite.gd")
const Metrics := preload("res://src/world/texture_metrics_cache.gd")
const TownUiTheme := preload("res://src/ui/ui_theme.gd")
const ResourceValueBarClass := preload("res://src/ui/resource_value_bar.gd")

const STATIC_BUILDING_TEXTURES := [
	"res://assets/processed/main/building/ranch.png",
	"res://assets/processed/main/building/farm.png",
	"res://assets/processed/main/building/workshop.png",
]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	node_added.connect(SaveFixture.silence_fixture_music)
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var save_path := "user://smoke-road-warehouse-sfx-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var main := MainScene.instantiate()
	main.save_path = save_path
	main.generation_seed = 23
	root.add_child(main)
	for _frame in 4:
		await process_frame
	# 暂停自然时钟与后台工人推进，由脚本确定性驱动每项断言。
	main._worker_manager.set_process(false)
	main._worker_manager.set_dispatch_seed(23)
	main._economy._timer.stop()

	await _check_road_drag_build_and_delete(main)
	var farm_id := await _check_worker_standing_and_relocation(main)
	await _check_independent_warehouse_and_block(main, farm_id)
	await _check_building_work_sounds(main, farm_id)
	_check_static_building_top_anchor()
	await _check_cost_highlights(main, farm_id)

	if is_instance_valid(main._building_sounds):
		main._building_sounds.stop_preview()
	main.queue_free()
	await process_frame
	# 无窗口帧可能快于混音线程。场景释放后留出时间回收短按与面板音效。
	await create_timer(0.15, true, false, true).timeout
	var global_save := ProjectSettings.globalize_path(save_path)
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(global_save)

	if _failures == 0:
		print("smoke_road_drag_warehouse_sfx: PASS (%d checks)" % _checks)
		quit(0)
	else:
		printerr("smoke_road_drag_warehouse_sfx: FAIL (%d/%d failed)" % [_failures, _checks])
		quit(1)


## 1) 左键拖路修建 + 右键拖路删除与 RoadRemovalDialog 取消/确认全链路。
func _check_road_drag_build_and_delete(main: Node) -> void:
	var road_net = main.get_road_network()
	var road_layer: Node2D = main.get_node("World/Roads")
	var start_cell := Vector2i(10, 12)
	var end_cell := Vector2i(14, 12)
	_clear_area_for_cells(main, [
		Vector2i(10, 12), Vector2i(11, 12), Vector2i(12, 12), Vector2i(13, 12), Vector2i(14, 12),
	])
	# 先放置起点道路并注册，作为左键拖路起点。
	_expect(road_net.place_road(start_cell), "seed road placed at %s" % start_cell)
	main._register_world_element("main.road.%d_%d" % [start_cell.x, start_cell.y], "road", start_cell, main.grid.cell_to_world_center(start_cell))
	_expect(road_net.nearest_road_cell(Vector2i(10, 13)) == start_cell, "nearest_road_cell snaps to adjacent seed road")

	var build_route: Array[Vector2i] = road_net.find_build_route(start_cell, end_cell)
	_expect(build_route.size() == 5 and build_route.front() == start_cell and build_route.back() == end_cell, "find_build_route returns shortest path from road to target")
	road_net.show_route_preview(build_route, "build", true)
	var preview_layer := road_layer.get_node_or_null("RoutePreviewLayer") as Node2D
	_expect(preview_layer != null and _visible_preview_count(preview_layer) == build_route.size(), "show_route_preview('build') renders preview sprites for route")
	road_net.clear_route_preview()
	_expect(road_layer.get_node_or_null("RoutePreviewLayer") == null, "clear_route_preview detaches preview layer")

	# 走主场景左键拖路修建链路：按下 -> 拖动 -> 松开铺路并同步存档注册表。
	var count_before: int = main.get_road_count()
	# 将路线移到视口中央，沿用正式拖路的视口和 HUD 拦截判定。
	var start_world: Vector2 = main.grid.cell_to_world_center(start_cell)
	var end_world: Vector2 = main.grid.cell_to_world_center(end_cell)
	main.camera.focus_world_position((start_world + end_world) * 0.5)
	var start_screen: Vector2 = main.camera.world_to_screen(start_world)
	var end_screen: Vector2 = main.camera.world_to_screen(end_world)
	_expect(not main._road_pointer_blocked(start_screen), "road start inside viewport and clear of HUD at %s" % start_screen)
	_expect(not main._road_pointer_blocked(end_screen), "road end inside viewport and clear of HUD at %s" % end_screen)
	main._begin_road_build_press(start_cell, start_screen)
	main._handle_road_drag_motion(end_screen)
	_expect(main._road_drag_active and road_layer.get_node_or_null("RoutePreviewLayer") != null, "left-drag road build activates preview before release")
	main._finish_road_build_press(end_screen)
	_expect(main.get_road_count() == count_before + 4, "left-drag build_route adds 4 new roads (count=%d)" % main.get_road_count())
	_expect(road_layer.get_node_or_null("RoutePreviewLayer") == null, "build preview clears after mouse release")
	var all_registered := true
	for cell in build_route:
		var rec: Dictionary = main._registry.get_element("main.road.%d_%d" % [cell.x, cell.y])
		if not road_net.has_road(cell) or rec.is_empty() or str(rec.get("kind", "")) != "road":
			all_registered = false
			break
	_expect(all_registered, "every built road cell exists in RoadNetwork and WorldElementRegistry")

	# 右键拖路删除：先验证 find_delete_route 与预览，再验证 RoadRemovalDialog 取消保留、确认删除。
	var del_start := Vector2i(11, 12)
	var del_end := Vector2i(14, 12)
	var del_route: Array[Vector2i] = road_net.find_delete_route(del_start, del_end)
	_expect(del_route.size() == 4 and del_route.front() == del_start and del_route.back() == del_end, "find_delete_route returns existing road segment")
	road_net.show_route_preview(del_route, "delete", true)
	preview_layer = road_layer.get_node_or_null("RoutePreviewLayer") as Node2D
	_expect(preview_layer != null and _visible_preview_count(preview_layer) == del_route.size(), "show_route_preview('delete') highlights roads to remove")
	road_net.clear_route_preview()

	var del_start_screen: Vector2 = main.camera.world_to_screen(main.grid.cell_to_world_center(del_start))
	var del_end_screen: Vector2 = main.camera.world_to_screen(main.grid.cell_to_world_center(del_end))
	var dialog: ConfirmationDialog = main.hud.get_node("RoadRemovalDialog") as ConfirmationDialog
	var count_after_build: int = main.get_road_count()
	main._begin_road_delete_drag(del_start, del_start_screen)
	main._handle_road_drag_motion(del_end_screen)
	main._finish_road_delete_drag(del_end_screen)
	await process_frame
	_expect(dialog != null and dialog.visible and road_layer.get_node_or_null("RoutePreviewLayer") != null, "right-drag release opens RoadRemovalDialog while keeping delete preview")
	# 取消删除：道路数量与节点必须全部保留，预览清理。
	dialog.canceled.emit()
	dialog.hide()
	await process_frame
	_expect(main.get_road_count() == count_after_build and road_net.has_road(del_end), "canceling RoadRemovalDialog preserves all roads")
	_expect(road_layer.get_node_or_null("RoutePreviewLayer") == null, "canceling RoadRemovalDialog clears delete preview")

	# 再次右键拖路并确认删除：remove_route 清理道路、注销注册表并清理预览。
	main._begin_road_delete_drag(del_start, del_start_screen)
	main._handle_road_drag_motion(del_end_screen)
	main._finish_road_delete_drag(del_end_screen)
	await process_frame
	_expect(dialog.visible, "second right-drag opens RoadRemovalDialog for confirm path")
	dialog.confirmed.emit()
	dialog.hide()
	await process_frame
	_expect(main.get_road_count() == count_after_build - 4 and road_net.has_road(start_cell), "confirming RoadRemovalDialog removes selected 4 road cells and keeps start seed")
	_expect(road_layer.get_node_or_null("RoutePreviewLayer") == null, "confirming RoadRemovalDialog clears delete preview")
	var all_unregistered := true
	for cell in del_route:
		if road_net.has_road(cell) or not main._registry.get_element("main.road.%d_%d" % [cell.x, cell.y]).is_empty():
			all_unregistered = false
			break
	_expect(all_unregistered, "removed road cells are cleared from both RoadNetwork and WorldElementRegistry")
	var seed_arr: Array[Vector2i] = [start_cell]
	road_net.remove_route(seed_arr)
	main._unregister_roads(seed_arr)


## 2) 工人站在门内工作和施工，门外允许铺路。
func _check_worker_standing_and_relocation(main: Node) -> int:
	var manager = main._worker_manager
	var road_net = main.get_road_network()
	manager.remove_all_workers()
	var plaza: Vector2i = main._town_square_center_cell()
	main._spawn_worker("smoke-work", 0, plaza, "", plaza)

	# 2a) 已完工农场工作站位检查。
	var farm_origin := Vector2i(14, -10)
	var farm_size: Vector2i = main.BUILDING_FOOTPRINTS[1]
	_clear_rect_decorations(main, farm_origin - Vector2i(1, 1), farm_size + Vector2i(2, 2))
	var farm_id := _place_finished_building(main, 1, farm_origin)
	_expect(farm_id > 0, "placed finished farm for standing & warehouse checks")
	var work_door := farm_origin + Vector2i(farm_size.x - 1, farm_size.y / 2)
	var work_approach := work_door + Vector2i.RIGHT
	_expect(road_net.has_road(work_approach) or road_net.place_road(work_approach), "a road leads to the production door")
	_expect(manager.assign_worker_to_worksite("smoke-work", farm_id), "assigned smoke-work to farm")
	for _i in 600:
		if manager.get_worker_snapshot("smoke-work", false).at_worksite:
			break
		manager._process(0.1)
	var work_snap: Dictionary = manager.get_worker_snapshot("smoke-work")
	var work_stand: Vector2i = work_snap["target_cell"]
	_expect(work_snap["at_worksite"] and work_stand == work_door and work_snap.sprite.position == main.grid.cell_to_world_center(work_door),
		"worker stands at the interior door center with a paved approach (%s)" % work_stand)
	manager.refresh_assignments()
	_expect(manager.get_worker_snapshot("smoke-work").at_worksite, "assignment refresh preserves attendance with a paved approach")
	_expect(not road_net.has_road(work_door) and not manager.is_walkable_cell(work_door), "the interior station is unavailable to ordinary road and worker paths")

	# 2b) 在建居民房的门内施工站位与门外铺路检查。
	var site_origin := Vector2i(14, 0)
	var site_size: Vector2i = main.BUILDING_FOOTPRINTS[0]
	_clear_rect_decorations(main, site_origin - Vector2i(1, 1), site_size + Vector2i(2, 2))
	var commit: Dictionary = main._commit_building_placement(0, site_origin, true)
	var site_id: int = int(commit.get("placement_id", -1))
	_expect(commit.get("ok", false) and site_id > 0, "placed constructing residence site for construction standing check")
	var build_cost: Dictionary = main._economy.get_building_snapshot(site_id)["build_cost"]
	for resource in build_cost:
		main._economy.register_collected_cargo(resource, int(build_cost[resource]))
		main._economy.put_logistics_goods(site_id, resource, int(build_cost[resource]))
	var site_door := site_origin + Vector2i(site_size.x - 1, site_size.y / 2)
	var site_approach := site_door + Vector2i.RIGHT
	_expect(road_net.has_road(site_approach) or road_net.place_road(site_approach), "a road leads to the construction door")
	# 工地齐料后通过正式候选观察与分派链条（避开随机资源采集抽签）确定性指派施工工人。
	main._spawn_worker("smoke-build", 1, plaza, "", plaza)
	var build_job := {}
	for raw_job: Dictionary in manager._collect_jobs():
		if str(raw_job.get("kind", "")) == "build" and int(raw_job.get("site", -1)) == site_id:
			build_job = manager._observe_job_candidate("smoke-build", raw_job)
			break
	if not build_job.is_empty():
		manager._start_job("smoke-build", build_job)
	var build_snap: Dictionary = manager.get_worker_snapshot("smoke-build")
	var build_stand: Vector2i = build_snap["target_cell"]
	var assigned_build: bool = str(build_snap.get("task_state", "")) in ["to_construction", "constructing_building"] and int(build_snap.get("construction_placement_id", -1)) == site_id
	_expect(assigned_build and build_stand == site_door and build_snap.route.slice(-2) == [site_approach, site_door],
		"the construction route crosses from the paved approach into the building (%s)" % build_stand)
	manager.refresh_assignments()
	var build_after: Dictionary = manager.get_worker_snapshot("smoke-build")
	_expect(int(build_after.get("construction_placement_id", -1)) == site_id,
		"assignment refresh preserves construction with a paved approach")
	road_net.remove_road(site_approach)
	main._remove_placed_building(site_id)
	return farm_id


## 3) 本厂独立货仓（0/20）：无需大仓库直入本厂 storage_inventory，满仓停产并羊皮纸深红预警，搬空后自动复产。
func _check_independent_warehouse_and_block(main: Node, farm_id: int) -> void:
	var economy = main._economy
	var panel: InspectionPanel = main.hud._inspection_panel
	var blocked_events: Array[Dictionary] = []
	economy.warehouse_storage_blocked.connect(func(pid: int, bname: String, reason: String) -> void:
		blocked_events.append({"id": pid, "name": bname, "reason": reason})
	)

	# 3a) 无额外大仓库时，农场直接正常生产并写入本厂自带独立货仓 storage_inventory（0/20 -> 2/20）。
	_expect(not economy.has_active_warehouse(), "no town-level warehouse exists before production")
	economy.run_production_tick()
	var farm_snap: Dictionary = economy.get_building_snapshot(farm_id)
	_expect(farm_snap["is_operational"] and not bool(farm_snap["storage_blocked"]),
		"farm produces normally into its own 0/20 storage without an extra warehouse")
	_expect(int(farm_snap["storage_inventory"].get("crop", 0)) == 2
		and int(farm_snap["storage_used"]) == 2 and int(farm_snap["storage_capacity"]) == 20
		and int(farm_snap["output_inventory"].get("crop", 0)) == 0,
		"farm physical output (2 crop) writes directly to own storage_inventory")
	main._select_building_for_inspection(farm_id)
	panel.set_expanded(true, false)
	await process_frame
	_expect(_find_status_value_label(panel, "独立货仓 2/20") != null,
		"inspection panel shows own storage occupancy 2/20")

	# 3b) 连续生产填满本厂 20/20 货仓后再次 tick：停产、产出为 0、发信号、自动生成单件急搬任务、羊皮纸深红高亮。
	for _cycle in 9:
		economy.run_production_tick()
	farm_snap = economy.get_building_snapshot(farm_id)
	_expect(int(farm_snap["storage_used"]) == 20 and int(farm_snap["storage_inventory"].get("crop", 0)) == 20,
		"ten production cycles fill farm own storage to 20/20")
	blocked_events.clear()
	economy.run_production_tick()
	farm_snap = economy.get_building_snapshot(farm_id)
	_expect(not farm_snap["is_operational"] and bool(farm_snap["storage_blocked"]),
		"farm halts when its own 20/20 storage lacks room for next cycle")
	_expect("独立货仓空间不足" in str(farm_snap["operation_reason"]),
		"operation_reason reports own storage space insufficient")
	_expect(int(farm_snap["storage_inventory"].get("crop", 0)) == 20,
		"full own storage halt produces zero extra crop")
	_expect(blocked_events.size() == 1 and blocked_events[0]["id"] == farm_id
		and "独立货仓空间不足" in str(blocked_events[0]["reason"]),
		"warehouse_storage_blocked signal fires on own storage full")
	var haul_job := {}
	for job: Dictionary in economy.get_logistics_jobs():
		if int(job.get("source", -1)) == farm_id and int(job.get("destination", -1)) == 0 and str(job.get("resource", "")) == "crop":
			haul_job = job
			break
	_expect(not haul_job.is_empty() and int(haul_job.get("batch_min_amount", 0)) == 1,
		"full own storage emits automatic plaza haul job with batch=1 to prevent deadlock")
	main._select_building_for_inspection(farm_id)
	await process_frame
	var full_label := _find_status_value_label(panel, "独立货仓空间不足")
	_expect(full_label != null and full_label.get_theme_color("font_color") == TownUiTheme.PAPER_LOSS,
		"inspection panel highlights own-storage halt in high-contrast PAPER_LOSS rust red")

	# 3c) 工人/物流提走作物搬空本厂货仓并运回广场后，下一周期立即自动复产。
	_expect(economy.take_logistics_goods(farm_id, "crop", 20) == 20
		and economy.put_logistics_goods(0, "crop", 20),
		"logistics haul clears full farm storage back to plaza")
	economy.run_production_tick()
	farm_snap = economy.get_building_snapshot(farm_id)
	_expect(farm_snap["is_operational"] and not bool(farm_snap["storage_blocked"])
		and int(farm_snap["storage_inventory"].get("crop", 0)) == 2,
		"farm resumes production automatically after own storage space is freed")


## 4) 18 种建筑工作音效、左键短反馈和详情主动试听。
func _check_building_work_sounds(main: Node, farm_id: int) -> void:
	var sounds: BuildingSoundsClass = main._building_sounds
	var catalog: Array = EconomyClass.BUILDING_CATALOG
	_expect(sounds != null and BuildingSoundsClass.BUILDING_SOUND_DEFS.size() == 18 and catalog.size() == 18,
		"BuildingSounds covers all 18 catalog buildings")
	var all_loaded := true
	for i in catalog.size():
		var expected_id := str(catalog[i]["id"])
		var def_entry: Dictionary = BuildingSoundsClass.BUILDING_SOUND_DEFS[i]
		var stream := sounds.get_sound_stream(i)
		var stream_by_id := sounds.get_sound_stream_by_id(expected_id)
		var label := sounds.get_sound_label(i)
		if str(def_entry["id"]) != expected_id or label.is_empty() or stream == null or stream_by_id != stream:
			all_loaded = false
			printerr("Sound mismatch at index %d (%s): stream=%s label=%s" % [i, expected_id, stream, label])
			break
	_expect(all_loaded, "all 18 building audio streams, IDs and Chinese labels loaded cleanly")

	var panel: InspectionPanel = main.hud._inspection_panel
	var requested_actions: Array[String] = []
	panel.action_requested.connect(func(action: String) -> void: requested_actions.append(action))
	# 短反馈由真实按下、松开路径触发。单独刷新详情不应启动任何工作声。
	var selection := main.get_node("UiSoundEffects/EntitySelection") as AudioStreamPlayer
	selection.stop()
	var origin: Vector2i = main.grid.get_placement(farm_id).origin
	var world: Vector2 = main.grid.cell_to_world_center(origin)
	main.camera.focus_world_position(world)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = main.camera.world_to_screen(world)
	click.pressed = true
	root.push_input(click, true)
	_expect(main._pressed_building_id == farm_id, "left press hits the farm")
	click.pressed = false
	root.push_input(click, true)
	_expect(main._selected_placed_id == farm_id and selection.playing
		and selection.stream.resource_path == "res://assets/audio/sfx/ui/selection/entity-select.ogg"
		and selection.stream.get_length() < sounds.get_sound_stream(1).get_length(),
		"short click selects the farm and plays its brief selection feedback")
	await process_frame
	var expected_label := sounds.get_sound_label(1)
	var snapshot: Dictionary = panel.get("_snapshot")
	_expect(expected_label in str(snapshot.get("work_sound_label", "")), "inspection snapshot includes farm work_sound_label")
	_expect(sounds._preview_player != null and not sounds._preview_player.playing and not requested_actions.has("preview_sound"),
		"selecting the farm does not start its full work sound")
	var sound_row := panel.find_child("WorkSoundRow", true, false) as Control
	var preview_btn := panel.find_child("WorkSoundPreviewButton", true, false) as Button
	var sound_label := panel.get("_work_sound_label") as Label
	_expect(sound_row != null and sound_row.visible and sound_label != null and expected_label in sound_label.text,
		"InspectionPanel displays WorkSoundRow with building work sound name")
	_expect(preview_btn != null and preview_btn.visible and preview_btn.text == "试听",
		"InspectionPanel displays visible preview button labeled '试听'")
	preview_btn.pressed.emit()
	_expect(requested_actions.count("preview_sound") == 1 and sounds._preview_player.playing and sounds._preview_player.stream == sounds.get_sound_stream(1),
		"clicking preview button emits 'preview_sound' once and plays the farm work sound")


## 5) 静态建筑贴图顶边透明留白扣除与 TextureMetricsCache 零重复 get_image 回读。
func _check_static_building_top_anchor() -> void:
	for path in STATIC_BUILDING_TEXTURES:
		var tex := load(path) as Texture2D
		_expect(tex != null, "loaded static building texture %s" % path.get_file())
		if tex == null:
			continue
		var sprite := Sprite2D.new()
		sprite.texture = tex
		sprite.offset = Vector2(0.0, -tex.get_height() * 0.5 + 12.0)
		var rects := Metrics.get_frame_used_rects(tex, 1, 1)
		var used_top := float(rects[0].position.y) if not rects.is_empty() and rects[0].size.y > 0 else 0.0
		var raw_top := sprite.get_rect().position.y
		var expected_top := raw_top + used_top
		var actual_top := AnimSprite.visible_top_local_y(sprite)
		_expect(is_equal_approx(actual_top, expected_top), "%s visible_top_local_y deducts top alpha padding (%.2f == %.2f)" % [path.get_file(), actual_top, expected_top])
		if used_top > 0.0:
			_expect(actual_top > raw_top, "%s visible_top_local_y shifts below raw rect top (used_top=%.1f)" % [path.get_file(), used_top])
		var calls_before: int = Metrics.get_image_calls
		for _repeat in 5:
			var repeated := AnimSprite.visible_top_local_y(sprite)
			if not is_equal_approx(repeated, expected_top):
				_expect(false, "%s repeated visible_top_local_y stays consistent" % path.get_file())
				break
		_expect(Metrics.get_image_calls == calls_before, "%s repeated calls cause zero extra TextureMetricsCache.get_image_calls" % path.get_file())
		sprite.free()


## 6) 建造选址与升级按钮悬浮：右上角即将消耗资源双色框选高亮（充足/不足实时跳色与退出归零）。
func _check_cost_highlights(main: Node, farm_id: int) -> void:
	var hud = main.hud
	var economy = main._economy
	var wood_bar = hud._resource_bars["wood"]
	var stone_bar = hud._resource_bars["stone"]
	var plank_bar = hud._resource_bars["plank"]

	# 6a) 建造选址充足态：居民房（索引 0，耗木 20）在木材 >= 20 时显示充足高亮，无关资源保持无高亮。
	_set_square_resource(economy, "wood", 40)
	_set_square_resource(economy, "stone", 0)
	main._select_building(0)
	_expect(hud.get_active_cost_highlight() == {"wood": 20}, "build selection exposes residence wood cost highlight")
	_expect(wood_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_SUFFICIENT,
		"build selection highlights sufficient wood bar")
	_expect(stone_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_NONE,
		"unrelated stone bar stays unhighlighted during residence build selection")

	# 6b) 建造选址不足态及实时跳色：独立仓库（索引 5，耗木 150）缺木显不足态，补足后实时切充足态。
	main._select_building(EconomyClass.WAREHOUSE_INDEX)
	_expect(hud.get_active_cost_highlight() == {"wood": 150}, "warehouse selection switches active cost highlight to 150 wood")
	_expect(wood_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_INSUFFICIENT,
		"warehouse build selection highlights insufficient wood bar when stock is below 150")
	economy.refund({"wood": 120})
	_expect(wood_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_SUFFICIENT,
		"topping up wood to >= 150 immediately flips highlight to sufficient")

	# 6c) 退出建造模式与进入已有建筑移动模式均立即清空建造高亮。
	main._exit_build_mode()
	_expect(hud.get_active_cost_highlight().is_empty() and wood_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_NONE,
		"exiting build mode clears build cost highlights")
	main._select_building(0)
	_expect(wood_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_SUFFICIENT,
		"re-selecting residence restores wood build highlight before move check")
	main._selected_placed_id = farm_id
	main._begin_selected_building_move()
	_expect(hud.get_active_cost_highlight().is_empty() and wood_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_NONE,
		"entering existing building move mode clears build cost highlights")
	main._exit_build_mode(true)

	# 6d) 升级按钮悬浮双色高亮（含部分不足/部分充足、实时跳色及离开/清空详情归零）。
	var upgrade_cost: Dictionary = economy.get_building_snapshot(farm_id).get("upgrade_cost", {})
	_expect(upgrade_cost == {"wood": 20, "plank": 5}, "level-1 farm upgrade cost is 20 wood and 5 plank")
	_set_square_resource(economy, "wood", 10)
	_set_square_resource(economy, "plank", 10)
	main._select_building_for_inspection(farm_id)
	var panel: InspectionPanel = hud._inspection_panel
	panel.set_expanded(true, false)
	await process_frame
	var upgrade_btn := panel.find_child("Action_升级", true, false) as Button
	_expect(upgrade_btn != null, "farm inspection exposes upgrade button for hover highlight check")
	if upgrade_btn != null:
		upgrade_btn.mouse_entered.emit()
		_expect(hud.get_active_cost_highlight() == upgrade_cost,
			"hovering upgrade button activates upgrade cost highlight")
		_expect(wood_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_INSUFFICIENT
			and plank_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_SUFFICIENT
			and stone_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_NONE,
			"upgrade hover shows insufficient wood, sufficient plank, and neutral stone simultaneously")
		economy.refund({"wood": 20})
		_expect(wood_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_SUFFICIENT
			and plank_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_SUFFICIENT,
			"topping up wood during upgrade hover immediately flips wood to sufficient")
		upgrade_btn.mouse_exited.emit()
		_expect(hud.get_active_cost_highlight().is_empty()
			and wood_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_NONE
			and plank_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_NONE,
			"exiting upgrade button hover clears all cost highlights")
		upgrade_btn.mouse_entered.emit()
		_expect(not hud.get_active_cost_highlight().is_empty(),
			"re-hovering upgrade button re-activates cost highlight before clear_inspection")
		hud.clear_inspection()
		_expect(hud.get_active_cost_highlight().is_empty()
			and wood_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_NONE
			and plank_bar.get_cost_highlight() == ResourceValueBarClass.COST_HIGHLIGHT_NONE,
			"hud.clear_inspection resets upgrade hover cost highlights to none")


func _set_square_resource(economy: Node, resource: String, target_amount: int) -> void:
	var current: int = int(economy.get_snapshot().get(resource, 0))
	if current > target_amount:
		economy.charge({resource: current - target_amount})
	elif current < target_amount:
		economy.refund({resource: target_amount - current})


func _place_finished_building(main: Node, definition_index: int, origin: Vector2i) -> int:
	var definition: Dictionary = main._building_definitions[definition_index]
	var size: Vector2i = definition["size"]
	var placement_id: int = main.grid.place(origin, size, {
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
	main._economy.set_logistics_cell(placement_id, main._worker_manager.get_construction_entry_cell(origin, size))
	var sprite: Sprite2D = main._add_building(definition["texture"], origin, size, false)
	sprite.set_meta("placement_id", placement_id)
	main._placed_buildings[placement_id] = sprite
	main._register_new_worksite(placement_id, origin, size, definition_index)
	return placement_id


func _clear_area_for_cells(main: Node, cells: Array[Vector2i]) -> void:
	for cell in cells:
		_clear_rect_decorations(main, cell, Vector2i.ONE)


func _clear_rect_decorations(main: Node, origin: Vector2i, size: Vector2i) -> void:
	# 装饰点不占建筑放置格，这里只需确保目标区域没有残留测试道路或建筑冲突。
	var rect := Rect2i(origin, size)
	var road_net = main.get_road_network()
	var to_remove: Array[Vector2i] = []
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			var c := Vector2i(x, y)
			if road_net.has_road(c):
				to_remove.append(c)
	if not to_remove.is_empty():
		road_net.remove_route(to_remove)
		main._unregister_roads(to_remove)


func _visible_preview_count(preview_layer: Node2D) -> int:
	var count := 0
	for child in preview_layer.get_children():
		if child is Sprite2D and child.visible:
			count += 1
	return count


func _find_status_value_label(panel: Control, needle: String) -> Label:
	for label: Label in panel.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and needle in label.text:
			return label
	return null


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
