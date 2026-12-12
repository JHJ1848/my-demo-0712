extends SceneTree

## P0 经济闭环冒烟测试，全部通过退出 0，断言失败或检查中断退出 1。
const EconomyClass = preload("res://src/economy/economy.gd")

var _failures := 0


func _initialize() -> void:
	# 在断言组外统一收尾。GDScript 运行错误会打断当前函数，不能把它当作已完成。
	for check: Callable in [_check_housing, _check_storage, _check_farm_transactions]:
		var economy := EconomyClass.new()
		var completed = check.call(economy)
		economy.free()
		if completed != true:
			_expect(false, "检查组未执行完毕：%s" % check.get_method())
	if _failures == 0:
		print("smoke_economy: all checks passed")
	else:
		printerr("smoke_economy: %d check(s) failed" % _failures)
	quit(0 if _failures == 0 else 1)


func _check_housing(economy: EconomyClass) -> bool:
	_expect(economy.get_housing_capacity() == 0, "开局无建筑时住宿容量为 0")
	_expect(economy.place_starter_building(99, 12).ok and economy.get_housing_capacity() == 10, "任务广场提供 10 个固定住宿位")
	economy.refund({"wood": 40, "plank": 5})
	_expect(economy.place_building(100, 0).ok and economy.get_housing_capacity() == 10, "未完工的居民房不增加住宿位")
	_expect(_haul(economy, 0, 100, "wood", 20), "居民房收到 20 木建材")
	economy.complete_construction(100)
	_expect(economy.get_housing_capacity() == 15, "一级居民房增加 5 个住宿位")
	_expect(economy.upgrade_building(100).ok and _haul(economy, 0, 100, "wood", 20)
		and economy.get_housing_capacity() == 15, "住宅升级材料未齐时住宿位不增加")
	_expect(_haul(economy, 0, 100, "plank", 5) and economy.get_housing_capacity() == 20, "住宅升级到货后多 5 个住宿位")
	_expect(economy.move_building(100, 101).ok and economy.get_housing_capacity() == 20, "移动居民房不改变住宿容量")
	_expect(economy.remove_building(101).ok and economy.get_housing_capacity() == 10, "删除居民房保留任务广场住宿位")
	return true


func _check_storage(economy: EconomyClass) -> bool:
	# 历史农场、仓库和供水塔通过旧建筑登记入口进入现行库存系统。
	_expect(economy.place_starter_building(10, 1).ok, "农场可登记独立库存")
	_expect(economy.place_starter_building(11, 5).ok, "仓库可登记独立库存")
	_expect(economy.place_starter_building(12, 7).ok, "供水塔可登记独立库存")
	economy.refund({"wood": 86, "crop": 10, "food": 125, "water": 201})
	var initial := economy.get_snapshot()
	_expect(economy.deposit_storage(10, "wood", 10).ok and economy.deposit_storage(10, "crop", 10).ok, "普通建筑可预约木材与农作物混存")
	_expect(economy.get_snapshot() == initial and economy.get_building_snapshot(10).get("storage_used") == 0, "预约尚未改变广场和仓内实物")
	var reserved := economy.export_state()
	_expect(not economy.deposit_storage(10, "water", 1).ok and economy.export_state() == reserved, "预约占用容量，超出容量的预约原子拒绝")
	_expect(_haul(economy, 0, 10, "wood", 10) and _haul(economy, 0, 10, "crop", 10), "普通建筑实际收到两种物资")
	var farm := economy.get_building_snapshot(10)
	_expect(farm.get("storage_capacity") == 20 and farm.get("storage_used") == 20
		and farm.get("storage_inventory") == {"wood": 10, "crop": 10}, "普通建筑总容量为 20 且支持混存")
	var full := economy.export_state()
	_expect(not economy.deposit_storage(10, "water", 1).ok and economy.export_state() == full, "已满库存原子拒绝超容订单")
	_expect(not economy.deposit_storage(10, "sand", 1).ok and economy.export_state() == full, "非法资源应原子拒绝")
	_expect(economy.deposit_storage(11, "wood", 75).ok and economy.deposit_storage(11, "food", 125).ok
		and _haul(economy, 0, 11, "wood", 75) and _haul(economy, 0, 11, "food", 125), "仓库实际收到两种物资")
	var warehouse := economy.get_building_snapshot(11)
	_expect(warehouse.get("storage_capacity") == 200 and warehouse.get("storage_used") == 200
		and warehouse.get("storage_inventory") == {"wood": 75, "food": 125}, "仓库混存总量为 200")
	var before_tower := economy.export_state()
	_expect(not economy.deposit_storage(12, "wood", 1).ok and economy.export_state() == before_tower, "有空位且广场有木时，供水塔仍原子拒绝木材")
	_expect(economy.deposit_storage(12, "water", 200).ok and _haul(economy, 0, 12, "water", 200), "供水塔收到 200 水")
	var tower := economy.get_building_snapshot(12)
	_expect(tower.get("storage_resources") == ["water"] and tower.get("storage_capacity") == 200
		and tower.get("storage_used") == 200 and tower.get("storage_inventory") == {"water": 200}, "供水塔仅存水且容量为 200")
	var before_withdraw := economy.get_snapshot()
	_expect(economy.withdraw_storage(10, "wood", 3).ok and economy.get_snapshot() == before_withdraw
		and economy.get_building_snapshot(10).get("storage_inventory") == {"wood": 7, "crop": 10}, "取仓先移至出货区，不提前给广场加库存")
	_expect(_haul(economy, 10, 0, "wood", 3) and economy.get_snapshot().wood == before_withdraw.wood + 3
		and not economy.put_logistics_goods(0, "wood", 3), "送达广场只归还一次")
	_expect(economy.move_building(10, 13).ok and economy.get_building_snapshot(10).is_empty()
		and economy.get_building_snapshot(13).get("storage_inventory") == {"wood": 7, "crop": 10}, "移动建筑应保留库存")
	var before_remove := economy.get_snapshot()
	var removed := economy.remove_building(13, Vector2i(4, 5))
	_expect(removed.ok and removed.get("refund") == {"wood": 7, "crop": 10}
		and economy.get_snapshot() == before_remove and economy.get_building_snapshot(13).is_empty(), "拆除旧建筑清除状态，库存原量留在现场")
	_expect(_haul(economy, removed.get("pile", -1), 0, "wood", 7) and _haul(economy, removed.get("pile", -1), 0, "crop", 10)
		and economy.get_snapshot().wood == before_remove.wood + 7 and economy.get_snapshot().crop == before_remove.crop + 10, "散料实际送达才归还仓内木材和农作物")
	var flow := economy.get_resource_flow_snapshot()
	_expect(economy.get_total_stock() == initial and flow.wood.gained_total == 0 and flow.wood.spent_total == 0
		and flow.crop.gained_total == 0 and flow.crop.spent_total == 0, "全程搬运守恒，存取和回收旧库存不计收支")
	return true


