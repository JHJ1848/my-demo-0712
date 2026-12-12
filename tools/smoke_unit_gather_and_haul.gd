extends "res://tools/smoke_foundation_haul.gd"

const Options := preload("res://src/world/town_game_options.gd")
const DEPOT := 81
const DEPOT_ENTRY := Vector2i(8, 3)

var _pickup_events: Array[Dictionary] = []


func _run() -> void:
	Options.reset_defaults()
	_check_units(false)
	_check_units(true)
	_check_dispatch_time()
	_check_fruit_gather(false)
	_check_fruit_gather(true)
	_check_shared_warehouse()
	_check_canceled_pickup()
	_check_factory_haul()
	_check_multiple_inputs()
	_check_multiple_outputs()
	_check_ground_and_demolition()
	_check_whole_harvest()
	_check_growing_order()
	for amount in [1, 10, 20]:
		_check_plaza_loading(amount)
	_check_over_capacity()
	_check_loading_save()
	_check_loading_cancellation()
	_check_scarce_supply()
	_check_stalled_tail()
	_check_arrival_time()
	_check_sustained_mill()
	_world.free()
	print("smoke_unit_gather_and_haul: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check_whole_harvest() -> void:
	_setup("stone", 40, Vector2i(2, 2))
	for id in ["a", "b"]:
		_add_worker(id, SQUARE, Vector2i(9, 0))
	_mark_source()
	_manager._run_task_scheduler()
	_manager._process(0.25)
	_expect(_cargo("a", "stone") == 1 and _cargo("b", "stone") == 1 and _manager._workers.a.task_state == "gathering_marked_resource" and _manager._workers.b.task_state == "gathering_marked_resource", "two natural gatherers stay after their first unit")
	_manager._process(4.75)
	_expect(_cargo("a", "stone") == 20 and _cargo("b", "stone") == 20 and _stock("stone") == 0, "after five seconds both gatherers leave with twenty stone")
	_expect(_until(func(): return _stock("stone") == 40), "both full natural loads reach the plaza")


func _setup_order(demand: int) -> void:
	_setup("wood", 0)
	_pickup_events.clear()
	_manager.plaza_material_picked.connect(func(at: Vector2, amount: int, capacity: int):
		_pickup_events.append({"at": at, "amount": amount, "capacity": capacity, "time": _manager._elapsed}))
	_economy.place_starter_building(DEPOT, 5)
	_economy.set_logistics_cell(DEPOT, DEPOT_ENTRY)
	_economy.refund({"wood": demand})
	_economy.deposit_storage(DEPOT, "wood", demand)


func _check_growing_order() -> void:
	_setup_order(1)
	for id in ["a", "b", "c", "original"]:
		_add_worker(id, SQUARE, Vector2i(-7, 1))
		if id != "original":
			_manager.begin_drag(id)
	_manager._run_task_scheduler()
	for id in ["a", "b", "c"]:
		_manager.cancel_drag(id)
	for i in 19:
		_economy.refund({"wood": 1})
		_economy.deposit_storage(DEPOT, "wood", 1)
		_manager._run_task_scheduler()
	var amounts: Array[int] = []
	for id in _manager.get_worker_ids():
		amounts.append(int(_manager.export_worker_logistics(id).get("amount", 0)))
	print("growing order reservations ", amounts)
	_expect(amounts == [0, 0, 0, 20], "the existing traveler absorbs nineteen additions before any idle worker can claim them")
	var loads: Array[int] = []
	var balance := [_stock("wood")]
	_economy.resources_changed.connect(func(snapshot):
		if snapshot.wood < balance[0]:
			loads.append(balance[0] - snapshot.wood)
		balance[0] = snapshot.wood)
	_expect(_until(func(): return _economy.get_building_snapshot(DEPOT).storage_used == 20), "all twenty ordered wood physically reach the depot")
	print("growing order actual loads ", loads)
	_expect(loads == [20] and _pickup_events.size() == 1, "one full cartload and one pickup event fulfill the growing order")


func _check_plaza_loading(amount: int) -> void:
	_setup_order(amount)
	for id in ["a", "b", "c"]:
		_add_worker(id, SQUARE, SQUARE)
	_manager._run_task_scheduler()
	var duration := amount / 20.0
	_manager._process(duration - 0.001)
	var loading: Dictionary = _manager.export_worker_logistics("a")
	_expect(loading.get("phase") == "loading_at_plaza" and _cargo("a", "wood") == 0 and _stock("wood") == amount and _pickup_events.is_empty(), "%d wood stays in the square until %.3f seconds" % [amount, duration])
	_manager._process(0.001)
	_expect(_cargo("a", "wood") == amount and _stock("wood") == 0 and _manager._workers.a.sprite.position == _grid.cell_to_world_center(SQUARE), "%d wood is debited together at %.3f seconds at the square" % [amount, duration])
	_expect(_pickup_events.size() == 1 and _pickup_events[0].at == _grid.to_global(_grid.cell_to_world_center(SQUARE)) and _pickup_events[0].amount == amount and _pickup_events[0].capacity == 20 and is_equal_approx(_pickup_events[0].time, duration), "one positional pickup at %.3f seconds reports %d/20" % [duration, amount])


func _check_over_capacity() -> void:
	_setup_order(23)
	for id in ["a", "b", "c"]:
		_add_worker(id, SQUARE, SQUARE)
	_manager._run_task_scheduler()
	_expect(_manager.export_worker_logistics("a").get("amount") == 20 and _manager.export_worker_logistics("b").get("amount") == 3 and _manager.export_worker_logistics("c").is_empty(), "twenty-three ordered wood reserve a full load and an exact tail")
	_manager._process(0.15)
	_expect(_stock("wood") == 20 and _cargo("b", "wood") == 3 and _cargo("a", "wood") == 0, "only the three-piece tail leaves after 0.15 seconds")
	_manager._process(0.85)
	_expect(_stock("wood") == 0 and _cargo("a", "wood") == 20 and _pickup_events.size() == 2, "a twenty-piece load finishes at one second alongside the first carrier")


func _check_loading_save() -> void:
	_setup_order(20)
	_add_worker("a", SQUARE, SQUARE)
	_manager._run_task_scheduler()
	_manager._process(0.4)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_manager.export_worker_logistics("a")))
	_expect(saved.get("phase") == "loading_at_plaza" and is_equal_approx(saved.get("loading_elapsed", 0.0), 0.4) and _stock("wood") == 20, "a loading save retains elapsed time and an unpaid reservation")
	_manager.remove_all_workers()
	_manager._process(2.0)
	_add_worker("a", SQUARE, SQUARE)
	_manager.restore_worker_logistics("a", saved)
	_manager._process(0.0)
	_manager._process(0.599)
	_expect(_cargo("a", "wood") == 0 and _pickup_events.is_empty(), "loading restoration and a paused tick leave the balance untouched")
	_manager._process(0.001)
	_expect(_cargo("a", "wood") == 20 and _stock("wood") == 0 and _pickup_events.size() == 1, "only the remaining 0.60 seconds are charged after restore")
	saved = JSON.parse_string(JSON.stringify(_manager.export_worker_logistics("a")))
	_manager.remove_all_workers()
	_add_worker("a", SQUARE, SQUARE)
	_manager.restore_worker_logistics("a", saved)
	_expect(_until(func(): return _economy.get_building_snapshot(DEPOT).storage_used == 20) and _pickup_events.size() == 1, "restoring a paid load completes delivery without another pickup sound")
	_economy.withdraw_storage(DEPOT, "wood", 20)
	_expect(_until(func(): return _stock("wood") == 20) and _pickup_events.size() == 1, "shipping stored output to the plaza never emits a plaza pickup")


