extends Node

## 经济闭环持有广场、建筑、散料和在途库存，以及实际收支的模拟秒样本。
## 规则（见 docs/memory/game-numbers.md）：校验必须是纯函数，校验通过才执行
## 扣费事务；全部使用整数；资源变化通过 signal 发布，对 UI 只暴露只读快照。

signal resources_changed(snapshot: Dictionary)
signal scarcity_changed(snapshot: Dictionary)
signal resource_display_changed(snapshot: Dictionary)
signal production_ticked(delta: Dictionary, snapshot: Dictionary)
signal housing_changed(capacity: int)
signal kitchen_supply_needed(placement_id: int)
signal kitchen_inventory_changed(placement_id: int, input_inventory: Dictionary)
signal materials_delivered(placement_id: int)
signal upgrade_completed(placement_id: int)
signal town_info_changed(town_snapshot: Dictionary)
signal town_leveled_up(new_level: int, unlocked_building_indices: Array, unlocked_max_building_level: int, town_snapshot: Dictionary)

## 资源命名单位均为整数计数；农作物和食物只由生产链消费与产出。
const RESOURCE_NAMES := {"gold": "金币", "wood": "木材", "coal": "煤炭", "crop": "农作物", "food": "食物", "iron_ore": "铁矿", "copper_ore": "铜矿", "iron_ingot": "铁锭", "copper_ingot": "铜锭", "water": "水", "stone": "石材", "plank": "木板"}

## 新镇从自主采集起步；读档以已有库存为期初。
const INITIAL_RESOURCES := {"gold": 0, "wood": 0, "coal": 0, "crop": 0, "food": 0, "iron_ore": 0, "copper_ore": 0, "iron_ingot": 0, "copper_ingot": 0, "water": 0, "stone": 0, "plank": 0}
const FOUNDATION_BUILDING_INDICES := [0, 13, 10]
const GameOptions := preload("res://src/world/town_game_options.gd")
const INPUT_BUFFER_CYCLES := 10
const INPUT_REFILL_AT_CYCLES := 5
const HAUL_BATCH_UNITS := 10

## 生产节拍：每 1 秒结算一次全部已登记的生产建筑。
const PRODUCTION_INTERVAL_SECONDS := 1.0
const DEFAULT_STORAGE_CAPACITY := 20

## 小镇成长体系常量：Lv.1~5 对应三阶段工业演进，阈值表示升下一级所需经验（Lv.5 满级为 0）。
const MAX_TOWN_LEVEL := 5
const TOWN_LEVEL_EXP_THRESHOLDS := {1: 100, 2: 240, 3: 480, 4: 800}
const TOWN_PHASE_NAMES := {
	1: "前期 · 原始开拓",
	2: "前期 · 矿脉开拓",
	3: "中期 · 城镇经济",
	4: "后期 · 工业升级",
	5: "巅峰 · 繁荣大镇",
}
const MAX_BUILDING_LEVEL := 3
const UPGRADE_BUILDING_EXP := 40
const GATHER_EXP_PER_UNIT := 1

## 保留历史 0~12 索引；12 为任务广场，13 追加木材加工厂。
## FOUNDATION_BUILDING_INDICES 限定本轮新建目录，历史建筑仍参与存档与模拟。
## requires_completed 指定首次完工前置；first_build_exp 为首次建成奖励经验。
const BUILDING_CATALOG := [
	{
		"id": "residence",
		"name": "居民房",
		"category": "基础",
		"unlock_level": 1,
		"first_build_exp": 35,
		"required_workers": 0,
		"build_cost": {"wood": 20},
		"upgrade_cost": {"wood": 40},
		"upkeep_per_second": {},
		"output_per_second": {},
		"cost": {"wood": 20},
		"production": {},
		"housing_per_level": 5,
		"storage_capacity": DEFAULT_STORAGE_CAPACITY,
	},
	{
		"id": "farm",
		"name": "农场",
		"category": "生产",
		"unlock_level": 1,
		"first_build_exp": 40,
		"required_workers": 1,
		"build_cost": {"wood": 120},
		"upkeep_per_second": {},
		"output_per_second": {"crop": 2},
		"cost": {"wood": 120},
		"production": {"crop": 2},
		"storage_capacity": DEFAULT_STORAGE_CAPACITY,
	},
	{
		"id": "kitchen",
		"name": "厨房",
		"category": "基础",
		"unlock_level": 1,
		"first_build_exp": 45,
		"required_workers": 1,
		"build_cost": {"wood": 140},
		"upkeep_per_second": {"crop": 1},
		"output_per_second": {"food": 2},
		"cost": {"wood": 140},
		"production": {"food": 2},
		"storage_capacity": DEFAULT_STORAGE_CAPACITY,
	},
	{
		"id": "blacksmith",
		"name": "铁匠铺",
		"category": "生产",
		"unlock_level": 3,
		"first_build_exp": 80,
		"required_workers": 1,
		"build_cost": {"wood": 260, "stone": 60},
		"upkeep_per_second": {"coal": 1},
		"output_per_second": {"gold": 2},
		"cost": {"wood": 260, "stone": 60},
		"production": {"gold": 2},
		"production_options": [
			{"id": "coin_minting", "name": "金币铸造", "upkeep_per_second": {"coal": 1}, "production": {"gold": 2}},
			{"id": "iron_forging", "name": "铁锭锻造", "upkeep_per_second": {"coal": 1, "iron_ore": 2}, "production": {"iron_ingot": 1}},
		],
		"storage_capacity": DEFAULT_STORAGE_CAPACITY,
	},
	{
		"id": "ironworks",
		"name": "炼铁厂",
		"category": "生产",
		"unlock_level": 3,
		"first_build_exp": 85,
		"required_workers": 1,
		"build_cost": {"wood": 300, "stone": 80},
		"upkeep_per_second": {"wood": 2},
		"output_per_second": {"coal": 2},
		"cost": {"wood": 300, "stone": 80},
		"production": {"coal": 2},
		"production_options": [
			{"id": "coking", "name": "炼焦制煤", "upkeep_per_second": {"wood": 2}, "production": {"coal": 2}},
			{"id": "iron_smelting", "name": "熔炼铁锭", "upkeep_per_second": {"coal": 1, "iron_ore": 2}, "production": {"iron_ingot": 2}},
		],
		"storage_capacity": DEFAULT_STORAGE_CAPACITY,
	},
	{
		"id": "warehouse",
		"name": "仓库",
		"category": "存储",
		"unlock_level": 1,
		"first_build_exp": 40,
		"required_workers": 0,
		"build_cost": {"wood": 150},
		"upkeep_per_second": {},
		"output_per_second": {},
		"cost": {"wood": 150},
		"production": {},
		"storage_capacity": 200,
	},
	{
		"id": "retail_shop",
		"name": "零售铺",
		"category": "贸易",
		"unlock_level": 3,
		"first_build_exp": 80,
		"required_workers": 1,
		"build_cost": {"wood": 240, "stone": 40},
		"upkeep_per_second": {"food": 2},
		"output_per_second": {"gold": 3},
		"cost": {"wood": 240, "stone": 40},
		"production": {"gold": 3},
		"production_options": [
			{"id": "sell_food", "name": "出售食物", "upkeep_per_second": {"food": 2}, "production": {"gold": 3}},
			{"id": "sell_wood", "name": "出售木材", "upkeep_per_second": {"wood": 3}, "production": {"gold": 2}},
			{"id": "sell_coal", "name": "出售煤炭", "upkeep_per_second": {"coal": 1}, "production": {"gold": 2}},
		],
		"storage_capacity": DEFAULT_STORAGE_CAPACITY,
	},
	{
		"id": "water_tower",
		"name": "供水塔",
		"category": "存储",
		"unlock_level": 2,
		"first_build_exp": 50,
		"required_workers": 0,
		"build_cost": {"wood": 180},
		"upkeep_per_second": {},
		"output_per_second": {},
		"cost": {"wood": 180},
		"production": {},
		"storage_capacity": 200,
		"storage_resources": ["water"],
	},
	{
		"id": "chemical_plant",
		"name": "化工厂",
		"category": "生产",
		"unlock_level": 5,
		"first_build_exp": 150,
		"required_workers": 1,
		"build_cost": {"wood": 380, "stone": 100},
		"upkeep_per_second": {"coal": 1},
		"output_per_second": {"gold": 4},
		"cost": {"wood": 380, "stone": 100},
		"production": {"gold": 4},
		"production_options": [
			{"id": "basic_chemical", "name": "煤化工", "upkeep_per_second": {"coal": 1}, "production": {"gold": 4}},
			{"id": "advanced_chemical", "name": "进阶化工", "upkeep_per_second": {"coal": 1, "copper_ingot": 1}, "production": {"gold": 8}},
		],
		"storage_capacity": DEFAULT_STORAGE_CAPACITY,
	},
	{
		"id": "copper_smelter",
		"name": "炼铜厂",
		"category": "生产",
		"unlock_level": 3,
		"first_build_exp": 85,
		"required_workers": 1,
		"build_cost": {"wood": 300, "stone": 80},
		"upkeep_per_second": {"coal": 1, "copper_ore": 2},
		"output_per_second": {"copper_ingot": 2},
		"cost": {"wood": 300, "stone": 80},
		"production": {"copper_ingot": 2},
		"production_options": [
			{"id": "copper_smelting", "name": "熔炼铜锭", "upkeep_per_second": {"coal": 1, "copper_ore": 2}, "production": {"copper_ingot": 2}},
			{"id": "coking_fallback", "name": "焦炭产煤", "upkeep_per_second": {}, "production": {"coal": 2}},
		],
		"storage_capacity": DEFAULT_STORAGE_CAPACITY,
	},
	{
		"id": "underground_mine",
		"name": "矿井",
		"category": "生产",
		"unlock_level": 1,
		"requires_completed": "sawmill",
		"first_build_exp": 60,
		"required_workers": 1,
		"build_cost": {"stone": 20, "plank": 10},
		"upkeep_per_second": {},
		"output_per_second": {"stone": 2},
		"cost": {"stone": 20, "plank": 10},
		"production": {"stone": 2},
		"production_options": [
			{"id": "stone_mining", "name": "开采石材", "upkeep_per_second": {}, "production": {"stone": 2}},
			{"id": "iron_mining", "name": "采集铁矿", "upkeep_per_second": {}, "production": {"iron_ore": 2}},
			{"id": "coal_mining", "name": "采集煤炭", "upkeep_per_second": {}, "production": {"coal": 2}},
		],
		"storage_capacity": DEFAULT_STORAGE_CAPACITY,
	},
	{
		"id": "tool_shop",
		"name": "工具店",
		"category": "贸易",
		"unlock_level": 4,
		"first_build_exp": 110,
		"required_workers": 1,
		"build_cost": {"wood": 320, "stone": 80},
		"upkeep_per_second": {"coal": 1, "iron_ingot": 1},
		"output_per_second": {"gold": 5},
		"cost": {"wood": 320, "stone": 80},
		"production": {"gold": 5},
		"production_options": [
			{"id": "precision_tools", "name": "精工工具", "upkeep_per_second": {"coal": 1, "iron_ingot": 1}, "production": {"gold": 5}},
			{"id": "basic_tools", "name": "基础工具", "upkeep_per_second": {"coal": 1}, "production": {"gold": 3}},
		],
		"storage_capacity": DEFAULT_STORAGE_CAPACITY,
	},
	{
		"id": "task_square",
		"name": "任务广场",
		"category": "系统",
		"unlock_level": 1,
		"first_build_exp": 0,
		"required_workers": 0,
		"build_cost": {},
		"upkeep_per_second": {},
		"output_per_second": {},
		"cost": {},
		"production": {},
		"housing_capacity": 10,
		"system": true,
		"storage_capacity": DEFAULT_STORAGE_CAPACITY,
	},
	{
		"id": "sawmill",
		"name": "木材加工厂",
		"category": "生产",
		"unlock_level": 1,
		"requires_completed": "residence",
		"first_build_exp": 40,
		"required_workers": 1,
		"build_cost": {"wood": 20, "stone": 10},
		"upkeep_per_second": {"wood": 2},
		"output_per_second": {"plank": 1},
		"cost": {"wood": 20, "stone": 10},
		"production": {"plank": 1},
		"storage_capacity": DEFAULT_STORAGE_CAPACITY,
	},
]

