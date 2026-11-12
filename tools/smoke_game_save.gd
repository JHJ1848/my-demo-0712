extends SceneTree

## 存档机制 + 游戏初始化验收：
## 复跑前先隔离 user://，见 docs/memory/validation-tools.md。
## 覆盖：新开局落盘 → 施工/升级/存库存/修路 → 销毁场景 → 重实例化 →
## 断言建筑位置/等级/库存、资源余额、装饰、道路、工人全部恢复一致。
const MainScene := preload("res://src/main.tscn")
const EconomyClass := preload("res://src/economy/economy.gd")
const AnimatedBuildingSprite := preload("res://src/world/animated_building_sprite.gd")
const FARM_ORIGIN := Vector2i(-20, 0)
const WAREHOUSE_ORIGIN := Vector2i(0, -20)
const ROAD_CELLS := [Vector2i(8, 2), Vector2i(9, 2)]

var _save_path := "user://smoke-game-save-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _failures := 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	paused = true # 只推进本用例所需的施工，避免生产和派遣时钟改变快照。
	var main := _load_world()
	await process_frame
	_expect(main.get_building_count() == 1, "新开局只有开局广场，实际 %d" % main.get_building_count())
	_expect(main._worker_manager.get_worker_count() == 10, "新开局生成 10 名工人")
	_expect(main.get_road_count() == 0, "新开局没有道路，实际 %d" % main.get_road_count())
	_expect(FileAccess.file_exists(_save_path), "新开局已写入测试存档")

	# 夹具补足建材，随后走取料、交付与完工入口，省去等待工人寻路。
	main._economy.refund({"wood": 1000})
	var farm_id := _place_building(main, 1, FARM_ORIGIN)
	var warehouse_id := _place_building(main, 5, WAREHOUSE_ORIGIN)
	if not _expect(farm_id > 0 and warehouse_id > 0 and main.get_building_count() == 3, "放置农场和仓库后共有三座建筑"):
		main.free()
		_finish()
		return
	var resources_before: Dictionary = main._economy.get_snapshot()
	var farm: Dictionary = main._economy.get_building_snapshot(farm_id)
	var warehouse: Dictionary = main._economy.get_building_snapshot(warehouse_id)
	if not _finish_construction(main, farm_id) or not _finish_construction(main, warehouse_id):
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
	_expect(main._economy.get_building_snapshot(farm_id)["level"] == 2, "农场升级到 2 级")
	_expect(main._economy.deposit_storage(warehouse_id, "wood", 10)["ok"], "向仓库成功存入 10 木材")
	# 手工修两格道路，验证道路持久化。
	for cell in ROAD_CELLS:
		if _expect(main._road_network.place_road(cell), "铺设测试道路 %s" % cell):
			main._on_worker_road_built(cell)
	var expected_resources := resources_before.duplicate()
	for cost: Dictionary in [farm["cost"], warehouse["cost"], farm["upgrade_cost"], {"wood": 10}]:
		for resource in cost:
			expected_resources[resource] -= cost[resource]
	var saved_resources: Dictionary = main._economy.get_snapshot()
	_expect(saved_resources == expected_resources, "建材、升级与入库精确扣账，期望 %s，实际 %s" % [expected_resources, saved_resources])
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
	_expect(reloaded.get_road_count() == 2, "恢复后道路为 2，实际 %d" % reloaded.get_road_count())
	for cell in ROAD_CELLS:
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
	_expect(restored_farm.get("assigned_workers") == 1, "完工农场恢复后自动派工 1 人")
	# 继续游戏：恢复后的世界仍可正常放置新建筑。
	var residence_id := _place_building(reloaded, 0, Vector2i(20, 0))
	_expect(residence_id > 0 and reloaded.get_building_count() == 4, "恢复后可继续放置居民房")
	reloaded.free()
	_finish()


func _load_world() -> Node:
	var main := MainScene.instantiate()
	main.save_path = _save_path
	main.generation_seed = 1
	root.add_child(main)
	main._auto_gather.set_enabled(false)
	return main


func _place_building(main, definition_index: int, origin: Vector2i) -> int:
	var footprint: Vector2i = main.BUILDING_FOOTPRINTS[definition_index]
	var pointer_cell := origin + Vector2i(floori(footprint.x * 0.5), floori(footprint.y * 0.5))
	main._select_building(definition_index)
	main._place_selected(main.camera.world_to_screen(main.grid.cell_to_world_center(pointer_cell)))
	var placement_id: int = main._selected_placed_id
	return placement_id if main.grid.get_placement(placement_id).get("origin") == origin else -1


func _finish_construction(main, placement_id: int) -> bool:
	var status: Dictionary = main.get_construction_status(placement_id)
	var materials: Dictionary = status.get("materials_needed", {})
	var cargo: Dictionary = main.pickup_construction_material(placement_id, int(materials.get("wood", 0)))
	if not _expect(not cargo.is_empty() and cargo == materials, "工地 %d 已从账本取齐所需木材" % placement_id):
		return false
	main.deliver_construction_material(placement_id, cargo)
	var sprite: AnimatedBuildingSprite = main._placed_buildings[placement_id]
	var finished: bool = main.advance_building_construction(placement_id, sprite.total_frames * sprite.frame_duration)
	return _expect(finished and main.get_construction_status(placement_id).is_empty(), "工地 %d 已交料并完工" % placement_id)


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