func _check_loading_cancellation() -> void:
	for remove_destination in [true, false]:
		_setup_order(20)
		_add_worker("a", SQUARE, SQUARE)
		_manager._run_task_scheduler()
		_manager._process(0.1)
		if remove_destination:
			_economy.remove_building(DEPOT, DEPOT_ENTRY)
		else:
			_economy.charge({"wood": 20})
		_manager._process(1.0)
		_expect(_manager.export_worker_logistics("a").is_empty() and _pickup_events.is_empty() and _stock("wood") == (20 if remove_destination else 0), "a canceled or exhausted loading order never withdraws goods or plays sound")


func _check_scarce_supply() -> void:
	_setup_order(20)
	_economy.charge({"wood": 19})
	for id in ["a", "b"]:
		_add_worker(id, SQUARE, SQUARE)
	_manager._run_task_scheduler()
	_manager._process(0.5)
	_expect(_stock("wood") == 1 and _manager.export_worker_logistics("a").is_empty() and _manager.export_worker_logistics("b").is_empty(), "a lone unit for a large shortage gets a short unstaffed batching window")
	_manager._process(0.5)
	_manager._process(0.05)
	_expect(_cargo("a", "wood") == 1 and _stock("wood") == 0 and _pickup_events.size() == 1, "bounded batching releases the only available unit after one second plus 0.05 seconds loading")


