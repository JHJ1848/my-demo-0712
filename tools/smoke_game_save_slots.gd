extends SceneTree

## 使用独立 user:// 路径。场景切换走 Main 的真实入口，模拟保持暂停。
const MainScene := preload("res://src/main.tscn")
const SaveFixture := preload("res://tools/smoke_game_save.gd")
const RegistryClass := preload("res://src/world/world_element_registry.gd")
const EconomyClass := preload("res://src/economy/economy.gd")

var _path := "user://smoke-game-save-slots-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _failures := 0


func _loose_stone(piles: Dictionary) -> int:
	var total := 0
	for pile: Dictionary in piles.values():
		total += int(pile.goods.get("stone", 0))
	return total


func _initialize() -> void:
	_run_checks.call_deferred()


func _run_checks() -> void:
	node_added.connect(SaveFixture.silence_fixture_music)
	paused = true
	var main := MainScene.instantiate()
	main.save_path = _path
	main.generation_seed = 1
	root.add_child(main)
	current_scene = main
	main._worker_manager.set_dispatch_seed(19)
	await _settle_hud()
	var slots: Array[Dictionary] = main.get_save_slots()
	if not _expect(slots.size() == 5, "five permanent slots"):
		_finish()
		return
	for index in slots.size():
		var row := slots[index]
		_expect(row.slot == index + 1 and not row.exists and not row.valid and row.path == main._save_slot_path(index + 1)
			and row.created_at == 0 and row.modified_at == 0, "empty slot %d" % (index + 1))
	for invalid in [0, 6]:
		_expect(not main.save_game_slot(invalid).ok and not main.load_game_slot(invalid).ok, "reject slot %d for both actions" % invalid)
	_expect(not main.load_game_slot(1)["ok"], "empty slot cannot load")

	var economy: Node = main._economy
	economy.refund({"wood": 1000, "stone": 10})
	economy.set_town_name("初次开拓")
	var house_id := _place_building(main, 0, Vector2i(20, 0))
	if not _expect(house_id > 0, "residence site placed through Main"):
		_finish()
		return
	_expect(_finish_construction(main, house_id), "house completes after material delivery")
	var mill_id := _place_building(main, 13, Vector2i(-20, 0))
	_expect(mill_id > 0 and main.get_construction_status(mill_id).is_constructing, "unlocked sawmill saved as an unfinished site")
	var first_exp: int = EconomyClass.BUILDING_CATALOG[0]["first_build_exp"]
	_expect(economy.get_town_snapshot()["town_exp"] == first_exp, "first completed construction earns catalog XP")
	economy.complete_construction(house_id)
	_expect(economy.get_town_snapshot()["town_exp"] == first_exp, "same completion does not earn XP twice")
	_check_gathering(main)
	economy.add_town_exp(EconomyClass.TOWN_LEVEL_EXP_THRESHOLDS[1], "smoke")
	var saved_town: Dictionary = economy.get_town_snapshot()
	var saved_wood: int = economy.get_snapshot()["wood"]
	var saved_piles: Dictionary = economy.export_state().ground_piles
	var source_id := _source_id(main)
	_expect(not saved_piles.is_empty(), "uncollected demolition piles exist before saving the slot")
	var slot_result: Dictionary = main.save_game_slot(1)
	if not _expect(slot_result.ok and main._registry.is_dirty(), "slot snapshot keeps active registry dirty: %s" % slot_result):
		_finish()
		return
	var slot_1_path: String = main._save_slot_path(1)
	var original_slot := FileAccess.get_file_as_string(slot_1_path)
	for slot in [4, 5]:
		_expect(main.save_game_slot(slot).ok, "write permanent slot %d" % slot)

	economy.set_town_name("第二小镇")
	economy.refund({"wood": 123})
	_expect(main.save_game_slot(2)["ok"], "slot 2 saved")
	economy.set_town_name("覆盖小镇")
	# 给待建加工厂运石的工人实际离开取货点后覆盖槽，保存整份运单。
	var manager = main._worker_manager
	var carrier_id := ""
	# 拆除厨房会在原址留下石材，另一位工人可能在本次提货前将它送回广场。
	var stone_before: int = economy.get_snapshot().stone
	var loose_before := _loose_stone(saved_piles)
	var got_cargo := SaveFixture.step_until(main, func():
		for id in manager.get_worker_ids():
			var job: Dictionary = manager.export_worker_logistics(id)
			if job.get("destination") == mill_id and job.get("resource") == "stone" and job.get("phase") == "delivery":
				return true
		return false)
	if not _expect(got_cargo, "real worker picks up sawmill stone before slot overwrite"):
		_finish()
		return
	for id in manager.get_worker_ids():
		var job: Dictionary = manager.export_worker_logistics(id)
		if job.get("destination") == mill_id and job.get("resource") == "stone" and job.get("phase") == "delivery":
			carrier_id = id
			break
	var cargo_record: Dictionary = manager.export_worker_logistics(carrier_id)
	var carried := int(cargo_record.cargo.stone)
	var square_at_save := int(economy.get_snapshot().stone)
	var recovered := loose_before - _loose_stone(economy.export_state().ground_piles)
	_expect(carried == 10 and square_at_save == stone_before + recovered - carried and economy.get_building_snapshot(mill_id).materials.get("stone", 0) == 0, "quarried stone debited once at pickup and still absent at destination")
	main.handle_ui_action("save_slot", {"slot": 2})
	slots = main.get_save_slots()
	for index in [0, 3, 4]:
		var saved := slots[index]
		_expect(saved.valid and saved.town_name == "初次开拓" and saved.created_at > 0
			and saved.modified_at >= saved.created_at, "slot %d lists town, creation and last save" % (index + 1))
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
	var legacy_carrier: String = workers.keys().front()
	var worker: Dictionary = workers[legacy_carrier]
	worker["cell"] = [0]
	candidate.update(meta_id, {"metadata": game_state})
	candidate.save_snapshot(slot_3_path)
	_expect(not main.load_game_slot(3)["ok"], "malformed worker state rejected before reload")
	_expect(current_scene == main and FileAccess.get_file_as_string(_path) == active_bytes, "failed preflight preserves active scene and file")

	# 模拟旧档无成长字段，但同一世界内既有完工建筑也有未完工建筑。
	# 旧厨房采果工已从树上取走四件，没有目的地或运单。该代存档也没有散料字段。
	var fruit_load := 4
	var old_tree: Dictionary = candidate.get_element(source_id).metadata.duplicate()
	old_tree.crop_remaining -= fruit_load
	candidate.update(source_id, {"metadata": old_tree})
	worker["cell"] = [8, 2]
	worker["cargo"] = {"crop": fruit_load}
	worker["fruit_cargo"] = true
	worker.erase("logistics")
	for key in ["town_name", "town_level", "town_exp", "first_built_ids", "completed_building_ids", "ground_piles", "in_transit", "resource_flow", "scarcity_cache"]:
		game_state.erase(key)
	game_state["auto_gather_enabled"] = false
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
	_expect(economy.get_town_snapshot() == saved_town and economy.get_snapshot()["wood"] == saved_wood, "reload restores slot 1 growth and ledger, expected %s/%d, actual %s/%d" % [saved_town, saved_wood, economy.get_town_snapshot(), economy.get_snapshot().wood])
	_expect(_same_json(economy.export_state().ground_piles, saved_piles), "slot preserves the position and goods of every ground pile, expected %s actual %s" % [saved_piles, economy.export_state().ground_piles])
	var saved_source: Dictionary = main._registry.get_element(source_id)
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
	_expect(not main.get_town_automation_state().auto_gather_enabled, "legacy switch remains off while delivering saved cargo")
	_expect(legacy_town["town_level"] == 1 and legacy_town["town_exp"] == 0, "legacy growth defaults to level 1 and zero XP")
	_expect(not economy.claim_first_build_exp(0)["claimed"], "legacy completed type is already claimed")
	_expect(_finish_construction(main, mill_id), "legacy sawmill can finish material delivery and construction")
	_expect(economy.get_town_snapshot()["town_exp"] == EconomyClass.BUILDING_CATALOG[13]["first_build_exp"], "legacy unfinished type can still earn XP")
	var old_square: int = game_state.resources.crop
	var old_total: int = economy.get_total_stock().crop
	var old_flow: Dictionary = economy.get_resource_flow_snapshot().crop
	_expect(economy.get_snapshot().crop == old_square and old_total == old_square + fruit_load and main._worker_manager.get_worker_snapshot(legacy_carrier, false).cargo.get("crop") == fruit_load and main.get_resource_node(source_id).crop_remaining == 16, "legacy fruit remains in its carrier on reload with exact source and square stocks")
	_expect(SaveFixture.step_until(main, func(): return main._economy.get_snapshot().crop == old_square + fruit_load), "legacy carrier physically returns the four fruit to the square")
	_expect(economy.get_total_stock().crop == old_total and economy.get_resource_flow_snapshot().crop == old_flow and main._worker_manager.get_worker_snapshot(legacy_carrier, false).cargo.is_empty(), "delivering old cargo changes no total, income or expenditure and clears the pack")
	_check_interrupted_promotion(candidate, slot_1_path, meta_id)
	if not _expect(main.load_game_slot(2)["ok"], "slot with construction materials in transit loads"):
		_finish()
		return
	await scene_changed
	main = current_scene
	await _settle_hud()
	var restored_job: Dictionary = main._worker_manager.export_worker_logistics(carrier_id)
	_expect(_same_json(restored_job, cargo_record) and main._economy.get_snapshot().stone == square_at_save, "slot reload restores carried stone and destination without crediting either store, expected %s/%d actual %s/%d" % [cargo_record, square_at_save, restored_job, main._economy.get_snapshot().stone])
	_expect(SaveFixture.step_until(main, func(): return int(main._economy.get_building_snapshot(mill_id).materials.get("stone", 0)) == carried), "worker delivers recovered cargo to its original construction site")
	main._save_world_if_dirty()
	candidate.load(_path)
	var saved_carrier: Dictionary = candidate.get_element(meta_id).metadata.workers[carrier_id]
	_expect(not saved_carrier.cargo.has("stone"), "delivered stone is absent from the next snapshot's cargo")
	main.handle_ui_action("restart")
	await scene_changed
	main = current_scene
	await _settle_hud()
	_expect(main.save_path == _path and main.get_building_count() == 1, "restart resets only the active world")
	_expect(main.get_save_slots()[0]["town_name"] == "初次开拓" and main.get_save_slots()[1]["town_name"] == "覆盖小镇", "restart retains manual slots")
	if not _expect(main.load_game_slot(5).ok, "highest permanent slot loads after restart"):
		_finish()
		return
	await scene_changed
	main = current_scene
	await _settle_hud()
	_expect(main._economy.get_town_snapshot() == saved_town and main._economy.get_snapshot().wood == saved_wood,
		"slot 5 restores original town and ledger")
	_finish()


