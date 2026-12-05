extends SceneTree

## 存档机制 + 游戏初始化验收：
## 复跑前先隔离 user://，见 docs/memory/validation-tools.md。
## 覆盖：新开局落盘 → 施工/升级/存库存/修路 → 销毁场景 → 重实例化 →
## 断言建筑位置/等级/库存、资源余额、装饰、道路、工人全部恢复一致。
const MainScene := preload("res://src/main.tscn")
const EconomyClass := preload("res://src/economy/economy.gd")
const FARM_ORIGIN := Vector2i(-20, 0)
const WAREHOUSE_ORIGIN := Vector2i(0, -20)
const ROAD_CELLS := [Vector2i(8, 2), Vector2i(9, 2)]

class SilentBackgroundMusic extends "res://src/audio/background_music.gd":
	func _play_random_track() -> void:
		pass


## 读槽会替换整个 Main。新场景入树时保留音乐控件接口，逻辑测试不启动 MP3 播放。
static func silence_fixture_music(node: Node) -> void:
	if node.get_script() == preload("res://src/audio/background_music.gd"):
		node.set_script(SilentBackgroundMusic)


var _save_path := "user://smoke-game-save-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _failures := 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	node_added.connect(silence_fixture_music)
	paused = true # 只推进本用例所需的施工，避免生产和派遣时钟改变快照。
	var main := _load_world()
	await process_frame
	_expect(main.get_building_count() == 1, "新开局只有开局广场，实际 %d" % main.get_building_count())
	_expect(main._worker_manager.get_worker_count() == 10, "新开局生成 10 名工人")
	_expect(main.get_road_count() == 0, "新开局没有道路，实际 %d" % main.get_road_count())
	_expect(FileAccess.file_exists(_save_path), "新开局已写入测试存档")

	# 旧建筑已退出新局托盘，先生成两处旧工地，再从磁盘恢复并走正式施工。
	var farm_id := 41
	var warehouse_id := 42
	add_legacy_site(main, farm_id, 1, FARM_ORIGIN, true)
	add_legacy_site(main, warehouse_id, 5, WAREHOUSE_ORIGIN, true)
	main.free()
	main = _load_world()
	await process_frame
	_expect(main.get_building_count() == 3, "旧档恢复农场、仓库工地与广场")
	main._economy.refund({"wood": 1000})
	var opening: Dictionary = main._economy.get_total_stock()
	var flow_before: Dictionary = main._economy.get_resource_flow_snapshot()
	var farm: Dictionary = main._economy.get_building_snapshot(farm_id)
	var warehouse: Dictionary = main._economy.get_building_snapshot(warehouse_id)
	# 首次移动前登记两格道路；工人随后踩出的道路也必须逐格保存。
	for cell in ROAD_CELLS:
		if _expect(main._road_network.place_road(cell), "铺设测试道路 %s" % cell):
			main._on_worker_road_built(cell)
	_expect(main.get_construction_status(farm_id).materials_needed == farm.build_cost and main.get_construction_status(warehouse_id).materials_needed == warehouse.build_cost, "旧工地发布完整的建材需求")
	if not _expect(step_until(main, func(): return main.get_construction_status(farm_id).is_empty() and main.get_construction_status(warehouse_id).is_empty()), "两处旧工地经工人分批运料后完工"):
		main.free()
		_finish()
		return

	# 建筑升至 2 级需要小镇 Lv.4，使用正常经验入口满足门槛。
	var upgrade_exp := 0
	for town_level in range(1, 4):
		upgrade_exp += int(EconomyClass.TOWN_LEVEL_EXP_THRESHOLDS[town_level])
	main._economy.add_town_exp(upgrade_exp, "smoke_game_save")
	main._selected_placed_id = farm_id
	main._upgrade_selected_building()
	_expect(main._economy.get_building_snapshot(farm_id)["upgrade_pending"], "农场升级创建运料订单")
	_expect(step_until(main, func(): return main._economy.get_building_snapshot(farm_id).level == 2), "升级木材到达后农场升至 2 级")
	_expect(main._economy.deposit_storage(warehouse_id, "wood", 10)["ok"], "仓库登记 10 木材的补货订单")
	_expect(step_until(main, func(): return main._economy.get_building_snapshot(warehouse_id).storage_inventory.get("wood", 0) == 10), "工人实际运到分仓后出现 10 木材")
	var saved_resources: Dictionary = main._economy.get_snapshot()
	var total: Dictionary = main._economy.get_total_stock()
	var flow: Dictionary = main._economy.get_resource_flow_snapshot()
	for resource in opening:
		var spent := 0
		for cost: Dictionary in [farm.build_cost, warehouse.build_cost, farm.upgrade_cost]:
			spent += int(cost.get(resource, 0))
		var gained := int(flow[resource].gained_total) - int(flow_before[resource].gained_total)
		_expect(int(flow[resource].spent_total) - int(flow_before[resource].spent_total) == spent and total[resource] == opening[resource] + gained - spent, "施工、升级、存仓及同期采集精确守恒 " + resource)
	var saved_roads: Array = main._registry.elements_by_kind("road", main.SCENARIO_ID)
	var saved_worker_ids: Array = main._worker_manager.get_worker_ids()
	saved_worker_ids.sort()
	var saved_decorations: Array = main.get_decoration_snapshot()
	main._save_world_if_dirty()

	main.queue_free()
	await process_frame

	# 重实例化：整世界必须按注册表记录重建。
	var reloaded := _load_world()
	await process_frame
	_expect(reloaded.get_building_count() == 3, "恢复后建筑数为 3，实际 %d" % reloaded.get_building_count())
	var restored_worker_ids: Array = reloaded._worker_manager.get_worker_ids()
	restored_worker_ids.sort()
	# 缺失工人表时会重建默认 ID，额外检查读出的存档确实包含这些工人。
	var restored_meta: Dictionary = reloaded._registry.get_element(reloaded._game_meta_slot())
	var persisted_worker_ids: Array = restored_meta.get("metadata", {}).get("workers", {}).keys()
	persisted_worker_ids.sort()
	_expect(persisted_worker_ids == saved_worker_ids and restored_worker_ids == saved_worker_ids, "存档和恢复后的工人 ID 集合均与保存前一致")
	_expect(reloaded.get_road_count() == saved_roads.size(), "恢复全部 %d 格道路" % saved_roads.size())
	for road in saved_roads:
		var cell := Vector2i(road.cell[0], road.cell[1])
		_expect(reloaded._road_network.has_road(cell), "道路恢复到原格 %s" % cell)
	var reloaded_decorations: Array = reloaded.get_decoration_snapshot()
	# 按 id 对齐逐条比对（仅 id/位置/贴图；资源标记与存量是运行时采集状态，可能已变化）。
	var reloaded_by_id := {}
	for element in reloaded_decorations:
		reloaded_by_id[element["id"]] = element
	var decoration_diffs := 0
	for element in saved_decorations:
		var other: Dictionary = reloaded_by_id.get(element["id"], {})
		var first_cell: Array = element["cell"]
		var other_cell: Array = other.get("cell", [])
		var same_cell := other_cell.size() == 2 and int(first_cell[0]) == int(other_cell[0]) and int(first_cell[1]) == int(other_cell[1])
		if not same_cell or element["asset_id"] != other.get("asset_id", ""):
			decoration_diffs += 1
	_expect(decoration_diffs == 0 and reloaded_decorations.size() == saved_decorations.size(), "装饰位置/贴图恢复一致（diffs=%d）" % decoration_diffs)
	var restored_resources: Dictionary = reloaded._economy.get_snapshot()
	_expect(restored_resources.size() == saved_resources.size(), "资源键数量与保存时一致，期望 %d，实际 %d" % [saved_resources.size(), restored_resources.size()])
	# JSON 将数字读为 float，逐项比较数值以保留精确余额校验。
	for resource in saved_resources:
		var expected: Variant = saved_resources[resource]
		var actual: Variant = restored_resources.get(resource)
		var matches: bool = typeof(actual) in [TYPE_INT, TYPE_FLOAT] and actual == expected
		_expect(matches, "资源 %s 余额与保存时一致，期望 %s (%s)，实际 %s (%s)" % [resource, expected, type_string(typeof(expected)), actual, type_string(typeof(actual))])
	_expect(reloaded.grid.get_placement(farm_id).get("origin") == FARM_ORIGIN and reloaded.grid.get_placement(warehouse_id).get("origin") == WAREHOUSE_ORIGIN, "农场和仓库恢复原位置与 ID")
	# 读档已重新派工。只发布在岗快照，保持工人模拟暂停。
	reloaded._worker_manager._sync_all_worksite_presence()
	var restored_farm: Dictionary = reloaded._economy.get_building_snapshot(farm_id)
	var restored_warehouse: Dictionary = reloaded._economy.get_building_snapshot(warehouse_id)
	_expect(restored_farm.get("level") == 2 and restored_farm.get("is_constructing") == false, "农场恢复 2 级和完工状态")
	_expect(restored_warehouse.get("storage_inventory", {}).get("wood") == 10, "仓库库存恢复为 10 木材")
	_expect(reloaded._economy.get_housing_capacity() == 10, "恢复后广场提供 10 个住宿位")
	_expect(step_until(reloaded, func(): return reloaded._economy.get_building_snapshot(farm_id).present_workers == 1), "完工农场恢复后自动派工 1 人")
	# 继续游戏：恢复后的世界仍可正常放置新建筑。
	var residence_id := _place_building(reloaded, 0, Vector2i(20, 0))
	_expect(residence_id > 0 and reloaded.get_building_count() == 4, "恢复后可继续放置居民房")
	# 场景树仍暂停，只让末次放置的音效播完再释放场景。
	var commit_sound: AudioStreamPlayer = reloaded.get_node("UiSoundEffects/BuildingCommit")
	commit_sound.process_mode = Node.PROCESS_MODE_ALWAYS
	if commit_sound.playing:
		await commit_sound.finished
	reloaded.queue_free()
	await process_frame
	_finish()


