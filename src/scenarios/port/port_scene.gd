extends Node2D

const MapItemClickFeedbackClass = preload("res://src/world/map_item_click_feedback.gd")
const WorldElementRegistryClass = preload("res://src/world/world_element_registry.gd")

const BACKGROUND := preload("res://assets/processed/port/background/background.png")
const FISH_SHOP := preload("res://assets/processed/port/building/item-001.png")
const WAREHOUSE := preload("res://assets/processed/port/building/item-002.png")
const DOCK_PLATFORM := preload("res://assets/processed/port/road/item-001.png")
const DOCK_TRIM := preload("res://assets/processed/port/road/item-014.png")
const FISHER := preload("res://assets/processed/port/role/item-001.png")
const PORTER := preload("res://assets/processed/port/role/item-002.png")
const TREE := preload("res://assets/processed/port/decoration/item-001.png")
const CRATE_STACK := preload("res://assets/processed/port/decoration/item-013.png")
const LAMP := preload("res://assets/processed/port/decoration/item-015.png")

const SCENARIO_ID := "port"
const SAVE_PATH := "user://port-scenario-elements.json"
const DYNAMIC_ID_PREFIX := "port.dynamic."
const GRID_ORIGIN := Vector2(640.0, 386.0)
const CELL_HALF_WIDTH := 48.0
const CELL_HALF_HEIGHT := 24.0
const NO_CELL := Vector2i(9999, 9999)
const BUILD_CELLS: Array[Vector2i] = [
	# 左侧岸线、左下木码头。
	Vector2i(-7, 0), Vector2i(-6, 0), Vector2i(-6, 1), Vector2i(-5, 1), Vector2i(-5, 2),
	Vector2i(-4, 2), Vector2i(-3, 4), Vector2i(-2, 4), Vector2i(-2, 5), Vector2i(0, 5),
	# 右上石砌码头。
	Vector2i(-4, -7), Vector2i(-3, -7), Vector2i(-2, -7), Vector2i(-1, -7),
	Vector2i(-3, -6), Vector2i(-2, -6), Vector2i(-1, -6), Vector2i(0, -6),
	Vector2i(0, -5),
	# 右下大码头。
	Vector2i(6, 0), Vector2i(7, 0), Vector2i(8, 0),
	Vector2i(6, 1), Vector2i(7, 1), Vector2i(8, 1),
	Vector2i(6, 2), Vector2i(7, 2), Vector2i(8, 2),
]

@onready var background: Sprite2D = $Background
@onready var world_items: Node2D = $WorldItems
@onready var top_bar: Panel = $HUD/TopBar
@onready var status: Label = $HUD/TopBar/Margin/Flow/Status

var registry = WorldElementRegistryClass.new()
var selected_index := 0
var hovered_cell := NO_CELL
var occupied: Dictionary = {}
var next_dynamic_index := 1
var palette := [
	{"name": "仓库", "asset_id": "port.building.warehouse", "kind": "building", "metadata": {"construction_state": "planned"}},
	{"name": "鱼铺", "asset_id": "port.building.fish-shop", "kind": "building", "metadata": {"construction_state": "planned"}},
	{"name": "渔夫", "asset_id": "port.role.fisher", "kind": "role", "metadata": {"role_state": "idle"}},
	{"name": "港口灯", "asset_id": "port.decoration.lamp", "kind": "decoration", "metadata": {"decoration_state": "static"}},
]


static func preset_elements() -> Array[Dictionary]:
	return [
		_element("port.preset.building.warehouse", "building", Vector2i(-7, 0), "port.building.warehouse", "仓库", 128.0, {"construction_state": "active"}),
		_element("port.preset.road.platform", "road", Vector2i(-3, 4), "port.road.platform", "码头平台", 92.0, {"road_state": "connected"}),
		_element("port.preset.road.mooring", "road", Vector2i(0, -6), "port.road.mooring", "系泊小件", 66.0, {"road_state": "connected"}),
		_element("port.preset.role.fisher", "role", Vector2i(-2, 5), "port.role.fisher", "渔夫", 58.0, {"role_state": "idle"}),
		_element("port.preset.role.porter", "role", Vector2i(6, 1), "port.role.porter", "搬运工", 54.0, {"role_state": "idle"}),
		_element("port.preset.decoration.tree", "decoration", Vector2i(-6, 1), "port.decoration.tree", "海岸树", 96.0, {"decoration_state": "static"}),
		_element("port.preset.decoration.lamp", "decoration", Vector2i(8, 1), "port.decoration.lamp", "港口灯", 48.0, {"decoration_state": "static"}),
		_element("port.preset.resource.crates", "resource", Vector2i(-6, 0), "port.resource.crates", "货箱", 72.0, {"resource_type": "cargo", "resource_state": "available"}),
	]


