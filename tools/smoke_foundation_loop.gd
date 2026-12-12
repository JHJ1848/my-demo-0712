extends SceneTree

## 隔离 APPDATA 后运行。暂停自然时钟，仅用真实工人 tick 推进运输和施工。
const SaveFixture := preload("res://tools/smoke_game_save.gd")
const MainScene = preload("res://src/main.tscn")
const EconomyClass = preload("res://src/economy/economy.gd")
const RegistryClass = preload("res://src/world/world_element_registry.gd")
const LEGACY_IDS := ["residence", "farm", "kitchen", "blacksmith", "ironworks", "warehouse", "retail_shop", "water_tower", "chemical_plant", "copper_smelter", "underground_mine", "tool_shop", "task_square"]
const RESIDENCE := 0
const WAREHOUSE := 5
const MINE := 10
const SAWMILL := 13
const STEP := 0.2
const MAX_STEPS := 6000
const RESOURCE_ORDER := ["residents", "food", "water", "gold", "wood", "stone", "plank", "coal", "crop", "iron_ore", "copper_ore", "iron_ingot", "copper_ingot", "meat", "wool", "leather", "crafts"]

var _main: Node
var _failures := 0
var _save_path := "user://smoke-foundation-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _capture := OS.get_cmdline_user_args().has("--capture-foundation")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not _capture:
		node_added.connect(SaveFixture.silence_fixture_music)
	paused = true
	var data_dir := OS.get_user_data_dir().replace("\\", "/").to_lower()
	var temp_dir := OS.get_temp_dir().replace("\\", "/").to_lower().trim_suffix("/")
	if not _expect(not temp_dir.is_empty() and data_dir.begins_with(temp_dir + "/"), "默认路径专测的 user:// 位于隔离临时目录"):
		_finish()
		return
	for path in ["user://foundation-town.json", "user://main-scenario-world.json", "user://main-scenario-world.slot-1.json"]:
		if not _expect(not FileAccess.file_exists(path), "隔离目录中目标夹具路径为空 %s" % path):
			_finish()
			return
	create_timer(120.0).timeout.connect(func():
		_expect(false, "120 秒总时限内完成")
		quit(1)
	)
	var entry_script: Script = load("res://src/main.gd")
	if not _expect(entry_script != null and entry_script.can_instantiate(), "正式 Main 脚本与资源依赖可实例化"):
		_finish()
		return
	var catalog: Array = EconomyClass.BUILDING_CATALOG
	if not _expect(catalog.size() > SAWMILL and catalog[SAWMILL]["id"] == "sawmill" and EconomyClass.RESOURCE_NAMES.has("plank"), "基础目录依赖已落地，加工厂索引 13 和板材存在"):
		_finish()
		return
	for index in LEGACY_IDS.size():
		_expect(catalog[index]["id"] == LEGACY_IDS[index], "旧目录索引 %d 保持 %s" % [index, LEGACY_IDS[index]])
	_check_legacy_economy()
	_main = _load_world()
	await process_frame
	await process_frame
	var economy = _main._economy
	var manager = _main._worker_manager
	_expect(_main.get_building_count() == 1 and _main._placement_definition_index(_main.get_town_square_placement()["id"]) == 12, "新局只有任务广场")
	_expect(manager.get_worker_count() == 10, "新局有 10 名真实工人")
	_expect(_amount("wood") == 0 and _amount("stone") == 0 and _amount("plank") == 0, "新局木材、石材、板材均为零")
	var top_right := _top_right_signature()
	_expect(not top_right.is_empty(), "右上角小地图与工人面板存在")
	_expect(_main.hud._resource_bars.keys() == RESOURCE_ORDER, "右上资源栏按木、石、板等 17 项显示")
	_expect(not _main._resource_nodes.auto_marked_ids("wood").is_empty() and not _main._resource_nodes.auto_marked_ids("stone").is_empty(), "新局自主发布木石采集机会")
	await _check_palette()
	_expect(not economy.validate_building_unlock(SAWMILL)["ok"] and not economy.validate_building_unlock(MINE)["ok"], "首次住宅完工前加工厂和矿井锁定")
	if not await _check_collection():
		await _close_world()
		_finish()
		return
	economy = _main._economy
	var residence := await _place(RESIDENCE, Vector2i(6, -4))
	_expect(not economy.validate_building_unlock(SAWMILL)["ok"], "仅放置住宅工地尚不解锁加工厂")
	if not await _build(residence, {"wood": 20}):
		await _close_world()
		_finish()
		return
	_expect(economy.validate_building_unlock(SAWMILL)["ok"] and not economy.validate_building_unlock(MINE)["ok"], "住宅首次完工解锁加工厂，矿井仍锁定")
	var house: Dictionary = economy.get_building_snapshot(residence)
	_expect(house["can_upgrade_by_town"] and house["upgrade_cost"] == {"wood": 20, "plank": 5}, "住宅首次升级已开放并需要 20 木 5 板")
	var sawmill := await _place(SAWMILL, Vector2i(6, 2))
	_expect(not economy.validate_building_unlock(MINE)["ok"], "仅放置加工厂工地尚不解锁矿井")
	if not await _build(sawmill, {"wood": 20, "stone": 10}):
		await _close_world()
		_finish()
		return
	_expect(economy.validate_building_unlock(MINE)["ok"], "加工厂首次完工解锁矿井")
	# 按本厂独立货仓（0/20）新规，无需另建大仓库，加工厂完工后工人到岗即可直接生产。
	if not await _wait(func(): return bool(economy.get_building_snapshot(sawmill)["is_operational"]), "工人自主到岗，加工厂本厂货仓就绪可生产"):
		await _close_world()
		_finish()
		return
	# 每个周期耗 2 木产 1 板写入本厂自带独立货仓 storage_inventory，再由工人自动运回广场。
	var before: Dictionary = economy.get_resource_flow_snapshot()
	for cycle in 10:
		if not await _wait(func(): return bool(economy.get_building_snapshot(sawmill).is_operational), "加工厂第 %d 批原料就绪" % (cycle + 1)):
			await _close_world()
			_finish()
			return
		var site: Dictionary = economy.get_building_snapshot(sawmill)
		var own_plank_before := _building_storage(sawmill, "plank")
		var plaza := _amount("plank")
		economy.run_production_tick()
		var after: Dictionary = economy.get_building_snapshot(sawmill)
		_expect(int(after.input_inventory.get("wood", 0)) == int(site.input_inventory.wood) - 2 and _building_storage(sawmill, "plank") == own_plank_before + 1 and int(after.output_inventory.get("plank", 0)) == 0 and _amount("plank") == plaza, "第 %d 批在厂内消耗 2 木、产出 1 板写入本厂独立货仓" % (cycle + 1))
	var flow: Dictionary = economy.get_resource_flow_snapshot()
	_expect(flow.wood.spent_total == before.wood.spent_total + 20 and flow.plank.gained_total == before.plank.gained_total + 10, "十个生产周期精确消耗 20 木、产出 10 板")
	if not await _wait(func(): return _amount("plank") == 10, "工人从加工厂本厂独立货仓取出十板，实际卸入广场"):
		await _close_world()
		_finish()
		return
	var mine := await _place(MINE, Vector2i(-11, -3))
	if not await _build(mine, {"stone": 20, "plank": 10}):
		await _close_world()
		_finish()
		return
	_expect(economy.get_building_snapshot(mine)["selected_production_id"] == "stone_mining", "矿井默认配方为石材")
	if not await _wait(func(): return bool(economy.get_building_snapshot(mine)["is_operational"]), "工人自主到达矿井岗位"):
		await _close_world()
		_finish()
		return
	for recipe in ["stone_mining", "iron_mining", "coal_mining"]:
		_main._select_building_for_inspection(mine)
		var selector := _main.hud._inspection_panel.find_child("ProductionSelector", true, false) as OptionButton
		if not _expect(is_instance_valid(selector) and selector.item_count == 3, "矿井详情提供石、铁、煤三项真实选择器"):
			break
		var selected := -1
		for index in selector.item_count:
			if selector.get_item_metadata(index) == recipe:
				selected = index
		if not _expect(selected >= 0, "详情选择器包含 %s" % recipe):
			continue
		if _capture:
			await _choose_mine_recipe(selector, selected)
		else:
			selector.select(selected)
			selector.item_selected.emit(selected)
		var state: Dictionary = economy.get_building_snapshot(mine)
		_expect(state["selected_production_id"] == recipe, "UI 信号驱动真实矿井配方 %s" % recipe)
		var prior_storage: Dictionary = economy.get_building_snapshot(mine).storage_inventory
		var plaza: Dictionary = economy.get_snapshot()
		var product: String = state.output_per_second.keys().front()
		var raw_before := _map_stock(product)
		var cargo_before := _cargo_total(product)
		economy.run_production_tick()
		var after_storage: Dictionary = economy.get_building_snapshot(mine).storage_inventory
		for resource in ["stone", "iron_ore", "coal"]:
			var output: int = int(state["output_per_second"].get(resource, 0))
			_expect(int(after_storage.get(resource, 0)) == int(prior_storage.get(resource, 0)) + output and int(economy.get_building_snapshot(mine).output_inventory.get(resource, 0)) == 0 and _amount(resource) == plaza[resource], "%s 周期精确核对 %s 产量写入本厂独立货仓" % [recipe, resource])
		# 矿产写入本厂独立货仓，联合地图、背包、广场与本厂货仓核对逐件守恒。
		var mined: int = state.output_per_second[product]
		_expect(_amount(product) + _cargo_total(product) + _building_storage(mine, product) == plaza[product] + cargo_before + int(prior_storage.get(product, 0)) + raw_before - _map_stock(product) + mined, "矿井入仓与同期采集逐件守恒 " + product)
	_expect(_top_right_signature() == top_right, "基础循环前后右上角面板结构与几何一致")
	if _capture:
		await _capture_recipe_list(mine)
	# 模拟时钟由夹具手动驱动，先让加工厂生产足够的下一批升级板材至本厂独立货仓（工人可自动回广场或直供住宅）。
	for cycle in 10:
		if not await _wait(func(): return economy.get_building_snapshot(sawmill).is_operational, "升级板材生产就绪"):
			await _close_world()
			_finish()
			return
		economy.run_production_tick()
	if not await _wait(func(): return _amount("wood") >= 20 and int(economy.get_total_stock().get("plank", 0)) >= 5, "工人采运足够的升级木材并备齐木板"):
		await _close_world()
		_finish()
		return
	_main._select_building_for_inspection(residence)
	await process_frame
	var upgrade := _main.hud._inspection_panel.find_child("Action_升级", true, false) as Button
	if _expect(is_instance_valid(upgrade) and not upgrade.disabled, "住宅详情提供可执行的正式升级按钮"):
		var upgrade_before: Dictionary = economy.get_resource_flow_snapshot()
		if _capture:
			_click_at(root, upgrade.get_global_rect().get_center())
		else:
			upgrade.pressed.emit()
		_expect(economy.get_building_snapshot(residence).upgrade_pending and economy.get_building_snapshot(residence).level == 1, "住宅详情动作只创建待运料的升级订单")
		await _wait(func(): return economy.get_building_snapshot(residence).level == 2, "升级木材和木板实际送到住宅后从 1 级升到 2 级")
		for resource in upgrade_before:
			_expect(economy.get_resource_flow_snapshot()[resource].spent_total == upgrade_before[resource].spent_total + int(house.upgrade_cost.get(resource, 0)), "住宅升级精确核对 %s，仅花费 20 木 5 板" % resource)
	var saved: Dictionary = economy.get_snapshot()
	_main._save_world_if_dirty()
	# 在隔离目录建立旧路径与旧槽副本，再通过新默认入口验证文件保留。
	var legacy_path: String = _main.LEGACY_SAVE_PATH
	var legacy_slot := "%s.slot-1.json" % legacy_path.get_basename()
	_expect(_main._registry.save_snapshot(legacy_path)["ok"], "隔离夹具生成可恢复的旧默认路径存档")
	_expect(_main._registry.save_snapshot(legacy_slot)["ok"], "隔离夹具生成旧路径手动槽")
	var legacy_bytes := FileAccess.get_file_as_bytes(legacy_path)
	var slot_bytes := FileAccess.get_file_as_bytes(legacy_slot)
	await _close_world()
	_main = _load_world()
	await process_frame
	_expect(_main.get_building_count() == 4, "读档恢复广场、住宅、加工厂与矿井")
	_expect(_main._economy.get_building_snapshot(residence)["level"] == 2, "读档保留住宅 2 级")
	_expect(_main._economy.get_building_snapshot(mine)["selected_production_id"] == "coal_mining", "读档保留 UI 最后选择的采煤配方")
	for resource in saved:
		_expect(_main._economy.get_snapshot().get(resource) == saved[resource], "读档精确保留 %s 余额" % resource)
	_expect(_main._economy.validate_building_unlock(SAWMILL)["ok"] and _main._economy.validate_building_unlock(MINE)["ok"], "读档保留首次完工前置进度")
	await _close_world()
	_main = MainScene.instantiate()
	root.add_child(_main)
	await process_frame
	_expect(_main.save_path == "user://foundation-town.json" and _main.get_building_count() == 1, "真实默认入口使用独立新档，仅创建任务广场")
	_expect(_amount("wood") == 0 and _amount("stone") == 0 and _amount("plank") == 0, "已有旧路径文件时新默认入口仍从零木石板开始")
	_expect(FileAccess.get_file_as_bytes(legacy_path) == legacy_bytes and FileAccess.get_file_as_bytes(legacy_slot) == slot_bytes, "新默认入口逐字节保留旧路径存档与手动槽")
	_expect(_main._read_save_slot(RegistryClass.new(), legacy_slot)["ok"], "旧路径手动槽通过真实槽校验")
	var slots: Array = _main.get_save_slots()
	_expect(slots[0]["exists"] and slots[0]["valid"], "新默认入口公开槽列表可见且识别旧槽")
	await _close_world()
	_main = _load_world(legacy_path)
	await process_frame
	_expect(_main.get_building_count() == 4 and _main._economy.get_building_snapshot(mine)["id"] == "underground_mine", "显式旧路径仍可恢复完整建筑及稳定矿井索引")
	await _close_world()
	_main = _load_world(_save_path + ".pine")
	await process_frame
	await _check_pine()
	await _close_world()
	_finish()