var _resources: Dictionary = INITIAL_RESOURCES.duplicate()
var _flow := preload("res://src/economy/town_resource_flow.gd").new()
var _scarcity_cache := {}
var _resource_display_cache := {}
var _since_refresh := 0
var _in_transit := {}
var _ground_piles := {}
var _next_pile_id := -2
var _timer: Timer
var _tick_count := 0
var _tick_time_left := PRODUCTION_INTERVAL_SECONDS
var _town_name: String = "开拓者小镇"
var _town_level: int = 1
var _town_exp: int = 0
var _first_built_ids: Dictionary = {}
var _completed_building_ids: Dictionary = {}


func _init() -> void:
	_flow.import_state({}, RESOURCE_NAMES.keys())
	_scarcity_cache = _calculate_scarcity()
	_resource_display_cache = _scarcity_cache


func _ready() -> void:
	_timer = Timer.new()
	_timer.wait_time = PRODUCTION_INTERVAL_SECONDS
	_timer.timeout.connect(_on_simulation_second)
	add_child(_timer)
	_timer.start(_tick_time_left)


func _on_simulation_second() -> void:
	# 读档后仅首个间隔用上次的剩余时长，此后恢复固定秒拍。
	if _timer.wait_time != PRODUCTION_INTERVAL_SECONDS:
		_timer.start(PRODUCTION_INTERVAL_SECONDS)
	run_production_tick()


## 建筑目录只读查询。
func get_catalog_entry(definition_index: int) -> Dictionary:
	if not _is_catalog_index_valid(definition_index):
		return {}
	return BUILDING_CATALOG[definition_index].duplicate(true)


func get_catalog() -> Array:
	return BUILDING_CATALOG.duplicate(true)


func get_tick_count() -> int:
	return _tick_count


## 对 UI 暴露的只读资源快照。
func get_snapshot() -> Dictionary:
	return _resources.duplicate()


## 设置小镇名称：自动去除首尾空白并限制 16 字，空串回落为默认名称。
func set_town_name(name_text: String) -> void:
	_town_name = _normalize_town_name(name_text)
	town_info_changed.emit(get_town_snapshot())


## 累加小镇经验并支持连续跨级解锁，每次升级发射 town_leveled_up。
func add_town_exp(amount: int, reason: String = "") -> Dictionary:
	if amount <= 0:
		return {"ok": false, "reason": "经验增量必须大于 0", "level_ups": [], "town_snapshot": get_town_snapshot()}
	_town_exp += amount
	var level_ups: Array = []
	while _town_level < MAX_TOWN_LEVEL:
		var threshold: int = int(TOWN_LEVEL_EXP_THRESHOLDS.get(_town_level, 0))
		if threshold <= 0 or _town_exp < threshold:
			break
		_town_exp -= threshold
		_town_level += 1
		var newly_unlocked := _building_indices_unlocked_at_level(_town_level)
		var unlocked_max_building := get_unlocked_max_building_level()
		var level_snapshot := get_town_snapshot()
		level_ups.append({
			"new_level": _town_level,
			"unlocked_building_indices": newly_unlocked,
			"unlocked_max_building_level": unlocked_max_building,
			"unlocked_building_upgrade": _town_level >= 4,
		})
		town_leveled_up.emit(_town_level, newly_unlocked, unlocked_max_building, level_snapshot)
	var final_snapshot := get_town_snapshot()
	town_info_changed.emit(final_snapshot)
	return {"ok": true, "amount": amount, "reason": reason, "level_ups": level_ups, "town_snapshot": final_snapshot}


