extends SceneTree

## 仅手动推进模拟秒，经济实例不入树，不加载主场景。
const Economy := preload("res://src/economy/economy.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_check_costs()
	_check_delivery()
	_check_restore()
	_check_other_production()
	print("smoke_waterworks_economy: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check_costs() -> void:
	_expect(Economy.waterwork_cost({"kind": "wood_bridge", "cells": range(8)}) == {"wood": 16}, "木桥只算水格")
	_expect(Economy.waterwork_cost({"kind": "stone_bridge", "cells": range(20)}) == {"wood": 20, "stone": 60}, "石桥逐格计木石")
	var stone_by_length := {1: 11, 4: 11, 5: 12, 8: 12, 9: 13}
	for length in stone_by_length:
		var cost := Economy.waterwork_cost({"kind": "wheel", "channel": range(length)})
		_expect(cost == {"wood": 20, "stone": stone_by_length[length]}, "%d 格水渠向上取整" % length)
	var economy := Economy.new()
	var bill := Economy.waterwork_cost({"kind": "wheel", "channel": range(5)})
	economy.refund({"wood": 20, "stone": 11})
	economy.register_carried_goods("stone", 1)
	_expect(not economy.validate_affordability(bill).ok and not economy.charge(bill), "在途石材不可预扣")
	_expect(economy.get_snapshot().wood == 20 and economy.get_resource_flow_snapshot().wood.spent_total == 0, "不足时没有部分扣款")
	economy.put_logistics_goods(0, "stone", 1)
	_expect(economy.validate_affordability(bill).ok and economy.charge(bill), "到货后一次付清")
	var flow := economy.get_resource_flow_snapshot()
	_expect(economy.get_total_stock() == Economy.INITIAL_RESOURCES and flow.wood.spent_total == 20 and flow.stone.spent_total == 12, "扣料与消耗一致")
	economy.free()


func _check_delivery() -> void:
	var economy := Economy.new()
	var changes := []
	var deltas := []
	var rows := []
	economy.resources_changed.connect(func(stock): changes.append(stock.water))
	economy.production_ticked.connect(func(delta, _stock): deltas.append(delta))
	economy.resource_display_changed.connect(func(display): rows.append(display.water))
	economy.run_production_tick()
	_expect(economy.get_snapshot() == Economy.INITIAL_RESOURCES and changes.is_empty(), "无设施不改变开局库存")
	economy.set_active_waterwheels(1)
	_expect(economy.get_snapshot().water == 0, "连通时不预发")
	economy.run_production_tick()
	economy.set_active_waterwheels(3)
	economy.set_active_waterwheels(3)
	economy.run_production_tick()
	economy.set_active_waterwheels(0)
	economy.run_production_tick()
	_expect(changes == [1, 4] and deltas == [{}, {"water": 1}, {"water": 3}, {}], "单台、多台、重复设置和停机均按秒结算")
	_expect(rows.size() == 4 and rows[2].square_stock == 4 and rows[2].town_stock == 4 and rows[2].gained_total == 4 and rows[2].gain_rate_10 == 0.4, "同秒 HUD 库存与收入同步")
	_expect(economy.get_total_stock().water == 4 and economy.get_logistics_jobs().is_empty(), "直达广场，无额外货物和搬运")
	_expect(economy.charge({"water": 4}), "水可立即支付")
	for tick in 10:
		economy.run_production_tick()
	var water: Dictionary = economy.get_resource_flow_snapshot().water
	_expect(water.gained_total == 4 and water.spent_total == 4 and water.gain_rate_10 == 0, "停机后累计数保留，滑窗收入归零")
	economy.free()


func _check_restore() -> void:
	var economy := Economy.new()
	economy.refund({"water": 7})
	economy.set_active_waterwheels(2)
	economy.run_production_tick()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(economy.export_state()))
	var resumed := Economy.new()
	_expect(resumed.import_state(saved).ok, "带水库存和流量的存档可恢复")
	resumed.set_active_waterwheels(2)
	_expect(not resumed.import_state({"resources": {"unknown": 1}}).ok, "拒绝无效账本")
	resumed.run_production_tick()
	economy.run_production_tick()
	_expect(resumed.get_snapshot() == economy.get_snapshot() and resumed.get_resource_flow_snapshot() == economy.get_resource_flow_snapshot(), "读档立即重绑后与连续运行一致，拒绝坏档保留连通数")
	resumed.free()
	_expect(not saved.has("active_waterwheels") and economy.import_state(saved).ok, "水车数非独立存档字段")
	economy.run_production_tick()
	_expect(economy.get_snapshot().water == 9 and economy.get_resource_flow_snapshot().water.gained_total == 2, "读档不沿用旧计数，不重复记录收入")
	economy.set_active_waterwheels(2)
	economy.run_production_tick()
	var water: Dictionary = economy.get_resource_flow_snapshot().water
	_expect(economy.get_snapshot().water == 11 and water.gained_total == 4 and water.gain_rate_5 == 0.8, "重算后流量接续，期初库存不算收入")
	_expect(economy.import_state({"resources": {"wood": 12}}).ok, "旧档无水字段可恢复")
	economy.run_production_tick()
	_expect(economy.get_snapshot().water == 0 and economy.get_snapshot().wood == 12, "旧档无设施不产水")
	economy.free()


func _check_other_production() -> void:
	var control := Economy.new()
	var supplied := Economy.new()
	supplied.set_active_waterwheels(2)
	for economy in [control, supplied]:
		economy.register_building(1, 1)
		economy.register_building(2, 2)
		economy.set_assigned_workers(1, 1, 1)
		economy.set_assigned_workers(2, 1, 1)
		for resource in ["crop", "meat"]:
			economy.register_carried_goods(resource, 3)
			economy.put_logistics_goods(2, resource, 3)
		for tick in 3:
			economy.run_production_tick()
	var expected := control.get_total_stock()
	_expect(expected.crop == 6 and expected.food == 6 and expected.meat == 0, "对照组农场与厨房实际生产三秒")
	expected.water = 6
	_expect(supplied.get_total_stock() == expected, "两台水车仅额外增加六份水")
	_expect(supplied.export_state().buildings == control.export_state().buildings and supplied.get_logistics_jobs() == control.get_logistics_jobs(), "农场与厨房独立货仓、原料和搬运任务一致")
	control.free()
	supplied.free()


func _expect(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(label)
