extends SceneTree

## P0 经济闭环冒烟测试（headless）：
##   godot --headless --path . --script tools/smoke_economy.gd
## 全部断言通过 exit 0；任一失败打印原因并 exit 1。
const EconomyClass = preload("res://src/economy/economy.gd")

var _failures := 0


func _initialize() -> void:
	_run_checks()


func _run_checks() -> void:
	var economy: EconomyClass = EconomyClass.new()
	root.add_child(economy)
	var initial: Dictionary = economy.get_snapshot()
	var housing_economy: EconomyClass = EconomyClass.new()
	root.add_child(housing_economy)
	_expect(housing_economy.get_housing_capacity() == 0, "开局没有居民房时住宿容量为 0")
	_expect(housing_economy.place_starter_building(99, 12)["ok"] and housing_economy.get_housing_capacity() == 8, "任务广场提供 8 个固定住宿位")
	var residence := housing_economy.place_building(100, 0)
	_expect(residence["ok"] and housing_economy.get_housing_capacity() == 13, "一级居民房在广场容量上增加 5 个住宿位")
	_expect(housing_economy.upgrade_building(100)["ok"] and housing_economy.get_housing_capacity() == 18, "居民房升级按等级增加住宿位")
	_expect(housing_economy.move_building(100, 101)["ok"] and housing_economy.get_housing_capacity() == 18, "移动居民房不改变住宿容量")
	_expect(housing_economy.remove_building(101)["ok"] and housing_economy.get_housing_capacity() == 8, "删除居民房保留任务广场住宿位")

	# 建筑库存通过全局账本原子转移：普通建筑 20 混存，仓库 200 混存，供水塔仅水 200。
	var storage_economy: EconomyClass = EconomyClass.new()
	root.add_child(storage_economy)
	_expect(storage_economy.place_starter_building(10, 1)["ok"], "农场可登记独立库存")
	_expect(storage_economy.place_starter_building(11, 5)["ok"], "仓库可登记独立库存")
	_expect(storage_economy.place_starter_building(12, 7)["ok"], "供水塔可登记独立库存")
	_expect(storage_economy.deposit_storage(10, "wood", 10)["ok"], "普通建筑可存入木材")
	storage_economy.refund({"crop": 10, "food": 125, "water": 201})
	_expect(storage_economy.deposit_storage(10, "crop", 10)["ok"], "普通建筑可混存农作物")
	var farm_storage := storage_economy.get_building_snapshot(10)
	_expect(farm_storage["storage_capacity"] == 20 and farm_storage["storage_used"] == 20 and farm_storage["storage_inventory"] == {"wood": 10, "crop": 10}, "普通建筑总容量为 20 且支持混存")
	var before_farm_reject := storage_economy.get_building_snapshot(10)
	var before_farm_ledger := storage_economy.get_snapshot()
	_expect(not storage_economy.deposit_storage(10, "water", 1)["ok"] and storage_economy.get_building_snapshot(10) == before_farm_reject and storage_economy.get_snapshot() == before_farm_ledger, "超容存入应原子拒绝")
	_expect(not storage_economy.deposit_storage(10, "sand", 1)["ok"] and storage_economy.get_building_snapshot(10) == before_farm_reject and storage_economy.get_snapshot() == before_farm_ledger, "非法资源应原子拒绝")
	_expect(storage_economy.deposit_storage(11, "wood", 75)["ok"] and storage_economy.deposit_storage(11, "food", 125)["ok"], "仓库可混存两种资源")
	var warehouse_storage := storage_economy.get_building_snapshot(11)
	_expect(warehouse_storage["storage_capacity"] == 200 and warehouse_storage["storage_used"] == 200, "仓库总容量为 200")
	_expect(storage_economy.deposit_storage(12, "water", 200)["ok"], "供水塔可存入 200 水")
	var tower_storage := storage_economy.get_building_snapshot(12)
	var before_tower_ledger := storage_economy.get_snapshot()
	_expect(tower_storage["storage_resources"] == ["water"] and tower_storage["storage_capacity"] == 200 and tower_storage["storage_used"] == 200 and not storage_economy.deposit_storage(12, "wood", 1)["ok"] and storage_economy.get_snapshot() == before_tower_ledger, "供水塔仅存水且容量为 200")
	var wood_before_withdraw: int = storage_economy.get_snapshot()["wood"]
	_expect(storage_economy.withdraw_storage(10, "wood", 3)["ok"] and storage_economy.get_snapshot()["wood"] == wood_before_withdraw + 3 and storage_economy.get_building_snapshot(10)["storage_inventory"]["wood"] == 7, "取出库存应归还全局账本且不复制资源")
	_expect(storage_economy.move_building(10, 13)["ok"] and storage_economy.get_building_snapshot(13)["storage_inventory"] == {"wood": 7, "crop": 10}, "移动建筑应保留库存")
	var ledger_before_remove := storage_economy.get_snapshot()
	_expect(storage_economy.remove_building(13)["ok"] and storage_economy.get_snapshot()["wood"] == ledger_before_remove["wood"] + 7 and storage_economy.get_snapshot()["crop"] == ledger_before_remove["crop"] + 10 and storage_economy.get_building_snapshot(13).is_empty(), "删除建筑应返还库存资源并清理状态")

	# ① 放置和升级是单一经济事务；未派工农场不得生产。
	var placed := economy.place_building(1, 1) # 农场：木 160，每秒农作物 2。
	_expect(placed["ok"], "资源足够时应放置农场")
	_expect(economy.get_snapshot()["wood"] == initial["wood"] - 160, "放置应扣除基础成本")
	var upgraded := economy.upgrade_building(1)
	_expect(upgraded["ok"] and upgraded["building"]["level"] == 2, "升级应扣费并递增等级")
	_expect(economy.get_snapshot()["wood"] == initial["wood"] - 320, "一级升级应再扣基础成本")
	economy.run_production_tick()
	_expect(economy.get_snapshot()["crop"] == 0, "未派工农场不得生产")
	economy.set_assigned_workers(1, 1)
	economy.run_production_tick()
	_expect(economy.get_snapshot()["crop"] == 4, "二级满员农场每秒应产出 4 农作物")

	# ② 资源不足时升级拒绝，资源、等级和后续产出都不变。
	economy.charge({"wood": economy.get_snapshot()["wood"]})
	var before_reject := economy.get_snapshot()
	var rejected := economy.upgrade_building(1) # 二级升级成本 320，余额不足。
	_expect(not rejected["ok"], "资源不足时升级应拒绝")
	_expect(economy.get_snapshot() == before_reject and economy.get_building_snapshot(1)["level"] == 2, "拒绝升级后资源与等级应保持不变")
	economy.move_building(1, 2)
	economy.run_production_tick()
	_expect(economy.get_snapshot()["crop"] == before_reject["crop"] + 4, "移动后派工与等级倍率应保持")

	# ③ 删除按基础成本半额退款，并从后续生产中原子移除。
	var removed := economy.remove_building(2)
	_expect(removed["ok"] and removed["refund"]["wood"] == 80, "删除应返还基础成本向下取整的 50%%")
	var after_remove := economy.get_snapshot()
	economy.run_production_tick()
	_expect(economy.get_snapshot() == after_remove and economy.get_building_snapshot(2).is_empty(), "删除后不再生产且状态被清理")

	# ④ 新资源生产仍遵守一人一建筑的工作契约。
	economy.refund({"wood": 160})
	_expect(economy.place_building(3, 1)["ok"], "资源足够时应放置农场")
	var crop_before: int = economy.get_snapshot()["crop"]
	economy.run_production_tick()
	_expect(economy.get_snapshot()["crop"] == crop_before, "未派工农场不得生产")
	economy.set_assigned_workers(3, 1)
	economy.run_production_tick()
	_expect(economy.get_snapshot()["crop"] == crop_before + 2, "满员农场每秒产出 2 农作物")

	_finish()


func _finish() -> void:
	if _failures == 0:
		print("smoke_economy: all checks passed")
		quit(0)
	else:
		printerr("smoke_economy: %d check(s) failed" % _failures)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