func _check_gathering(main: Node) -> void:
	var economy: Node = main._economy
	var source_id := _source_id(main)
	if not _expect(not source_id.is_empty() and main.toggle_resource_collection(source_id), "real wood source marked"):
		return
	var source_meta: Dictionary = main._registry.get_element(source_id).metadata.duplicate()
	source_meta["resource_remaining"] = 22
	source_meta["crop_remaining"] = 23
	source_meta["crop_capacity"] = 23
	main._registry.update(source_id, {"metadata": source_meta})
	var before: int = economy.get_town_snapshot()["town_exp"]
	_expect(main.harvest_marked_resource(source_id, 0)["amount"] == 0, "zero-capacity harvest rejected")
	var wood: Dictionary = main.harvest_marked_resource(source_id, 2)
	economy.register_collected_cargo("wood", wood.amount)
	_expect(wood.amount == 2 and economy.put_logistics_goods(0, "wood", wood.amount), "two harvested wood enter transit and can be unloaded once")
	_expect(economy.get_town_snapshot()["town_exp"] == before + 2, "wood XP awarded only for successful depletion")
	var stone_id := _source_id(main, "stone")
	_expect(not stone_id.is_empty() and main.toggle_resource_collection(stone_id), "raw stone source marked")
	var stone: Dictionary = main.harvest_marked_resource(stone_id, 1)
	economy.register_collected_cargo("stone", stone.amount)
	_expect(stone.amount == 1 and economy.put_logistics_goods(0, "stone", stone.amount), "one harvested stone enters transit and unloads once")
	_expect(economy.get_town_snapshot()["town_exp"] == before + 3, "stone earns the same XP per unit")
	var kitchen_index := 2
	economy.register_building(10000, kitchen_index)
	_expect(not economy.deposit_kitchen_crop(10000, 0)["ok"], "empty fruit delivery rejected")
	var fruit: Dictionary = main.harvest_fruit_crop(source_id, 3)
	_expect(fruit["amount"] == 3 and main.return_fruit_crop(source_id, 3), "canceled delivery returns fruit to its source")
	_expect(economy.get_town_snapshot()["town_exp"] == before + 3, "returned fruit earns no XP")
	fruit = main.harvest_fruit_crop(source_id, 3)
	economy.register_collected_cargo("crop", fruit.amount)
	_expect(economy.deposit_kitchen_crop(10000, fruit["amount"])["ok"], "fruit credited to kitchen input inventory")
	_expect(economy.get_town_snapshot()["town_exp"] == before + 6, "fruit XP awarded at delivery")
	# 拆除遗留厨房后，未加工的果实和回收建材作为散料随槽保存。
	economy.remove_building(10000)
	var meta: Dictionary = main._registry.get_element(source_id).metadata
	_expect(meta.resource_remaining == 20 and meta.crop_remaining == 20, "finite legacy tree reaches exactly 20 wood and 20 fruit by real harvest")