## 调用方已扣除资源点库存或确认果实入库，搬运同一批货物不再计经验。
func record_gather_exp(amount: int) -> void:
	if amount > 0:
		add_town_exp(amount * GATHER_EXP_PER_UNIT, "gather")


## 领取首次建造某类建筑的一次性经验奖励；同一建筑 id 仅生效一次。
func claim_first_build_exp(definition_index: int) -> Dictionary:
	if not _is_catalog_index_valid(definition_index):
		return {"ok": false, "reason": "无效建筑索引", "claimed": false, "awarded_exp": 0}
	var entry: Dictionary = BUILDING_CATALOG[definition_index]
	var building_id := str(entry["id"])
	var first_exp := int(entry.get("first_build_exp", 0))
	if bool(entry.get("system", false)) or first_exp <= 0 or _first_built_ids.has(building_id):
		return {"ok": true, "claimed": false, "building_id": building_id, "awarded_exp": 0}
	_first_built_ids[building_id] = true
	var exp_result := add_town_exp(first_exp, "first_build:" + building_id)
	return {"ok": true, "claimed": true, "building_id": building_id, "awarded_exp": first_exp, "exp_result": exp_result}


func is_building_unlocked(definition_index: int) -> bool:
	return bool(validate_building_unlock(definition_index)["ok"])


## 新建资格只看开放目录和首次完工记录，注册/导入历史建筑不消费此门槛。
func validate_building_unlock(definition_index: int) -> Dictionary:
	if not _is_catalog_index_valid(definition_index):
		return {"ok": false, "reason": "无效建筑类型", "unlock_level": 0}
	var unlock_level := int(BUILDING_CATALOG[definition_index].get("unlock_level", 1))
	if not FOUNDATION_BUILDING_INDICES.has(definition_index):
		return {"ok": false, "reason": "本轮暂未开放新建", "unlock_level": unlock_level}
	var prerequisite := str(BUILDING_CATALOG[definition_index].get("requires_completed", ""))
	if not prerequisite.is_empty() and not _completed_building_ids.has(prerequisite):
		var prerequisite_name := "居民房" if prerequisite == "residence" else "木材加工厂"
		return {"ok": false, "reason": "需先建成%s" % prerequisite_name, "unlock_level": unlock_level}
	return {"ok": true, "reason": "", "unlock_level": unlock_level}


## 按小镇等级返回当前允许升级的建筑最高等级：Lv.1~3 为 1，Lv.4 为 2，Lv.5 为 3。
func get_unlocked_max_building_level() -> int:
	if _town_level >= 5:
		return 3
	if _town_level >= 4:
		return 2
	return 1


## 纯校验建筑升级门控：检查最高建筑等级上限与当前小镇开放的升级上限。
func validate_building_upgrade_unlock(placement_id: int) -> Dictionary:
	var building: Dictionary = _buildings.get(placement_id, {})
	return _validate_upgrade_unlock_for_building(building)


## 对 UI 与主场景暴露的只读小镇成长快照。
func get_town_snapshot() -> Dictionary:
	var unlocked_indices: Array = []
	for index in BUILDING_CATALOG.size():
		if is_building_unlocked(index):
			unlocked_indices.append(index)
	return {
		"town_name": _town_name,
		"town_level": _town_level,
		"town_exp": _town_exp,
		"exp_to_next": int(TOWN_LEVEL_EXP_THRESHOLDS.get(_town_level, 0)),
		"max_level": MAX_TOWN_LEVEL,
		"phase_name": str(TOWN_PHASE_NAMES.get(_town_level, "")),
		"unlocked_max_building_level": get_unlocked_max_building_level(),
		"unlocked_building_indices": unlocked_indices,
		"completed_building_ids": _completed_building_ids.keys(),
	}


## 存档导出：资源账本 + 建筑状态 + 小镇成长与首建记录，catalog 常量不重复落盘。
func export_state() -> Dictionary:
	var buildings: Dictionary = {}
	for placement_id in _buildings:
		buildings[str(placement_id)] = _buildings[placement_id].duplicate(true)
	# 注册表在 JSON 序列化前就要求字符串键；运行时散料编号仍用负整数。
	var piles := {}
	for id in _ground_piles:
		piles[str(id)] = _ground_piles[id].duplicate(true)
	return {
		"resources": _resources.duplicate(),
		"resource_flow": _flow.export_state(),
		"scarcity_cache": _scarcity_cache.duplicate(true),
		"resource_display_cache": get_resource_display_snapshot(),
		"since_refresh": _since_refresh,
		"in_transit": _in_transit.duplicate(),
		"ground_piles": piles,
		"next_pile_id": _next_pile_id,
		"buildings": buildings,
		"tick_count": _tick_count,
		"tick_time_left": _timer.time_left if _timer != null and not _timer.is_stopped() else _tick_time_left,
		"town_name": _town_name,
		"town_level": _town_level,
		"town_exp": _town_exp,
		"first_built_ids": _first_built_ids.keys(),
		"completed_building_ids": _completed_building_ids.keys(),
	}


## 存档导入：整表替换内存状态；旧存档按默认成长状态载入，并将已完工的非系统建筑标记为已首建。
func import_state(state: Dictionary) -> Dictionary:
	var resources: Dictionary = state.get("resources", {})
	for resource in resources:
		if not RESOURCE_NAMES.has(resource):
			return {"ok": false, "reason": "unknown_resource"}
	var buildings: Dictionary = state.get("buildings", {})
	var restored: Dictionary = {}
	for id_key in buildings:
		var building: Dictionary = buildings[id_key]
		if typeof(building) != TYPE_DICTIONARY or not _is_catalog_index_valid(int(building.get("definition_index", -1))):
			return {"ok": false, "reason": "invalid_building"}
		var local := building.duplicate(true)
		for field in ["input_inventory", "output_inventory", "materials", "storage_inventory", "storage_orders", "storage_withdrawals"]:
			if local.has(field):
				local[field] = _integer_stock(local[field])
		restored[int(id_key)] = local
		# 铜矿配方已移出本轮矿井，显式迁移并落盘，避免依靠查询时的默认选择。
		if int(building["definition_index"]) == 10 and building.get("selected_production_id", "") == "copper_mining":
			restored[int(id_key)]["selected_production_id"] = "stone_mining"
	var restored_first_built: Dictionary = {}
	if state.has("first_built_ids"):
		var raw_first_built = state["first_built_ids"]
		if typeof(raw_first_built) == TYPE_ARRAY:
			for bid in raw_first_built:
				restored_first_built[str(bid)] = true
		elif typeof(raw_first_built) == TYPE_DICTIONARY:
			for bid in raw_first_built:
				if bool(raw_first_built[bid]):
					restored_first_built[str(bid)] = true
	else:
		# 旧档只迁移已完工建筑的首建记录，在建工地仍可在完工时领取。
		for placement_id in restored:
			var def_index := int(restored[placement_id]["definition_index"])
			var entry: Dictionary = BUILDING_CATALOG[def_index]
			if not entry.get("system", false) and not restored[placement_id].get("is_constructing", false):
				restored_first_built[str(entry["id"])] = true
	restored_first_built.erase("task_square")
	# 新档保留拆除后的里程碑；旧档从玩家完工记录迁移，启动广场不产生首建奖励。
	var restored_completed: Dictionary = {}
	for building_id in state.get("completed_building_ids", restored_first_built.keys()):
		restored_completed[str(building_id)] = true
	for building in restored.values():
		if not _is_system_building(building) and not building.get("is_constructing", false):
			restored_completed[str(BUILDING_CATALOG[int(building["definition_index"])]["id"])] = true
	restored_completed.erase("task_square")
	var merged := INITIAL_RESOURCES.duplicate()
	merged.merge(_integer_stock(resources), true)
	_resources = merged
	_buildings = restored
	_flow.import_state(state.get("resource_flow", {}), RESOURCE_NAMES.keys())
	_since_refresh = int(state.get("since_refresh", 0))
	_in_transit = _integer_stock(state.get("in_transit", {}))
	_ground_piles.clear()
	_next_pile_id = int(state.get("next_pile_id", -2))
	for key in state.get("ground_piles", {}):
		_ground_piles[int(key)] = state["ground_piles"][key].duplicate(true)
		_ground_piles[int(key)]["goods"] = _integer_stock(_ground_piles[int(key)]["goods"])
		_next_pile_id = mini(_next_pile_id, int(key) - 1)
	_tick_count = int(state.get("tick_count", 0))
	_tick_time_left = clampf(float(state.get("tick_time_left", PRODUCTION_INTERVAL_SECONDS)), 0.000001, PRODUCTION_INTERVAL_SECONDS)
	if _timer != null:
		_timer.start(_tick_time_left)
	_town_name = _normalize_town_name(str(state.get("town_name", "开拓者小镇")))
	_town_level = clampi(int(state.get("town_level", 1)), 1, MAX_TOWN_LEVEL)
	_town_exp = maxi(int(state.get("town_exp", 0)), 0)
	_first_built_ids = restored_first_built
	_completed_building_ids = restored_completed
	if state.has("scarcity_cache"):
		_scarcity_cache = state["scarcity_cache"].duplicate(true)
		var old_stock := {}
		for resource in _scarcity_cache:
			var row: Dictionary = _scarcity_cache[resource]
			if not row.has("town_stock"):
				if old_stock.is_empty():
					old_stock = get_total_stock()
				row["town_stock"] = old_stock[resource]
				row["square_stock"] = _resources[resource]
			_restore_scarcity_row(row)
	else:
		# 历史存量只作期初，已有承诺缺料在下个模拟刷新周期发布。
		_scarcity_cache = _calculate_scarcity(true)
	# 新档恢复上一次完整秒拍；旧档从已恢复的实物和滑动窗口建立显示基线。
	if state.has("resource_display_cache"):
		_resource_display_cache = state["resource_display_cache"].duplicate(true)
		for row: Dictionary in _resource_display_cache.values():
			_restore_scarcity_row(row)
	else:
		_resource_display_cache = _calculate_scarcity()
	resource_display_changed.emit(get_resource_display_snapshot())
	resources_changed.emit(get_snapshot())
	housing_changed.emit(get_housing_capacity())
	town_info_changed.emit(get_town_snapshot())
	return {"ok": true}


