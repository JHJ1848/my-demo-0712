extends Node

## 经济闭环单一数据源：资源存量、建筑成本/产出目录、施工取料扣费与 tick 产出。
## 规则（见 docs/memory/game-numbers.md）：校验必须是纯函数，校验通过才执行
## 扣费事务；全部使用整数；资源变化通过 signal 发布，对 UI 只暴露只读快照。

signal resources_changed(snapshot: Dictionary)
signal production_ticked(delta: Dictionary, snapshot: Dictionary)
signal housing_changed(capacity: int)
signal kitchen_supply_needed(placement_id: int)
signal kitchen_inventory_changed(placement_id: int, input_inventory: Dictionary)
signal town_info_changed(town_snapshot: Dictionary)
signal town_leveled_up(new_level: int, unlocked_building_indices: Array, unlocked_max_building_level: int, town_snapshot: Dictionary)

## 资源命名单位均为整数计数；农作物和食物只由生产链消费与产出。
const RESOURCE_NAMES := {"gold": "金币", "wood": "木材", "coal": "煤炭", "crop": "农作物", "food": "食物", "iron_ore": "铁矿", "copper_ore": "铜矿", "iron_ingot": "铁锭", "copper_ingot": "铜锭", "water": "水", "stone": "石材"}

## 开局资源：基础木料与食物足够开局自给，矿石、煤炭和金属锭需随阶段逐步开采冶炼。
const INITIAL_RESOURCES := {"gold": 100, "wood": 100, "coal": 0, "crop": 0, "food": 200, "iron_ore": 0, "copper_ore": 0, "iron_ingot": 0, "copper_ingot": 0, "water": 0, "stone": 0}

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