func _source_id(main: Node, resource_key := "wood") -> String:
	for element in main.get_decoration_snapshot():
		if element["metadata"].get("resource_key") == resource_key and not element.metadata.get("gather_mark_auto", false):
			return element["id"]
	return ""


## 比较落盘字段的形状和值，JSON 数值在 Godot 读取后一律为浮点数。
func _same_json(left: Dictionary, right: Dictionary) -> bool:
	return JSON.parse_string(JSON.stringify(left)) == JSON.parse_string(JSON.stringify(right))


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
	var id: int = main._selected_placed_id
	var placement: Dictionary = main.grid.get_placement(id)
	return id if placement.get("origin") == origin and placement.metadata.definition_index == index else -1


func _finish_construction(main: Node, placement_id: int) -> bool:
	var needed: Dictionary = main.get_construction_status(placement_id).get("materials_needed", {})
	while not needed.is_empty():
		var cargo: Dictionary = main.pickup_construction_material(placement_id, int(needed.values().max()))
		if cargo.is_empty():
			return false
		main.deliver_construction_material(placement_id, cargo)
		needed = main.get_construction_status(placement_id).materials_needed
	var sprite = main._placed_buildings[placement_id]
	return main.advance_building_construction(placement_id, sprite.work_seconds)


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
		for slot in range(1, 6):
			paths.append("%s.slot-%d.json" % [_path.get_basename(), slot])
		for path in paths:
			for suffix in ["", ".tmp", ".commit"]:
				if FileAccess.file_exists(path + suffix):
					DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
		print("smoke_game_save_slots: all checks passed")
	else:
		printerr("smoke_game_save_slots: %d failure(s), save: %s" % [_failures, _path])
	quit(0 if _failures == 0 else 1)
