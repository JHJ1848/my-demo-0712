extends SceneTree

## 使用独立 user:// 路径。场景切换走 Main 的真实入口，模拟保持暂停。
const MainScene := preload("res://src/main.tscn")
const RegistryClass := preload("res://src/world/world_element_registry.gd")
const EconomyClass := preload("res://src/economy/economy.gd")

var _path := "user://smoke-game-save-slots-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _failures := 0


func _initialize() -> void:
	_run_checks.call_deferred()


func _run_checks() -> void:
	paused = true
	var main := MainScene.instantiate()
	main.save_path = _path
	main.generation_seed = 1
	root.add_child(main)
	current_scene = main
	main._auto_gather.set_enabled(false)
	await _settle_hud()
	var slots: Array[Dictionary] = main.get_save_slots()
	_expect(slots.size() == 3, "three slots")
	for index in slots.size():
		_expect(slots[index]["slot"] == index + 1 and not slots[index]["exists"] and not slots[index]["valid"], "empty slot %d" % (index + 1))
	_expect(not main.save_game_slot(0)["ok"] and not main.load_game_slot(4)["ok"], "invalid slot numbers rejected")
	_expect(not main.load_game_slot(1)["ok"], "empty slot cannot load")

	var economy: Node = main._economy
	economy.refund({"wood": 1000})
	economy.set_town_name("初次开拓")
	var house_id := _place_building(main, 0, Vector2i(20, 0))
	var farm_id := _place_building(main, 1, Vector2i(-20, 0))
	if not _expect(house_id > 0 and farm_id > 0, "real construction sites placed"):
		_finish()
		return
	_expect(_finish_construction(main, house_id), "house completes after material delivery")
	var first_exp: int = EconomyClass.BUILDING_CATALOG[0]["first_build_exp"]
	_expect(economy.get_town_snapshot()["town_exp"] == first_exp, "first completed construction earns catalog XP")
	economy.complete_construction(house_id)
	_expect(economy.get_town_snapshot()["town_exp"] == first_exp, "same completion does not earn XP twice")
	_check_gathering(main)
	economy.add_town_exp(EconomyClass.TOWN_LEVEL_EXP_THRESHOLDS[1], "smoke")
	var saved_town: Dictionary = economy.get_town_snapshot()
	var saved_wood: int = economy.get_snapshot()["wood"]
	_expect(main.save_game_slot(1)["ok"] and main._registry.is_dirty(), "slot snapshot keeps active registry dirty")
	var slot_1_path: String = main._save_slot_path(1)
	var original_slot := FileAccess.get_file_as_string(slot_1_path)

	economy.set_town_name("第二小镇")
	economy.refund({"wood": 123})
	_expect(main.save_game_slot(2)["ok"], "slot 2 saved")
	economy.set_town_name("覆盖小镇")
	var fruit_amount: int = main.harvest_fruit_crop(_source_id(main), 4)["amount"]
	var carrier_id: String = main._worker_manager.get_worker_ids().front()
	main._worker_manager._workers[carrier_id]["task_state"] = "returning"
	main._worker_manager._workers[carrier_id]["cargo"] = {"crop": fruit_amount}
	var crop_before: int = economy.get_snapshot()["crop"]
	main.handle_ui_action("save_slot", {"slot": 2})
	slots = main.get_save_slots()
	_expect(slots[0]["valid"] and slots[0]["town_name"] == "初次开拓" and slots[0]["modified_at"] > 0, "slot 1 lists saved town and date")
	_expect(slots[1]["valid"] and slots[1]["town_name"] == "覆盖小镇", "slot 2 can be overwritten via HUD action")
	_expect(FileAccess.get_file_as_string(slot_1_path) == original_slot, "slot 1 bytes unchanged by slot 2 overwrite")

	main._save_world_if_dirty()
	var active_bytes := FileAccess.get_file_as_string(_path)
	var slot_3_path: String = main._save_slot_path(3)
	var broken := FileAccess.open(slot_3_path, FileAccess.WRITE)
	broken.store_string("{")
	broken.close()
	_expect(not main.load_game_slot(3)["ok"], "malformed JSON rejected")
	_expect(main.get_save_slots()[2]["exists"] and not main.get_save_slots()[2]["valid"], "malformed slot listed as damaged")
	var candidate := RegistryClass.new()
	var meta_id: String = main._game_meta_slot()
	candidate.load(slot_1_path)
	var game_state: Dictionary = candidate.get_element(meta_id)["metadata"]
	var workers: Dictionary = game_state["workers"]
	var worker: Dictionary = workers.values().front()
	var worker_cell: Array = worker["cell"]
	worker["cell"] = [0]
	candidate.update(meta_id, {"metadata": game_state})
	candidate.save_snapshot(slot_3_path)
	_expect(not main.load_game_slot(3)["ok"], "malformed worker state rejected before reload")
	_expect(current_scene == main and FileAccess.get_file_as_string(_path) == active_bytes, "failed preflight preserves active scene and file")

	# 模拟旧档无成长字段，但同一世界内既有完工建筑也有未完工建筑。
	worker["cell"] = worker_cell
	for key in ["town_name", "town_level", "town_exp", "first_built_ids"]:
		game_state.erase(key)
	candidate.update(meta_id, {"metadata": game_state})
	candidate.save_snapshot(slot_3_path)
	_expect(main.get_save_slots()[2]["valid"], "legacy slot passes preflight")

	main._save_world_async_if_dirty()
	economy.refund({"wood": 50})
	main._save_world_async_if_dirty()
	if not _expect(main.load_game_slot(1)["ok"], "slot 1 loads with active asynchronous saves"):
		_finish()
		return
	await scene_changed
	main = current_scene
	await _settle_hud()
	economy = main._economy
	_expect(main.save_path == _path and main.get_building_count() == 3, "scene reload preserves custom active path and world")
	_expect(economy.get_town_snapshot() == saved_town and economy.get_snapshot()["wood"] == saved_wood, "reload restores slot 1 growth and ledger")
	var saved_source: Dictionary = main._registry.get_element(_source_id(main))
	_expect(saved_source["metadata"]["resource_remaining"] == 20 and saved_source["metadata"]["crop_remaining"] == 20, "exact stock of 20 survives reload")
	candidate.load(_path)
	_expect(candidate.get_element(meta_id)["metadata"]["town_name"] == saved_town["town_name"], "outgoing scene did not overwrite installed active save")
	_expect(main.get_save_slots()[1]["town_name"] == "覆盖小镇", "other slots survive scene reload")
	if not _expect(main.load_game_slot(3)["ok"], "legacy slot loads through Main"):
		_finish()
		return
	await scene_changed
	main = current_scene
	await _settle_hud()
	economy = main._economy
	var legacy_town: Dictionary = economy.get_town_snapshot()
	_expect(legacy_town["town_level"] == 1 and legacy_town["town_exp"] == 0, "legacy growth defaults to level 1 and zero XP")
	_expect(not economy.claim_first_build_exp(0)["claimed"], "legacy completed type is already claimed")
	_expect(_finish_construction(main, farm_id), "legacy farm can finish material delivery and construction")
	_expect(economy.get_town_snapshot()["town_exp"] == EconomyClass.BUILDING_CATALOG[1]["first_build_exp"], "legacy unfinished type can still earn XP")
	_check_interrupted_promotion(candidate, slot_1_path, meta_id)
	if not _expect(main.load_game_slot(2)["ok"], "slot with fruit in transit loads"):
		_finish()
		return
	await scene_changed
	main = current_scene
	await _settle_hud()
	_expect(main._economy.get_snapshot()["crop"] == crop_before + fruit_amount, "in-flight fruit credited to global ledger")
	_expect(main._economy.get_town_snapshot()["town_exp"] == saved_town["town_exp"] + fruit_amount, "restored fruit earns XP on final credit")
	main._save_world_if_dirty()
	candidate.load(_path)
	_expect(candidate.get_element(meta_id)["metadata"]["workers"][carrier_id]["cargo"].is_empty(), "credited fruit is absent from the next snapshot's cargo")
	main.handle_ui_action("restart")
	await scene_changed
	main = current_scene
	await _settle_hud()
	_expect(main.save_path == _path and main.get_building_count() == 1, "restart resets only the active world")
	_expect(main.get_save_slots()[0]["town_name"] == "初次开拓" and main.get_save_slots()[1]["town_name"] == "覆盖小镇", "restart retains manual slots")
	_finish()