func _check_stalled_tail() -> void:
	_setup("stone", 0)
	var mine := 79
	var entry := Vector2i(6, 0)
	_economy.register_building(mine, 10)
	_economy.set_logistics_cell(mine, entry)
	_economy.set_assigned_workers(mine, 1, 1)
	_economy.run_production_tick()
	for id in ["a", "b"]:
		_add_worker(id, entry, entry)
	_manager._run_task_scheduler()
	_step(75)
	_expect(not _manager._workers.a.has("logistics") and _economy.get_building_snapshot(mine).output_inventory.stone == 2, "two pieces of normal mine output await a batch")
	_economy.run_production_tick()
	_manager._run_task_scheduler()
	_step(79)
	_expect(not _manager._workers.a.has("logistics") and _economy.get_building_snapshot(mine).output_inventory.stone == 4, "a changed tail waits its own eight seconds after two more pieces arrive")
	_manager._process(0.1)
	_manager._run_task_scheduler()
	_manager._process(0.0)
	_expect(_cargo("a", "stone") == 4 and _stock("stone") == 0, "exactly eight seconds of unchanged tail release four pieces even with production stopped")
	_expect(_until(func(): return _stock("stone") == 4), "the finite mine output actually reaches the square")


func _check_arrival_time() -> void:
	_setup_order(20)
	var start := SQUARE + Vector2i.LEFT
	_add_worker("a", start, start)
	_manager._run_task_scheduler()
	var travel := _grid.cell_to_world_center(start).distance_to(_grid.cell_to_world_center(SQUARE)) / WorkerManager.WALK_SPEED_PIXELS_PER_SECOND
	_manager._process(travel + 0.4)
	var loading: Dictionary = _manager.export_worker_logistics("a")
	_expect(loading.get("phase") == "loading_at_plaza" and is_equal_approx(loading.get("loading_elapsed", 0.0), 0.4) and _stock("wood") == 20, "a long frame spends only its time after physical arrival on loading")
	_manager._process(0.599)
	_expect(_cargo("a", "wood") == 0 and _pickup_events.is_empty(), "the traveling worker remains at the square until a full second has elapsed there")
	_manager._process(0.001)
	_expect(_cargo("a", "wood") == 20 and _pickup_events.size() == 1, "split and merged arrival frames debit the same twenty-piece load once")


func _check_sustained_mill() -> void:
	_setup("wood", 0)
	_economy.register_building(SAWMILL, 13)
	var entry := Vector2i(2, 0)
	_economy.set_logistics_cell(SAWMILL, entry)
	_manager.add_worksite(SAWMILL, entry, 1)
	_economy.refund({"wood": 200})
	_economy.take_logistics_goods(0, "wood", 20)
	_economy.put_logistics_goods(SAWMILL, "wood", 20)
	var loads: Array[int] = []
	var previous := [_stock("wood")]
	_economy.resources_changed.connect(func(snapshot):
		if snapshot.wood < previous[0]:
			loads.append(previous[0] - snapshot.wood)
		previous[0] = snapshot.wood)
	for i in 5:
		_add_worker("mill-%d" % i, SQUARE, SQUARE)
	for second in 60:
		_step(10)
		_economy.run_production_tick()
	print("mill 60s actual plaza loads ", loads)
	_expect(loads.size() >= 5 and loads.all(func(amount): return amount >= 10) and _stock("plank") >= 10, "five workers keep a mill running sixty seconds without a two-wood trip behind regular refills")


