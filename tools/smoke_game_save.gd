extends SceneTree

## 存档机制 + 游戏初始化验收（headless 自包含）：
##   godot --headless --path . --script tools/smoke_game_save.gd
## 覆盖：新开局落盘 → 放建筑/升级/存库存/修路 → 销毁场景 → 重实例化 →
## 断言建筑位置/等级/库存、资源余额、装饰、道路、工人全部恢复一致。
const MainScene := preload("res://src/main.tscn")
const SMOKE_SAVE_PATH := "user://smoke-game-save.json"

var _failures := 0


func _initialize() -> void:
	_run_checks()


func _run_checks() -> void:
	_delete_smoke_save()
	var main := MainScene.instantiate()
	main.save_path = SMOKE_SAVE_PATH
	root.add_child(main)
	await process_frame
	# 新开局：只有广场 + 5 工人，装饰为新生成。
	_expect(main.get_building_count() == 1, "新开局只有开局广场，实际 %d" % main.get_building_count())
	_expect(main.get_role_count() == 5, "新开局生成 5 名工人，实际 %d" % main.get_role_count())
	_expect(main.get_road_count() == 0, "新开局没有道路，实际 %d" % main.get_road_count())
	var decoration_json := JSON.stringify(main.get_decoration_snapshot())
	var wood_before: int = main._economy.get_snapshot()["wood"]

	# 放置一座农场（生产类，带工位）与一座仓库（存储类）。
	main._select_building(1) # 农场
	main._place_selected(Vector2(300, 140))
	main._select_building(5) # 仓库
	main._place_selected(Vector2(500, 400))
	_expect(main.get_building_count() == 3, "放置两座建筑后总数为 3，实际 %d" % main.get_building_count())
	var placed_ids: Array = main._placed_buildings.keys()
	placed_ids.sort()
	var farm_id: int = placed_ids[1]
	var warehouse_id: int = placed_ids[2]
	# 升级农场并往仓库存 10 木材。
	main._selected_placed_id = farm_id
	main._upgrade_selected_building()
	_expect(main._economy.get_building_snapshot(farm_id)["level"] == 2, "农场升级到 2 级")
	main._economy.deposit_storage(warehouse_id, "wood", 10)
	# 手工修两格道路，验证道路持久化。
	main._road_network.place_road(Vector2i(8, 2))
	main._road_network.place_road(Vector2i(9, 2))
	main._on_worker_road_built(Vector2i(8, 2))
	main._on_worker_road_built(Vector2i(9, 2))
	# 资源变化（生产 tick 之外的部分）即时进元数据槽。
	main._mark_game_meta_dirty()
	main._save_world_if_dirty()
	var wood_after: int = main._economy.get_snapshot()["wood"]
	_expect(wood_after < wood_before, "建造+升级后木材减少（%d → %d）" % [wood_before, wood_after])

	main.queue_free()
	await process_frame

	# 重实例化：整世界必须按注册表记录重建。
	var reloaded := MainScene.instantiate()
	reloaded.save_path = SMOKE_SAVE_PATH
	root.add_child(reloaded)
	await process_frame
	_expect(reloaded.get_building_count() == 3, "恢复后建筑数为 3，实际 %d" % reloaded.get_building_count())
	_expect(reloaded.get_role_count() == 5, "恢复后工人为 5，实际 %d" % reloaded.get_role_count())
	_expect(reloaded.get_road_count() == 2, "恢复后道路为 2，实际 %d" % reloaded.get_road_count())
	var reloaded_decorations: Array = reloaded.get_decoration_snapshot()
	var first_decorations: Array = JSON.parse_string(decoration_json)
	# 按 id 对齐逐条比对（仅 id/位置/贴图；资源标记与存量是运行时采集状态，可能已变化）。
	var reloaded_by_id := {}
	for element in reloaded_decorations:
		reloaded_by_id[element["id"]] = element
	var decoration_diffs := 0
	for element in first_decorations:
		var other: Dictionary = reloaded_by_id.get(element["id"], {})
		var first_cell: Array = element["cell"]
		var other_cell: Array = other.get("cell", [])
		var same_cell := other_cell.size() == 2 and int(first_cell[0]) == int(other_cell[0]) and int(first_cell[1]) == int(other_cell[1])
		if not same_cell or element["asset_id"] != other.get("asset_id", ""):
			decoration_diffs += 1
	_expect(decoration_diffs == 0 and reloaded_decorations.size() == first_decorations.size(), "装饰位置/贴图恢复一致（diffs=%d）" % decoration_diffs)
	_expect(reloaded._economy.get_snapshot()["wood"] == wood_after, "木材余额恢复为 %d，实际 %d" % [wood_after, reloaded._economy.get_snapshot()["wood"]])
	# 建筑按原 placement id 恢复：等级与库存与落盘时一致。
	_expect(reloaded._economy.get_building_snapshot(farm_id)["level"] == 2, "农场等级恢复为 2")
	_expect(int(reloaded._economy.get_building_snapshot(warehouse_id)["storage_inventory"].get("wood", 0)) == 10, "仓库库存恢复为 10 木材")
	_expect(reloaded._economy.get_housing_capacity() == 8, "恢复后住宿容量为 8（广场），实际 %d" % reloaded._economy.get_housing_capacity())
	# 工位恢复后派工应重新发生（生产建筑要求 1 人）。
	_expect(int(reloaded._economy.get_building_snapshot(farm_id).get("assigned_workers", 0)) == 1, "农场恢复后自动派工 1 人")
	# 继续游戏：恢复后的世界仍可正常放置新建筑。
	reloaded._select_building(0) # 居民房
	reloaded._place_selected(Vector2(700, 200))
	_expect(reloaded.get_building_count() == 4, "恢复后可继续放置建筑，实际 %d" % reloaded.get_building_count())
	reloaded.queue_free()
	await process_frame
	# 不删档直接退出，便于失败时检查 user:// 存档内容。
	if _failures == 0:
		_delete_smoke_save()
	if _failures == 0:
		print("smoke_game_save: all checks passed")
		quit(0)
	else:
		printerr("smoke_game_save: %d check(s) failed" % _failures)
		quit(1)


func _delete_smoke_save() -> void:
	for path in [SMOKE_SAVE_PATH, SMOKE_SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _finish() -> void:
	_delete_smoke_save()
	if _failures == 0:
		print("smoke_game_save: all checks passed")
		quit(0)
	else:
		printerr("smoke_game_save: %d check(s) failed" % _failures)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
