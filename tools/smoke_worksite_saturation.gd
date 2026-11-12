extends SceneTree

## 工位补员的库存感知：产出饱和（>= HIGH 120）暂停自动补员并在岗工人自行离岗，
## 解除需库存 < LOW 30（滞回）；未饱和时产出最稀缺（库存最低）的工位优先补员。
const MainScene := preload("res://src/main.tscn")
const SAVE_PATH := "user://smoke-worksite-saturation.json"

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var main := MainScene.instantiate()
	main.save_path = SAVE_PATH
	main.generation_seed = 23
	root.add_child(main)
	await process_frame
	var manager = main.get_node("WorkerManager")

	# 只保留 worker-1/2，排除其余工人干扰分配断言（开局工人数随版本变化，动态清理）。
	# 精灵一并释放：role_layer 残留的孤儿精灵会让 main._update_item_hover 取快照时访问空字典的 cell 键。
	for wid in manager._workers.keys():
		if wid != "worker-1" and wid != "worker-2":
			var orphan: Dictionary = manager.get_worker_snapshot(wid)
			if is_instance_valid(orphan.get("sprite")):
				orphan["sprite"].queue_free()
			manager._workers.erase(wid)

	var farm_index := _find_definition(main, "农场")
	var iron_index := _find_definition(main, "炼铁厂")
	_expect(farm_index >= 0 and iron_index >= 0, "farm and ironworks definitions exist")
	var farm_id := _place(main, Vector2i(8, 2), farm_index)
	var iron_id := _place(main, Vector2i(8, 10), iron_index)
	_expect(farm_id > 0 and iron_id > 0 and manager._worksites.has(farm_id) and manager._worksites.has(iron_id), "both production worksites registered")
	var farm_out: String = main._economy.get_building_snapshot(farm_id)["output_per_second"].keys()[0]
	var iron_out: String = main._economy.get_building_snapshot(iron_id)["output_per_second"].keys()[0]

	# 阶段 A：稀缺优先——库存低的产出工位先补员。
	_set_stock(main, iron_out, 60)
	_set_stock(main, farm_out, 0)
	_reset_worker(manager, "worker-1")
	_reset_worker(manager, "worker-2")
	manager._refresh_assignments()
	_expect(_worksite_of(manager, "worker-1") == farm_id and _worksite_of(manager, "worker-2") == iron_id, "scarcer output (farm 0 < iron 60) is staffed first")
	_set_stock(main, farm_out, 80)
	_set_stock(main, iron_out, 10)
	_reset_worker(manager, "worker-1")
	_reset_worker(manager, "worker-2")
	manager._refresh_assignments()
	_expect(_worksite_of(manager, "worker-1") == iron_id and _worksite_of(manager, "worker-2") == farm_id, "priority follows stock, not placement order (iron 10 < farm 80)")

	# 阶段 B：双产出均饱和——完全停止自动补员（双击清空后冷却结束也不会回填）。
	_set_stock(main, farm_out, 200)
	_set_stock(main, iron_out, 200)
	_reset_worker(manager, "worker-1")
	_reset_worker(manager, "worker-2")
	manager._refresh_assignments()
	_expect(_worksite_of(manager, "worker-1") == -1 and _worksite_of(manager, "worker-2") == -1, "saturated outputs block all auto-assignment")

	# 阶段 C：滞回——库存回落到 40（>= LOW）仍饱和；降到 10（< LOW）才恢复补员。
	_set_stock(main, farm_out, 0)
	_set_stock(main, iron_out, 40)
	_reset_worker(manager, "worker-1")
	_reset_worker(manager, "worker-2")
	manager._refresh_assignments()
	_expect(_worksite_of(manager, "worker-1") == farm_id and _worksite_of(manager, "worker-2") == -1, "ironworks stays gated at 40 (hysteresis band)")
	_set_stock(main, iron_out, 10)
	_reset_worker(manager, "worker-1")
	_reset_worker(manager, "worker-2")
	manager._refresh_assignments()
	_expect(_worksite_of(manager, "worker-2") == iron_id, "ironworks refills after stock drops below 30")

	# 阶段 D：在岗工人面对饱和产出白站 10 秒后自行离岗，并被重新派往稀缺工位。
	# 只留 worker-1：worker-2 若被补员到农场，离岗时会给农场加 15s 冷却，干扰 worker-1 的回填断言。
	var orphan2: Dictionary = manager.get_worker_snapshot("worker-2")
	if is_instance_valid(orphan2.get("sprite")):
		orphan2["sprite"].queue_free()
	manager._workers.erase("worker-2")
	_set_stock(main, farm_out, 0)
	_set_stock(main, iron_out, 200)
	_reset_worker(manager, "worker-1")
	var staffed: Dictionary = manager.get_worker_snapshot("worker-1")
	staffed["worksite_id"] = iron_id
	staffed["preferred_worksite_id"] = iron_id
	manager._workers["worker-1"] = staffed
	manager._refresh_assignments()
	_expect(_worksite_of(manager, "worker-1") == iron_id, "manually retained worker stays at a saturated worksite")
	for _step in 120:
		if _worksite_of(manager, "worker-1") != iron_id:
			break
		manager._process(0.1)
	_expect(_worksite_of(manager, "worker-1") == farm_id, "staffed worker leaves a saturated worksite after 10s and joins the scarce one")
	_expect(manager._worksite_auto_assign_cooldowns.has(iron_id), "leaving sets the auto-assign cooldown on the saturated worksite")

	main.queue_free()
	await process_frame
	_finish()


func _find_definition(main, building_name: String) -> int:
	for i in main._building_definitions.size():
		if main._building_definitions[i]["name"] == building_name:
			return i
	return -1


func _place(main, origin: Vector2i, definition_index: int) -> int:
	var definition: Dictionary = main._building_definitions[definition_index]
	var placement_id: int = main.grid.place(origin, definition["size"], {
		"definition_index": definition_index,
		"name": definition["name"],
		"cost": definition["cost"],
		"production": definition["production"],
	})
	if placement_id < 0 or not main._economy.place_building(placement_id, definition_index)["ok"]:
		return -1
	main._economy.complete_construction(placement_id)
	var sprite: Sprite2D = main._add_building(definition["texture"], main.grid.footprint_anchor(origin, definition["size"]), definition["size"])
	sprite.set_meta("placement_id", placement_id)
	main._placed_buildings[placement_id] = sprite
	main._register_new_worksite(placement_id, origin, definition["size"], definition_index)
	return placement_id


## 精确设定库存：高出部分 refund，低于部分 charge。
func _set_stock(main, resource: String, value: int) -> void:
	var current := int(main._economy.get_snapshot().get(resource, 0))
	if value > current:
		main._economy.refund({resource: value - current})
	elif value < current:
		main._economy.charge({resource: current - value})


func _reset_worker(manager, worker_id: String) -> void:
	var w: Dictionary = manager.get_worker_snapshot(worker_id)
	w["worksite_id"] = -1
	w["preferred_worksite_id"] = -1
	w["task_state"] = "worksite"
	w["cargo"] = {}
	w["route"] = []
	w["route_index"] = 0
	manager._workers[worker_id] = w


func _worksite_of(manager, worker_id: String) -> int:
	return int(manager.get_worker_snapshot(worker_id).get("worksite_id", -1))


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_worksite_saturation: all checks passed")
		quit(0)
	else:
		printerr("smoke_worksite_saturation: %d check(s) failed" % _failures)
		quit(1)