func _check_units(automatic: bool) -> void:
	_setup("wood", 30)
	_add_worker("worker", SQUARE, Vector2i(9, 0))
	if automatic:
		var coordinator := AutoGatherCoordinator.new()
		coordinator.configure(self, func(): return SQUARE, ["wood"])
		coordinator.commands_ready.connect(func(commands):
			_node.automatic = commands.front().op == "mark" and commands.front().id == "source"
			_mark_source())
		coordinator.apply_snapshot(_economy.get_snapshot())
		_expect(_node.get("automatic", false), "the built-in coordinator marks the available wood node")
	else:
		_mark_source()
	_manager._run_task_scheduler()
	if automatic:
		_manager._process(1.0)
	else:
		_manager._process(0.24)
		_expect(_cargo("worker", "wood") == 0, "no unit is taken before 0.25 seconds")
		_manager._process(0.01)
		_expect(_cargo("worker", "wood") == 1 and _node.remaining == 29, "one unit moves from source to backpack at 0.25 seconds")
		_manager._process(0.15)
		_manager._process(0.6)
	_expect(_cargo("worker", "wood") == 4 and _node.remaining == 26, "one second yields four units across manual or automatic dispatch, with split or merged frames")
	_expect(_stock("wood") == 0 and _economy.get_total_stock().wood == 4, "the four gathered units belong to the town and are still outside its warehouse")
	Options.set_value("gather_rate", 8)
	_manager._process(0.25)
	_expect(_cargo("worker", "wood") == 6, "the live gather rate applies to the next interval")
	Options.reset_defaults()
	_cancel_mark()
	var state: Dictionary = _manager.export_worker_logistics("worker")
	var saved_cell: Vector2i = _manager._workers.worker.cell
	_expect(state.phase == "delivery" and state.cargo.wood == 6 and state.source_node == "source", "canceling a partially gathered load saves its source and actual amount")
	_manager.remove_all_workers()
	_add_worker("worker", SQUARE, saved_cell)
	_manager.restore_worker_logistics("worker", JSON.parse_string(JSON.stringify(state)))
	_expect(_until(func(): return _stock("wood") == 6), "the restored partial load enters the square once")
	_expect(_manager._workers.worker.cell == SQUARE and _economy.get_total_stock().wood == 6 and _node.remaining == 24, "the node, backpack and square conserve every gathered unit")
	_expect(_economy.get_resource_flow_snapshot().wood.gained_total == 6, "six harvests are income once across cancellation, reload and unloading")


func has_active_auto_mark(_resource: String) -> bool:
	return _node.marked


func _check_dispatch_time() -> void:
	for frames in [[1.0], [0.3, 0.25, 0.45]]:
		_setup("wood", 10)
		_add_worker("worker", SQUARE, Vector2i(9, 0))
		_mark_source()
		for delta: float in frames:
			_manager._process(delta)
		_expect(_cargo("worker", "wood") == 2 and _node.remaining == 8, "half a second after the normal dispatch boundary gives two units in either frame partition")


func find_nearest_available(_resource: String, _anchor: Vector2i) -> Dictionary:
	return {"id": "source", "marked": _node.marked}


func find_nearest_fruit_tree(_from: Vector2i, _range: int, claims: Dictionary) -> Dictionary:
	return {"id": "source", "cell": _node.cell, "remaining_crop": _node.remaining} if _node.remaining > 0 and not claims.has("source") else {}


func harvest_fruit_crop(_source: String, amount: int) -> Dictionary:
	_expect(amount == 1, "one fruit per harvesting event")
	_node.remaining -= 1
	return {"amount": 1, "remaining_crop": _node.remaining}


func _check_fruit_gather(shared_entry: bool) -> void:
	_setup("crop", 5)
	var site := 30
	var kitchen := Vector2i(9, 0) if shared_entry else Vector2i(-4, -3)
	_economy.register_building(site, 2)
	_manager.add_worksite(site, kitchen, 1)
	_manager.request_kitchen_supply(site)
	_add_worker("picker", SQUARE, Vector2i(9, 0))
	_manager._run_task_scheduler()
	_manager._process(1.0)
	_expect(_cargo("picker", "crop") == 4 and _node.remaining == 1 and _economy.get_resource_flow_snapshot().crop.gained_total == 4, "one second at the fruit tree adds exactly four carried crops")
	_manager._process(0.25)
	_expect(_until(func(): return _economy.get_building_snapshot(site).input_inventory.get("crop", 0) == 5), "the five crops reach the kitchen's local input stock")
	_expect(_manager._workers.picker.cell == kitchen and _economy.get_resource_flow_snapshot().crop.gained_total == 5, "fruit delivery preserves the five original receipts")


func _check_shared_warehouse() -> void:
	_setup("wood", 0)
	for site in [61, 62]:
		_economy.place_building(site, 0)
		_economy.set_logistics_cell(site, Vector2i(site - 58, 2))
		_economy.register_collected_cargo("wood", 16)
		_economy.put_logistics_goods(site, "wood", 16)
	_economy.refund({"wood": 6})
	_add_worker("a", SQUARE, Vector2i(-4, 0))
	_add_worker("b", SQUARE, Vector2i(-4, 1))
	_manager._run_task_scheduler()
	_until(func(): return _manager._workers.a.has("logistics") and _manager._workers.b.has("logistics"))
	var first: Dictionary = _manager.export_worker_logistics("a")
	var second: Dictionary = _manager.export_worker_logistics("b")
	_expect(first.get("amount") == 4 and second.get("amount") == 2 and first.destination != second.destination, "two sites each needing four reserve four and two from a shared six wood")
	_expect(_until(func(): return _stock("wood") == 0 and _economy.get_building_snapshot(61).materials.wood + _economy.get_building_snapshot(62).materials.wood == 38), "both non-production destinations receive their separately reserved wood")


