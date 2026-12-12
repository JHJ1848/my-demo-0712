extends "res://tools/smoke_building_facing.gd"

## 使用真实放置、物流、调度与读档入口。仅初始库存及到场人数由夹具指定。
const Town := preload("res://src/economy/economy.gd")
const Stages := preload("res://src/world/construction_stages.gd")
const STEP := 0.125


func _run() -> void:
	node_added.connect(Fixture.silence_fixture_music)
	create_timer(60.0, true, false, true).timeout.connect(func():
		printerr("construction stages timed out")
		quit(1)
	)
	root.size = Vector2i(1980, 1080)
	root.content_scale_size = root.size
	for index in Town.BUILDING_CATALOG.size():
		_check(Stages.work_seconds(index) == {0: 24.0, 13: 36.0}.get(index, 4.0), "work seconds %d" % index)
	_check(Stages.display_percent(0.98999999999999988) == 99 and Stages.display_percent(0.98999) == 98,
		"absorb only integer percentage rounding noise")
	# GDScript 会把十进制字面量 0.9999999999999999 读为 1，直接构造 1 的前一个双精度数。
	var below_one := 1.0 - 1.0 / (1 << 53)
	_check(Stages.display_percent(below_one) == 99 and Stages.display_percent(1.0) == 100,
		"do not show completion early")
	_open()
	await process_frame
	main.handle_ui_action("toggle_auto_gather", {"enabled": false})
	main._economy.refund({"wood": 60, "stone": 20})
	await _site(0, 24.0, Vector2i(-15, -12))
	if failures == 0:
		await _site(13, 36.0, Vector2i(12, -10))
	if failures == 0:
		main._select_building(13)
		var mill := _place(Vector2i(17, 2))
		_deliver(mill, "wood", 1, 1)
		_deliver(mill, "wood", 19, 2)
		_deliver(mill, "stone", 9, 4)
		await _bar(mill, true, 29.0 / 30.0)
		_deliver(mill, "stone", 1, 5)
	main.free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("smoke_construction_stages: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _deliver(id: int, key: String, amount: int, frame: int) -> void:
	var site = main._placed_buildings[id]
	var before: int = site.frame
	_check(main._economy.take_logistics_goods(0, key, amount, id) == amount, "load %d %s" % [amount, key])
	_check(not main.advance_building_construction(id, 1.0) and site.progress == 0 and site.frame == before,
		"cargo in transit cannot change the frame or enable work")
	main.deliver_construction_material(id, {key: amount})
	_check(site.frame == frame and site.progress == 0, "delivery %d %s -> frame %d" % [amount, key, frame])


func _bar(id: int, hauling: bool, ratio: float) -> void:
	# 容器重排发生在赋值后。跨帧检查，并再次查询同一百分比以覆盖缓存命中。
	var site = main._placed_buildings[id]
	var label := ("收集建材 %d%%" if hauling else "建造中 %d%%") % int(100 * ratio)
	for pass_index in 2:
		for i in 3:
			await process_frame
		var width: float = site._progress_bar_fill.size.x
		_check(is_equal_approx(width, 126.0 * ratio) and site._progress_bar_label.text == label,
			"%s layout %d width=%.3f" % [label, pass_index, width])
		main.get_construction_status(id)


func _site(index: int, seconds: float, origin: Vector2i) -> void:
	main._worker_manager.remove_all_workers()
	var before: Dictionary = main._economy.get_resource_flow_snapshot()
	var xp: int = main._economy.get_town_snapshot().town_exp
	main._select_building(index)
	var id := _place(origin)
	_check(id > 0 and main.grid.get_placement(id).origin == origin, "place %d" % index)
	if id <= 0:
		return
	var site = main._placed_buildings[id]
	_check(site.work_seconds == seconds and site.hframes == 5 and site.vframes == 5 and site.frame == 0,
		"empty stage and duration %d" % index)
	await _bar(id, true, 0.0)
	if index == 0:
		_deliver(id, "wood", 1, 1)
		_deliver(id, "wood", 4, 2)
		_deliver(id, "wood", 5, 3)
		await _bar(id, true, 0.5)
		_deliver(id, "wood", 9, 4)
		await _bar(id, true, 0.95)
		_deliver(id, "wood", 1, 5)
	else:
		_deliver(id, "stone", 10, 3)
		_deliver(id, "wood", 5, 4)
		await _bar(id, true, 0.5)
		_deliver(id, "wood", 15, 5)
	await _bar(id, false, 0.0)
	if not await _crew(id, seconds):
		return
	# 在帧区间内部采样，跨过 50% 时执行搬迁、镜像和完整的落盘重开。
	for frame in range(6, 24):
		var ratio := 0.5 if frame == 14 else (frame - 5 + 0.25) / 19.0
		_check(not main.advance_building_construction(id, (ratio - site.progress) * seconds)
			and site.frame == frame and is_equal_approx(site.progress, ratio), "site %d step %d" % [index, frame])
		if frame == 14:
			await _bar(id, false, ratio)
			await _move_and_restore(id, origin + Vector2i(1, 0))
			site = main._placed_buildings[id]
	main.advance_building_construction(id, (0.99 - site.progress) * seconds)
	await _bar(id, false, 0.99)
	var detail: Dictionary = main._building_inspection_snapshot(main.grid.get_placement(id))
	_check(detail.rows.has(["运行状态", "建造中 (99%)"]), "drawer agrees with overhead progress")
	_check(site.frame == 23 and main._economy.get_town_snapshot().town_exp == xp, "no early completion")
	var signal_count := [0]
	site.construction_completed.connect(func(): signal_count[0] += 1)
	_check(main.advance_building_construction(id, seconds * 0.01) and site.frame == 24, "final work completes")
	var finished = main._placed_buildings[id]
	_check(finished != site and finished.flip_h and finished.offset == site.offset and finished.scale == site.scale
		and finished.texture.resource_path.get_file() == site.texture.resource_path.get_file()
		and finished.has_node("BuildingActivity"), "same oriented projection at handoff")
	main.advance_building_construction(id, STEP)
	var definition: Dictionary = Town.BUILDING_CATALOG[index]
	_check(signal_count[0] == 1 and main._economy.get_town_snapshot().town_exp == xp + definition.first_build_exp,
		"completion and experience exactly once")
	var flow: Dictionary = main._economy.get_resource_flow_snapshot()
	for key in before:
		_check(flow[key].spent_total == before[key].spent_total + definition.build_cost.get(key, 0),
			"site %d settles %s once" % [id, key])


func _crew(id: int, seconds: float) -> bool:
	var manager = main._worker_manager
	var site = main._placed_buildings[id]
	var clock = main._simulation_speed
	main._spawn_worker("lead", 0, main._town_square_center_cell())
	manager._process(STEP)
	_check(site.progress == 0 and site.frame == 5, "walking is not work")
	if not _arrive(id, "lead"):
		return false
	var start: float = site.progress
	clock.select(0)
	await process_frame
	await process_frame
	_check(clock.rate == 0 and not manager.is_processing() and site.progress == start, "pause holds work")
	clock.select(3)
	clock._process(STEP)
	_check(is_equal_approx((site.progress - start) * seconds, STEP * 3), "3x single builder")
	clock.select(1)
	manager.set_process(false)
	main._economy._timer.stop()
	start = site.progress
	_check(manager.begin_drag("lead"), "lift builder")
	for i in 8:
		manager._process(STEP)
	_check(site.progress == start, "no builder, no progress")
	main._spawn_worker("relief", 1, main._economy.get_logistics_cell(id))
	if not _arrive(id, "relief"):
		return false
	_check(site.progress == start, "arrival itself contributes no work")
	manager._process(STEP)
	_check(is_equal_approx((site.progress - start) * seconds, STEP), "replacement resumes without a jump")
	manager.cancel_drag("lead")
	start = site.progress
	manager._process(STEP)
	var lead: Dictionary = manager._workers.lead
	var relief: Dictionary = manager._workers.relief
	_check(lead.cell == relief.cell and lead.sprite.offset != relief.sprite.offset
		and is_equal_approx((site.progress - start) * seconds, 2.0 * STEP), "two visible builders share a door and contribute once each")
	return true


func _arrive(id: int, name: String) -> bool:
	var manager = main._worker_manager
	var worker: Dictionary = manager._workers[name]
	for i in 240:
		manager._process(STEP)
		if worker.task_state == "constructing_building" and worker.construction_placement_id == id:
			_check(manager._at_work_door(worker, id, manager._construction_door(id)), "on site " + name)
			return true
	_check(false, "arrival timed out " + name)
	return false


func _move_and_restore(id: int, origin: Vector2i) -> void:
	main._select_building_for_inspection(id)
	main._begin_selected_building_move()
	_key(KEY_R)
	_key(KEY_H)
	var view: String = main.preview.texture.resource_path
	_check(main.preview.frame == 14 and main.preview.flip_h and view.ends_with("-r90.png"), "rotated half-built preview")
	_place(origin)
	_check(main.grid.get_placement(id).origin == origin and main._placed_buildings[id].frame == 14, "relocate in progress")
	_check(main._save_world_if_dirty(), "commit half-built town")
	main.free()
	await process_frame
	_open()
	await process_frame
	var site = main._placed_buildings[id]
	_check(main.grid.get_placement(id).origin == origin and main.get_construction_status(id).materials_complete
		and site.texture.resource_path == view and site.flip_h and site.frame == 14 and site.progress == 0.5,
		"restored materials, facing and half-built stage")