static func cell_to_world(cell: Vector2i) -> Vector2:
	return GRID_ORIGIN + Vector2((cell.x - cell.y) * CELL_HALF_WIDTH, (cell.x + cell.y) * CELL_HALF_HEIGHT + CELL_HALF_HEIGHT)


static func _element(id: String, kind: String, cell: Vector2i, asset_id: String, label: String, width: float, state: Dictionary) -> Dictionary:
	var metadata := state.duplicate(true)
	metadata["label"] = label
	metadata["width"] = width
	return {
		"id": id,
		"scenario": SCENARIO_ID,
		"kind": kind,
		"cell": cell,
		"world_position": cell_to_world(cell),
		"footprint": Vector2i.ONE,
		"asset_id": asset_id,
		"metadata": metadata,
	}


func _ready() -> void:
	background.texture = BACKGROUND
	background.scale = Vector2.ONE * (1280.0 / BACKGROUND.get_width())
	_initialize_registry()
	_update_status("移动到码头可建区")
	get_viewport().size_changed.connect(_update_hud_layout)
	call_deferred("_update_hud_layout")
	if OS.get_cmdline_user_args().has("--port-smoke"):
		call_deferred("_finish_smoke")


func _process(_delta: float) -> void:
	var cell := _screen_to_cell(get_viewport().get_mouse_position())
	var next_hover := cell if BUILD_CELLS.has(cell) else NO_CELL
	if next_hover != hovered_cell:
		hovered_cell = next_hover
		queue_redraw()
		if hovered_cell != NO_CELL:
			_update_status("%s · 可建格 %d, %d" % [_selected_name(), hovered_cell.x, hovered_cell.y])


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_index := int(event.keycode) - int(KEY_1)
		if key_index >= 0 and key_index < palette.size():
			selected_index = key_index
			_update_status("已选择：%s" % _selected_name())
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if not top_bar.get_global_rect().has_point(event.position):
			var clicked_sprite := _pick_sprite(event.position)
			if clicked_sprite:
				MapItemClickFeedbackClass.play(clicked_sprite)
				return
			_place_at(_screen_to_cell(event.position))


func _update_hud_layout() -> void:
	# The header grows when its flow children wrap on compact viewports.
	top_bar.offset_bottom = maxf(68.0, top_bar.get_combined_minimum_size().y + 20.0)


func _draw() -> void:
	for cell in BUILD_CELLS:
		var active := cell == hovered_cell
		var fill := Color(0.22, 0.7, 0.58, 0.54) if active else Color(0.12, 0.48, 0.43, 0.18)
		var edge := Color(0.7, 1.0, 0.88, 0.95) if active else Color(0.44, 0.85, 0.77, 0.38)
		var diamond := _diamond(cell)
		draw_colored_polygon(diamond, fill)
		draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), edge, 1.0, true)


func _initialize_registry() -> void:
	var load_result: Dictionary = registry.load(SAVE_PATH)
	if not load_result["ok"]:
		_update_status("港口存档无效，未写入新布局")
		return
	if load_result["loaded"]:
		_rebuild_saved_elements()
		return
	for element in preset_elements():
		var register_result: Dictionary = registry.register(element)
		if not register_result["ok"]:
			_update_status("港口预置注册失败")
			return
	var save_result: Dictionary = registry.save(SAVE_PATH)
	if not save_result["ok"]:
		registry.clear()
		_update_status("港口预置保存失败")
		return
	_rebuild_saved_elements()


func _rebuild_saved_elements() -> void:
	occupied.clear()
	for child in world_items.get_children():
		child.queue_free()
	for element in registry.snapshot():
		if element["scenario"] != SCENARIO_ID:
			continue
		_create_visual(element)
		occupied[_cell_from(element["cell"])] = element["id"]
	_derive_next_dynamic_index()