## 独立新镇只派一棵真实松树，避免其他采集点的木材抵消漏送。
func _check_pine() -> void:
	_main.handle_ui_action("toggle_auto_gather", {"enabled": false})
	var manager: Node = _main._worker_manager
	var nearest := INF
	var target := {}
	for element in _main.get_decoration_snapshot():
		if not element.asset_id.ends_with("/item-002.png") or element.footprint != [1, 1]:
			continue
		var node: Dictionary = _main.get_resource_node(element.id)
		var cell: Vector2i = node.cell
		var distance: float = cell.distance_to(_main._town_square_center_cell())
		if distance < nearest and manager.is_walkable_cell(cell + Vector2i.LEFT) and manager.is_walkable_cell(cell + Vector2i.RIGHT):
			nearest = distance
			target = node
	if not _expect(not target.is_empty() and target.remaining > 0, "选到左右两侧有干地的 1×1 松树"):
		return
	var pine: Vector2i = target.cell
	var path: Array = manager._find_route(pine + Vector2i.LEFT, pine + Vector2i.RIGHT)
	_expect(_main.grid.is_resource_cell(pine) and not manager.is_walkable_cell(pine) and path.size() > 3
		and pine not in path and path.back() == pine + Vector2i.RIGHT, "工人路线从另一侧绕过松树 %s" % pine)
	_expect(not _main._road_network.place_road(pine) and not _main._road_network.has_road(pine), "资源占格拒绝直接铺路")
	if not _expect(_main.toggle_resource_collection(target.id), "关闭自动采集仍可指定松树"):
		return
	if not await _wait(func(): return _amount("wood") == target.remaining, "松树采尽并全部实送广场"):
		return
	_expect(_cargo_total("wood") == 0 and _main.get_resource_node(target.id).is_empty()
		and manager.is_walkable_cell(pine) and _main._road_network.place_road(pine), "采尽无在途残留且原占格恢复通行和铺路")