func _check_farm_transactions(economy: EconomyClass) -> bool:
	# 先用正式施工入口完成住宅和加工厂前置，再验证农场的原子扣料与生产。
	economy.refund({"wood": 90, "stone": 10, "plank": 15})
	_expect(economy.place_building(91, 0).ok and _haul(economy, 0, 91, "wood", 20), "住宅施工收料")
	economy.complete_construction(91)
	_expect(economy.place_building(92, 13).ok and _haul(economy, 0, 92, "wood", 20)
		and _haul(economy, 0, 92, "stone", 10), "加工厂施工收料")
	economy.complete_construction(92)
	var initial := economy.get_snapshot()
	var before_build_flow := economy.get_resource_flow_snapshot()
	var placed := economy.place_building(1, 1)
	_expect(placed.ok and placed.get("cost") == {"wood": 15, "plank": 5} and economy.get_snapshot() == initial, "放置农场登记新账单，不预扣广场库存")
	_expect(_haul(economy, 0, 1, "wood", 15) and _haul(economy, 0, 1, "plank", 4), "送到部分农场建材")
	economy.complete_construction(1)
	_expect(economy.get_building_snapshot(1).get("is_constructing") == true and economy.get_total_stock() == initial
		and economy.get_resource_flow_snapshot() == before_build_flow, "缺一块木板时无法完工，已运材料仍归全镇所有")
	_expect(_haul(economy, 0, 1, "plank", 1), "农场收齐建材")
	economy.complete_construction(1)
	economy.complete_construction(1)
	var built_flow := economy.get_resource_flow_snapshot()
	_expect(economy.get_building_snapshot(1).get("is_constructing") == false
		and economy.get_building_snapshot(1).get("level") == 1 and economy.get_building_snapshot(1).get("materials") == {}
		and economy.get_total_stock().wood == initial.wood - 15 and economy.get_total_stock().plank == initial.plank - 5
		and built_flow.wood.spent_total == before_build_flow.wood.spent_total + 15
		and built_flow.plank.spent_total == before_build_flow.plank.spent_total + 5, "完工一次性扣除 15 木、5 板，重复完工不扣料")
	var before_upgrade := economy.get_snapshot()
	var upgrade := economy.upgrade_building(1)
	_expect(upgrade.ok and upgrade.get("cost") == {"wood": 20, "plank": 5}
		and economy.get_snapshot() == before_upgrade, "一级升级提出材料订单，不立即扣费")
	var pending := economy.export_state()
	_expect(not economy.upgrade_building(1).ok and economy.export_state() == pending, "重复升级申请原子拒绝")
	_expect(_haul(economy, 0, 1, "wood", 20) and _haul(economy, 0, 1, "plank", 4)
		and economy.get_building_snapshot(1).get("level") == 1 and economy.get_total_stock() == before_upgrade, "升级差一板时不消耗已到建材，等级不变")
	_expect(_haul(economy, 0, 1, "plank", 1), "升级的最后一块板送达")
	var upgraded_flow := economy.get_resource_flow_snapshot()
	_expect(economy.get_building_snapshot(1).get("level") == 2 and economy.get_building_snapshot(1).get("upgrade_pending") == false
		and economy.get_total_stock().wood == before_upgrade.wood - 20 and economy.get_total_stock().plank == before_upgrade.plank - 5
		and upgraded_flow.wood.spent_total == built_flow.wood.spent_total + 20
		and upgraded_flow.plank.spent_total == built_flow.plank.spent_total + 5, "最终交付结算 20 木、5 板，农场升到二级")
	var before_reject := economy.export_state()
	_expect(not economy.upgrade_building(1).ok and economy.get_building_snapshot(1).get("level") == 2
		and economy.export_state() == before_reject, "小镇等级不足时原子拒绝升三级")
	_expect(not economy.charge({"wood": 1, "plank": 6}) and economy.export_state() == before_reject, "多物资支付余额不足时不部分扣费")

	economy.run_production_tick()
	_expect(economy.get_total_stock().crop == 0, "未派工二级农场不生产")
	economy.set_assigned_workers(1, 1, 0)
	economy.run_production_tick()
	_expect(economy.get_total_stock().crop == 0, "工人未到岗不生产")
	economy.set_assigned_workers(1, 1, 1)
	economy.run_production_tick()
	_expect(economy.get_snapshot().crop == 0 and economy.get_total_stock().crop == 4
		and economy.get_building_snapshot(1).get("output_inventory") == {"crop": 4}, "二级满员农场每秒产 4 作物，先留厂内")
	_expect(economy.move_building(1, 2).ok and economy.get_building_snapshot(1).is_empty()
		and economy.get_building_snapshot(2).get("present_workers") == 1, "迁址保留等级、工位和待运物资")
	economy.run_production_tick()
	_expect(economy.get_building_snapshot(2).get("level") == 2 and economy.get_building_snapshot(2).get("output_inventory") == {"crop": 8}, "迁址后按二级产量继续生产")
	_expect(_haul(economy, 2, 0, "crop", 4) and economy.get_snapshot().crop == 4 and economy.get_total_stock().crop == 8, "实物运抵广场，镇内总量不变")
	var plaza_before_remove := economy.get_snapshot()
	var removed := economy.remove_building(2, Vector2i(4, 5))
	_expect(removed.ok and removed.get("refund") == {"wood": 7, "plank": 2, "crop": 4}
		and economy.get_snapshot() == plaza_before_remove, "拆除在现场留下基础建材半额向下取整和剩余产物")
	var after_remove := economy.get_total_stock()
	economy.run_production_tick()
	_expect(economy.get_total_stock() == after_remove and economy.get_building_snapshot(2).is_empty()
		and economy.get_resource_flow_snapshot().crop.gained_total == 8, "移除建筑后保留货物，停止后续产出")

	_expect(economy.place_building(3, 1).ok and _haul(economy, 0, 3, "wood", 15)
		and _haul(economy, 0, 3, "plank", 5), "可建另一座农场并收齐建材")
	economy.complete_construction(3)
	economy.run_production_tick()
	_expect(economy.get_total_stock() == after_remove.duplicate().merged({"wood": after_remove.wood - 15, "plank": after_remove.plank - 5}, true), "重建只消耗建材，未派工时不产出")
	economy.set_assigned_workers(3, 1, 1)
	economy.run_production_tick()
	_expect(economy.get_building_snapshot(3).get("output_inventory") == {"crop": 2}
		and economy.get_snapshot().crop == 4 and economy.get_total_stock().crop == 10, "新建一级满员农场每秒产 2 作物")
	return true


func _haul(economy: EconomyClass, source: int, destination: int, resource: String, amount: int) -> bool:
	# 每趟先提货，再卸下这一趟，不写入夹具自造的目的地库存。
	while amount > 0:
		var batch := mini(amount, 20)
		if economy.take_logistics_goods(source, resource, batch, destination) != batch or not economy.put_logistics_goods(destination, resource, batch):
			return false
		amount -= batch
	return true


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
