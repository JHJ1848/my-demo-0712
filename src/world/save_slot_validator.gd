extends RefCounted

const EconomyClass = preload("res://src/economy/economy.gd")
const Facing = preload("res://src/world/building_facing.gd")
const RegistryClass = preload("res://src/world/world_element_registry.gd")
const Grid = preload("res://src/world/build_grid.gd")
const River = preload("res://src/world/town_river.gd")
const Network = preload("res://src/world/waterworks_network.gd")
const FIRST_WATERWORK_ID := 1000000000


## 无固定指派的旧热档沿用原有迁移流程。有指派或结构异常时走完整预检。
static func needs_roster_check(metadata: Dictionary) -> bool:
	var sites = metadata.get("worksites", {})
	if not sites is Dictionary:
		return true
	for site in sites.values():
		if not site is Dictionary:
			return true
		var fixed = site.get("fixed_workers", [])
		if not fixed is Array or not fixed.is_empty():
			return true
	return false


## 只读校验恢复流程会使用的几何、资产与账本引用，避免坏档进入新场景后才失败。
static func is_world_valid(
		candidate: RegistryClass, metadata: Dictionary, scenario_id: String, world_bounds: Rect2i,
		building_footprints: Array, town_square_index: int, legacy_kitchen_index: int, avatar_count: int,
		building_asset_is_valid: Callable) -> bool:
	if not _valid_slot_ledger(metadata.get("resources")):
		return false
	var town_square_id = metadata.get("town_square_save_id", "main.building.town_square")
	if not town_square_id is String or not metadata.get("town_name", "") is String:
		return false
	for key in ["auto_gather_enabled", "auto_build_enabled", "foundation_mode"]:
		if not metadata.get(key, false) is bool:
			return false
	if not integer_in_range(metadata.get("town_level", 1), 1, EconomyClass.MAX_TOWN_LEVEL):
		return false
	for key in ["town_exp", "tick_count"]:
		if not integer_in_range(metadata.get(key, 0), 0):
			return false
	var first_built = metadata.get("first_built_ids", [])
	if not first_built is Array and not first_built is Dictionary:
		return false
	for id in first_built:
		if not id is String or (first_built is Dictionary and not first_built[id] is bool):
			return false
	var completed = metadata.get("completed_building_ids", [])
	if not completed is Array:
		return false
	for id in completed:
		if not id is String:
			return false
	var building_states = metadata.get("buildings")
	var worksites = metadata.get("worksites")
	var workers = metadata.get("workers")
	var traffic = metadata.get("traffic")
	if not building_states is Dictionary or not worksites is Dictionary or not workers is Dictionary or not traffic is Dictionary:
		return false
	for element in candidate.elements_by_kind("decoration", scenario_id):
		var attributes: Dictionary = element["metadata"]
		for key in ["resource_remaining", "crop_remaining"]:
			if not integer_in_range(attributes.get(key, 0), 0):
				return false
		for key in ["gather_marked", "gather_mark_auto"]:
			if not attributes.get(key, false) is bool:
				return false
	var placements := {}
	var building_indices := {}
	var constructing := {}
	var occupied := {}
	for element in candidate.elements_by_kind("building", scenario_id):
		var id: String = element["id"]
		var attributes: Dictionary = element.get("metadata", {})
		var index = attributes.get("definition_index")
		var placement_id = attributes.get("placement_id")
		var is_square: bool = id == town_square_id
		if not integer_in_range(index, 0, EconomyClass.BUILDING_CATALOG.size() - 1) or is_square != (int(index) == town_square_index):
			return false
		if not integer_in_range(placement_id, 1) or placements.has(int(placement_id)):
			return false
		if not is_square and not building_asset_is_valid.call(int(index), str(element.get("asset_id", ""))):
			return false
		var turns = attributes.get("quarter_turns", 0)
		var mirrored = attributes.get("mirrored", false)
		if not integer_in_range(turns, 0, 3) or not mirrored is bool:
			return false
		var expected := Facing.footprint(building_footprints[int(index)], int(turns), mirrored)
		if int(index) == legacy_kitchen_index and element.get("footprint") == [4, 4]:
			expected = Vector2i(4, 4)
		if not _claim_slot_cells(element, expected, occupied, world_bounds):
			return false
		for key in ["build_cost", "delivered_materials"]:
			if not _valid_slot_ledger(attributes.get(key, {})):
				return false
		for key in ["is_paused", "is_constructing", "materials_complete"]:
			if not attributes.get(key, false) is bool:
				return false
		var progress = attributes.get("construction_progress", 0.0)
		if not (progress is int or progress is float) or progress < 0.0 or progress > 1.0:
			return false
		placements[int(placement_id)] = true
		building_indices[id] = int(index)
		if attributes.get("is_constructing", false):
			constructing[id] = true
	if not building_indices.has(town_square_id) or building_states.size() != building_indices.size() - 1:
		return false
	for id in building_states:
		var state = building_states[id]
		if not state is Dictionary or not building_indices.has(id) or id == town_square_id:
			return false
		if not integer_in_range(state.get("definition_index"), building_indices[id], building_indices[id]):
			return false
		if not integer_in_range(state.get("level"), 1, EconomyClass.MAX_BUILDING_LEVEL):
			return false
		for key in ["input_inventory", "output_inventory", "storage_inventory", "storage_orders", "storage_withdrawals", "materials", "construction_cost", "upgrade_bill"]:
			if not _valid_slot_ledger(state.get(key, {})):
				return false
		if state.has("last_sale"):
			var sale = state.last_sale
			if not sale is Dictionary or not _valid_slot_ledger(sale.get("goods")) or not integer_in_range(sale.get("gold"), 1) or not integer_in_range(sale.get("tick"), 1):
				return false
		for key in ["assigned_workers", "present_workers"]:
			if not integer_in_range(state.get(key, 0), 0):
				return false
	for element in candidate.elements_by_kind("road", scenario_id):
		if not _claim_slot_cells(element, Vector2i.ONE, occupied, world_bounds):
			return false
	var fixed_ids := {}
	for id in worksites:
		var worksite = worksites[id]
		if not building_indices.has(id) or not worksite is Dictionary or not _valid_slot_cell(worksite.get("entry_cell"), world_bounds) or not integer_in_range(worksite.get("required_workers"), 1):
			return false
		var fixed = worksite.get("fixed_workers", [])
		if not fixed is Array:
			return false
		if fixed.is_empty():
			continue
		# 旧档的 required_workers 是开工人数。固定名额只信建筑实际等级。
		if not building_states.has(id) or constructing.has(id):
			return false
		if fixed.size() > EconomyClass.worker_capacity(building_indices[id], int(building_states[id].level)):
			return false
		for worker_id in fixed:
			if not worker_id is String or worker_id.is_empty() or not workers.has(worker_id) or fixed_ids.has(worker_id):
				return false
			fixed_ids[worker_id] = true
	for worker in workers.values():
		if not worker is Dictionary or not _valid_slot_cell(worker.get("plaza_cell"), world_bounds) or not _valid_slot_cell(worker.get("cell", worker.get("plaza_cell")), world_bounds) or not _valid_slot_ledger(worker.get("cargo", {})):
			return false
		for key in ["fruit_cargo", "marked_cargo"]:
			if not worker.get(key, false) is bool:
				return false
		if not integer_in_range(worker.get("avatar_index", 0), 0, avatar_count - 1):
			return false
	for key in ["candidates", "claimed"]:
		var cells = traffic.get(key)
		if not cells is Array:
			return false
		for cell in cells:
			if not _valid_slot_cell(cell, world_bounds):
				return false
	return integer_in_range(traffic.get("total_steps"), 0)


