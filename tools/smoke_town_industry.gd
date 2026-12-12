extends "res://tools/smoke_building_facing.gd"

# 复用正式放置、交料和隔离存档入口。模拟秒由夹具推进，运单必须来自经济层。
const Town := preload("res://src/economy/economy.gd")
const Models := preload("res://src/world/foundation_art.gd")
var ids := {}


func _run() -> void:
	_market()
	_upgrades()
	node_added.connect(Fixture.silence_fixture_music)
	root.size = Vector2i(1980, 1080)
	root.content_scale_size = root.size
	_open()
	await process_frame
	# 全目录放置包含仓库，单独预留其用木，保留原产业链和升级用量。
	main._economy.refund({"wood": 200 + Town.BUILDING_CATALOG[5].build_cost.wood, "stone": 200, "plank": 200, "iron_ingot": 10})
	for index in Town.FOUNDATION_BUILDING_INDICES:
		var origin := Vector2i(10 + ids.size() % 3 * 7, -12 + floori(ids.size() / 3.0) * 8)
		main._select_building(index)
		if Models.MODELS.has(index):
			_views(index, origin)
		var id := _place(origin)
		ids[index] = id
		_check(main.grid.get_placement(id).origin == origin, "legal placement %d" % index)
		var site = main._placed_buildings[id]
		var offset: Vector2 = site.offset
		_supply(id)
		main.advance_building_construction(id, site.work_seconds)
		if Models.MODELS.has(index):
			var sprite = main._placed_buildings[id]
			_check(sprite.offset == offset and sprite.flip_h and not sprite.has_method("advance_construction"), "construction alignment %d" % index)
			var detail: Dictionary = main._building_inspection_snapshot(main.grid.get_placement(id))
			_check(detail.level == 1 and detail.max_level == 4 and detail.upgrade_cost == Town.UPGRADE_COSTS[0] and detail.has_all(["upkeep_per_second", "output_per_second"]), "detail %d" % index)
			_check(main._economy.get_logistics_cell(id) == Facing.door(origin, Vector2i(5, 5), index, 0, true), "delivery entrance %d" % index)
			for q in 4:
				main._select_building_for_inspection(id)
				main._begin_selected_building_move()
				_key(KEY_R)
				_place(origin)
				_motion(sprite, index, posmod(-q-1, 4))
	_chain()
	_trade_slot()
	_legacy_slot()
	main.free()
	await process_frame
	print("smoke_town_industry: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _views(index: int, origin: Vector2i) -> void:
	var def: Dictionary = main._building_definitions[index]
	_check(def.id == Models.MODELS[index] and def.size == Vector2i(5, 5) and def.has_all(["upkeep_per_second","output_per_second"]), "palette %d" % index)
	_check(Facing.base_direction(index) == Vector2i.RIGHT, "default +X")
	_key(KEY_H)
	for q in 4:
		main._position_building_preview(origin)
		var preview = main.preview
		var base: Vector2 = preview.position + (preview.offset + Vector2(0, 42.16)) * preview.scale
		_check(base.is_equal_approx(main._building_center_anchor(origin, def.size)) and is_equal_approx(preview.scale.x * 284, main._building_projection_width(def.size)), "base alignment %d/%d" % [index, q])
		_key(KEY_R)


func _motion(sprite: Sprite2D, index: int, q: int) -> void:
	var activity = sprite.get_node("BuildingActivity")
	var motion = activity._motion
	var suffix := "" if q == 0 else "-r%d" % (90*q)
	_check(sprite.texture.resource_path.ends_with(Models.MODELS[index]+suffix+".png") and motion.texture.resource_path == sprite.texture.resource_path.get_basename()+"-working.png", "oriented atlas %d/%d" % [index, q])
	activity.set_running(true)
	activity._process(.1)
	_check(motion.frame == 1 and motion.hframes == 6 and motion.vframes == 4 and motion.get_rect() == sprite.get_rect() and motion.flip_h and motion.visible, "10 fps mirrored motion")
	if index in [2, 14]:
		var mouth: Vector2 = activity.MODEL_STACKS[index][q]
		mouth.x = 320 - mouth.x
		var stack = activity._stacks[0]
		_check(stack.emitting and stack.position.is_equal_approx(sprite.get_rect().position + mouth), "mirrored chimney")
	activity.set_running(false)
	_check(not motion.visible and (activity._stacks.is_empty() or not activity._stacks[0].emitting), "idle stops effects")


func _job(e, source: int, dest: int, key: String) -> Dictionary:
	for job in e.get_logistics_jobs():
		if job.source == source and job.destination == dest and job.resource == key:
			return job
	return {}


func _send(e, source: int, dest: int, key: String, n: int) -> void:
	_check(_job(e, source, dest, key).get("amount", 0) >= n, "offered %d %s %d→%d" % [n, key, source, dest])
	_check(e.take_logistics_goods(source, key, n, dest) == n and e.put_logistics_goods(dest, key, n), "deliver "+key)


func _chain() -> void:
	var e = main._economy
	for index in [1, 17, 10, 2, 14, 16]:
		e.set_assigned_workers(ids[index], 1, 1)
	e.select_production_option(ids[10], "iron_mining")
	e.run_production_tick()
	e.select_production_option(ids[10], "coal_mining")
	e.run_production_tick()
	for index in [1, 17, 10]:
		var cargo: Dictionary = e.get_building_snapshot(ids[index]).storage_inventory
		for key in cargo:
			_send(e, ids[index], 0, key, cargo[key])
	for index in [2, 14]:
		var bill: Dictionary = e.get_building_snapshot(ids[index]).upkeep_per_second
		for key in bill:
			_check(not e.get_building_snapshot(ids[index]).can_staff_production, "wait for complete input")
			_send(e, 0, ids[index], key, bill[key])
	e.run_production_tick()
	_send(e, ids[2], 0,"food", 2)
	_send(e, ids[14], 0,"iron_ingot", 1)
	for key in ["wool","leather","plank","iron_ingot"]:
		_check(not e.get_building_snapshot(ids[16]).can_staff_production, "four inputs required")
		_send(e, 0, ids[16], key, 1)
	e.run_production_tick()
	_send(e, ids[16], 0,"crafts", 1)
	_check(e.get_snapshot().crafts == 1 and e.get_snapshot().food == 2, "physical finished goods reach plaza")


func _trade_slot() -> void:
	var e = main._economy
	var market: int = ids[15]
	var ranch: int = ids[17]
	e.refund({"crafts": 5})
	_send(e, 0, market, "crafts", 1)
	e.set_assigned_workers(market, 1, 1)
	e.run_production_tick()
	var detail: Dictionary = main._building_inspection_snapshot(main.grid.get_placement(market))
	_check(str(detail.rows).contains("手工品") and str(detail.rows).contains("12"), "trade detail names sold goods and payment")
	_check(e.upgrade_building(ranch).ok, "ranch upgrade ordered")
	_send(e, 0, ranch, "wood", 20)
	_check(main.save_game_slot(1).ok and main._read_save_slot(Registry.new(), main._save_slot_path(1)).ok, "slot validates trade and upgrade records")
	main.free()
	_open()
	e = main._economy
	_check(e.get_building_snapshot(market).last_sale.goods == {"crafts": 1}, "last trade restored")
	_send(e, market, 0, "gold", 12)
	detail = main._building_inspection_snapshot(main.grid.get_placement(ranch))
	_check(detail.upgrade_pending and detail.materials.wood == 20, "partial upgrade restored in details")
	_send(e, 0, ranch, "plank", 5)
	_check(e.get_building_snapshot(ranch).level == 2, "remaining delivery completes restored order")


func _market() -> void:
	var e := Town.new()
	e.register_building(1, 15)
	e.register_building(2, 15)
	e.register_building(3, 13)
	e.refund({"wood": 50,"gold": 100,"crafts": 6})
	var opening := e.export_state()
	e.refund({"plank": 20})
	_check(e.upgrade_building(3).ok and e.deposit_storage(3,"plank", 4).ok, "reserve upgrade and storage")
	_check(_job(e, 0, 1,"plank").amount == 1, "reserve ten planks, five upgrade planks and four storage planks")
	e.import_state(opening)
	_check(_job(e, 0, 1,"wood").amount == 10 and _job(e, 0, 1,"wood").market_sale and _job(e, 0, 1,"gold").is_empty(), "protect ten mill cycles and never sell gold")
	_check(e.take_logistics_goods(0,"wood", 10, 1) == 10 and e.take_logistics_goods(0,"wood", 10, 2) == 0, "competing markets cannot spend the same surplus")
	e.put_logistics_goods(1,"wood", 10)
	e.take_logistics_goods(0,"wood", 20, 3)
	e.run_production_tick()
	_check(e.get_building_snapshot(1).input_inventory.wood == 10, "in-flight mill refill causes no market round trip")
	e.put_logistics_goods(3,"wood", 20)
	e.place_building(4, 0)
	e.set_assigned_workers(1, 1, 1)
	e.run_production_tick()
	_check(e.get_building_snapshot(1).output_inventory.wood == 10 and e.get_resource_flow_snapshot().wood.spent_total == 0, "new construction recalls unsold goods")
	_send(e, 1, 0,"wood", 10)
	_check(_job(e, 0, 1,"wood").is_empty(), "no return loop")
	_send(e, 0, 1,"crafts", 1)
	e.run_production_tick()
	_check(e.get_snapshot().gold == 100 and e.get_building_snapshot(1).last_sale.gold == 12 and e.get_resource_flow_snapshot().crafts.spent_total == 1, "sale consumes local goods once")
	e.import_state(JSON.parse_string(JSON.stringify(e.export_state())))
	_send(e, 1, 0,"gold", 12)
	_check(e.get_snapshot().gold == 112 and e.get_building_snapshot(1).last_sale.goods == {"crafts": 1}, "payment survives save and physical delivery")
	e.free()


func _upgrades() -> void:
	var e := Town.new()
	e.add_town_exp(2000)
	e.register_building(1, 17)
	e.refund({"wood": 20,"plank": 45,"stone": 50,"iron_ingot": 10})
	for level in range(1, 4):
		var xp: int = e.get_town_snapshot().town_exp
		var cost: Dictionary = Town.UPGRADE_COSTS[level-1]
		_check(e.upgrade_building(1).cost == cost, "upgrade bill")
		for key in cost:
			_check(e.get_building_snapshot(1).level == level, "no early level")
			_send(e, 0, 1, key, cost[key])
			e.import_state(JSON.parse_string(JSON.stringify(e.export_state())))
		_check(e.get_town_snapshot().town_exp == xp + Town.UPGRADE_BUILDING_EXP, "one XP award on final delivery")
		var b := e.get_building_snapshot(1)
		_check(b.level == level+1 and b.storage_capacity == 20*b.level and b.output_per_second == {"meat": b.level,"wool": b.level,"leather": b.level}, "level capacity and simultaneous products")
	_check(not e.upgrade_building(1).ok and e.get_building_snapshot(1).upgrade_cost.is_empty(), "cap at four")
	e.import_state({"buildings": {"1": {"definition_index": 0,"level": 1,"upgrade_pending": true,"materials": {"wood": 39}}}})
	e.register_collected_cargo("wood", 1)
	_check(e.put_logistics_goods(1,"wood", 1) and e.get_building_snapshot(1).level == 2, "old upgrade finishes on original bill")
	e.free()


func _legacy_slot() -> void:
	# 模拟旧图 ID 和四格厨房。转换一次后再保存重读，入口不能再转。
	var farm: String = main._building_save_id(ids[1])
	var kitchen: String = main._building_save_id(ids[2])
	var old: Dictionary = main._registry.get_element(farm).metadata
	old.mirrored = false
	old.quarter_turns = 0
	main._registry.update(farm, {"asset_id": main.BUILDING_ASSET_PATHS[1],"metadata": old})
	main._registry.update(kitchen, {"asset_id": main.BUILDING_ASSET_PATHS[2],"footprint": [4, 4]})
	_check(main.save_game_slot(1).ok, "write historical slot")
	var slot: String = main._save_slot_path(1)
	_check(main._read_save_slot(Registry.new(), slot).ok, "accept historical footprint")
	main.free()
	_open()
	for cycle in 2:
		_check(main._placed_buildings[ids[1]].texture.resource_path.ends_with("farm-r90.png"), "historical farm keeps +Y")
		main._select_building_for_inspection(ids[2])
		main._begin_selected_building_move()
		_check(main._preview_footprint() == Vector2i(4, 4), "historical kitchen keeps footprint on move")
		_key(KEY_Q)
		_check(main.save_game_slot(1).ok and main._read_save_slot(Registry.new(), slot).ok, "resaved slot validates")
		main.free()
		_open()