func _load_world(path: String = "") -> Node:
	var main := MainScene.instantiate()
	main.save_path = _save_path if path.is_empty() else path
	main.generation_seed = 23
	root.add_child(main)
	main._worker_manager.set_dispatch_seed(23)
	if _capture:
		# 可见采图允许 UI 接收事件，业务时钟仍只由本脚本推进。
		main.process_mode = Node.PROCESS_MODE_ALWAYS
		main.set_process(false)
		main._worker_manager.set_process(false)
		main._economy.set_process(false)
		main._economy._timer.stop()
	return main


func _check_collection() -> bool:
	# 启动即有自主标记；玩家可额外标记同一资源种类的第二个真实点。
	var anchor: Vector2i = _main._town_square_center_cell()
	var manual_id := ""
	var nearest := 2147483647
	var initial := {"wood": 0, "stone": 0}
	for element in _main.get_decoration_snapshot():
		var node: Dictionary = _main.get_resource_node(element.id)
		if node.get("resource_key") not in initial:
			continue
		initial[node.resource_key] += int(node.remaining)
		var distance := anchor.distance_squared_to(node.cell)
		if node.resource_key == "wood" and not node.marked and distance < nearest:
			nearest = distance
			manual_id = node.id
	if not _expect(not manual_id.is_empty() and _main.toggle_resource_collection(manual_id) and not _main.get_resource_node(manual_id).automatic, "额外手动标记树木并保留自主采集"):
		return false
	if _capture:
		_main._selected_resource_element_id = manual_id
		_main._refresh_selected_resource_inspection()
		_main.hud.open_inspection()
		await _capture_gathering()
	if not await _wait(func(): return _cargo_total("wood") > 0, "工人到达木材点，首件木材进入背包"):
		return false
	var carried := _cargo_total("wood")
	var square := _amount("wood")
	var remaining := _map_stock("wood")
	_expect(square == 0 and remaining + carried == initial.wood, "首批在途木材只从地图转入背包")
	_main._save_world_if_dirty()
	await _close_world()
	_main = _load_world()
	await process_frame
	_expect(_amount("wood") == square and _cargo_total("wood") == carried and _map_stock("wood") == remaining, "读档保留在途木材和点位余量，尚未入仓")
	if not await _wait(func(): return _amount("wood") >= 40 and _amount("stone") >= 30, "自主与手动采集经真实运输向广场交付木石"):
		return false
	for key in initial:
		_expect(_map_stock(key) + _cargo_total(key) + _amount(key) == initial[key], "地图、背包与广场精确守恒 " + key)
	return true