## 纯校验：返回 {ok, reason}，不修改任何状态。
func validate_affordability(cost: Dictionary) -> Dictionary:
	for resource in cost:
		if not RESOURCE_NAMES.has(resource) or int(cost[resource]) < 0:
			return {"ok": false, "reason": "无效资源数量"}
		var balance: int = int(_resources.get(resource, 0))
		if cost[resource] > balance:
			return {
				"ok": false,
				"reason": "%s不足：需要 %d，当前 %d" % [RESOURCE_NAMES.get(resource, resource), cost[resource], balance],
			}
	return {"ok": true, "reason": ""}


## 扣费事务：内部复核纯校验，通过才落账并发布资源变化信号。
func charge(cost: Dictionary) -> bool:
	if not validate_affordability(cost)["ok"]:
		return false
	_flow.record(_flow.spent, cost)
	for resource in cost:
		_resources[resource] = int(_resources.get(resource, 0)) - cost[resource]
	resources_changed.emit(get_snapshot())
	return true


## 导入或设置广场期初库存。游戏中的实采、产出、拆除回收各在实物取得处入账。
func refund(amounts: Dictionary) -> void:
	for resource in amounts:
		_resources[resource] = int(_resources.get(resource, 0)) + amounts[resource]
	resources_changed.emit(get_snapshot())


## 建筑经济状态与格子 id 绑定；主场景只维护格子和精灵投影。
const KITCHEN_ID := "kitchen"

var _buildings: Dictionary = {} # placement id -> {definition_index, level}


func register_building(placement_id: int, definition_index: int) -> Dictionary:
	if not _is_catalog_index_valid(definition_index) or _buildings.has(placement_id):
		return {"ok": false, "reason": "建筑登记失败"}
	_buildings[placement_id] = {"definition_index": definition_index, "level": 1, "input_inventory": {}, "storage_inventory": {}}
	housing_changed.emit(get_housing_capacity())
	return {"ok": true, "building": get_building_snapshot(placement_id)}


## Starter structures join simulation state without providing a free demolition refund.
func place_starter_building(placement_id: int, definition_index: int) -> Dictionary:
	if not _is_catalog_index_valid(definition_index) or _buildings.has(placement_id):
		return {"ok": false, "reason": "建筑登记失败"}
	_buildings[placement_id] = {"definition_index": definition_index, "level": 1, "starter": true, "assigned_workers": 0, "input_inventory": {}, "storage_inventory": {}}
	housing_changed.emit(get_housing_capacity())
	return {"ok": true, "building": get_building_snapshot(placement_id)}


## 放置登记材料需求。领、送只是移库，施工完成时才记实际消耗。
func place_building(placement_id: int, definition_index: int) -> Dictionary:
	if not _is_catalog_index_valid(definition_index) or _buildings.has(placement_id):
		return {"ok": false, "reason": "建筑登记失败"}
	var unlock_check := validate_building_unlock(definition_index)
	if not unlock_check["ok"]:
		return unlock_check
	var cost: Dictionary = BUILDING_CATALOG[definition_index]["cost"]
	_buildings[placement_id] = {"definition_index": definition_index, "level": 1, "assigned_workers": 0, "input_inventory": {}, "storage_inventory": {}, "is_constructing": true}
	housing_changed.emit(get_housing_capacity())
	return {"ok": true, "cost": cost.duplicate(), "building": get_building_snapshot(placement_id)}


func has_construction_materials(placement_id: int) -> bool:
	var building: Dictionary = _buildings.get(placement_id, {})
	return building.get("is_constructing", false) and _missing(_material_cost(building), building.get("materials", {})).is_empty()


func complete_construction(placement_id: int) -> void:
	if not has_construction_materials(placement_id):
		return
	var building: Dictionary = _buildings[placement_id]
	_consume_materials(building, _material_cost(building))
	building["is_constructing"] = false
	_completed_building_ids[str(BUILDING_CATALOG[int(building["definition_index"])]["id"])] = true
	housing_changed.emit(get_housing_capacity())
	claim_first_build_exp(int(building["definition_index"]))
	town_info_changed.emit(get_town_snapshot())
	resources_changed.emit(get_snapshot())


## 持久化失败发生在派发施工任务前，此时只需撤销工地登记。
func rollback_placed_building(placement_id: int) -> Dictionary:
	var building: Dictionary = _buildings.get(placement_id, {})
	if not building.get("is_constructing", false) or not building.get("materials", {}).is_empty():
		return {"ok": false, "reason": "建筑回滚失败"}
	_buildings.erase(placement_id)
	housing_changed.emit(get_housing_capacity())
	return {"ok": true}


## 建立升级订单，到齐建筑当地材料后一次结算。
func upgrade_building(placement_id: int) -> Dictionary:
	var unlock := validate_building_upgrade_unlock(placement_id)
	if not unlock["ok"]:
		return unlock
	var building: Dictionary = _buildings[placement_id]
	if building.get("is_constructing", false) or building.get("upgrade_pending", false):
		return {"ok": false, "reason": "建筑已有施工任务"}
	# 订单一经确认即产生材料需求。只有最后一车抵达本建筑，才消耗材料并升级。
	building["upgrade_pending"] = true
	resources_changed.emit(get_snapshot())
	return {"ok": true, "pending": true, "cost": _upgrade_cost(building), "building": get_building_snapshot(placement_id)}


