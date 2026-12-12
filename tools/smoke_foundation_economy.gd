extends SceneTree

## 纯经济定向验收；实例不入树，以手动 tick 验证生产与存档。
## godot --headless --path . --script res://tools/smoke_foundation_economy.gd
const Economy = preload("res://src/economy/economy.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_check_catalog_and_unlocks()
	_check_sawmill()
	_check_mining()
	_check_legacy_import()
	_check_system_square_milestone()
	print("smoke_foundation_economy: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check_catalog_and_unlocks() -> void:
	var economy := Economy.new()
	# 适配独立货仓新规：索引 5（warehouse）加入基础开放建造目录。
	_expect(economy.get_catalog().size() == 18 and Economy.FOUNDATION_BUILDING_INDICES == [0, 5, 13, 10, 1, 17, 2, 14, 16, 15], "目录追加到 17，开放顺序固定（含独立货仓索引 5）")
	_expect(economy.get_catalog_entry(0)["id"] == "residence"
		and economy.get_catalog_entry(10)["id"] == "underground_mine"
		and economy.get_catalog_entry(12)["id"] == "task_square"
		and economy.get_catalog_entry(13)["id"] == "sawmill", "稳定建筑 id 与索引")
	for resource in economy.get_snapshot():
		_expect(economy.get_snapshot()[resource] == 0, "新局 %s 为 0" % resource)
	_expect(economy.get_catalog_entry(0)["cost"] == {"wood": 20}
		and economy.get_catalog_entry(13)["cost"] == {"wood": 20, "stone": 10}
		and economy.get_catalog_entry(10)["cost"] == {"stone": 20, "plank": 10}, "三种基础建筑成本")
	_expect(economy.is_building_unlocked(0) and not economy.is_building_unlocked(13)
		and not economy.is_building_unlocked(10), "开局仅居民房可新建")
	_expect(not economy.is_building_unlocked(12) and not economy.place_building(12, 12)["ok"], "任务广场不能经玩家新建入口复制")
	_expect(economy.place_starter_building(12, 12)["ok"], "开局仍可独立注册系统广场")
	_expect(not economy.place_building(13, 13)["ok"] and economy.get_building_snapshot(13).is_empty(), "锁定建筑不可登记新工地")
	economy.add_town_exp(2000)
	_expect(not economy.is_building_unlocked(13) and not economy.is_building_unlocked(10), "高镇等级不能替代首次完工")
	economy.claim_first_build_exp(0)
	_expect(not economy.is_building_unlocked(13), "单独领取经验不能替代完工")
	_expect(not economy.is_building_unlocked(1), "农场仍需先完成加工厂")
	_expect(economy.place_building(1, 0)["ok"], "零资源仍可登记居民房工地")
	_expect(not economy.is_building_unlocked(13), "放置未完工住房不会解锁加工厂")
	_finish_site(economy, 1)
	_expect(economy.is_building_unlocked(13) and not economy.is_building_unlocked(10), "住房完工解锁加工厂")
	_expect(economy.place_building(2, 13)["ok"], "加工厂工地可登记")
	_expect(not economy.is_building_unlocked(10), "加工厂在建时矿井仍锁定")
	_finish_site(economy, 2)
	_expect(economy.is_building_unlocked(10), "加工厂完工解锁矿井")
	economy.remove_building(1)
	economy.remove_building(2)
	var restored := Economy.new()
	_expect(restored.import_state(economy.export_state())["ok"] and restored.is_building_unlocked(13)
		and restored.is_building_unlocked(10), "拆除后保存和读档保留首次完工解锁")
	restored.free()
	economy.free()
	var early := Economy.new()
	early.place_building(1, 0)
	_expect(not early.upgrade_building(1)["ok"], "住房完工前不可升级")
	_finish_site(early, 1)
	_expect(early.upgrade_building(1)["ok"] and early.get_building_snapshot(1)["level"] == 1, "缺木材时可登记升级等待运料")
	_expect(early.get_building_snapshot(1)["upgrade_cost"] == {"wood": 20, "plank": 5}, "住房首次升级成本 20 木 5 板")
	_supply(early, 1, {"wood": 20, "plank": 5})
	_expect(early.get_building_snapshot(1)["level"] == 2
		and early.get_snapshot()["wood"] == 0 and early.get_town_snapshot()["town_level"] == 1, "镇 1 级即可用 20 木 5 板升级住房")
	early.free()


func _check_sawmill() -> void:
	var economy := Economy.new()
	economy.place_building(1, 0)
	_finish_site(economy, 1)
	economy.place_building(2, 13)
	# 按独立货仓新规，生产厂房物理产物必须存入独立货仓，先登记一座已完工仓库（索引 5）。
	economy.register_building(3, Economy.WAREHOUSE_INDEX)
	economy.refund({"wood": 5})
	economy.set_assigned_workers(2, 1, 1)
	var before := economy.get_total_stock()
	economy.run_production_tick()
	_expect(economy.get_total_stock() == before, "在建加工厂不生产")
	_finish_site(economy, 2)
	economy.take_logistics_goods(0, "wood", 5)
	economy.put_logistics_goods(2, "wood", 5)
	economy.set_assigned_workers(2, 0)
	economy.run_production_tick()
	_expect(economy.get_total_stock() == before, "无工人不耗木不产板")
	economy.set_assigned_workers(2, 1, 0)
	economy.run_production_tick()
	_expect(economy.get_total_stock() == before, "派工未到岗不生产")
	economy.set_assigned_workers(2, 1, 1)
	economy.run_production_tick()
	_expect(economy.get_total_stock()["wood"] == 3 and economy.get_total_stock()["plank"] == 1, "一个周期消耗 2 木生产 1 板")
	economy.run_production_tick()
	economy.run_production_tick()
	_expect(economy.get_total_stock()["wood"] == 1 and economy.get_total_stock()["plank"] == 2, "输入不足停止且保持资源守恒")
	var restored := Economy.new()
	_expect(restored.import_state(economy.export_state())["ok"], "加工状态可导入")
	restored.set_assigned_workers(2, 0)
	_supply(restored, 2, {"wood": 1})
	var paused := restored.get_total_stock()
	restored.run_production_tick()
	_expect(restored.get_total_stock() == paused, "读档后停工不产生资源")
	restored.set_assigned_workers(2, 1, 1)
	restored.run_production_tick()
	_expect(restored.get_total_stock()["wood"] == 0 and restored.get_total_stock()["plank"] == 3, "读档后复工只结算当前周期")
	restored.add_town_exp(2000)
	_expect(restored.upgrade_building(2)["ok"], "加工厂可沿既有等级体系升级")
	_supply(restored, 2, {"wood": 20, "plank": 5})
	_supply(restored, 2, {"wood": 4})
	restored.run_production_tick()
	_expect(restored.get_total_stock()["wood"] == 0 and restored.get_total_stock()["plank"] == 5, "升级加工厂用 4 木产 2 板保持比例")
	restored.free()
	economy.free()


func _check_mining() -> void:
	var economy := Economy.new()
	# 恢复和系统注册不消费新建解锁，保持历史建筑可运行；同时登记独立货仓承接矿产产出。
	_expect(economy.register_building(1, 10)["ok"], "可登记历史矿井")
	economy.register_building(2, Economy.WAREHOUSE_INDEX)
	_expect(economy.get_building_snapshot(1)["selected_production_id"] == "stone_mining", "新矿井默认采石")
	_expect(economy.get_production_options(1).size() == 3, "矿井仅有三种配方")
	economy.set_assigned_workers(1, 1, 1)
	for choice in [{"id": "stone_mining", "resource": "stone"}, {"id": "iron_mining", "resource": "iron_ore"}, {"id": "coal_mining", "resource": "coal"}]:
		var before_choice := economy.get_snapshot()
		_expect(economy.select_production_option(1, choice["id"])["ok"], "选择 %s" % choice["id"])
		_expect(economy.get_snapshot() == before_choice, "切换配方不改变账本")
		var expected := economy.get_total_stock()
		expected[choice["resource"]] += 2
		economy.run_production_tick()
		_expect(economy.get_total_stock() == expected, "每次仅产 2 个 %s" % choice["resource"])
		var restored := Economy.new()
		_expect(restored.import_state(economy.export_state())["ok"]
			and restored.get_building_snapshot(1)["selected_production_id"] == choice["id"], "读档保留当前配方 %s" % choice["id"])
		restored.free()
	var before_reject := economy.export_state()
	_expect(not economy.select_production_option(1, "copper_mining")["ok"] and economy.export_state() == before_reject, "旧铜矿选择被原子拒绝")
	economy.free()


func _check_legacy_import() -> void:
	var economy := Economy.new()
	var old_state := {"resources": {"gold": 73, "wood": 105, "stone": 17, "food": 9, "copper_ore": 5}, "town_level": 5,
		"buildings": {"1": {"definition_index": 0, "level": 2},
		"2": {"definition_index": 10, "level": 3, "selected_production_id": "copper_mining", "present_workers": 1},
		"3": {"definition_index": 1, "level": 1, "assigned_workers": 1, "present_workers": 1},
		"4": {"definition_index": 13, "level": 1, "is_constructing": true}}}
	_expect(economy.import_state(old_state)["ok"], "旧账本及所有历史建筑可导入")
	for resource in old_state["resources"]:
		_expect(economy.get_snapshot()[resource] == old_state["resources"][resource], "旧档 %s 数值保持" % resource)
	_expect(economy.get_snapshot()["plank"] == 0 and economy.export_state()["buildings"].size() == 4, "新资源补零且建筑不丢失")
	_expect(economy.export_state()["buildings"]["2"]["selected_production_id"] == "stone_mining", "旧铜矿选择显式迁移并导出")
	_expect(economy.get_building_snapshot(2)["level"] == 3
		and economy.get_production_options(2)[0]["output_per_second"] == {"stone": 6}, "旧三级矿井按等级每周期产 6 个")
	_expect(economy.is_building_unlocked(13) and not economy.is_building_unlocked(10), "旧完工住房可解锁，旧在建加工厂不解锁")
	# 保留旧档 4 座建筑导入断言，生产前按独立货仓新规建好一座仓库承接物理产物（走正式完工流程保证往返存档一致）。
	economy.place_building(5, Economy.WAREHOUSE_INDEX)
	_finish_site(economy, 5)
	economy.run_production_tick()
	_expect(economy.get_total_stock()["stone"] == 23 and economy.get_total_stock()["crop"] == 2
		and economy.get_snapshot()["copper_ore"] == 5, "迁移矿井与旧农场仍可正常生产")
	_finish_site(economy, 4)
	_expect(economy.is_building_unlocked(10), "旧在建加工厂完工后解锁矿井")
	var round_trip := Economy.new()
	var exported := economy.export_state()
	_expect(round_trip.import_state(exported)["ok"] and round_trip.export_state() == exported, "完整存档往返稳定")
	var invalid := exported.duplicate(true)
	invalid["buildings"]["99"] = {"definition_index": 99, "level": 1}
	_expect(not round_trip.import_state(invalid)["ok"] and round_trip.export_state() == exported, "非法建筑导入整体拒绝且保留原存档状态")
	round_trip.free()
	economy.free()


func _check_system_square_milestone() -> void:
	var town := Economy.new()
	town.place_starter_building(12, 12)
	town.place_building(1, 0)
	_finish_site(town, 1)
	var before := town.get_town_snapshot()
	_expect(before.completed_building_ids == ["residence"], "初始广场不登记为玩家首建")
	var saved := town.export_state()
	town.import_state(JSON.parse_string(JSON.stringify(saved)))
	_expect(town.get_town_snapshot() == before, "有广场的新镇读档后成长、解锁与首建完全一致")
	saved.first_built_ids.append("task_square")
	saved.completed_building_ids.append("task_square")
	town.import_state(saved)
	_expect(town.get_town_snapshot() == before and not town.export_state().first_built_ids.has("task_square"), "迁移已有广场标记时保留真实首建和经验")
	saved.erase("completed_building_ids")
	saved.erase("first_built_ids")
	town.import_state(saved)
	_expect(town.get_town_snapshot() == before, "无里程碑的旧档从玩家完工住宅迁移")
	town.free()


func _supply(economy: Economy, placement_id: int, goods: Dictionary) -> void:
	for resource in goods:
		economy.register_collected_cargo(resource, goods[resource])
		_expect(economy.put_logistics_goods(placement_id, resource, goods[resource]), "实物送达 %s" % resource)


func _finish_site(economy: Economy, placement_id: int) -> void:
	_supply(economy, placement_id, economy.get_building_snapshot(placement_id)["build_cost"])
	economy.complete_construction(placement_id)


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