func _place_at(cell: Vector2i) -> void:
	if not BUILD_CELLS.has(cell):
		_update_status("水面不可放置")
		return
	if occupied.has(cell):
		_update_status("该码头格已被占用")
		return
	var choice: Dictionary = palette[selected_index]
	var element := _element(
		"%s%06d" % [DYNAMIC_ID_PREFIX, next_dynamic_index],
		choice["kind"],
		cell,
		choice["asset_id"],
		choice["name"],
		_texture_width(choice["asset_id"]),
		choice["metadata"],
	)
	var register_result: Dictionary = registry.register(element)
	if not register_result["ok"]:
		_update_status("放置注册失败")
		return
	var sprite := _create_visual(register_result["element"])
	occupied[cell] = register_result["element"]["id"]
	var save_result: Dictionary = registry.save(SAVE_PATH)
	if not save_result["ok"]:
		registry.remove(register_result["element"]["id"])
		occupied.erase(cell)
		sprite.queue_free()
		_update_status("放置保存失败")
		return
	next_dynamic_index += 1
	_update_status("已放置 %s · 格 %d, %d" % [choice["name"], cell.x, cell.y])


func _create_visual(element: Dictionary) -> Sprite2D:
	var texture := _texture_for(element["asset_id"])
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.position = _position_from(element["world_position"])
	sprite.offset = Vector2(0.0, -texture.get_height() * 0.5)
	sprite.scale = Vector2.ONE * float(element["metadata"]["width"]) / texture.get_width()
	sprite.name = element["id"].replace(".", "_")
	world_items.add_child(sprite)
	MapItemClickFeedbackClass.prepare(sprite)
	return sprite


func _pick_sprite(screen_position: Vector2) -> Sprite2D:
	var children := world_items.get_children()
	for index in range(children.size() - 1, -1, -1):
		var sprite := children[index] as Sprite2D
		if sprite and sprite.visible and sprite.get_rect().has_point(sprite.to_local(screen_position)):
			return sprite
	return null


func _texture_for(asset_id: String) -> Texture2D:
	match asset_id:
		"port.building.fish-shop": return FISH_SHOP
		"port.building.warehouse": return WAREHOUSE
		"port.road.platform": return DOCK_PLATFORM
		"port.road.mooring": return DOCK_TRIM
		"port.role.fisher": return FISHER
		"port.role.porter": return PORTER
		"port.decoration.tree": return TREE
		"port.decoration.lamp": return LAMP
		"port.resource.crates": return CRATE_STACK
	return null


func _texture_width(asset_id: String) -> float:
	match asset_id:
		"port.building.warehouse": return 128.0
		"port.building.fish-shop": return 118.0
		"port.role.fisher": return 62.0
		"port.decoration.lamp": return 48.0
	return 48.0


func _derive_next_dynamic_index() -> void:
	next_dynamic_index = 1
	for element in registry.snapshot():
		if element["scenario"] != SCENARIO_ID:
			continue
		var id: String = element["id"]
		if id.begins_with(DYNAMIC_ID_PREFIX):
			next_dynamic_index = maxi(next_dynamic_index, id.trim_prefix(DYNAMIC_ID_PREFIX).to_int() + 1)


func _cell_from(pair: Array) -> Vector2i:
	return Vector2i(int(pair[0]), int(pair[1]))


func _position_from(pair: Array) -> Vector2:
	return Vector2(float(pair[0]), float(pair[1]))


func _screen_to_cell(point: Vector2) -> Vector2i:
	var relative := point - GRID_ORIGIN
	var x := (relative.x / CELL_HALF_WIDTH + relative.y / CELL_HALF_HEIGHT) * 0.5
	var y := (relative.y / CELL_HALF_HEIGHT - relative.x / CELL_HALF_WIDTH) * 0.5
	return Vector2i(roundi(x), roundi(y))


func _diamond(cell: Vector2i) -> PackedVector2Array:
	var center := cell_to_world(cell) - Vector2(0.0, CELL_HALF_HEIGHT)
	return PackedVector2Array([
		center + Vector2(0.0, -CELL_HALF_HEIGHT),
		center + Vector2(CELL_HALF_WIDTH, 0.0),
		center + Vector2(0.0, CELL_HALF_HEIGHT),
		center + Vector2(-CELL_HALF_WIDTH, 0.0),
	])


func _selected_name() -> String:
	return palette[selected_index]["name"]


func _update_status(message: String) -> void:
	status.text = "%s · %s" % [_selected_name(), message]


func _finish_smoke() -> void:
	await get_tree().process_frame
	get_tree().quit()