func _load_world() -> Node:
	var main := MainScene.instantiate()
	main.save_path = _save_path
	main.generation_seed = 1
	root.add_child(main)
	main._worker_manager.set_dispatch_seed(41)
	return main


## 登记历史建筑元素，交给 Main 在下一次正式读档时重建工地、工位及经济状态。
static func add_legacy_site(main: Node, id: int, index: int, origin: Vector2i, constructing: bool = false) -> void:
	var save_id: String = main._register_player_building(id, origin, main.BUILDING_FOOTPRINTS[index], index)
	var metadata: Dictionary = main._registry.get_element(save_id).metadata.duplicate()
	metadata["is_constructing"] = constructing
	main._registry.update(save_id, {"metadata": metadata})


## 保留真实寻路、取货、卸货和派工，仅由场景测试控制经过的模拟时间。
static func step_until(main: Node, condition: Callable, limit: int = 1200) -> bool:
	for step in limit:
		if condition.call():
			return true
		main._worker_manager._process(0.2)
	return condition.call()


func _place_building(main, definition_index: int, origin: Vector2i) -> int:
	var footprint: Vector2i = main.BUILDING_FOOTPRINTS[definition_index]
	var pointer_cell := origin + Vector2i(floori(footprint.x * 0.5), floori(footprint.y * 0.5))
	main._select_building(definition_index)
	main._place_selected(main.camera.world_to_screen(main.grid.cell_to_world_center(pointer_cell)))
	var placement_id: int = main._selected_placed_id
	return placement_id if main.grid.get_placement(placement_id).get("origin") == origin else -1


func _finish() -> void:
	if _failures == 0:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_save_path))
		print("smoke_game_save: all checks passed")
	else:
		printerr("smoke_game_save: %d check(s) failed, save: %s" % [_failures, _save_path])
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
	return condition