## 移动仅更换格子分配的 id，不改变建筑等级或生产状态。
func move_building(from_placement_id: int, to_placement_id: int) -> Dictionary:
	if not _buildings.has(from_placement_id) or _buildings.has(to_placement_id):
		return {"ok": false, "reason": "建筑移动登记失败"}
	var building: Dictionary = _buildings[from_placement_id]
	if _is_system_building(building):
		return {"ok": false, "reason": "任务广场不可移动"}
	_buildings.erase(from_placement_id)
	_buildings[to_placement_id] = building
	housing_changed.emit(get_housing_capacity())
	return {"ok": true, "building": get_building_snapshot(to_placement_id)}


## 已耗建材按基础成本折半回收；楼内原有物资随散料留在拆除地。
func remove_building(placement_id: int, pickup_cell := Vector2i.ZERO) -> Dictionary:
	var building: Dictionary = _buildings.get(placement_id, {})
	if building.is_empty() or _is_system_building(building):
		return {"ok": false, "reason": "建筑无法拆除"}
	var goods := _refund_for(building)
	_flow.record(_flow.gained, goods)
	for inventory in ["input_inventory", "output_inventory", "storage_inventory", "materials"]:
		_add_goods(goods, building.get(inventory, {}))
	_buildings.erase(placement_id)
	var pile := add_ground_goods(pickup_cell, goods)
	resources_changed.emit(get_snapshot())
	housing_changed.emit(get_housing_capacity())
	return {"ok": true, "refund": goods, "pile": pile, "recovered_crop": int(building.get("input_inventory", {}).get("crop", 0)), "building": _building_snapshot(building)}


## UI 和主场景只读取此快照，不再复制目录成本、等级或缩放产出。
func get_building_snapshot(placement_id: int) -> Dictionary:
	var building: Dictionary = _buildings.get(placement_id, {})
	return _building_snapshot(building)


## A building can only select one of its catalog-declared recipes; UI never supplies values.
func get_production_options(placement_id: int) -> Array:
	var building: Dictionary = _buildings.get(placement_id, {})
	return _production_options_for(building)


func select_production_option(placement_id: int, production_id: String) -> Dictionary:
	var building: Dictionary = _buildings.get(placement_id, {})
	if building.is_empty():
		return {"ok": false, "reason": "建筑不存在"}
	var options := _production_options_for(building)
	if options.size() < 2:
		return {"ok": false, "reason": "该建筑没有可切换的生产对象"}
	for option: Dictionary in options:
		if str(option["id"]) == production_id:
			building["selected_production_id"] = production_id
			# 旧配方剩料留在原厂成为可运出的货，不会瞬间回仓。
			var inputs: Dictionary = building.get_or_add("input_inventory", {})
			var outputs: Dictionary = building.get_or_add("output_inventory", {})
			var upkeep := _upkeep_for(building)
			for resource in inputs.keys():
				if not upkeep.has(resource):
					outputs[resource] = int(outputs.get(resource, 0)) + int(inputs[resource])
					inputs.erase(resource)
			resources_changed.emit(get_snapshot())
			return {"ok": true, "building": get_building_snapshot(placement_id)}
	return {"ok": false, "reason": "生产对象不可用"}


## 存仓申请占用当地剩余容量，库存仅在实际卸货后增加。
func deposit_storage(placement_id: int, resource: String, amount: int) -> Dictionary:
	var building: Dictionary = _buildings.get(placement_id, {})
	if building.is_empty() or not _can_store_resource(building, resource) or amount <= 0:
		return {"ok": false, "reason": "建筑库存存入失败"}
	var orders: Dictionary = building.get("storage_orders", {})
	var reserved := 0
	for ordered in orders.values():
		reserved += int(ordered)
	if _storage_used(building) + reserved + amount > _storage_capacity(building) or int(_resources[resource]) < amount:
		return {"ok": false, "reason": "建筑库存空间或广场可用资源不足"}
	orders[resource] = int(orders.get(resource, 0)) + amount
	building["storage_orders"] = orders
	resources_changed.emit(get_snapshot())
	return {"ok": true, "building": get_building_snapshot(placement_id)}


## 待取物资移至同一建筑的出货区，广场在工人送达时收货。
func withdraw_storage(placement_id: int, resource: String, amount: int) -> Dictionary:
	var building: Dictionary = _buildings.get(placement_id, {})
	if building.is_empty() or not _can_store_resource(building, resource) or amount <= 0:
		return {"ok": false, "reason": "建筑库存取出失败"}
	var inventory: Dictionary = building.get("storage_inventory", {})
	if int(inventory.get(resource, 0)) < amount:
		return {"ok": false, "reason": "建筑库存资源不足"}
	inventory[resource] -= amount
	if inventory[resource] == 0:
		inventory.erase(resource)
	_add_goods(building.get_or_add("output_inventory", {}), {resource: amount})
	# 显式取仓已移至出货区，记录其中须立即提走的数量，即使与该厂产品同种。
	_add_goods(building.get_or_add("storage_withdrawals", {}), {resource: amount})
	resources_changed.emit(get_snapshot())
	return {"ok": true, "building": get_building_snapshot(placement_id)}


## 固定与随等级增长的住宿位都由已登记建筑的目录数据推导。
func get_housing_capacity() -> int:
	var capacity := 0
	for placement_id in _buildings:
		var building: Dictionary = _buildings[placement_id]
		if building.get("is_constructing", false):
			continue
		var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
		capacity += int(entry.get("housing_capacity", 0))
		capacity += int(entry.get("housing_per_level", 0)) * int(building["level"])
	return capacity


func set_assigned_workers(placement_id: int, assigned_workers: int, present_workers: int = 0) -> void:
	if not _buildings.has(placement_id):
		return
	var building: Dictionary = _buildings[placement_id]
	building["assigned_workers"] = maxi(assigned_workers, 0)
	building["present_workers"] = maxi(present_workers, 0)
	_buildings[placement_id] = building


## 兼容直接送往厨房的采集任务。卸货复用在途账本。
func deposit_kitchen_crop(placement_id: int, amount: int) -> Dictionary:
	var building: Dictionary = _buildings.get(placement_id, {})
	if building.is_empty() or not _is_kitchen(building) or not put_logistics_goods(placement_id, "crop", amount):
		return {"ok": false, "reason": "厨房卸货失败"}
	record_gather_exp(amount)
	return {"ok": true, "amount": amount, "input_inventory": building["input_inventory"].duplicate()}


func run_production_tick() -> void:
	_tick_time_left = PRODUCTION_INTERVAL_SECONDS
	_tick_count += 1
	var delta := {}
	for placement_id in _buildings:
		var building: Dictionary = _buildings[placement_id]
		if not _is_operational(building):
			if _is_kitchen(building) and not building.get("is_constructing", false) and not building.get("is_paused", false) and not _has_local_inputs(building):
				kitchen_supply_needed.emit(placement_id)
			continue
		var upkeep := _upkeep_for(building)
		var output := _production_for(building)
		_flow.record(_flow.spent, upkeep)
		var input: Dictionary = building.get_or_add("input_inventory", {})
		for resource in upkeep:
			input[resource] -= upkeep[resource]
			delta[resource] = int(delta.get(resource, 0)) - int(upkeep[resource])
		_add_goods(building.get_or_add("output_inventory", {}), output)
		_flow.record(_flow.gained, output)
		_add_goods(delta, output)
		if _is_kitchen(building):
			kitchen_inventory_changed.emit(placement_id, input.duplicate())
	# 一个模拟秒只有一个样本；同秒各厂的收入、消耗独立汇总，净额为零也保留两侧。
	_flow.sample(RESOURCE_NAMES.keys())
	# 每个模拟秒只计算一次全镇快照。派工到期时复用同一计算结果。
	_resource_display_cache = _calculate_scarcity()
	_since_refresh += 1
	if _since_refresh >= int(GameOptions.get_value("scarcity_refresh_s")):
		_since_refresh = 0
		_scarcity_cache = _resource_display_cache
		scarcity_changed.emit(get_scarcity_snapshot())
	resource_display_changed.emit(get_resource_display_snapshot())
	if not delta.is_empty():
		resources_changed.emit(get_snapshot())
	production_ticked.emit(delta, get_snapshot())