func _map_stock(resource: String) -> int:
	var total := 0
	for element in _main.get_decoration_snapshot():
		var meta: Dictionary = element.metadata
		if meta.get("resource_key") == resource:
			total += int(meta.resource_remaining)
	return total


func _cargo_total(resource: String) -> int:
	var amount := 0
	for id in _main._worker_manager.get_worker_ids():
		amount += int(_main._worker_manager.get_worker_snapshot(id, false)["cargo"].get(resource, 0))
	return amount


func _amount(resource: String) -> int:
	return int(_main._economy.get_snapshot().get(resource, 0))


func _building_storage(building_id: int, resource: String) -> int:
	return int(_main._economy.get_building_snapshot(building_id).get("storage_inventory", {}).get(resource, 0))


func _place(index: int, origin: Vector2i) -> int:
	var before: Dictionary = _main._economy.get_snapshot()
	var footprint: Vector2i = _main.BUILDING_FOOTPRINTS[index]
	var pointer := origin + Vector2i(floori(footprint.x * 0.5), floori(footprint.y * 0.5))
	var tab_key := "base" if index == RESIDENCE else ("storage" if index == WAREHOUSE else "production")
	if not await _press_build_tab(tab_key):
		return -1
	# 切页可能自动选中第一项，退出预览后才能独立验证卡片触发建造。
	_main._exit_build_mode()
	var card := _main.item_bar.get_node_or_null("BuildCard_%d" % index) as Button
	if not _expect(is_instance_valid(card) and card.is_visible_in_tree() and not card.disabled, "所属页签显示可选建筑卡片 %d" % index):
		return -1
	if _capture and index == MINE:
		await _capture_cost_panel(card)
	await _press_build_button(card)
	if not _expect(_main._preview_enabled and _main._selected_index == index, "实际建造卡片 %d 进入对应预览" % index):
		return -1
	_main._place_selected(_main.camera.world_to_screen(_main.grid.cell_to_world_center(pointer)))
	var id: int = _main._selected_placed_id
	_expect(id > 0 and _main.grid.get_placement(id).get("origin") == origin, "通过真实放置动作登记建筑 %d" % index)
	_expect(_main._economy.get_snapshot() == before, "建筑 %d 放置时不提前扣料或凭空采集" % index)
	return id