func _check_gathering(main: Node) -> void:
	var economy: Node = main._economy
	var source_id := _source_id(main)
	if not _expect(not source_id.is_empty() and main.toggle_resource_collection(source_id), "real wood source marked"):
		return
	var before: int = economy.get_town_snapshot()["town_exp"]
	_expect(main.harvest_marked_resource(source_id, 0)["amount"] == 0, "zero-capacity harvest rejected")
	_expect(main.harvest_marked_resource(source_id, 2)["amount"] == 2, "resource harvest consumes two wood")
	_expect(economy.get_town_snapshot()["town_exp"] == before + 2, "wood XP awarded only for successful depletion")
	var stone_id := _source_id(main, "stone")
	_expect(not stone_id.is_empty() and main.toggle_resource_collection(stone_id), "raw stone source marked")
	_expect(main.harvest_marked_resource(stone_id, 1)["amount"] == 1, "one raw stone harvested")
	_expect(economy.get_town_snapshot()["town_exp"] == before + 3, "stone earns the same XP per unit")
	var kitchen_index := 2
	economy.register_building(10000, kitchen_index)
	_expect(not economy.deposit_kitchen_crop(10000, 0)["ok"], "empty fruit delivery rejected")
	var fruit: Dictionary = main.harvest_fruit_crop(source_id, 3)
	_expect(fruit["amount"] == 3 and main.return_fruit_crop(source_id, 3), "canceled delivery returns fruit to its source")
	_expect(economy.get_town_snapshot()["town_exp"] == before + 3, "returned fruit earns no XP")
	fruit = main.harvest_fruit_crop(source_id, 3)
	_expect(economy.deposit_kitchen_crop(10000, fruit["amount"])["ok"], "fruit credited to kitchen input inventory")
	_expect(economy.get_town_snapshot()["town_exp"] == before + 6, "fruit XP awarded at delivery")
	economy.rollback_placed_building(10000)
	# 20 是旧档的初始值，也是新档可能真实出现的库存值。
	var metadata: Dictionary = main._registry.get_element(source_id)["metadata"]
	metadata["resource_remaining"] = 20
	metadata["crop_remaining"] = 20
	main._registry.update(source_id, {"metadata": metadata})