## 全镇持有量包含厂内、工地、散料和背包；放置与支付查询仍从广场可领库存取数。
func get_total_stock() -> Dictionary:
	var total := _resources.duplicate()
	_add_goods(total, _in_transit)
	for building: Dictionary in _buildings.values():
		for inventory in ["input_inventory", "output_inventory", "materials", "storage_inventory"]:
			_add_goods(total, building.get(inventory, {}))
	for pile: Dictionary in _ground_piles.values():
		_add_goods(total, pile["goods"])
	return total


## JSON 把数字读作浮点数，恢复库存时统一回到整数件数。
static func _integer_stock(goods: Dictionary) -> Dictionary:
	var stock := {}
	_add_goods(stock, goods)
	return stock


static func _add_goods(to: Dictionary, goods: Dictionary) -> void:
	for resource in goods:
		to[resource] = int(to.get(resource, 0)) + int(goods[resource])


func get_resource_flow_snapshot() -> Dictionary:
	return _flow.snapshot(RESOURCE_NAMES.keys())


func _material_cost(building: Dictionary) -> Dictionary:
	if building.get("is_constructing", false):
		return BUILDING_CATALOG[int(building["definition_index"])]["cost"]
	return _upgrade_cost(building) if building.get("upgrade_pending", false) else {}


static func _missing(cost: Dictionary, inventory: Dictionary, cycles := 1) -> Dictionary:
	var needs := {}
	for resource in cost:
		var amount := int(cost[resource]) * cycles - int(inventory.get(resource, 0))
		if amount > 0:
			needs[resource] = amount
	return needs


func get_scarcity_snapshot() -> Dictionary:
	return _scarcity_cache.duplicate(true)


func get_resource_display_snapshot() -> Dictionary:
	return _resource_display_cache.duplicate(true)


## 保留已发布的秒拍与刷新相位，旧存档中零需求的灰色档转换为充足档。
func _restore_scarcity_row(row: Dictionary) -> void:
	for field in ["level", "gained_total", "spent_total", "town_stock", "square_stock"]:
		row[field] = int(row[field])
	if row.level == 0:
		row.merge({"level": 1, "score": 1.0, "neutral": false, "pressure": 0.0}, true)


func _calculate_scarcity(opening := false) -> Dictionary:
	var needs := {}
	if not opening:
		for building: Dictionary in _buildings.values():
			_add_goods(needs, _missing(_material_cost(building), building.get("materials", {})))
			if not building.get("is_constructing", false) and not building.get("is_paused", false):
				_add_goods(needs, _missing(_upkeep_for(building), building.get("input_inventory", {})))
	var stock := get_total_stock()
	var result := {}
	var flow := get_resource_flow_snapshot()
	var n := GameOptions.get_value("scarcity_n")
	var ratio := GameOptions.get_value("coverage_band_ratio")
	var horizon := GameOptions.get_value("demand_horizon_s")
	var w5 := GameOptions.get_value("demand_weight_5s")
	var w10 := GameOptions.get_value("demand_weight_10s")
	var w30 := GameOptions.get_value("demand_weight_30s")
	for resource in RESOURCE_NAMES:
		var row: Dictionary = flow[resource]
		var rate: float = (w5 * row.spend_rate_5 + w10 * row.spend_rate_10 + w30 * row.spend_rate_30) / (w5 + w10 + w30)
		var demand := maxf(horizon * rate, float(needs.get(resource, 0)))
		var coverage: Variant = null
		var score := 1.0
		if demand > 0.0:
			coverage = float(stock[resource]) / (n * demand)
			score = 5.0
			if coverage > 0.0:
				var exponent := log(float(coverage)) / log(ratio)
				# 仅在覆盖倍数与整档幂值相等时校正对数舍入；略低于 5 的分值严格向下取整。
				var boundary := roundi(clampf(exponent, 0.0, 4.0))
				if float(coverage) == pow(ratio, boundary):
					exponent = float(boundary)
				score = clampf(5.0 - exponent, 1.0, 5.0)
		result[resource] = {"pressure": maxf(0.0, (score - 1.0) / 4.0), "level": floori(score), "score": score,
			"demand": demand, "coverage": coverage, "neutral": false, "town_stock": int(stock[resource]),
			"square_stock": int(_resources[resource]), "gained_total": row.gained_total,
			"spent_total": row.spent_total, "gain_rate_10": row.gain_rate_10, "spend_rate_10": row.spend_rate_10}
	return result


func register_collected_cargo(resource: String, amount: int) -> void:
	if amount > 0 and RESOURCE_NAMES.has(resource):
		_flow.record(_flow.gained, {resource: amount})
		register_carried_goods(resource, amount)


## 货物此前已属于小镇，实体提货和旧档背包迁移均只更新位置。
func register_carried_goods(resource: String, amount: int) -> void:
	_in_transit[resource] = int(_in_transit.get(resource, 0)) + amount


func set_production_paused(id: int, paused: bool) -> void:
	_buildings[id]["is_paused"] = paused
	resources_changed.emit(get_snapshot())


func get_logistics_cell(id: int) -> Vector2i:
	var pair: Array = _buildings[id]["entry_cell"]
	return Vector2i(int(pair[0]), int(pair[1]))


func set_logistics_cell(id: int, cell: Vector2i) -> void:
	_buildings[id]["entry_cell"] = [cell.x, cell.y]


## 清场与注册表写入同一事务，存盘失败时撤销刚登记且尚未进入采样的采集收入。
func rollback_ground_goods(id: int) -> void:
	if _ground_piles.has(id):
		for resource in _ground_piles[id]["goods"]:
			_flow.gained[resource] -= _ground_piles[id]["goods"][resource]
		_ground_piles.erase(id)


## 拆除与清场保留独立的取货点；负编号持久化，避免建筑拆除后新建筑复用目的地。
func add_ground_goods(cell: Vector2i, goods: Dictionary, newly_harvested := false) -> int:
	var stock := {}
	for resource in goods:
		if int(goods[resource]) > 0:
			stock[resource] = int(goods[resource])
	if stock.is_empty():
		return 0
	var pile_id := _next_pile_id
	_next_pile_id -= 1
	_ground_piles[pile_id] = {"cell": [cell.x, cell.y], "goods": stock}
	if newly_harvested:
		_flow.record(_flow.gained, stock)
	return pile_id


func _append_job(jobs: Array, source: int, destination: int, resource: String, available: int, needed: int, output: String, batch_deficit := 1) -> void:
	var amount := mini(available, needed)
	if amount <= 0:
		return
	# 缓冲缺口决定何时补货，来源只须凑够一批；实物数量原样留给已有认领复核。
	var min_amount := mini(batch_deficit, HAUL_BATCH_UNITS)
	var job := {"id": "%d/%d/%s" % [source, destination, resource], "source": source, "destination": destination,
		"resource": resource, "amount": amount, "available": available, "needed": needed, "output_resource": output,
		"batch_ready": needed >= batch_deficit and amount >= min_amount, "batch_min_amount": min_amount}
	for end in ["source", "destination"]:
		var id := int(job[end])
		var cell: Array = _ground_piles[id]["cell"] if id < 0 else _buildings.get(id, {}).get("entry_cell", [])
		if not cell.is_empty():
			job[end + "_cell"] = Vector2i(int(cell[0]), int(cell[1]))
	jobs.append(job)


