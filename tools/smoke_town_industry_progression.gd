extends SceneTree

## 零库存完整建镇。玩家只放建筑、选择两座矿井的矿种、申请升级。
## 不注入资源、经验、工位或运单。使用隔离 user:// 和正式主场景。
const MainScene := preload("res://src/main.tscn")
const LIMIT_SECONDS := 1800
const STEPS_PER_SECOND := 8
const PLAN := [
	{"index": 0, "cell": Vector2i(6, -5)},
	{"index": 13, "cell": Vector2i(6, 2)},
	{"index": 10, "cell": Vector2i(-11, 2), "recipe": "iron_mining"},
	{"index": 10, "cell": Vector2i(-11, -5), "recipe": "coal_mining"},
	{"index": 1, "cell": Vector2i(0, 7)},
	{"index": 17, "cell": Vector2i(-6, 7)},
	{"index": 14, "cell": Vector2i(-11, -11)},
	{"index": 2, "cell": Vector2i(6, 8)},
	{"index": 16, "cell": Vector2i(0, -11)},
	{"index": 15, "cell": Vector2i(12, 2)},
]
const GOODS := ["plank", "iron_ore", "coal", "crop", "meat", "leather", "wool", "iron_ingot", "food", "crafts", "gold"]


class SilentBackground extends "res://src/audio/background_music.gd":
	func _play_random_track() -> void:
		pass


var main
var economy
var workers
var sites: Array[int] = []
var completed := 0
var foundry := -1
var market := -1
var level := 1
var first_stock := {}
var first_delivery := {}
var gold_carried := false
var second := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# 暂停实时计时器。每模拟秒推进八次工人，再按正式配方结算一次。
	paused = true
	main = MainScene.instantiate()
	main.get_node("BackgroundMusic").set_script(SilentBackground)
	main.save_path = "user://industry-progression-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	main.generation_seed = 23
	root.add_child(main)
	current_scene = main
	await process_frame
	economy = main._economy
	workers = main._worker_manager
	workers.set_dispatch_seed(37)
	if main.get_building_count() != 1 or economy.get_total_stock().values().any(func(n): return n != 0):
		_fail("expected only the starter plaza and zero town stock")
		return

	for t in range(LIMIT_SECONDS + 1):
		second = t
		var error := _advance_plan()
		if not error.is_empty():
			_fail(error)
			return
		var stock: Dictionary = economy.get_total_stock()
		for key in GOODS:
			if stock[key] > 0 and not first_stock.has(key):
				first_stock[key] = t
				print("FIRST ", key, " ", t)
		if completed == PLAN.size() and level == 4 and first_stock.has_all(GOODS) and first_delivery.has_all(GOODS) and gold_carried:
			var flow: Dictionary = economy.get_resource_flow_snapshot()
			for key in GOODS:
				if flow[key].gained_total <= 0:
					_fail("missing real production for " + key)
					return
			if economy.get_building_snapshot(market).last_sale.is_empty():
				_fail("gold without a recorded market sale")
				return
			print("smoke_town_industry_progression: PASS seconds=", t, " foundry=4 first=", first_stock, " plaza=", first_delivery)
			var path: String = main.save_path
			main.free()
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			quit(0)
			return
		if t == LIMIT_SECONDS:
			break
		if t % 60 == 0:
			print("TIME ", t, " town=", economy.get_town_snapshot().town_level, " stock=", stock,
				" jobs=", economy.get_logistics_jobs().size(), " completed=", completed)
		for step in STEPS_PER_SECOND:
			workers._process(1.0 / STEPS_PER_SECOND)
			_observe_delivery(t + float(step + 1) / STEPS_PER_SECOND)
		economy.run_production_tick()
		if t % 5 == 0:
			await process_frame
	_fail("simulation timeout")


func _advance_plan() -> String:
	if completed < sites.size():
		var id := sites[completed]
		var building: Dictionary = economy.get_building_snapshot(id)
		if building.is_constructing:
			return ""
		print("FINISH ", second, " ", building.id)
		if PLAN[completed].has("recipe"):
			var recipe: String = PLAN[completed].recipe
			main._select_building_for_inspection(id)
			main._select_building_production(recipe)
			if economy.get_building_snapshot(id).selected_production_id != recipe:
				return "mine selection failed " + recipe
		if building.id == "foundry":
			foundry = id
		elif building.id == "market":
			market = id
		completed += 1

	if completed < PLAN.size():
		var next: Dictionary = PLAN[completed]
		var unlock: Dictionary = economy.validate_building_unlock(next.index)
		if not unlock.ok:
			return "unexpected locked building %d %s" % [next.index, unlock.reason]
		var placed := _place(next.index, next.cell)
		if placed < 0:
			return "placement failed for index %d" % next.index
		sites.append(placed)
		return ""

	var furnace: Dictionary = economy.get_building_snapshot(foundry)
	if furnace.level != level:
		if furnace.level != level + 1:
			return "foundry skipped a level"
		level = furnace.level
		print("LEVEL ", level, " ", second)
	if level < 4 and not furnace.upgrade_pending and economy.validate_building_upgrade_unlock(foundry).ok:
		main._select_building_for_inspection(foundry)
		main._upgrade_selected_building()
		if not economy.get_building_snapshot(foundry).upgrade_pending:
			return "foundry upgrade order was rejected"
	return ""


func _place(index: int, preferred: Vector2i) -> int:
	var size: Vector2i = main.BUILDING_FOOTPRINTS[index]
	for radius in 12:
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell := preferred + Vector2i(dx, dy)
				if not main.grid.can_place(cell, size, true):
					continue
				var result: Dictionary = main._commit_building_placement(index, cell, true)
				if not result.ok:
					printerr("placement rejected ", result)
					return -1
				print("PLACE ", index, " at ", cell, " => ", result.placement_id)
				return int(result.placement_id)
	return -1


func _observe_delivery(at: float) -> void:
	# 同一秒可能先卸货又被下游取走，逐步观察广场并单独确认金币确实由工人携带。
	if first_delivery.size() < GOODS.size():
		var square: Dictionary = economy.get_snapshot()
		for key in GOODS:
			if square[key] > 0 and not first_delivery.has(key):
				first_delivery[key] = at
	if market < 0 or gold_carried:
		return
	for id in workers.get_worker_ids():
		var job: Dictionary = workers.export_worker_logistics(id)
		if job.get("source") == market and job.get("destination") == 0 and job.get("cargo", {}).get("gold", 0) > 0:
			gold_carried = true
			break


func _fail(reason: String) -> void:
	printerr("smoke_town_industry_progression: FAIL ", reason, " seconds=", second, " save=", main.save_path)
	printerr("completed=", completed, " level=", level, " first=", first_stock, " plaza=", first_delivery, " gold_carried=", gold_carried)
	printerr("town=", economy.get_town_snapshot(), " stock=", economy.get_total_stock(), " square=", economy.get_snapshot())
	for id in sites:
		printerr("SITE ", id, " ", economy.get_building_snapshot(id))
	printerr("jobs=", economy.get_logistics_jobs(), " workers=", main.get_worker_monitor_rows())
	main.free()
	quit(1)