func _build(id: int, cost: Dictionary) -> bool:
	if id <= 0:
		return false
	var before: Dictionary = _main._economy.get_resource_flow_snapshot()
	_expect(_main._economy.get_building_snapshot(id).get("build_cost") == cost, "工地 %d 使用已约定建造成本 %s" % [id, cost])
	if not await _wait(func(): return not _main._economy.get_building_snapshot(id).get("is_constructing", true), "工地 %d 经真实工人收料、交付与施工完工" % id):
		printerr("construction=%s workers=%s" % [_main.get_construction_status(id), _main.get_worker_monitor_rows()])
		return false
	# 同期采集、搬运不属于支出；只计现场完工时的一次材料消耗。
	var flow: Dictionary = _main._economy.get_resource_flow_snapshot()
	for resource in before:
		_expect(flow[resource].spent_total == before[resource].spent_total + cost.get(resource, 0), "工地 %d 精确核对 %s 消耗" % [id, resource])
	return true


func _wait(predicate: Callable, contract: String) -> bool:
	for step in MAX_STEPS:
		if predicate.call():
			return _expect(true, contract)
		_main._worker_manager._process(STEP)
		if step % 50 == 0:
			await process_frame
	printerr("bounded wait: resources=%s workers=%s" % [_main._economy.get_snapshot(), _main.get_worker_monitor_rows()])
	return _expect(false, "%s，达到 %d 个工人 tick 的边界" % [contract, MAX_STEPS])