static func _claim_slot_cells(element: Dictionary, size: Vector2i, occupied: Dictionary, world_bounds: Rect2i) -> bool:
	var cell = element.get("cell")
	if not _valid_slot_cell(cell, world_bounds):
		return false
	var saved_size: Array = element.get("footprint", [1, 1])
	if Vector2i(saved_size[0], saved_size[1]) != size:
		return false
	var origin := Vector2i(cell[0], cell[1])
	if not world_bounds.encloses(Rect2i(origin, size)):
		return false
	for x in range(origin.x, origin.x + size.x):
		for y in range(origin.y, origin.y + size.y):
			var point := Vector2i(x, y)
			if occupied.has(point):
				return false
			occupied[point] = true
	return true


static func _valid_slot_cell(value: Variant, world_bounds: Rect2i) -> bool:
	return value is Array and value.size() == 2 \
		and integer_in_range(value[0], world_bounds.position.x, world_bounds.end.x - 1) \
		and integer_in_range(value[1], world_bounds.position.y, world_bounds.end.y - 1)


static func _valid_slot_ledger(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key in value:
		if not EconomyClass.RESOURCE_NAMES.has(key) or not integer_in_range(value[key], 0):
			return false
	return true


static func integer_in_range(value: Variant, minimum: int, maximum: int = 9007199254740991) -> bool:
	# JSON 读取数值为 float；只接受能无损转回整数的值。
	return (value is int or value is float) and value >= minimum and value <= maximum and value == floor(value)


## 资源不在建筑占用表内。悬停和读档都按实际占地避让，不能只检查贴图中心。
static func blocked_cells(registry: RegistryClass, scenario: String, kind: String) -> Dictionary:
	var blocked := {}
	for element in registry.elements_by_kind_readonly(kind, scenario):
		var origin: Array = element.cell
		var size: Array = element.get("footprint", [1, 1])
		for y in int(size[1]):
			for x in int(size[0]):
				blocked[Vector2i(origin[0] + x, origin[1] + y)] = true
	return blocked


## 先检查 JSON 类型再还原向量。缺字段的旧世界由调用方整体跳过。
static func decode_waterwork(raw: Variant, bounds: Rect2i, next_id: int) -> Dictionary:
	if not raw is Dictionary or not integer_in_range(raw.get("id"), FIRST_WATERWORK_ID, next_id - 1) \
			or not raw.get("kind") is String or not raw.get("complete") is bool:
		return {}
	var progress = raw.get("progress")
	if not (progress is float or progress is int) or not is_finite(progress) or progress < 0 or progress > 1 \
			or raw.complete != (progress == 1):
		return {}
	var record := {"id": int(raw.id), "kind": raw.kind, "complete": raw.complete, "progress": float(progress)}
	for field in ["anchor", "entry", "exit", "axis"]:
		var limit := Rect2i(-1, -1, 3, 3) if field == "axis" else bounds
		if not _valid_slot_cell(raw.get(field), limit):
			return {}
		record[field] = Vector2i(raw[field][0], raw[field][1])
	for field in ["cells", "channel"]:
		if not raw.get(field) is Array or raw[field].size() > bounds.get_area():
			return {}
		var path: Array[Vector2i] = []
		for pair in raw[field]:
			if not _valid_slot_cell(pair, bounds):
				return {}
			path.append(Vector2i(pair[0], pair[1]))
		record[field] = path
	return record


## 必须在 resolve_layout 成功之后调用。只读同一份河床掩码，逐条试装以检测互相覆盖。
static func valid_waterworks(registry: RegistryClass, metadata: Dictionary, scenario: String, bounds: Rect2i, layout: int) -> bool:
	if not metadata.has("waterworks"):
		return true
	var state = metadata.waterworks
	if not state is Dictionary or not integer_in_range(state.get("next_id"), FIRST_WATERWORK_ID) \
			or not state.get("records") is Array:
		return false
	if state.records.is_empty():
		return true
	if layout == River.DRY:
		return false
	var plaza := Rect2i()
	var building_ids := {}
	for building in registry.elements_by_kind_readonly("building", scenario):
		building_ids[int(building.metadata.placement_id)] = true
		if building.id == metadata.get("town_square_save_id", "main.building.town_square"):
			plaza = Rect2i(building.cell[0], building.cell[1], building.footprint[0], building.footprint[1])
	if not plaza.has_area():
		return false
	var blocked := blocked_cells(registry, scenario, "decoration")
	blocked.merge(blocked_cells(registry, scenario, "building"))
	var probe := Grid.new()
	probe.water_cells = River._saved_masks[layout]
	var valid := true
	for raw in state.records:
		var record := decode_waterwork(raw, bounds, int(state.next_id))
		if record.is_empty() or building_ids.has(record.id) or not Network.validate(probe, record, plaza, blocked) \
				or not probe.install_waterwork(record):
			valid = false
			break
	probe.free()
	return valid