func _check_canceled_pickup() -> void:
	_setup("wood", 0)
	var store := 63
	_economy.register_building(store, 6)
	_economy.select_production_option(store, "sell_wood")
	_economy.set_logistics_cell(store, Vector2i(5, -2))
	_economy.refund({"wood": 3})
	_add_worker("carrier", SQUARE, SQUARE)
	_manager._run_task_scheduler()
	_until(func(): return _manager._workers.carrier.has("logistics"))
	_expect(_manager.export_worker_logistics("carrier").get("amount") == 3, "a store orders three wood for its current recipe")
	_economy.select_production_option(store, "sell_coal")
	_manager._process(0.15)
	_expect(_manager.export_worker_logistics("carrier").is_empty() and _stock("wood") == 3, "a recipe canceled between dispatch and pickup leaves all wood at its source")


func _check_factory_haul() -> void:
	_setup("wood", 0)
	var entry := Vector2i(8, -3)
	_economy.register_building(SAWMILL, 13)
	_economy.set_logistics_cell(SAWMILL, entry)
	_manager.add_worksite(SAWMILL, entry + Vector2i(2, 0), 1)
	_economy.refund({"wood": 10})
	_add_worker("worker", Vector2i(-5, 0), Vector2i(-5, 0))
	_manager._run_task_scheduler()
	_until(func(): return _manager._workers.worker.has("logistics"))
	var pickup: Dictionary = _manager.export_worker_logistics("worker")
	_expect(pickup.phase == "pickup" and pickup.source == 0 and pickup.destination == SAWMILL and _stock("wood") == 10, "booking an input delivery leaves source stock untouched")
	var initial_gain: int = _economy.get_resource_flow_snapshot().wood.gained_total
	_manager.remove_all_workers()
	_add_worker("worker", Vector2i(-5, 0), Vector2i(-5, 0))
	_manager.restore_worker_logistics("worker", JSON.parse_string(JSON.stringify(pickup)))
	_add_worker("other", Vector2i(-4, 0), Vector2i(-4, 0))
	_manager._run_task_scheduler()
	_expect(not _manager._workers.other.has("logistics"), "a restored unpaid reservation prevents another worker from booking the same demand")
	_expect(_until(func(): return _cargo("worker", "wood") > 0), "the reserved stock is picked up upon reaching the square")
	var amount := _cargo("worker", "wood")
	_expect(_manager._workers.worker.cell == SQUARE and _stock("wood") == 10 - amount and _economy.get_building_snapshot(SAWMILL).input_inventory.is_empty(), "input held in transit is absent from the factory")
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		_grid.place(SQUARE + direction, Vector2i.ONE)
	_step(15)
	_expect(_cargo("worker", "wood") == amount and _manager._workers.worker.cell == SQUARE and _economy.get_building_snapshot(SAWMILL).input_inventory.is_empty(), "a blocked delivery waits with its full load outside the factory")
	var delivery: Dictionary = _manager.export_worker_logistics("worker")
	_manager.remove_all_workers()
	_add_worker("worker", SQUARE, SQUARE)
	_manager.restore_worker_logistics("worker", JSON.parse_string(JSON.stringify(delivery)))
	_grid.remove_at(SQUARE + Vector2i.RIGHT)
	_expect(_until(func(): return _economy.get_building_snapshot(SAWMILL).input_inventory.get("wood", 0) == amount), "restored picked goods reach the intended factory without a second withdrawal")
	_expect(_manager._workers.worker.cell == entry and _economy.get_total_stock().wood == 10, "actual delivery changes ownership at the factory doorway")
	_expect(_economy.get_resource_flow_snapshot().wood.gained_total == initial_gain, "shipping inputs to a factory records no new town income")
	_expect(_until(func(): return _economy.get_building_snapshot(SAWMILL).present_workers == 1), "a real worker takes the newly executable production job")
	_economy.run_production_tick()
	var mill: Dictionary = _economy.get_building_snapshot(SAWMILL)
	_expect(mill.output_inventory.plank == 1 and _stock("plank") == 0 and _economy.get_total_stock().wood == 8, "one on-site cycle creates local output and consumes local inputs")
	for i in 400:
		if _stock("plank") > 0:
			break
		_step(1)
		if i % 10 == 9:
			_economy.run_production_tick()
	_expect(_stock("plank") > 0 and _manager._workers.worker.cell == SQUARE, "the same worker can finish processing and haul the actual output home")