func _check_palette() -> void:
	var visible_categories: Array[String] = []
	for tab in _main.hud._build_tabs.get_node("BuildTabRail").get_children():
		if tab is Button and tab.is_visible_in_tree():
			visible_categories.append(str(tab.get_meta("build_category", "")))
	# 适配 4 页签建造栏（含独立货仓所属「存储」页签）。
	_expect(visible_categories == ["base", "production", "storage", "trade"], "建造栏显示基础、生产、存储、贸易四个页签，实际 %s" % [visible_categories])
	if not await _press_build_tab("base"):
		return
	var base := _visible_build_cards()
	_expect(base == [RESIDENCE, 2], "基础页显示居民房和厨房")
	if not await _press_build_tab("production"):
		return
	var production := _visible_build_cards()
	_expect(production == [SAWMILL, MINE, 1, 17, 14, 16], "生产页显示六种生产建筑")
	if not await _press_build_tab("storage"):
		return
	_expect(_visible_build_cards() == [WAREHOUSE], "存储页显示独立仓库")
	if not await _press_build_tab("trade"):
		return
	_expect(_visible_build_cards() == [15], "贸易页仅显示市场")
	await _press_build_tab("base")
	_main._exit_build_mode()
	_expect(_main._active_build_category == "基础" and not _main._preview_enabled, "切回基础页并恢复浏览状态")


