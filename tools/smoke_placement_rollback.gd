extends SceneTree

## godot --headless --path . --script res://tools/smoke_placement_rollback.gd
const EconomyClass = preload("res://src/economy/economy.gd")
const RESIDENCE_INDEX := 0

var _failures := 0


func _initialize() -> void:
	# 经济实例不加入场景树，生产定时器不参与这组事务。
	var economy := EconomyClass.new()
	var cost: Dictionary = economy.get_catalog_entry(RESIDENCE_INDEX)["cost"]
	economy.refund(cost)
	var initial := economy.get_snapshot()
	var resource_updates: Array[Dictionary] = []
	var housing_updates: Array[int] = []
	economy.resources_changed.connect(func(snapshot: Dictionary) -> void: resource_updates.append(snapshot))
	economy.housing_changed.connect(func(capacity: int) -> void: housing_updates.append(capacity))

	var placed := economy.place_building(1, RESIDENCE_INDEX)
	_expect(placed["ok"] and placed["building"]["is_constructing"] and placed["cost"] == cost,
		"落位应登记施工状态并返回目录成本")
	_expect(economy.get_snapshot() == initial, "落位时账本应保持原样")
	var rolled_back := economy.rollback_placed_building(1)
	_expect(rolled_back["ok"] and economy.get_building_snapshot(1).is_empty(), "回滚应删除工地登记")
	_expect(not economy.rollback_placed_building(1)["ok"], "重复回滚应被拒绝")
	_expect(economy.get_snapshot() == initial and resource_updates.is_empty(), "落位与回滚均不得改变账本或发布资源变更")
	_expect(housing_updates.size() == 2 and housing_updates[1] == 0, "回滚应发布恢复后的住房容量")

	_expect(economy.place_starter_building(2, RESIDENCE_INDEX)["ok"], "登记开局建筑")
	var starter := economy.get_building_snapshot(2)
	_expect(not economy.rollback_placed_building(2)["ok"] and economy.get_building_snapshot(2) == starter
		and economy.get_snapshot() == initial, "开局建筑不可回滚，建筑与账本均保持原样")

	_expect(economy.place_building(3, RESIDENCE_INDEX)["ok"], "登记用于取消的未完工建筑")
	var cancelled := economy.remove_building(3)
	_expect(cancelled["ok"] and cancelled["refund"].is_empty() and economy.get_snapshot() == initial,
		"拆除未完工建筑时没有建造退款")

	# 用经济接口模拟工人取料、完工和拆除，不加载主场景。
	_expect(economy.place_building(4, RESIDENCE_INDEX)["ok"], "登记用于完工的建筑")
	_expect(economy.take_logistics_goods(0, "wood", cost["wood"]) == cost["wood"], "施工取料应从广场进入在途")
	var after_pickup := initial.duplicate()
	after_pickup["wood"] -= cost["wood"]
	_expect(economy.get_snapshot() == after_pickup, "取料后账本应扣除建造成本")
	_expect(economy.put_logistics_goods(4, "wood", cost["wood"]), "建材实际到达工地")
	economy.complete_construction(4)
	_expect(not economy.get_building_snapshot(4)["is_constructing"], "完工应清除施工状态")
	var demolished := economy.remove_building(4)
	var half_cost := floori(int(cost["wood"]) / 2.0)
	var after_demolition := after_pickup.duplicate()
	after_demolition["wood"] += half_cost
	_expect(demolished["ok"] and demolished["refund"] == {"wood": half_cost}
		and economy.get_total_stock() == after_demolition and economy.get_snapshot() == after_pickup and economy.get_building_snapshot(4).is_empty(),
		"拆除后注销建筑，一半基础成本留在原址")

	economy.free()
	if _failures == 0:
		print("smoke_placement_rollback: all checks passed")
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: %s" % message)