## 建筑目录：与 main.gd 的 BUILDING_FOOTPRINTS、贴图清单按下标 0~12 一一对应，严禁改变索引与 id。
## 0-11 为玩家可建造项；12 为开局任务广场，只可由主场景注册。
## unlock_level 决定建筑解锁小镇等级；first_build_exp 为首次建成奖励经验。
const BUILDING_CATALOG := [
	{
		"id": "residence",
		"name": "居民房",
		"category": "基础",
		"unlock_level": 1,
		"first_build_exp": 35,
		"required_workers": 0,
		"build_cost": {"wood": 100},
		"upkeep_per_second": {},
		"output_per_second": {},
		"cost": {"wood": 100},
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
		"name": "地下矿厂",
		"category": "生产",
		"unlock_level": 2,
		"first_build_exp": 60,
		"required_workers": 1,
		"build_cost": {"wood": 220},
		"upkeep_per_second": {},
		"output_per_second": {"coal": 2},
		"cost": {"wood": 220},
		"production": {"coal": 2},
		"production_options": [
			{"id": "coal_mining", "name": "采集煤炭", "upkeep_per_second": {}, "production": {"coal": 2}},
			{"id": "iron_mining", "name": "采集铁矿", "upkeep_per_second": {}, "production": {"iron_ore": 2}},
			{"id": "copper_mining", "name": "采集铜矿", "upkeep_per_second": {}, "production": {"copper_ore": 2}},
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
]

var _resources: Dictionary = INITIAL_RESOURCES.duplicate()
var _timer: Timer
var _tick_count := 0
var _town_name: String = "开拓者小镇"
var _town_level: int = 1
var _town_exp: int = 0
var _first_built_ids: Dictionary = {}


func _ready() -> void:
	_timer = Timer.new()
	_timer.wait_time = PRODUCTION_INTERVAL_SECONDS
	_timer.timeout.connect(run_production_tick)
	add_child(_timer)
	_timer.start()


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
	if not _is_catalog_index_valid(definition_index):
		return false
	return int(BUILDING_CATALOG[definition_index].get("unlock_level", 1)) <= _town_level


## 纯校验建筑放置解锁门槛：供主场景或 UI 查询未解锁提示文案。
func validate_building_unlock(definition_index: int) -> Dictionary:
	if not _is_catalog_index_valid(definition_index):
		return {"ok": false, "reason": "无效建筑类型", "unlock_level": 0}
	var unlock_level := int(BUILDING_CATALOG[definition_index].get("unlock_level", 1))
	if unlock_level > _town_level:
		return {"ok": false, "reason": "需小镇达到 Lv.%d 解锁" % unlock_level, "unlock_level": unlock_level}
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
	}


## 存档导出：资源账本 + 建筑状态 + 小镇成长与首建记录，catalog 常量不重复落盘。
func export_state() -> Dictionary:
	var buildings: Dictionary = {}
	for placement_id in _buildings:
		buildings[str(placement_id)] = _buildings[placement_id].duplicate(true)
	return {
		"resources": _resources.duplicate(),
		"buildings": buildings,
		"tick_count": _tick_count,
		"town_name": _town_name,
		"town_level": _town_level,
		"town_exp": _town_exp,
		"first_built_ids": _first_built_ids.keys(),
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
		restored[int(id_key)] = building.duplicate(true)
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
	var merged := INITIAL_RESOURCES.duplicate()
	merged.merge(resources, true)
	_resources = merged
	_buildings = restored
	_tick_count = int(state.get("tick_count", 0))
	_town_name = _normalize_town_name(str(state.get("town_name", "开拓者小镇")))
	_town_level = clampi(int(state.get("town_level", 1)), 1, MAX_TOWN_LEVEL)
	_town_exp = maxi(int(state.get("town_exp", 0)), 0)
	_first_built_ids = restored_first_built
	resources_changed.emit(get_snapshot())
	housing_changed.emit(get_housing_capacity())
	town_info_changed.emit(get_town_snapshot())
	return {"ok": true}


## 纯校验：返回 {ok, reason}，不修改任何状态。
func validate_affordability(cost: Dictionary) -> Dictionary:
	for resource in cost:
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
	for resource in cost:
		_resources[resource] = int(_resources.get(resource, 0)) - cost[resource]
	resources_changed.emit(get_snapshot())
	return true


## 返还入账（删除退款等正向变动）：直接累加并发布一次资源变化信号。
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


## 放置只登记施工状态；工人领取施工材料时才从资源账本扣除。
func place_building(placement_id: int, definition_index: int) -> Dictionary:
	if not _is_catalog_index_valid(definition_index) or _buildings.has(placement_id):
		return {"ok": false, "reason": "建筑登记失败"}
	var cost: Dictionary = BUILDING_CATALOG[definition_index]["cost"]
	_buildings[placement_id] = {"definition_index": definition_index, "level": 1, "assigned_workers": 0, "input_inventory": {}, "storage_inventory": {}, "is_constructing": true}
	housing_changed.emit(get_housing_capacity())
	return {"ok": true, "cost": cost.duplicate(), "building": get_building_snapshot(placement_id)}


func complete_construction(placement_id: int) -> void:
	var building: Dictionary = _buildings.get(placement_id, {})
	if not building.get("is_constructing", false):
		return
	building["is_constructing"] = false
	housing_changed.emit(get_housing_capacity())
	claim_first_build_exp(int(building["definition_index"]))


## 持久化失败发生在派发施工任务前，此时只需撤销工地登记。
func rollback_placed_building(placement_id: int) -> Dictionary:
	var building: Dictionary = _buildings.get(placement_id, {})
	if building.is_empty() or building.get("starter", false):
		return {"ok": false, "reason": "建筑回滚失败"}
	_buildings.erase(placement_id)
	housing_changed.emit(get_housing_capacity())
	return {"ok": true}


## 升级事务：先校验小镇等级解锁门控与资源购买力，再一次性扣费、升等级并奖励升级经验。
func upgrade_building(placement_id: int) -> Dictionary:
	var unlock_check := validate_building_upgrade_unlock(placement_id)
	if not unlock_check["ok"]:
		return unlock_check
	var building: Dictionary = _buildings[placement_id]
	var level: int = int(building["level"])
	var cost := _upgrade_cost(building)
	var affordability := validate_affordability(cost)
	if not affordability["ok"]:
		return affordability
	for resource in cost:
		_resources[resource] -= cost[resource]
	building["level"] = level + 1
	_buildings[placement_id] = building
	var exp_result := add_town_exp(UPGRADE_BUILDING_EXP, "upgrade_building")
	resources_changed.emit(get_snapshot())
	housing_changed.emit(get_housing_capacity())
	return {"ok": true, "cost": cost, "building": get_building_snapshot(placement_id), "exp_result": exp_result}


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


## 删除事务：基础成本逐资源向下取整 50%，退款和生产注销同步完成。
func remove_building(placement_id: int) -> Dictionary:
	var building: Dictionary = _buildings.get(placement_id, {})
	if building.is_empty():
		return {"ok": false, "reason": "建筑不存在"}
	if _is_system_building(building):
		return {"ok": false, "reason": "任务广场不可删除"}
	var refund := _refund_for(building)
	var recovered_crop := int(building.get("input_inventory", {}).get("crop", 0)) if _is_kitchen(building) else 0
	_buildings.erase(placement_id)
	for resource in refund:
		_resources[resource] += refund[resource]
	# 删除前将独立库存原样归还全局账本，和建造退款合并为同一次资源变更。
	for resource in building.get("storage_inventory", {}):
		_resources[resource] += building["storage_inventory"][resource]
	# A demolished kitchen has no local processing destination for unprocessed input.
	if recovered_crop > 0:
		_resources["crop"] += recovered_crop
	resources_changed.emit(get_snapshot())
	housing_changed.emit(get_housing_capacity())
	return {"ok": true, "refund": refund, "recovered_crop": recovered_crop, "building": _building_snapshot(building)}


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
			_buildings[placement_id] = building
			return {"ok": true, "building": get_building_snapshot(placement_id)}
	return {"ok": false, "reason": "生产对象不可用"}


## 存入从全局账本转入建筑库存；所有约束先校验，成功后一次性更新两端状态。
func deposit_storage(placement_id: int, resource: String, amount: int) -> Dictionary:
	var building: Dictionary = _buildings.get(placement_id, {})
	if building.is_empty() or not _can_store_resource(building, resource) or amount < 0:
		return {"ok": false, "reason": "建筑库存存入失败"}
	if _storage_used(building) + amount > _storage_capacity(building) or int(_resources[resource]) < amount:
		return {"ok": false, "reason": "建筑库存空间或资源不足"}
	var inventory: Dictionary = building.get("storage_inventory", {}).duplicate()
	inventory[resource] = int(inventory.get(resource, 0)) + amount
	building["storage_inventory"] = inventory
	_buildings[placement_id] = building
	_resources[resource] -= amount
	if amount > 0:
		resources_changed.emit(get_snapshot())
	return {"ok": true, "building": get_building_snapshot(placement_id)}


## 取出把建筑库存原样归还全局账本，不会凭空创建资源。
func withdraw_storage(placement_id: int, resource: String, amount: int) -> Dictionary:
	var building: Dictionary = _buildings.get(placement_id, {})
	if building.is_empty() or not _can_store_resource(building, resource) or amount < 0:
		return {"ok": false, "reason": "建筑库存取出失败"}
	var inventory: Dictionary = building.get("storage_inventory", {})
	if int(inventory.get(resource, 0)) < amount:
		return {"ok": false, "reason": "建筑库存资源不足"}
	inventory = inventory.duplicate()
	inventory[resource] = int(inventory[resource]) - amount
	if inventory[resource] == 0:
		inventory.erase(resource)
	building["storage_inventory"] = inventory
	_buildings[placement_id] = building
	_resources[resource] += amount
	if amount > 0:
		resources_changed.emit(get_snapshot())
	return {"ok": true, "building": get_building_snapshot(placement_id)}


## 固定与随等级增长的住宿位都由已登记建筑的目录数据推导。
func get_housing_capacity() -> int:
	var capacity := 0
	for placement_id in _buildings:
		var building: Dictionary = _buildings[placement_id]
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


## Kitchen crops stay in the building until a staffed cook processes them; they never
## enter the global resource ledger before delivery.
func deposit_kitchen_crop(placement_id: int, amount: int) -> Dictionary:
	var building: Dictionary = _buildings.get(placement_id, {})
	if building.is_empty() or not _is_kitchen(building) or amount <= 0:
		return {"ok": false, "reason": "厨房卸货失败"}
	var inventory: Dictionary = building.get("input_inventory", {}).duplicate()
	inventory["crop"] = int(inventory.get("crop", 0)) + amount
	building["input_inventory"] = inventory
	_buildings[placement_id] = building
	kitchen_inventory_changed.emit(placement_id, inventory.duplicate())
	record_gather_exp(amount)
	return {"ok": true, "amount": amount, "input_inventory": inventory.duplicate()}


func run_production_tick() -> void:
	_tick_count += 1
	var delta := {}
	for placement_id in _buildings:
		var building: Dictionary = _buildings[placement_id]
		if _is_kitchen(building):
			if int(building.get("assigned_workers", 0)) < int(BUILDING_CATALOG[building["definition_index"]]["required_workers"]):
				continue
			var kitchen_input: int = _kitchen_crop_per_tick(building)
			var inventory: Dictionary = building.get("input_inventory", {})
			if int(inventory.get("crop", 0)) < kitchen_input:
				kitchen_supply_needed.emit(placement_id)
				continue
			inventory["crop"] = int(inventory["crop"]) - kitchen_input
			building["input_inventory"] = inventory
			_buildings[placement_id] = building
			var kitchen_production: Dictionary = _production_for(building)
			for resource in kitchen_production:
				_resources[resource] += kitchen_production[resource]
				delta[resource] = int(delta.get(resource, 0)) + kitchen_production[resource]
			kitchen_inventory_changed.emit(placement_id, inventory.duplicate())
			continue
		if not _is_operational(building):
			continue
		var upkeep: Dictionary = _upkeep_for(building)
		for resource in upkeep:
			_resources[resource] -= upkeep[resource]
			delta[resource] = int(delta.get(resource, 0)) - upkeep[resource]
		var production: Dictionary = _production_for(building)
		for resource in production:
			_resources[resource] += production[resource]
			delta[resource] = int(delta.get(resource, 0)) + production[resource]
	if not delta.is_empty():
		resources_changed.emit(get_snapshot())
	production_ticked.emit(delta, get_snapshot())


func _is_catalog_index_valid(definition_index: int) -> bool:
	return definition_index >= 0 and definition_index < BUILDING_CATALOG.size()


func _building_snapshot(building: Dictionary) -> Dictionary:
	if building.is_empty():
		return {}
	var definition_index: int = building["definition_index"]
	var entry: Dictionary = BUILDING_CATALOG[definition_index]
	var level: int = int(building["level"])
	var upgrade_unlock := _validate_upgrade_unlock_for_building(building)
	var upgrade_unlock_level := _town_level_for_building_level(level + 1) if level < MAX_BUILDING_LEVEL else 0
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
	var cost := {}
	for resource in entry["cost"]:
		cost[resource] = entry["cost"][resource] * building["level"]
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
	if building.get("is_constructing", false):
		return false
	var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
	if int(building.get("present_workers", 0)) < int(entry["required_workers"]):
		return false
	if _is_kitchen(building):
		return int(building.get("input_inventory", {}).get("crop", 0)) >= _kitchen_crop_per_tick(building)
	# 必须校验当前选中配方的实际维护耗材，避免多配方切换时漏扣检查导致库存变负。
	return validate_affordability(_upkeep_for(building))["ok"]


func _is_kitchen(building: Dictionary) -> bool:
	return BUILDING_CATALOG[building["definition_index"]]["id"] == KITCHEN_ID


func _kitchen_crop_per_tick(building: Dictionary) -> int:
	var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
	return int(entry.get("upkeep_per_second", {}).get("crop", 1))


func _upkeep_for(building: Dictionary) -> Dictionary:
	if not _is_kitchen(building):
		var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
		return _selected_recipe_for(building).get("upkeep_per_second", entry["upkeep_per_second"]).duplicate()
	return {"crop": _kitchen_crop_per_tick(building)}


func _operation_reason(building: Dictionary) -> String:
	var entry: Dictionary = BUILDING_CATALOG[building["definition_index"]]
	if int(building.get("assigned_workers", 0)) < int(entry["required_workers"]):
		return "缺少工人"
	if int(building.get("present_workers", 0)) < int(entry["required_workers"]):
		return "工人前往中"
	if _is_kitchen(building) and int(building.get("input_inventory", {}).get("crop", 0)) < _kitchen_crop_per_tick(building):
		return "缺少农作物"
	if not validate_affordability(_upkeep_for(building))["ok"]:
		return "缺少维护资源"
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
		if int(BUILDING_CATALOG[index].get("unlock_level", 1)) == town_level:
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
	var next_level := level + 1
	var required_town_level := _town_level_for_building_level(next_level)
	if next_level > get_unlocked_max_building_level():
		return {
			"ok": false,
			"reason": "需小镇达到 Lv.%d 才可升至 %d 级" % [required_town_level, next_level],
			"required_town_level": required_town_level,
		}
	return {"ok": true, "reason": "", "required_town_level": required_town_level}