func _visible_build_cards() -> Array[int]:
	var visible_indices: Array[int] = []
	for card in _main._card_buttons:
		if card.is_visible_in_tree():
			visible_indices.append(int(card.get_meta("definition_index")))
	return visible_indices


func _press_build_tab(action: String) -> bool:
	var tab := _main.hud._build_tabs.get_node_or_null("BuildTabRail/BuildTab_%s" % action) as Button
	if not _expect(is_instance_valid(tab) and tab.is_visible_in_tree() and not tab.disabled, "真实建造页签 %s 可用" % action):
		return false
	await _press_build_button(tab)
	var category: String = {"base":"基础", "production":"生产", "storage":"存储", "trade":"贸易"}[action]
	return _expect(_main.hud._selected_build_tab == tab and _main._active_build_category == category, "真实切页入口激活「%s」" % category)


func _press_build_button(button: Button) -> void:
	if _capture:
		await process_frame
		_click_at(root, button.get_global_rect().get_center())
		await process_frame
	else:
		button.pressed.emit()


func _top_right_signature() -> Dictionary:
	var result := {}
	for name in ["Minimap", "WorkerMonitor", "TopResourceBoard"]:
		var panel := _main.hud.get_node_or_null(name) as Control
		if is_instance_valid(panel):
			result[name] = {"position": panel.position, "size": panel.size, "script": panel.get_script(), "children": panel.get_child_count()}
	if result.size() != 3:
		return {}
	var resources: Array = []
	for key in _main.hud._resource_bars:
		var bar = _main.hud._resource_bars[key]
		resources.append({"key": key, "name": bar.name, "icon": bar._icon.texture.resource_path, "size": bar.size, "position": bar.position})
	result["resource_cells"] = resources
	return result


func _check_legacy_economy() -> void:
	# 独立旧档夹具只验证历史索引和缺失新字段的迁移，不参与基础流程资源获取。
	var legacy := EconomyClass.new()
	root.add_child(legacy)
	legacy.place_starter_building(901, 1)
	legacy.place_starter_building(902, MINE)
	var old_state: Dictionary = legacy.export_state()
	old_state["resources"].erase("plank")
	old_state["resources"]["wood"] = 37
	old_state["resources"]["stone"] = 11
	old_state.erase("completed_building_ids")
	old_state.erase("first_built_ids")
	old_state["buildings"]["902"]["selected_production_id"] = "copper_mining"
	_expect(legacy.import_state(old_state)["ok"], "含历史矿种与旧字段的经济快照可导入")
	_expect(legacy.get_building_snapshot(901)["id"] == "farm" and legacy.get_building_snapshot(902)["id"] == "underground_mine", "旧档建筑索引恢复农场和矿井")
	_expect(legacy.get_snapshot()["wood"] == 37 and legacy.get_snapshot()["stone"] == 11, "旧档已有木材、石材余额原值保留")
	_expect(legacy.get_snapshot().has("plank") and legacy.get_snapshot()["plank"] == 0, "旧档缺失板材字段时补为零")
	_expect(legacy.get_building_snapshot(902)["selected_production_id"] == "stone_mining", "旧铜矿配方显式迁移为默认石材配方")
	legacy.queue_free()


func _capture_gathering() -> void:
	var panel: Control = _main.hud._inspection_panel
	var deadline := Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		# 抽屉提前入屏也要等动画结束，录到完整的标题、库存和操作区。
		var tween: Tween = panel._drawer_tween
		var rect := panel.get_global_rect()
		if (tween == null or not tween.is_running()) and panel.is_visible_in_tree() and rect.has_area() and root.get_visible_rect().encloses(rect):
			_expect(true, "采集详情抽屉动画结束，完整位于视口内")
			await _capture_frame("foundation-gathering.png")
			return
	_expect(false, "采集详情抽屉未完整入屏：面板 %s，视口 %s" % [panel.get_global_rect(), root.get_visible_rect()])