func get_logistics_jobs() -> Array:
	var jobs := []
	var stores := {}
	var downstream_shortages := {}
	for id: int in _buildings:
		var storage: Dictionary = _buildings[id].get("storage_inventory", {})
		for resource in storage:
			if int(storage[resource]) > 0 and int(_buildings[id].get("output_inventory", {}).get(resource, 0)) == 0:
				stores.get_or_add(resource, {})[id] = int(storage[resource])
	for id: int in _buildings:
		var b: Dictionary = _buildings[id]
		var products := _production_for(b)
		var needs := _missing(_material_cost(b), b.get("materials", {}))
		var urgent := needs.duplicate()
		var refill_batches := {}
		var orders: Dictionary = b.get("storage_orders", {})
		# 与卸货分配顺序一致：建材、指定存仓、配方原料分别是可独立补齐的需求。
		urgent.merge(orders)
		if not b.get("is_constructing", false) and not b.get("is_paused", false):
			var upkeep := _upkeep_for(b)
			var inputs: Dictionary = b.get("input_inventory", {})
			urgent.merge(_missing(upkeep, inputs))
			for resource in upkeep:
				if not needs.has(resource) and int(inputs.get(resource, 0)) >= int(upkeep[resource]):
					refill_batches[resource] = (INPUT_BUFFER_CYCLES - INPUT_REFILL_AT_CYCLES) * int(upkeep[resource])
			_add_goods(needs, _missing(upkeep, inputs, INPUT_BUFFER_CYCLES))
		# 旧档分仓也是实物取货点；没有广场库存时仍可给生产或工地直送。
		for resource in needs:
			var target := str(products.keys()[0]) if not products.is_empty() else str(resource)
			for source: int in stores.get(resource, {}):
				if source != id or not orders.has(resource):
					_append_job(jobs, source, id, resource, stores[resource][source], needs[resource], target, refill_batches.get(resource, 1))
		_add_goods(needs, orders)
		for resource in urgent:
			var shortage := int(urgent[resource]) - int(_resources[resource])
			if shortage > 0:
				downstream_shortages[resource] = mini(shortage, downstream_shortages.get(resource, HAUL_BATCH_UNITS))
		for resource in needs:
			var target := str(products.keys()[0]) if not products.is_empty() else str(resource)
			var threshold := 1 if orders.has(resource) else int(refill_batches.get(resource, 1))
			_append_job(jobs, 0, id, resource, _resources[resource], needs[resource], target, threshold)
		for resource in b.get("output_inventory", {}):
			var available := int(b["output_inventory"][resource])
			var active_product: bool = products.has(resource) and not b.get("is_paused", false)
			var withdrawal := int(b.get("storage_withdrawals", {}).get(resource, 0))
			var batch := HAUL_BATCH_UNITS if active_product and withdrawal == 0 else 1
			_append_job(jobs, id, 0, resource, available, available, resource, batch)
	# 等所有用料点均已扫描，再放行能补足下一次开工或交付的成品，结果与建筑登记顺序无关。
	for job: Dictionary in jobs:
		if job.destination == 0 and downstream_shortages.has(job.resource):
			job.batch_min_amount = mini(job.batch_min_amount, downstream_shortages[job.resource])
			job.batch_ready = job.amount >= job.batch_min_amount
	for id: int in _ground_piles:
		for resource in _ground_piles[id]["goods"]:
			var available := int(_ground_piles[id]["goods"][resource])
			_append_job(jobs, id, 0, resource, available, available, resource)
	return jobs


func take_logistics_goods(source: int, resource: String, requested: int) -> int:
	if requested <= 0 or not RESOURCE_NAMES.has(resource):
		return 0
	var inventories := [_resources]
	if source < 0:
		inventories = [_ground_piles.get(source, {}).get("goods", {})]
	elif source > 0:
		var building: Dictionary = _buildings.get(source, {})
		inventories = [building.get("output_inventory", {}), building.get("storage_inventory", {})]
	var taken := 0
	for inventory: Dictionary in inventories:
		var quantity := mini(requested - taken, int(inventory.get(resource, 0)))
		if quantity <= 0:
			continue
		inventory[resource] -= quantity
		taken += quantity
		if source != 0 and int(inventory[resource]) == 0:
			inventory.erase(resource)
	if taken > 0:
		if source < 0 and inventories[0].is_empty():
			_ground_piles.erase(source)
		elif source > 0:
			var withdrawals: Dictionary = _buildings[source].get("storage_withdrawals", {})
			if withdrawals.has(resource):
				withdrawals[resource] = maxi(0, int(withdrawals[resource]) - taken)
				if withdrawals[resource] == 0:
					withdrawals.erase(resource)
		register_carried_goods(resource, taken)
		resources_changed.emit(get_snapshot())
	return taken


## 到达后才卸货。配方切换/拆除后的无效目的地返回 false，由携货工人改送广场。
func put_logistics_goods(destination: int, resource: String, amount: int) -> bool:
	if amount <= 0 or amount > int(_in_transit.get(resource, 0)) or not RESOURCE_NAMES.has(resource):
		return false
	var building: Dictionary = _buildings.get(destination, {})
	if destination == 0:
		_resources[resource] += amount
	else:
		if building.is_empty():
			return false
		var cost := _material_cost(building)
		var materials: Dictionary = building.get("materials", {})
		var for_site := mini(amount, maxi(0, int(cost.get(resource, 0)) - int(materials.get(resource, 0))))
		var orders: Dictionary = building.get("storage_orders", {})
		var for_store := mini(amount - for_site, int(orders.get(resource, 0)))
		var for_factory := amount - for_site - for_store
		if for_factory > 0 and (building.get("is_constructing", false) or building.get("is_paused", false) or not _upkeep_for(building).has(resource)):
			return false
		if for_site > 0:
			_add_goods(building.get_or_add("materials", {}), {resource: for_site})
		if for_store > 0:
			_add_goods(building.get_or_add("storage_inventory", {}), {resource: for_store})
			orders[resource] -= for_store
			if orders[resource] == 0:
				orders.erase(resource)
		if for_factory > 0:
			_add_goods(building.get_or_add("input_inventory", {}), {resource: for_factory})
	_in_transit[resource] -= amount
	if destination > 0:
		if building.get("upgrade_pending", false) and _missing(_upgrade_cost(building), building.get("materials", {})).is_empty():
			_consume_materials(building, _upgrade_cost(building))
			building["upgrade_pending"] = false
			building["level"] = int(building["level"]) + 1
			add_town_exp(UPGRADE_BUILDING_EXP, "upgrade_building")
			upgrade_completed.emit(destination)
			housing_changed.emit(get_housing_capacity())
		if _is_kitchen(building):
			kitchen_inventory_changed.emit(destination, building.get("input_inventory", {}).duplicate())
		materials_delivered.emit(destination)
	resources_changed.emit(get_snapshot())
	return true


func _consume_materials(building: Dictionary, cost: Dictionary) -> void:
	_flow.record(_flow.spent, cost)
	for resource in cost:
		building["materials"][resource] -= cost[resource]


func _is_catalog_index_valid(definition_index: int) -> bool:
	return definition_index >= 0 and definition_index < BUILDING_CATALOG.size()


func _building_snapshot(building: Dictionary) -> Dictionary:
	if building.is_empty():
		return {}
	var definition_index: int = building["definition_index"]
	var entry: Dictionary = BUILDING_CATALOG[definition_index]
	var level: int = int(building["level"])
	var upgrade_unlock := _validate_upgrade_unlock_for_building(building)
	var upgrade_unlock_level := int(upgrade_unlock.get("required_town_level", 0))
	return {
		"definition_index": definition_index,
		"id": entry["id"],
		"name": entry["name"],
		"category": entry["category"],
		"unlock_level": int(entry.get("unlock_level", 1)),
		"required_workers": entry["required_workers"],
		"assigned_workers": int(building.get("assigned_workers", 0)),
		"present_workers": int(building.get("present_workers", 0)),
		"is_operational": _is_operational(building),
		"can_staff_production": _can_staff_production(building),
		"target_resource": str(_production_for(building).keys().front()) if not _production_for(building).is_empty() else "",
		"output_inventory": building.get("output_inventory", {}).duplicate(),
		"materials": building.get("materials", {}).duplicate(),
		"upgrade_pending": building.get("upgrade_pending", false),
		"is_constructing": building.get("is_constructing", false),
		"build_cost": entry["build_cost"].duplicate(),
		"upkeep_per_second": _upkeep_for(building),
		"output_per_second": _production_for(building),
		"production_options": _production_options_for(building),
		"selected_production_id": _selected_production_id(building),
		"input_inventory": building.get("input_inventory", {}).duplicate(),
		"storage_inventory": building.get("storage_inventory", {}).duplicate(),
		"storage_capacity": _storage_capacity(building),
		"storage_used": _storage_used(building),
		"storage_resources": _storage_resources(building),
		"operation_reason": _operation_reason(building),
		"level": level,
		"max_building_level": MAX_BUILDING_LEVEL,
		"can_upgrade_by_town": bool(upgrade_unlock["ok"]),
		"upgrade_unlock_level": upgrade_unlock_level,
		"starter": bool(building.get("starter", false)),
		"cost": entry["cost"].duplicate(),
		"production": _production_for(building),
		"upgrade_cost": _upgrade_cost(building) if level < MAX_BUILDING_LEVEL else {},
		"refund": _refund_for(building),
	}


