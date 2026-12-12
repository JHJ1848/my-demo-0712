extends SceneTree

## 无游戏窗口、手动推进模拟秒；所有资源移动都走工人所用的经济接口。
const Economy = preload("res://src/economy/economy.gd")
const Registry = preload("res://src/world/world_element_registry.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_production_catalog()
	_construction_upgrade_salvage()
	_store_and_transport()
	_old_stock_and_diversion()
	_check_factory_inspection()
	_clearing_and_cancellation()
	_world_registry_piles()
	print("smoke_physical_production: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL ", label)


func _haul(e: Economy, source: int, destination: int, resource: String, amount: int) -> void:
	_expect(e.take_logistics_goods(source, resource, amount, destination) == amount, "pickup %d %s at %d" % [amount, resource, source])
	_expect(e.put_logistics_goods(destination, resource, amount), "deliver %s to %d" % [resource, destination])


func _job(e: Economy, source: int, destination: int, resource: String) -> Dictionary:
	for job: Dictionary in e.get_logistics_jobs():
		if job.source == source and job.destination == destination and job.resource == resource:
			return job
	return {}


func _check_factory_inspection() -> void:
	var main := preload("res://src/main.gd").new()
	var e := Economy.new()
	main._economy = e
	e.register_building(41, 13)
	var placement := {"id": 41, "size": Vector2i(2, 2), "metadata": {"definition_index": 13}}
	var detail := main._building_inspection_snapshot(placement)
	_expect(detail.rows.has(["厂内原料", "木材 0"]) and detail.rows.has(["待运成品", "木板 0"]), "empty recipe stocks remain visible")
	_expect(detail.rows.has(["运行状态", "等候原料送达"]), "missing input takes priority over an empty worksite")
	e.refund({"wood": 18, "plank": 75})
	_haul(e, 0, 41, "wood", 18)
	_expect(main._building_inspection_snapshot(placement).rows.has(["运行状态", "缺少工人"]), "stocked but unstaffed factory waits for a worker")
	e.set_assigned_workers(41, 1, 0)
	_expect(main._building_inspection_snapshot(placement).rows.has(["运行状态", "工人前往中"]), "assigned worker still travelling")
	e.set_assigned_workers(41, 1, 1)
	for tick in 4:
		e.run_production_tick()
	detail = main._building_inspection_snapshot(placement)
	# 按本厂独立货仓（0/20）新规，木板成品写入本厂 storage_inventory 而非 output_inventory，且仍不直接入广场账本。
	_expect(detail.rows.has(["厂内原料", "木材 10"]) and detail.rows.has(["待运成品", "木板 0"]) and e.get_building_snapshot(41).storage_inventory.get("plank", 0) == 4, "local input and finished goods in own storage after four cycles")
	_expect(detail.storage.capacity == 20 and detail.storage.items == ["plank", "plank", "plank", "plank"] and e.get_snapshot().plank == 75, "finished planks enter own storage without changing plaza stock")
	e.take_logistics_goods(41, "plank", 4)
	_expect(main._building_inspection_snapshot(placement).storage.items.is_empty() and e.get_snapshot().plank == 75, "pickup clears factory own storage before delivery")
	e.register_building(42, 10)
	e.set_assigned_workers(42, 1, 1)
	e.run_production_tick()
	e.select_production_option(42, "coal_mining")
	placement = {"id": 42, "size": Vector2i(2, 2), "metadata": {"definition_index": 10}}
	detail = main._building_inspection_snapshot(placement)
	_expect(detail.rows.has(["厂内原料", "无需原料"]) and detail.rows.has(["待运成品", "煤炭 0"]) and detail.storage.items == ["stone", "stone"], "mine lists the new recipe and keeps unshipped previous ore in own storage")
	main.free()
	e.free()


func _production_catalog() -> void:
	for index in Economy.BUILDING_CATALOG.size():
		var entry: Dictionary = Economy.BUILDING_CATALOG[index]
		if entry.production.is_empty():
			continue
		for recipe: Dictionary in entry.get("production_options", [entry]):
			var e := Economy.new()
			e.register_building(41, index)
			if entry.get("production_options", []).size() > 1:
				_expect(e.select_production_option(41, recipe.id).ok, "select " + str(recipe.id))
			var before := e.get_building_snapshot(41)
			var inputs: Dictionary = before.upkeep_per_second
			var outputs: Dictionary = before.output_per_second
			# 市场配方由本地待售货决定。广场先留五件，仅第六件可卖。
			if recipe.id == "market":
				e.refund({"crafts": 6})
				inputs = {"crafts": 1}
				outputs = {"gold": 12}
			else:
				e.refund(inputs)
			e.set_assigned_workers(41, 1, 0)
			e.run_production_tick()
			_expect(e.get_building_snapshot(41).output_inventory.is_empty(), "absent worker " + str(recipe.id))
			e.set_assigned_workers(41, 1, 1)
			if not inputs.is_empty():
				e.run_production_tick()
				_expect(e.get_building_snapshot(41).output_inventory.is_empty() and e.get_building_snapshot(41).can_staff_production == false, "plaza inventory cannot feed " + str(recipe.id))
			var delivered := 0
			for resource in inputs:
				var amount: int = inputs[resource]
				_expect(not _job(e, 0, 41, resource).is_empty(), "local input request " + str(resource))
				_haul(e, 0, 41, resource, amount)
				delivered += 1
				if delivered < inputs.size():
					e.run_production_tick()
					_expect(e.get_building_snapshot(41).output_inventory.is_empty() and e.get_resource_flow_snapshot()[resource].spent_total == 0, "multi-input waits without charging partial supply")
			_expect(e.get_building_snapshot(41).can_staff_production, "all local requirements ready " + str(recipe.id))
			e.set_production_paused(41, true)
			e.run_production_tick()
			_expect(e.get_building_snapshot(41).output_inventory.is_empty(), "paused recipe " + str(recipe.id))
			e.set_production_paused(41, false)
			e.run_production_tick()
			# 按本厂独立货仓新规，生产类建筑及厨房的非金币物理产物写入本厂 storage_inventory，金币及其他沿用 output_inventory。
			var uses_own_storage: bool = str(entry.category) == "生产" or str(entry.id) == "kitchen"
			var expected_storage := {}
			var expected_output := {}
			for resource in outputs:
				if uses_own_storage and str(resource) != "gold":
					expected_storage[resource] = outputs[resource]
				else:
					expected_output[resource] = outputs[resource]
			var produced := e.get_building_snapshot(41)
			_expect(produced.storage_inventory == expected_storage and produced.output_inventory == expected_output, "factory receives output " + str(recipe.id))
			for resource in inputs:
				_expect(e.get_resource_flow_snapshot()[resource].spent_total == inputs[resource], "all local input consumed once " + str(resource))
			for resource in outputs:
				var amount: int = outputs[resource]
				_expect(e.get_snapshot()[resource] == 0 and e.get_resource_flow_snapshot()[resource].gained_total == amount, "output local until delivery " + str(resource))
				_haul(e, 41, 0, resource, amount)
				_expect(e.get_snapshot()[resource] == amount and e.get_resource_flow_snapshot()[resource].gained_total == amount, "plaza receives goods once")
				_expect(not e.put_logistics_goods(0, resource, amount), "repeated delivery rejected")
			e.free()


func _construction_upgrade_salvage() -> void:
	var e := Economy.new()
	_expect(e.place_building(1, 0).ok, "place house without funds")
	e.complete_construction(1)
	_expect(e.get_building_snapshot(1).is_constructing and not e.is_building_unlocked(13), "no building before materials arrive")
	_expect(e.get_housing_capacity() == 0, "an empty construction site houses no residents")
	e.register_collected_cargo("wood", 20)
	_expect(e.get_snapshot().wood == 0 and e.put_logistics_goods(0, "wood", 20), "raw harvest physically returns")
	_haul(e, 0, 1, "wood", 20)
	_expect(e.get_total_stock().wood == 20 and e.get_resource_flow_snapshot().wood.spent_total == 0, "delivered site material remains owned")
	_expect(not e.rollback_placed_building(1).ok, "only an empty new placement can be rolled back")
	e.complete_construction(1)
	e.complete_construction(1)
	_expect(e.is_building_unlocked(13) and e.get_total_stock().wood == 0 and e.get_resource_flow_snapshot().wood.spent_total == 20, "completion consumes once")
	_expect(e.get_housing_capacity() == 5, "finished housing supplies five beds")
	_expect(e.upgrade_building(1).ok and not e.upgrade_building(1).ok, "upgrade pending can be ordered only once")
	e.register_collected_cargo("wood", 25)
	e.put_logistics_goods(0, "wood", 25)
	e.register_collected_cargo("plank", 5)
	e.put_logistics_goods(0, "plank", 5)
	_haul(e, 0, 1, "wood", 20)
	_haul(e, 0, 1, "plank", 4)
	_expect(e.get_building_snapshot(1).level == 1 and e.get_resource_flow_snapshot().wood.spent_total == 20, "partial upgrade waits")
	_haul(e, 0, 1, "plank", 1)
	_expect(e.get_building_snapshot(1).level == 2 and not e.get_building_snapshot(1).upgrade_pending and e.get_resource_flow_snapshot().wood.spent_total == 40 and e.get_resource_flow_snapshot().plank.spent_total == 5, "final upgrade material charged on arrival")
	_expect(e.get_building_snapshot(1).materials.is_empty(), "spent wood and planks leave no zero-quantity entries for demolition")
	e.deposit_storage(1, "wood", 5)
	_haul(e, 0, 1, "wood", 5)
	var result := e.remove_building(1, Vector2i(5, 9))
	_expect(result.refund == {"wood": 15} and e.get_snapshot().wood == 0, "salvage ten plus five stored remain at site (refund %s, plaza wood %d)" % [result.refund, e.get_snapshot().wood])
	_expect(_job(e, result.pile, 0, "wood").get("source_cell") == Vector2i(5, 9) and e.get_resource_flow_snapshot().wood.gained_total == 55, "only ten salvaged units increase lifetime income")
	_haul(e, result.pile, 0, "wood", 15)
	_expect(e.get_snapshot().wood == 15 and e.get_resource_flow_snapshot().wood.gained_total == 55, "ruin pickup counted as transfer")
	e.free()


func _store_and_transport() -> void:
	var e := Economy.new()
	e.refund({"water": 10_000, "wood": 40})
	e.register_building(5, 7)
	_expect(not e.deposit_storage(5, "wood", 1).ok and e.deposit_storage(5, "water", 200).ok, "water tower resource restrictions")
	_expect(not e.deposit_storage(5, "water", 1).ok and e.get_snapshot().water == 10_000 and e.get_building_snapshot(5).storage_used == 0, "pending orders reserve local slots only")
	var order := _job(e, 0, 5, "water")
	_expect(order.amount == 200 and order.available == 10_000 and order.needed == 200, "source supply and destination need differentiated")
	_haul(e, 0, 5, "water", 200)
	_expect(e.get_building_snapshot(5).storage_used == 200 and e.get_total_stock().water == 10_000, "local capacity independent of town stock")
	_expect(e.withdraw_storage(5, "water", 17).ok and e.get_snapshot().water == 9800, "withdrawal waits at building")
	_haul(e, 5, 0, "water", 17)
	_expect(e.get_snapshot().water == 9817 and e.get_resource_flow_snapshot().water.gained_total == 0 and e.get_resource_flow_snapshot().water.spent_total == 0, "storage issues travel without producing water")
	e.free()


func _old_stock_and_diversion() -> void:
	var e := Economy.new()
	e.import_state({"buildings": {"5": {"definition_index": 5, "level": 1, "storage_inventory": {"wood": 15}},
		"13": {"definition_index": 13, "level": 1}}})
	e.set_logistics_cell(5, Vector2i(-7, 3))
	e.set_logistics_cell(13, Vector2i(4, 10))
	var order := _job(e, 5, 13, "wood")
	_expect(order.get("amount") == 15 and order.get("source_cell") == Vector2i(-7, 3) and order.get("destination_cell") == Vector2i(4, 10), "old warehouse supplies sawmill when plaza is empty")
	_expect(e.get_snapshot().wood == 0 and e.get_total_stock().wood == 15 and e.get_resource_flow_snapshot().wood.gained_total == 0, "legacy stock is an opening balance")
	_haul(e, 5, 13, "wood", 2)
	e.set_assigned_workers(13, 1, 1)
	e.run_production_tick()
	# 加工厂物理成品（木板）写入本厂独立货仓 storage_inventory，而非 output_inventory。
	_expect(e.get_building_snapshot(13).storage_inventory.get("plank", 0) == 1 and e.get_building_snapshot(13).output_inventory.is_empty() and e.get_resource_flow_snapshot().wood.spent_total == 2, "old warehouse wood produces a plank into sawmill own storage")
	e.take_logistics_goods(5, "wood", 3)
	var restored := Economy.new()
	_expect(restored.import_state(JSON.parse_string(JSON.stringify(e.export_state()))).ok, "in-flight state reads from JSON")
	_expect(restored.get_total_stock() == e.get_total_stock() and restored.get_resource_flow_snapshot() == e.get_resource_flow_snapshot(), "reload preserves all locations and counters")
	restored.remove_building(13, Vector2i(4, 10))
	_expect(not restored.put_logistics_goods(13, "wood", 3) and restored.export_state().in_transit.wood == 3, "missing destination leaves cargo in pack")
	_expect(restored.put_logistics_goods(0, "wood", 3) and not restored.put_logistics_goods(0, "wood", 3), "redirected cargo arrives once")
	e.register_carried_goods("stone", 7)
	_expect(e.get_resource_flow_snapshot().stone.gained_total == 0 and e.put_logistics_goods(0, "stone", 7), "legacy pack migration is not a harvest")
	e.free()
	restored.free()


func _world_registry_piles() -> void:
	var e := Economy.new()
	var first := e.add_ground_goods(Vector2i(-3, 5), {"wood": 7}, true)
	var second := e.add_ground_goods(Vector2i(8, -6), {"stone": 4}, true)
	e.take_logistics_goods(first, "wood", 2)
	var saved := e.export_state()
	_expect(saved.ground_piles.has(str(first)) and saved.ground_piles.has(str(second)), "world-compatible pile IDs before serialization")
	var registry := Registry.new()
	var registered := registry.register({"id": "test.town", "scenario": "test", "kind": "system", "cell": Vector2i.ZERO, "metadata": saved})
	_expect(registered.ok, "registry accepts multiple negative pile IDs")
	var path := "user://smoke-physical-piles-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var restored := Economy.new()
	if registered.ok:
		_expect(registry.save_snapshot(path).ok, "write through real save-slot serializer")
		var copy := Registry.new()
		_expect(copy.load(path).ok, "read committed registry file")
		var metadata: Dictionary = copy.get_element("test.town").metadata
		_expect(restored.import_state(metadata).ok and restored.get_total_stock() == e.get_total_stock(), "all stored piles and two carried pieces survive")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		_expect(_job(restored, first, 0, "wood").source_cell == Vector2i(-3, 5) and _job(restored, second, 0, "stone").source_cell == Vector2i(8, -6), "workers can locate both restored pickup points")
		_haul(restored, first, 0, "wood", 5)
		_haul(restored, second, 0, "stone", 4)
		_expect(restored.put_logistics_goods(0, "wood", 2), "deliver earlier partial pickup")
		_expect(restored.get_logistics_jobs().is_empty() and restored.get_snapshot().wood == 7 and restored.get_snapshot().stone == 4, "both piles fully delivered once")
		_expect(restored.get_resource_flow_snapshot().wood.gained_total == 7 and restored.get_resource_flow_snapshot().stone.gained_total == 4, "restored pile transport has zero turnover")
	# 旧版内存导出可能保留整型键且无下一个编号。
	saved.ground_piles = {first: saved.ground_piles[str(first)], second: saved.ground_piles[str(second)]}
	saved.erase("next_pile_id")
	_expect(restored.import_state(saved).ok and restored.add_ground_goods(Vector2i.ZERO, {"coal": 1}, true) < second, "legacy pile IDs do not collide with the next new pile")
	e.free()
	restored.free()


func _clearing_and_cancellation() -> void:
	var e := Economy.new()
	var patch := {"wood": 7, "crop": 2}
	var failed := e.add_ground_goods(Vector2i(2, 4), patch, true)
	e.rollback_ground_goods(failed)
	_expect(e.get_total_stock().wood == 0 and e.get_resource_flow_snapshot().wood.gained_total == 0 and e.get_logistics_jobs().is_empty(), "rejected clearing restores both ledgers")
	var pile := e.add_ground_goods(Vector2i(2, 4), patch, true)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(e.export_state()))
	e.import_state(saved)
	_expect(_job(e, pile, 0, "wood").get("source_cell") == Vector2i(2, 4), "ground pickup coordinates survive JSON")
	_expect(e.get_snapshot().wood == 0 and e.get_resource_flow_snapshot().wood.gained_total == 7 and e.get_resource_flow_snapshot().crop.gained_total == 2, "clearing takes only remaining wood and fruit")
	e.place_building(1, 0)
	_haul(e, pile, 0, "wood", 7)
	_haul(e, 0, 1, "wood", 7)
	var cancelled := e.remove_building(1, Vector2i(-4, -5))
	_expect(cancelled.refund == {"wood": 7} and e.get_resource_flow_snapshot().wood.spent_total == 0 and e.get_resource_flow_snapshot().wood.gained_total == 7, "cancelled worksite creates no extra recovered units")
	_haul(e, cancelled.pile, 0, "wood", 7)
	_haul(e, pile, 0, "crop", 2)
	_expect(e.get_logistics_jobs().is_empty() and e.get_snapshot().wood == 7 and e.get_snapshot().crop == 2, "all ground piles exhaust")
	e.free()