func _source_id(main: Node, resource_key := "wood") -> String:
	for element in main.get_decoration_snapshot():
		if element["metadata"].get("resource_key") == resource_key:
			return element["id"]
	return ""


func _check_interrupted_promotion(candidate: RegistryClass, slot_path: String, meta_id: String) -> void:
	var test_path := _path + ".publication-test"
	candidate.load(_path)
	candidate.save_snapshot(test_path)
	candidate.load(slot_path)
	candidate.save_snapshot(test_path + ".commit")
	var readback := RegistryClass.new()
	readback.load(test_path)
	_expect(readback.get_element(meta_id)["metadata"]["town_name"] == "初次开拓", "published snapshot survives interrupted promotion")
	for suffix in ["", ".commit"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path + suffix))


func _place_building(main: Node, index: int, origin: Vector2i) -> int:
	var size: Vector2i = main.BUILDING_FOOTPRINTS[index]
	var pointer := origin + Vector2i(floori(size.x * 0.5), floori(size.y * 0.5))
	main._select_building(index)
	main._place_selected(main.camera.world_to_screen(main.grid.cell_to_world_center(pointer)))
	return main._selected_placed_id


func _finish_construction(main: Node, placement_id: int) -> bool:
	var needed: Dictionary = main.get_construction_status(placement_id).get("materials_needed", {})
	var cargo: Dictionary = main.pickup_construction_material(placement_id, int(needed.get("wood", 0)))
	if cargo.is_empty() or cargo != needed:
		return false
	main.deliver_construction_material(placement_id, cargo)
	var sprite = main._placed_buildings[placement_id]
	return main.advance_building_construction(placement_id, sprite.total_frames * sprite.frame_duration)


func _settle_hud() -> void:
	for frame in range(8):
		await process_frame


func _expect(condition: bool, description: String) -> bool:
	if condition:
		print("PASS: ", description)
	else:
		printerr("FAIL: ", description)
		_failures += 1
	return condition


func _finish() -> void:
	if is_instance_valid(current_scene):
		current_scene.free()
	if _failures == 0:
		var paths := [_path]
		for slot in range(1, 4):
			paths.append("%s.slot-%d.json" % [_path.get_basename(), slot])
		for path in paths:
			for suffix in ["", ".tmp", ".commit"]:
				if FileAccess.file_exists(path + suffix):
					DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
		print("smoke_game_save_slots: all checks passed")
	else:
		printerr("smoke_game_save_slots: %d failure(s), save: %s" % [_failures, _path])
	quit(0 if _failures == 0 else 1)
