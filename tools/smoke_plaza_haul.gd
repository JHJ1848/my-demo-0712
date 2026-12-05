extends SceneTree

## 隔离的缓冲补货、真实提货量和空间声验证，不创建游戏窗口。
const Economy = preload("res://src/economy/economy.gd")
const Sounds = preload("res://src/audio/worker-sounds.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_continuous_production()
	_check_urgent_deliveries()
	_check_storage_withdrawal()
	_check_pickup_sound()
	_check_main_loading()
	print("smoke_plaza_haul: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", message)


func _job(e: Economy, source: int, destination: int, resource: String) -> Dictionary:
	for job: Dictionary in e.get_logistics_jobs():
		if job.source == source and job.destination == destination and job.resource == resource:
			return job
	return {}


func _check_continuous_production() -> void:
	var e := Economy.new()
	e.import_state({"resources": {"crop": 20}, "buildings": {"3": {
		"definition_index": 2, "level": 1, "input_inventory": {"crop": 10},
		"assigned_workers": 1, "present_workers": 1}}})
	for tick in range(1, 6):
		e.run_production_tick()
		var supply := _job(e, 0, 3, "crop")
		var outgoing := _job(e, 3, 0, "food")
		_check(supply.amount == tick and supply.available == 20 and supply.needed == tick, "existing input claim can read its real quantity")
		_check(supply.batch_ready == (tick == 5) and supply.batch_min_amount == 5, "refill at the five-cycle low water mark")
		_check(outgoing.amount == 2 * tick and outgoing.batch_ready == (tick == 5), "food waits for ten while remaining claimable")
	var before := e.get_resource_flow_snapshot()
	_check(e.take_logistics_goods(0, "crop", 5) == 5 and e.put_logistics_goods(3, "crop", 5), "five crop refills the kitchen to ten")
	_check(e.take_logistics_goods(3, "food", 10) == 10 and e.put_logistics_goods(0, "food", 10), "ten finished units reach the square")
	_check(e.get_building_snapshot(3).input_inventory.crop == 10 and e.get_snapshot().food == 10, "both batches reach the actual destinations")
	_check(e.get_resource_flow_snapshot() == before and before.crop.spent_total == 5 and before.food.gained_total == 10, "hauls preserve both cumulative counters")
	e.free()


func _check_urgent_deliveries() -> void:
	var e := Economy.new()
	e.import_state({"resources": {"wood": 1}, "buildings": {
		"1": {"definition_index": 13, "level": 1, "input_inventory": {"wood": 10}, "output_inventory": {"plank": 1}},
		"2": {"definition_index": 0, "level": 1, "is_constructing": true, "materials": {"wood": 19}},
		"3": {"definition_index": 0, "level": 1, "upgrade_pending": true, "materials": {"wood": 39}},
		"4": {"definition_index": 5, "level": 1, "storage_orders": {"wood": 1}},
		"5": {"definition_index": 10, "level": 1, "is_constructing": true, "materials": {"stone": 20, "plank": 9}},
		"6": {"definition_index": 13, "level": 1}}})
	var partial := _job(e, 0, 1, "wood")
	_check(partial.amount == 1 and partial.needed == 10 and not partial.batch_ready, "one available unit does not start a routine ten-unit refill")
	for destination in [2, 3, 4, 6]:
		var urgent := _job(e, 0, destination, "wood")
		_check(urgent.amount == 1 and urgent.batch_ready and urgent.batch_min_amount == 1, "one unit immediately serves site, upgrade, order or stopped production")
	var plank := _job(e, 1, 0, "plank")
	_check(plank.amount == 1 and plank.batch_ready and plank.batch_min_amount == 1, "downstream's last plank releases an incomplete output batch")
	e.refund({"plank": 1})
	_check(not _job(e, 1, 0, "plank").batch_ready, "a plank already available at the square covers the downstream shortage")
	e.import_state({"buildings": {
		"1": {"definition_index": 10, "level": 1, "selected_production_id": "coal_mining", "output_inventory": {"coal": 1}},
		"2": {"definition_index": 3, "level": 1, "storage_orders": {"coal": 1}}}})
	_check(_job(e, 1, 0, "coal").batch_ready, "one coal can complete the store order at a blacksmith also waiting for recipe coal")
	e.free()


func _check_storage_withdrawal() -> void:
	var e := Economy.new()
	e.import_state({"buildings": {"1": {"definition_index": 13, "level": 1,
		"output_inventory": {"plank": 2}, "storage_inventory": {"plank": 1}}}})
	_check(not _job(e, 1, 0, "plank").batch_ready and e.withdraw_storage(1, "plank", 1).ok, "player requests a single unit of the factory's own product")
	var restored := Economy.new()
	restored.import_state(JSON.parse_string(JSON.stringify(e.export_state())))
	var outgoing := _job(restored, 1, 0, "plank")
	_check(outgoing.amount == 3 and outgoing.batch_ready, "explicit pickup survives a save with factory products")
	_check(restored.take_logistics_goods(1, "plank", 1) == 1 and restored.put_logistics_goods(0, "plank", 1), "actual requested unit ships once")
	_check(not _job(restored, 1, 0, "plank").batch_ready and restored.get_total_stock().plank == 3 and restored.get_resource_flow_snapshot().plank.gained_total == 0, "remaining ordinary product can batch with no duplicated stock")
	e.free()
	restored.free()


func _check_pickup_sound() -> void:
	var camera := Camera2D.new()
	root.add_child(camera)
	camera.make_current()
	var sounds := Sounds.new()
	root.add_child(sounds)
	var at := camera.get_screen_center_position() + Vector2(14, 5)
	var player: AudioStreamPlayer2D = sounds._pickups.front()
	sounds.plaza_material_picked(at, 0, 20)
	sounds.plaza_material_picked(at + Vector2(600, 0), 20, 20)
	_check(not player.playing, "empty and distant pickups leave the voice free")
	var last_db := -INF
	for units in range(1, 21):
		sounds.plaza_material_picked(at, units, 20)
		_check(player.playing and player.stream == Sounds.MATERIAL_PICKUP and player.global_position == at, "single crate sound starts at the pickup point")
		_check(player.volume_db > last_db and player.volume_db < 0.0, "each additional unit raises gain with headroom")
		last_db = player.volume_db
		player.stop()
	_check(player.bus == &"Workers" and player.attenuation == 1.5 and player.max_distance == 490.0, "pickup uses the existing spatial worker mix")
	_check(sounds._pickups.all(func(p): return not p.playing), "one pickup starts at most one voice")
	sounds.free()
	camera.free()


func _check_main_loading() -> void:
	node_added.connect(preload("res://tools/smoke_game_save.gd").silence_fixture_music)
	paused = true
	var main := preload("res://src/main.tscn").instantiate()
	var path := "user://plaza-haul-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	main.save_path = path
	main.generation_seed = 9173
	root.add_child(main)
	var e: Economy = main._economy
	var manager = main._worker_manager
	var sounds: Sounds = main.get_node("WorkerSounds")
	var square: Vector2i = main._town_square_center_cell()
	var pickup_position: Vector2 = main.grid.cell_to_world_center(square)
	main.camera.position = pickup_position
	main.camera.reset_smoothing()
	main.camera.force_update_scroll()
	manager.remove_all_workers()
	main._spawn_worker("carrier", 0, square, "搬运工", square)
	e.register_building(81, 5)
	e.set_logistics_cell(81, square + Vector2i(5, 0))
	e.refund({"wood": 20})
	e.deposit_storage(81, "wood", 20)
	var claim: Dictionary = _job(e, 0, 81, "wood")
	manager.restore_worker_logistics("carrier", claim.merged({"phase": "pickup", "cargo": {}}))
	manager._process(0.25)
	var rows: Array = main.get_worker_monitor_rows()
	_check(rows.size() == 1 and rows[0].task == "广场装料 · 木材 ×20", "formal worker monitor shows the reserved material and quantity during loading")
	_check(e.get_snapshot().wood == 20 and sounds._pickups.all(func(p): return not p.playing), "no debit or pickup sound while the load is pending")
	manager._process(0.75)
	var voices := sounds._pickups.filter(func(p): return p.playing)
	_check(voices.size() == 1 and voices[0].global_position == pickup_position and is_equal_approx(voices[0].volume_db, -11.0), "one successful full pickup reaches the spatial player through Main")
	_check(e.get_snapshot().wood == 0 and manager.get_worker_snapshot("carrier").cargo == {"wood": 20}, "the formal signal coincides with the physical debit")
	main._is_restarting = true
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