func _upgrade_cost(building: Dictionary) -> Dictionary:
	var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
	var base_cost: Dictionary = entry.get("upgrade_cost", entry["cost"])
	var cost := {}
	for resource in base_cost:
		cost[resource] = base_cost[resource] * building["level"]
	return cost


## 存储容量随建筑等级线性扩展：基础容量 * 等级（Lv.1=1x, Lv.2=2x, Lv.3=3x）。
func _storage_capacity(building: Dictionary) -> int:
	var base_capacity := int(BUILDING_CATALOG[building["definition_index"]]["storage_capacity"])
	return base_capacity * maxi(int(building.get("level", 1)), 1)


func _storage_resources(building: Dictionary) -> Array:
	var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
	return entry.get("storage_resources", RESOURCE_NAMES.keys()).duplicate()


func _storage_used(building: Dictionary) -> int:
	var used := 0
	for amount in building.get("storage_inventory", {}).values():
		used += int(amount)
	return used


func _can_store_resource(building: Dictionary, resource: String) -> bool:
	return RESOURCE_NAMES.has(resource) and _storage_resources(building).has(resource)


func _production_for(building: Dictionary) -> Dictionary:
	var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
	var selected_recipe := _selected_recipe_for(building)
	var base_production: Dictionary = selected_recipe.get("production", entry["production"])
	var production := {}
	var scale: int = 1 << (int(building["level"]) - 1)
	# 基础矿井按所选资源固定产出 2 个，旧档等级仍保留。
	if entry["id"] == "underground_mine":
		scale = 1
	for resource in base_production:
		production[resource] = base_production[resource] * scale
	return production


func _production_options_for(building: Dictionary) -> Array:
	if building.is_empty():
		return []
	var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
	var recipes: Array = entry.get("production_options", [])
	var options: Array = []
	var scale: int = 1 << (int(building["level"]) - 1)
	if entry["id"] == "underground_mine":
		scale = 1
	for recipe: Dictionary in recipes:
		var output := {}
		for resource in recipe["production"]:
			output[resource] = int(recipe["production"][resource]) * scale
		options.append({
			"id": recipe["id"],
			"name": recipe["name"],
			"upkeep_per_second": recipe.get("upkeep_per_second", entry["upkeep_per_second"]).duplicate(),
			"output_per_second": output,
		})
	return options


func _selected_production_id(building: Dictionary) -> String:
	var options := _production_options_for(building)
	if options.is_empty():
		return ""
	var selected_id := str(building.get("selected_production_id", options[0]["id"]))
	for option: Dictionary in options:
		if str(option["id"]) == selected_id:
			return selected_id
	return str(options[0]["id"])


func _selected_recipe_for(building: Dictionary) -> Dictionary:
	var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
	var selected_id := _selected_production_id(building)
	for recipe: Dictionary in entry.get("production_options", []):
		if str(recipe["id"]) == selected_id:
			return recipe
	return {}


func _is_operational(building: Dictionary) -> bool:
	return _can_staff_production(building) and int(building.get("present_workers", 0)) >= int(BUILDING_CATALOG[building["definition_index"]]["required_workers"])


func _can_staff_production(building: Dictionary) -> bool:
	return not building.get("is_constructing", false) and not building.get("is_paused", false) and not _production_for(building).is_empty() and _has_local_inputs(building)


func _has_local_inputs(building: Dictionary) -> bool:
	return _missing(_upkeep_for(building), building.get("input_inventory", {})).is_empty()


func _is_kitchen(building: Dictionary) -> bool:
	return BUILDING_CATALOG[building["definition_index"]]["id"] == KITCHEN_ID


func _kitchen_crop_per_tick(building: Dictionary) -> int:
	var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
	return int(entry.get("upkeep_per_second", {}).get("crop", 1))


func _upkeep_for(building: Dictionary) -> Dictionary:
	if not _is_kitchen(building):
		var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
		var upkeep: Dictionary = _selected_recipe_for(building).get("upkeep_per_second", entry["upkeep_per_second"]).duplicate()
		# 加工厂升级同时放大输入和产出，始终保持 2 木材 -> 1 木板。
		if entry["id"] == "sawmill":
			var scale: int = 1 << (int(building["level"]) - 1)
			for resource in upkeep:
				upkeep[resource] *= scale
		return upkeep
	return {"crop": _kitchen_crop_per_tick(building)}


func _operation_reason(building: Dictionary) -> String:
	if building.get("is_paused", false):
		return "已暂停"
	if not _has_local_inputs(building):
		return "等候原料送达"
	var required := int(BUILDING_CATALOG[building["definition_index"]]["required_workers"])
	if int(building.get("assigned_workers", 0)) < required:
		return "缺少工人"
	if int(building.get("present_workers", 0)) < required:
		return "工人前往中"
	return "运行中"


func _is_system_building(building: Dictionary) -> bool:
	var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
	return bool(entry.get("system", false))


func _refund_for(building: Dictionary) -> Dictionary:
	if building.get("starter", false) or building.get("is_constructing", false):
		return {}
	var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
	var refund := {}
	for resource in entry["cost"]:
		var amount: int = entry["cost"][resource] / 2
		if amount > 0:
			refund[resource] = amount
	return refund


func _normalize_town_name(name_text: String) -> String:
	var trimmed := name_text.strip_edges()
	if trimmed.is_empty():
		return "开拓者小镇"
	return trimmed.left(16)


func _building_indices_unlocked_at_level(town_level: int) -> Array:
	var indices: Array = []
	for index in BUILDING_CATALOG.size():
		if is_building_unlocked(index) and int(BUILDING_CATALOG[index].get("unlock_level", 1)) == town_level:
			indices.append(index)
	return indices


func _town_level_for_building_level(target_level: int) -> int:
	if target_level >= 3:
		return 5
	if target_level == 2:
		return 4
	return 1


func _validate_upgrade_unlock_for_building(building: Dictionary) -> Dictionary:
	if building.is_empty():
		return {"ok": false, "reason": "建筑不存在", "required_town_level": 0}
	if _is_system_building(building):
		return {"ok": false, "reason": "系统建筑不可升级", "required_town_level": 0}
	var level: int = int(building["level"])
	if level >= MAX_BUILDING_LEVEL:
		return {"ok": false, "reason": "已达最高等级 %d" % MAX_BUILDING_LEVEL, "required_town_level": 0}
	# 住房首次扩容属于开拓阶段，完成施工即可用木材升级至 2 级。
	if int(building["definition_index"]) == 0 and level == 1:
		if building.get("is_constructing", false):
			return {"ok": false, "reason": "需先完成施工", "required_town_level": 1}
		return {"ok": true, "reason": "", "required_town_level": 1}
	var next_level := level + 1
	var required_town_level := _town_level_for_building_level(next_level)
	if next_level > get_unlocked_max_building_level():
		return {
			"ok": false,
			"reason": "需小镇达到 Lv.%d 才可升至 %d 级" % [required_town_level, next_level],
			"required_town_level": required_town_level,
		}
	return {"ok": true, "reason": "", "required_town_level": required_town_level}
