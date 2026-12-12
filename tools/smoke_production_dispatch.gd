extends "res://tools/smoke_foundation_haul.gd"

## 只设置已建工位和期初广场库存。取货、送货、到岗、生产及升级均由真实模拟推进。
const Options := preload("res://src/world/town_game_options.gd")
const FARM := 1
const KITCHEN := 2
const FOUNDRY := 14
const MARKET := 15
const WORKSHOP := 16
const RANCH := 17
const SIZE := Vector2i(5, 5)
var _loads := {}
var _opening := {}


func _run() -> void:
	_check_preferences()
	_check_kitchen()
	_check_one_worker()
	_check_chain()
	_check_market()
	_check_market_reservations()
	_check_recalled_sale()
	_check_upgrades()
	_world.free()
	print("smoke_production_dispatch: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check_preferences() -> void:
	Options.get_definitions()
	Options._config = ConfigFile.new()
	Options._config.set_value("game", "resource_priority_wood", 2.5)
	_expect(is_equal_approx(Options.get_value("resource_priority_wood"), 2.5), "existing resource preference survives")
	for key in ["meat", "wool", "leather", "crafts"]:
		_expect(Options.get_value("resource_priority_" + key) == 1.0, "old settings give %s neutral weight" % key)
	Options._config.clear()


func _town(stock: Dictionary, workers: int) -> void:
	seed(71) # 闲逛使用全局随机数，派工抽样另由 _setup 固定种子。
	_setup("wood", 1)
	_grid.remove_at(_node.cell)
	_economy.refund(stock)
	_opening = _economy.get_total_stock()
	_loads.clear()
	for i in workers:
		_add_worker("worker-%02d" % i, SQUARE, SQUARE)


func _site(index: int, origin: Vector2i, id: int = -1) -> void:
	if id < 0:
		id = index
	var meta := {"definition_index": index, "quarter_turns": 0, "mirrored": false}
	_grid.place_with_id(id, origin, SIZE, meta)
	var door: Vector2i = _manager.get_construction_entry_cell(origin, SIZE)
	_expect(door == origin + Vector2i(5, 2), "building %d uses its +X entrance" % index)
	var building: Dictionary = _economy.register_building(id, index).building
	_economy.set_logistics_cell(id, door)
	_manager.add_worksite(id, door, building.required_workers)


func _run_until(done: Callable, seconds: int) -> bool:
	for second in seconds:
		for frame in 10:
			_step(1)
			for worker: Dictionary in _manager._workers.values():
				if worker.cargo.is_empty() or not worker.has("logistics"):
					continue
				var job: Dictionary = worker.logistics
				var carried: Dictionary = _loads.get_or_add(Vector2i(job.source, job.destination), {})
				if not carried.has(job.resource):
					var source: Vector2i = SQUARE if job.source == 0 else _economy.get_logistics_cell(job.source)
					_expect(worker.cell == source, "first %s load starts at %s" % [job.resource, source])
				carried[job.resource] = true
		_economy.run_production_tick()
		if not _balanced():
			return false
		if done.call():
			return true
	return false


## 逐秒核对两本账。背包之和须等于经济在途，全镇总量须等于期初加新增减消耗。
func _balanced() -> bool:
	var carried := {}
	for worker: Dictionary in _manager._workers.values():
		for key in worker.cargo:
			carried[key] = carried.get(key, 0) + worker.cargo[key]
	var transit: Dictionary = _economy.export_state().in_transit
	var total: Dictionary = _economy.get_total_stock()
	var flow: Dictionary = _economy.get_resource_flow_snapshot()
	for key in total:
		var expected: int = _opening[key] + flow[key].gained_total - flow[key].spent_total
		if total[key] != expected or transit.get(key, 0) != carried.get(key, 0):
			_expect(false, "%s stock=%s expected=%d transit=%s carried=%s" % [key, total[key], expected, transit, carried])
			return false
	return true


func _check_kitchen() -> void:
	_town({"crop": 20}, 2)
	_site(KITCHEN, Vector2i(-8, -2))
	_run_until(func(): return false, 20)
	var kitchen: Dictionary = _economy.get_building_snapshot(KITCHEN)
	_expect(kitchen.input_inventory.get("crop", 0) > 0 and not kitchen.can_staff_production and _economy.get_total_stock().food == _opening.food, "crop alone reaches the kitchen but cannot staff it or produce food")


func _check_one_worker() -> void:
	_town({"iron_ore": 2, "coal": 1}, 1)
	_site(FOUNDRY, Vector2i(-8, -2))
	_expect(_run_until(func(): return _stock("iron_ingot") == 1, 90), "one worker supplies both inputs, staffs the foundry and brings back the final ingot")


func _check_chain() -> void:
	_town({"iron_ore": 40, "coal": 40, "plank": 40}, 11)
	_site(FARM, Vector2i(-8, -2))
	_site(RANCH, Vector2i(-8, 5))
	_site(FOUNDRY, Vector2i(-8, -9))
	_site(KITCHEN, Vector2i(2, 5))
	_site(WORKSHOP, Vector2i(2, -9))
	var ranch_jobs: Array = _manager._collect_jobs().filter(func(job): return job.id == "process_17")
	var choice: Dictionary = _manager._choose_worker_job("worker-00", ranch_jobs, {"leather": {"pressure": 0.7}})
	_expect(ranch_jobs.size() == 1 and choice.output_resource == "leather", "scarce leather raises the single joint production job")
	var produced := _run_until(func(): return _stock("food") > _opening.food and _stock("crafts") > Economy.MARKET_DEFAULT_RESERVE, 180)
	_expect(produced, "food and crafts reach the square through both staffed chains")
	_expect(_loads.get(Vector2i(FOUNDRY, 0), {}).has("iron_ingot"), "foundry ingots physically leave the factory")
	for key in ["meat", "wool", "leather"]:
		_expect(_loads.get(Vector2i(RANCH, 0), {}).has(key), "ranch ships " + key)
	for key in ["wool", "leather", "plank", "iron_ingot"]:
		_expect(_loads.get(Vector2i(0, WORKSHOP), {}).has(key), "workshop receives carried " + key)
	for key in ["crop", "meat"]:
		_expect(_loads.get(Vector2i(0, KITCHEN), {}).has(key), "kitchen receives carried " + key)
	_economy.set_production_paused(RANCH, true)
	_expect(_run_until(_ranch_empty, 90), "all three ranch output tails drain after production stops")
	_site(MARKET, Vector2i(-8, 12))
	_expect(_run_until(_sold_workshop_goods, 180), "workers sell workshop-made crafts and return market proceeds")
	print("CHAIN square=", _economy.get_snapshot())


func _sold_workshop_goods() -> bool:
	return _loads.get(Vector2i(0, MARKET), {}).has("crafts") and _economy.get_resource_flow_snapshot().crafts.spent_total > 0 and _stock("gold") > 0


func _ranch_empty() -> bool:
	for amount in _economy.get_building_snapshot(RANCH).output_inventory.values():
		if amount > 0:
			return false
	for worker: Dictionary in _manager._workers.values():
		if worker.get("logistics", {}).get("source") == RANCH:
			return false
	return true


func _check_market() -> void:
	_town({"crafts": Economy.MARKET_DEFAULT_RESERVE + 10}, 4)
	_economy.charge({"food": _stock("food")})
	_site(MARKET, Vector2i(-8, -2))
	var proceeds: int = 10 * Economy.MARKET_PRICES.crafts
	_expect(_run_until(func(): return _stock("gold") == proceeds, 90), "market exchanges ten surplus crafts for %d gold" % proceeds)
	_expect(_loads.get(Vector2i(0, MARKET), {}).has("crafts"), "workers carry sale goods to the market")
	_expect(_loads.get(Vector2i(MARKET, 0), {}).has("gold") and _stock("crafts") == Economy.MARKET_DEFAULT_RESERVE, "proceeds return physically and the reserve stays in the square")
	print("MARKET crafts=", _stock("crafts"), " gold=", _stock("gold"))


func _check_market_reservations() -> void:
	_town({"wood": Economy.MARKET_RESERVE.wood + 30}, 4)
	_economy.charge({"food": _stock("food")})
	_site(13, Vector2i(-8, -2))
	_manager._run_task_scheduler()
	_site(MARKET, Vector2i(-8, 5))
	_site(MARKET, Vector2i(2, 5), 85)
	_manager._run_task_scheduler()
	var sales := 0
	var saved := {}
	for id in _manager.get_worker_ids():
		var claim: Dictionary = _manager.export_worker_logistics(id)
		saved[id] = JSON.parse_string(JSON.stringify(claim))
		if claim.get("destination") in [MARKET, 85]:
			sales += claim.amount
	_expect(sales == 10, "two markets share ten surplus wood while the mill reserves twenty")
	_manager.remove_all_workers()
	for id in saved:
		_add_worker(id, SQUARE, SQUARE)
		_manager.restore_worker_logistics(id, saved[id])
	_manager._run_task_scheduler()
	var restored := 0
	for id in saved:
		var claim: Dictionary = _manager.export_worker_logistics(id)
		if claim.get("market_sale", false):
			restored += claim.amount
	_expect(restored == 10, "reloaded sale claims still share exactly the surplus")
	# 装料尚未完成时新增另一座锯木厂，可售量归零。
	_site(13, Vector2i(2, -9), 86)
	_run_until(func(): return false, 6)
	_expect(not _loads.has(Vector2i(0, MARKET)) and not _loads.has(Vector2i(0, 85)), "a new input deficit cancels both market pickups before payment")


func _check_recalled_sale() -> void:
	_town({"wood": Economy.MARKET_RESERVE.wood + 10}, 3)
	_economy.charge({"food": _stock("food")})
	_site(MARKET, Vector2i(-8, 12))
	_expect(_run_until(func(): return _loads.has(Vector2i(0, MARKET)), 10), "sale leaves the square before new demand")
	_site(WORKSHOP, Vector2i(-8, -2))
	_economy.add_town_exp(5000, "fixture")
	var upgrade: Dictionary = _economy.upgrade_building(WORKSHOP)
	_expect(upgrade.ok, "upgrade requests wood while a sale is in transit")
	var settled := func():
		var materials: Dictionary = _economy.get_building_snapshot(WORKSHOP).materials
		return (_loads.get(Vector2i(MARKET, 0), {}).has("wood")
			and _stock("wood") == _opening.wood - upgrade.cost.wood
			and materials.get("wood", 0) == upgrade.cost.wood)
	var returned := _run_until(settled, 90)
	_expect(returned and _economy.get_total_stock().gold == 0, "workers return recalled sale goods without selling them")


func _check_upgrades() -> void:
	_town({"wood": 500, "plank": 500, "stone": 500, "iron_ingot": 500}, 5)
	_site(WORKSHOP, Vector2i(-8, -2))
	_economy.add_town_exp(5000, "fixture")
	for target in range(2, 5):
		_loads.clear()
		var before: Dictionary = _economy.get_resource_flow_snapshot()
		var order: Dictionary = _economy.upgrade_building(WORKSHOP)
		if not order.ok:
			_expect(false, "upgrade order failed: %s" % order)
			return
		var reached := _run_until(func(): return _economy.get_building_snapshot(WORKSHOP).level == target, 180)
		_expect(reached, "workers complete level %d" % target)
		var after: Dictionary = _economy.get_resource_flow_snapshot()
		for key in order.cost:
			var spent: int = after[key].spent_total - before[key].spent_total
			_expect(_loads.get(Vector2i(0, WORKSHOP), {}).has(key) and spent == order.cost[key], "workers carry level %d %s and pay once" % [target, key])
		print("UPGRADE level=", target, " cost=", order.cost, " loads=", _loads)