func _capture_cost_panel(card: Button) -> void:
	await process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = card.get_global_rect().get_center()
	motion.global_position = motion.position
	root.push_input(motion, true)
	await process_frame
	await process_frame
	_expect(_main.hud._build_card_tooltip.visible, "真实卡片 rect 悬浮展开矿井木板成本提示")
	await _capture_frame("foundation-plank-cost.png")


func _capture_recipe_list(mine: int) -> void:
	_main._exit_build_mode()
	_main._select_building_for_inspection(mine)
	var selector := _main.hud._inspection_panel.find_child("ProductionSelector", true, false) as OptionButton
	var popup := await _open_mine_popup(selector, "真实控件 rect 点击展开石铁煤列表")
	if popup == null:
		return
	if _expect(selector.get_item_metadata(selector.selected) == "coal_mining", "矿种列表采图时当前选中煤矿"):
		await _capture_frame("foundation-mine-recipes.png")
	popup.hide()


func _open_mine_popup(selector: OptionButton, contract: String) -> PopupMenu:
	# 详情和容器重排是延迟执行的，矩形连续两帧稳定后再命中控件。
	var previous := Rect2()
	for _frame in 12:
		await process_frame
		if not is_instance_valid(selector) or not selector.is_visible_in_tree():
			break
		var rect := selector.get_global_rect()
		if rect == previous and rect.has_area() and root.get_visible_rect().has_point(rect.get_center()):
			_click_at(root, rect.get_center())
			for _gui_frame in 2:
				await process_frame
			if not is_instance_valid(selector) or not selector.is_inside_tree():
				break
			var popup := selector.get_popup()
			if _expect(popup.visible and popup.is_embedded() and popup.get_item_count() == 3, contract):
				return popup
			return null
		previous = rect
	_expect(false, "%s：矿种控件未获得稳定可见的矩形" % contract)
	return null


func _choose_mine_recipe(selector: OptionButton, selected: int) -> void:
	var popup := await _open_mine_popup(selector, "点击真实矿种控件后菜单可交互")
	if popup == null:
		return
	var committed: Array[int] = []
	popup.index_pressed.connect(func(index: int) -> void: committed.append(index), CONNECT_ONE_SHOT)
	# 根窗口会把按键转发至嵌入的 PopupMenu；同帧导航和确认避免鼠标重置行焦点。
	for _step in popup.get_item_count():
		if popup.get_focused_item() == selected:
			break
		_press_window_key(KEY_DOWN)
	var focused := popup.get_focused_item()
	if _expect(focused == selected, "嵌入菜单按键聚焦矿种行 %d（实际 %d）" % [selected, focused]):
		_press_window_key(KEY_ENTER)
		await process_frame
	_expect(committed == [selected], "嵌入菜单实际提交矿种行 %d" % selected)
	if is_instance_valid(popup) and popup.visible:
		popup.hide()


func _click_at(viewport: Viewport, point: Vector2) -> void:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		viewport.push_input(click, true)


func _press_window_key(keycode: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.pressed = pressed
		root.push_input(key, true)


func _capture_frame(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "res://artifacts/screenshots/" + filename
	var image := root.get_texture().get_image()
	_expect(image.save_png(path) == OK, "真实视口截图 %s (%d×%d)" % [path, image.get_width(), image.get_height()])


func _close_world() -> void:
	_main.queue_free()
	await process_frame
	await process_frame
	_main = null


func _expect(condition: bool, contract: String) -> bool:
	if condition:
		print("PASS: %s" % contract)
	else:
		_failures += 1
		printerr("FAIL: %s" % contract)
	return condition


func _finish() -> void:
	print("smoke_foundation_loop: failures=%d save=%s" % [_failures, ProjectSettings.globalize_path(_save_path)])
	quit(0 if _failures == 0 else 1)
