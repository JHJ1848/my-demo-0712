extends SceneTree

## 固定种子、西河实景、真实主场景与独立档。禁止用直接完工或改库存模拟水利交付。
const Fixture := preload("res://tools/smoke_game_save.gd")
const Registry := preload("res://src/world/world_element_registry.gd")
const Network := preload("res://src/world/waterworks_network.gd")
const Economy := preload("res://src/economy/economy.gd")
const NARROW := Vector2i(-9, 16)
const WIDE := Vector2i(-22, 11)
const LIMIT := Vector2i(29, 83)
const WHEEL := Vector2i(-6, 18)
const FARM := 41

var main: Node
var folder := "user://hydro-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var checks := 0
var failures := 0


class SceneErrors extends Logger:
	var failed := false

	func _log_error(_function: String, _file: String, _line: int, _code: String, _reason: String,
			_notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			set_deferred("failed", true)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1980, 1080)
	root.content_scale_size = root.size
	root.gui_embed_subwindows = true
	root.notify_mouse_entered()
	node_added.connect(Fixture.silence_fixture_music)
	var errors := SceneErrors.new()
	OS.add_logger(errors)
	create_timer(65.0, true, false, true).timeout.connect(func():
		printerr("FAIL: 水利场景或工人超时")
		quit(1)
	)
	if DirAccess.make_dir_absolute(folder) != OK:
		quit(1)
		return
	_open("town")
	_check_plans()
	_check_legacy()
	_check(await _exercise(), "正式水利链路走到拆除重载")
	main.free()
	await process_frame
	OS.remove_logger(errors)
	_check(not errors.failed, "全程无脚本与引擎错误")
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	_check(DirAccess.remove_absolute(folder) == OK, "清理独立测试档")
	print("smoke_waterworks_integration: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _open(name: String) -> void:
	main = Fixture.MainScene.instantiate()
	main.generation_seed = 712
	main.save_path = folder.path_join(name + ".json")
	root.add_child(main)
	current_scene = main
	_freeze()


func _freeze() -> void:
	main._simulation_speed.select(0)
	main._worker_manager.set_dispatch_seed(712)


func _check_plans() -> void:
	var grid = main.grid
	var square: Dictionary = main.get_town_square_placement()
	var plaza := Rect2i(square.origin, square.size)
	var blocked := {}
	for element in main.get_decoration_snapshot():
		var size: Vector2i = main._decoration_footprint(element)
		for x in size.x:
			for y in size.y:
				blocked[Vector2i(element.cell[0] + x, element.cell[1] + y)] = true
	_check(grid.water_cells.size() == 2268 and grid.waterworks.is_empty(), "双泉新镇无预置设施")
	for row in [["wood_bridge", NARROW, 8], ["wood_bridge", WIDE, 0], ["stone_bridge", WIDE, 9],
			["stone_bridge", LIMIT, 20], ["stone_bridge", WHEEL, 0]]:
		var plan := Network.plan(grid, row[0], row[1], plaza, blocked)
		var valid: bool = plan.ok and plan.cells.size() == row[2] and Network.validate(grid, plan, plaza, blocked)
		_check(valid if row[2] else not plan.ok and not plan.reason.is_empty(), "%s %s 允许跨度 %d" % row)
	var wheel := Network.plan(grid, "wheel", WHEEL, plaza, blocked)
	_check(wheel.ok and wheel.channel.size() == 14 and wheel.entry == Vector2i(-6, 17)
		and wheel.exit == Vector2i(-6, 4) and Network.validate(grid, wheel, plaza, blocked), "水车沿干地接到广场外缘")
	_check(Economy.waterwork_cost(wheel) == {"wood": 20, "stone": 14}, "十四格引水渠向上取整加四石")


## 用同一份世界登记表派生旧档，只调整历史版本标记。保留原有工人、建筑和装饰。
func _check_legacy() -> void:
	var registry := Registry.new()
	_check(registry.load(main.save_path).ok, "读取开局原档")
	main.free()
	var meta: Dictionary = registry.get_element("main.system.game_state").metadata
	for version in [0, 1]:
		if version == 0:
			meta.erase("west_river")
			meta.erase("west_river_version")
		else:
			meta["west_river"] = true
			meta["west_river_version"] = 1
		var name := "legacy%d" % version
		_check(registry.update("main.system.game_state", {"metadata": meta}).ok, "设置历史河形 " + name)
		_check(registry.save_snapshot(folder.path_join(name + ".json")).ok, "独立保存 " + name)
		_open(name)
		print(name, " water=", main.grid.water_cells.size(), " workers=", main._worker_manager.get_worker_count())
		_check(main.grid.water_cells.size() == 794 * version and main.grid.waterworks.is_empty()
			and main.get_building_count() == 1 and main._worker_manager.get_worker_count() == 10, "恢复历史河形和实体 " + name)
		main.free()
	_open("town")


func _click(pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pos
		event.global_position = pos
		event.button_index = button
		event.pressed = down
		root.push_input(event, true)


func _press(control: Button) -> bool:
	var rect := control.get_global_rect()
	if not _check(control.is_visible_in_tree() and not control.disabled and rect.has_area()
			and control.get_viewport().get_visible_rect().encloses(rect), "%s 可点" % control.name):
		return false
	var window := control.get_window()
	_click(rect.get_center() + (Vector2.ZERO if window == root else Vector2(window.position)))
	return true


func _point(cell: Vector2i) -> Vector2:
	var world: Vector2 = main.grid.cell_to_world_center(cell)
	main.camera.focus_world_position(world)
	var screen: Vector2 = main.camera.world_to_screen(world)
	_check(not main._road_pointer_blocked(screen) and main.grid.world_to_cell(main.camera.screen_to_world(screen)) == cell, "世界命中 %s" % cell)
	return screen


func _preview(kind: String, cell: Vector2i) -> Dictionary:
	var menu: Control = main.hud.find_child("WaterworksMenu", true, false)
	if not menu.is_visible_in_tree():
		_press(main.hud.find_child("BuildTab_waterworks", true, false))
		await process_frame
		await process_frame
	_press(menu.get_node(kind))
	var pos := _point(cell)
	# 无头视口没有系统指针，暂停 Main 的指针轮询，按原投影调用正式预览。点击仍投递视口。
	main.set_process(false)
	main._waterworks.update_preview(pos)
	await process_frame
	main.set_process(true)
	var status: Dictionary = main.waterwork_status()
	print(kind, " ", cell, " ", status)
	_check(status.kind == kind and menu.get_node(kind + "/Body/Heading/Artwork").texture != null, "HUD 选择和图标 " + kind)
	_check(menu.get_node("Quote").is_visible_in_tree() and not status.message.is_empty()
		and menu._message.text == status.message, "HUD 显示当前河段反馈")
	return status


func _build(kind: String, cell: Vector2i, cost: Dictionary) -> int:
	var status := await _preview(kind, cell)
	if not _check(status.ok and status.message.contains(main._format_cost_delta(cost, "")), "有效预览报价 %s" % cost):
		return -1
	var expected: Dictionary = main._economy.get_snapshot()
	for key in cost:
		expected[key] -= cost[key]
	_click(_point(cell))
	var id: int = main.grid.waterwork_at(cell)
	if not _check(id >= 1000000000 and main.grid.get_placement(id).is_empty(), "独立设施编号 %d" % id):
		return -1
	var site: Dictionary = main.grid.waterworks[id]
	_check(site.kind == kind and not site.complete and site.progress == 0.0, "确认后仅建工地")
	_check(main._economy.get_snapshot() == expected and Economy.waterwork_cost(site) == cost, "一次扣料，其余资源不变")
	await process_frame
	return id


## 用正式按钮切速，逐帧手推同一个倍速节点，避免 GUI 等帧改变工人进度和经济秒拍。
func _speed(rate: int) -> void:
	var action := "Pause" if rate == 0 else "Speed%d" % rate
	_press(main.get_node("HUD/SimulationSpeedBar/" + action))
	_check(main._simulation_speed.rate == rate, "本镇倍速 %d" % rate)
	main._simulation_speed.set_process(false)


func _advance_until(done: Callable, label: String) -> bool:
	_speed(2)
	for step in 1500:
		main._simulation_speed._process(0.1)
		if done.call():
			break
	_speed(0)
	return _check(done.call(), label)


func _reload() -> bool:
	var sites: Dictionary = main.grid.waterworks.duplicate(true)
	var stock: Dictionary = main._economy.get_snapshot()
	if not _check(main.save_game_slot(1).ok and main.load_game_slot(1).ok, "正式槽位保存和载入"):
		return false
	await scene_changed
	main = current_scene
	_freeze()
	await process_frame
	await process_frame
	_check(stock == main._economy.get_snapshot(), "读档不补发物资或再扣料")
	var restored: Dictionary = main.grid.waterworks
	for id in sites:
		if not restored.has(id):
			return _check(false, "缺少设施 %s" % id)
		for key in sites[id]:
			var previous = sites[id][key]
			var actual = restored[id][key]
			if key == "progress" and is_equal_approx(previous, actual):
				continue
			if previous != actual:
				return _check(false, "%s.%s 重载前 %s，重载后 %s" % [id, key, previous, actual])
	return _check(sites.size() == restored.size(), "设施 ID、岸线、路径、进度和完工状态重建")


func _exercise() -> bool:
	await process_frame
	await process_frame
	var status := await _preview("wood_bridge", NARROW)
	_check(not status.ok and status.message.contains("16"), "空仓仍显示八格木桥造价")
	_click(_point(NARROW))
	_check(main.grid.waterworks.is_empty() and main._economy.get_snapshot().wood == 0, "缺料点击不建不透支")
	_click(_point(NARROW), MOUSE_BUTTON_RIGHT)
	_check(main.waterwork_status().kind.is_empty(), "右键取消预览")
	# 独立档准备期初库存和一座有真实岗位的一级农场，全程只在这里注资。
	Fixture.add_legacy_site(main, FARM, 1, Vector2i(6, 2))
	main.free()
	_open("town")
	main._economy.refund({"wood": 100, "stone": 100})
	await process_frame
	await process_frame
	status = await _preview("wood_bridge", WIDE)
	_check(not status.ok and status.message.contains("8"), "九格河面拒绝木桥并提示上限")
	_click(_point(WIDE))
	status = await _preview("stone_bridge", WHEEL)
	_check(not status.ok and status.message.contains("20"), "二十一格河面拒绝石桥")
	_click(_point(WHEEL))
	_check(main.grid.waterworks.is_empty() and main._economy.get_snapshot().wood == 100, "无效预览不落地不扣料")
	_click(_point(WHEEL), MOUSE_BUTTON_RIGHT)
	_check_farm(0)
	var wheel := await _build("wheel", WHEEL, {"wood": 20, "stone": 14})
	if wheel == -1:
		return false
	if not _advance_until(func(): return main.grid.waterworks[wheel].progress > 0.0, "工人抵岸施工"):
		return false
	_check(main.grid.waterworks[wheel].progress < 1.0 and main._economy.get_snapshot().water == 0, "半成品不送水")
	if not await _reload():
		return false
	if not _advance_until(func(): return main.grid.waterworks[wheel].complete, "恢复施工并自动通水"):
		return false
	return await _check_completed(wheel)


func _check_completed(wheel: int) -> bool:
	var channel: Array = main.grid.waterworks[wheel].channel
	var crossing: Vector2i = channel[5]
	_check(main.grid.waterwork_at(crossing) == wheel and main._worker_manager.is_walkable_cell(crossing)
		and not main.grid.can_place(crossing, Vector2i(2, 2), true), "浅渠可走人、建筑不可覆盖")
	if not main.get_road_network().has_road(crossing):
		_check(main.get_road_network().place_road(crossing), "生成一处真实道路交叉")
		main._on_worker_road_built(crossing)
	_check(main.grid.waterwork_at(crossing) == wheel and main.get_road_network().has_road(crossing), "道路和水渠共存")
	_check_water(1)
	var wood := await _bridge("wood_bridge", NARROW, {"wood": 16}, 8)
	if wood == -1:
		return false
	var stone := await _bridge("stone_bridge", WIDE, {"wood": 9, "stone": 27}, 9)
	if stone == -1 or not await _reload():
		return false
	_check(main.get_road_network().has_road(crossing) and main.grid.waterwork_at(crossing) == wheel, "恢复盖板交叉")
	_check_water(1)
	# 在对岸开工，等待工人实际踏上石桥。全程不挪动工人或直接指定任务。
	var far := await _build("wheel", Vector2i(-30, 10), {"wood": 20, "stone": 34})
	if far == -1:
		return false
	_check(wheel == 1000000000 and wheel < wood and wood < stone and stone < far, "跨重载保持设施编号独立递增")
	if not _advance_until(func(): return _worker_on_bridge(stone), "工人为对岸水车踏上成桥"):
		return false
	var bridge: Dictionary = main.grid.waterworks[stone]
	_check(not main._worker_manager.can_remove_waterwork(bridge), "工人在桥上阻止拆除")
	_click(_point(WIDE), MOUSE_BUTTON_RIGHT)
	_check(not main.hud.get_node("WaterworkRemovalDialog").visible and main.grid.waterworks.has(stone), "占用中右键不开放拆除")
	if not _advance_until(func(): return main.grid.waterworks[far].complete, "过桥后在远岸建成第二座水车"):
		return false
	var costs: Dictionary = main._economy.get_resource_flow_snapshot()
	_check(costs.wood.spent_total == 65 and costs.stone.spent_total == 75, "四座设施仅支出各自造价，复工与完工不重复扣料")
	_check_water(2)
	_check_farm(2)
	if not await _remove(WHEEL, wheel):
		return false
	_check(main.get_road_network().has_road(crossing) and main.grid.waterwork_at(crossing) == -1, "拆渠保留交叉道路")
	_check_water(1)
	if not await _remove(Vector2i(-30, 10), far):
		return false
	_check_water(0)
	_check_farm(0)
	if not _advance_until(func(): return main._worker_manager.can_remove_waterwork(bridge), "石桥空闲后可拆"):
		return false
	if not await _remove(WIDE, stone):
		return false
	_check(not main.grid.is_bridge_cell(WIDE) and not main._worker_manager.is_walkable_cell(WIDE)
		and not main.grid.find_worker_path(bridge.entry, bridge.exit).has(WIDE), "拆桥后立即恢复水面阻挡并刷新路径")
	if not await _reload():
		return false
	_check_water(0)
	return _check(main.grid.waterworks.size() == 1 and main.grid.is_bridge_cell(NARROW)
		and main.grid.waterwork_at(NARROW) == wood, "重载仅保留未拆的木桥")


func _bridge(kind: String, cell: Vector2i, cost: Dictionary, span: int) -> int:
	var id := await _build(kind, cell, cost)
	if id == -1:
		return -1
	var site: Dictionary = main.grid.waterworks[id]
	var grid = main.grid
	_check(site.cells.size() == span and not grid.water_cells.has(site.entry) and not grid.water_cells.has(site.exit)
		and site.cells.all(func(c): return grid.water_cells.has(c) and not main._worker_manager.is_walkable_cell(c)),
		"两端干岸，未完工水格不通行")
	if not _advance_until(func(): return site.complete, "工人建成 " + kind):
		return -1
	var path: Array = grid.find_worker_path(site.entry, site.exit)
	var open := true
	for c in site.cells:
		open = open and grid.is_bridge_cell(c) and main._worker_manager.is_walkable_cell(c) \
			and path.has(c) and not grid.can_place(c, Vector2i.ONE, true)
	_check(open, "桥面全部可达且不可盖房铺路")
	return id


func _worker_on_bridge(id: int) -> bool:
	for worker in main._worker_manager.get_worker_ids():
		var cell: Vector2i = main._worker_manager.get_worker_snapshot(worker, false).cell
		if main.grid.waterworks[id].cells.has(cell):
			return true
	return false


func _check_water(wheels: int) -> void:
	var economy = main._economy
	var water: int = economy.get_snapshot().water
	var flow: Dictionary = economy.get_resource_flow_snapshot()
	var ticks: int = economy.get_tick_count()
	main._simulation_speed._process(1.0)
	_check(economy.get_tick_count() == ticks and economy.get_snapshot().water == water, "暂停不送水")
	_speed(3)
	for frame in 20:
		main._simulation_speed._process(0.1)
	_speed(0)
	var after: Dictionary = economy.get_resource_flow_snapshot()
	_check(economy.get_tick_count() == ticks + 6 and economy.get_snapshot().water - water == wheels * 6
		and after.water.gained_total - flow.water.gained_total == wheels * 6 and after.water.gain_rate_5 == wheels
		and after.water.spent_total == flow.water.spent_total,
		"%d 座水车，三倍速两秒的库存、累计入库与五秒流量一致" % wheels)


## 工人会离岗搬货。取真实在岗、仓库未满的一拍，在工人下一步移动前核对产出。
func _check_farm(wheels: int) -> void:
	var samples: Array[Dictionary] = []
	var sample := func(delta: Dictionary, _stock: Dictionary):
		var farm: Dictionary = main._economy.get_building_snapshot(FARM)
		if farm.present_workers == 1 and farm.warehouse_free_space >= 2:
			samples.append(delta)
	main._economy.production_ticked.connect(sample)
	var ran := _advance_until(func(): return not samples.is_empty(), "捕获在岗且未满仓的农场生产周期")
	main._economy.production_ticked.disconnect(sample)
	if ran:
		_check(samples[0].get("crop", 0) == 2 and samples[0].get("water", 0) == wheels,
			"%d 座水车，一级农场保持每拍两作物且不耗水" % wheels)


func _remove(cell: Vector2i, id: int) -> bool:
	var stock: Dictionary = main._economy.get_snapshot()
	var dialog: ConfirmationDialog = main.hud.get_node("WaterworkRemovalDialog")
	for confirm in [false, true]:
		_click(_point(cell), MOUSE_BUTTON_RIGHT)
		await process_frame
		await process_frame
		if not _check(dialog.visible and main.grid.waterworks.has(id), "拆除前弹窗，未确认时设施保留"):
			return false
		_press(dialog.get_ok_button() if confirm else dialog.get_cancel_button())
		await process_frame
		if not _check(not dialog.visible and main.grid.waterworks.has(id) != confirm, "确认拆除" if confirm else "取消后仍在"):
			return false
	return _check(stock == main._economy.get_snapshot(), "拆除不返还或重复扣除材料")


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL: ", label)
	return ok