func _check_multiple_inputs() -> void:
	_setup("wood", 0)
	var site := 85
	_economy.register_building(site, 3)
	_economy.select_production_option(site, "iron_forging")
	_manager.add_worksite(site, Vector2i(8, -3), 1)
	_economy.refund({"coal": 3, "iron_ore": 6})
	_add_worker("a", SQUARE, SQUARE)
	_add_worker("b", SQUARE, SQUARE)
	_manager._run_task_scheduler()
	_until(func(): return _manager._workers.a.has("logistics") and _manager._workers.b.has("logistics"))
	var a: Dictionary = _manager.export_worker_logistics("a")
	var b: Dictionary = _manager.export_worker_logistics("b")
	_expect(a.resource != b.resource and a.destination == site and b.destination == site, "different input materials for one recipe have independent reservations")
	_expect(_until(func(): return _economy.get_building_snapshot(site).is_operational), "the multi-input producer starts only after both materials and a worker arrive")


func _check_multiple_outputs() -> void:
	_setup("wood", 0)
	var depot := 77
	_economy.register_building(depot, 5)
	_economy.set_logistics_cell(depot, Vector2i(-6, 2))
	var saved: Dictionary = _economy.export_state()
	saved.buildings[str(depot)].output_inventory = {"coal": 4, "iron_ingot": 6}
	_economy.import_state(saved)
	_add_worker("a", SQUARE, SQUARE)
	_add_worker("b", SQUARE, SQUARE)
	_manager._run_task_scheduler()
	var first: Dictionary = _manager.export_worker_logistics("a")
	var second: Dictionary = _manager.export_worker_logistics("b")
	_expect(first.source == depot and second.source == depot and first.resource != second.resource, "two saved outputs at the same building produce independent physical orders")
	_expect(_until(func(): return _stock("coal") == 4 and _stock("iron_ingot") == 6), "both saved outputs reach the warehouse intact")
	_expect(_economy.get_resource_flow_snapshot().iron_ingot.gained_total == 0, "moving saved products adds no new income")


func _check_ground_and_demolition() -> void:
	_setup("wood", 0)
	var origin := Vector2i(6, 3)
	_grid.place(origin, Vector2i(3, 2))
	var pile: int = _economy.add_ground_goods(origin, {"stone": 7})
	_add_worker("carrier", SQUARE, SQUARE)
	_manager._run_task_scheduler()
	var pickup: Dictionary = _manager.export_worker_logistics("carrier")
	_expect(pickup.source == pile and pickup.source_cell == [origin.x, origin.y] and pickup.phase == "pickup", "ground pile reservation preserves its negative ID and world cell")
	_manager.remove_all_workers()
	_add_worker("carrier", SQUARE, SQUARE)
	_manager.restore_worker_logistics("carrier", JSON.parse_string(JSON.stringify(pickup)))
	_expect(_until(func(): return _cargo("carrier", "stone") == 7), "a saved pile under a building can be picked up at its reachable perimeter")
	var at: Vector2i = _manager._workers.carrier.cell
	var occupied := Rect2i(origin, Vector2i(3, 2))
	_expect(occupied.grow(1).has_point(at) and not occupied.has_point(at) and _stock("stone") == 0, "the carrier physically reaches the pile perimeter before taking it")
	_expect(_until(func(): return _stock("stone") == 7), "all ground goods arrive at the square")
	_economy.register_building(SAWMILL, 13)
	var entry := Vector2i(13, 3)
	_economy.set_logistics_cell(SAWMILL, entry)
	_manager.add_worksite(SAWMILL, entry, 1)
	_economy.refund({"wood": 2})
	_expect(_until(func(): return _cargo("carrier", "wood") == 2), "the carrier takes the factory's two wood")
	_expect(_until(func(): return _manager._workers.carrier.cell != SQUARE), "the carrier leaves the square before the destination is demolished")
	_economy.remove_building(SAWMILL, entry)
	_manager.remove_worksite(SAWMILL)
	_expect(_stock("wood") == 0 and _cargo("carrier", "wood") == 2, "demolition leaves the in-flight load on its carrier")
	_expect(_until(func(): return _stock("wood") == 2), "the displaced cargo is physically returned to the square")
