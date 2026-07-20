extends Node2D

const MapItemClickFeedbackClass = preload("res://src/world/map_item_click_feedback.gd")
const WorldElementRegistryClass = preload("res://src/world/world_element_registry.gd")

const TILE_SIZE := Vector2(96.0, 48.0)
const GRID_ORIGIN := Vector2(778.0, 384.0)
const GRID_COLUMNS := 6
const GRID_ROWS := 6
const BLOCKED_CELLS := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)]
const SCENARIO_ID := "mine"
const SAVE_PATH := "user://mine-scenario-elements.json"
const MANIFEST_PATH := "res://assets/processed/manifest.json"
const DYNAMIC_ID_PREFIX := "mine.dynamic."

@onready var objects: Node2D = $Objects
@onready var preview: Sprite2D = $Preview
@onready var hint_panel: Panel = $Hud/HintPanel
@onready var hint: Label = $Hud/HintPanel/Margin/Content/Hint

var registry = WorldElementRegistryClass.new()
var asset_paths: Dictionary = {}
var occupied_cells: Dictionary = {}
var selected_texture: Texture2D
var selected_asset_id := "mine.building.001"
var selected_kind := "building"
var selected_metadata := {"construction_state": "planned"}
var selected_label := "矿石分选机"
var hovered_cell := Vector2i(4, 3)
var next_dynamic_index := 1
var preset_element_count := 0
var restored_element_count := 0


static func preset_elements() -> Array[Dictionary]:
	return [
		_element("mine.preset.building.workshop", "building", Vector2i(3, 1), Vector2(874, 480), "mine.building.001", {"construction_state": "active"}),
		_element("mine.preset.road.ore", "road", Vector2i(4, 2), Vector2(874, 528), "mine.road.001", {"road_state": "connected"}),
		_element("mine.preset.role.miner", "role", Vector2i(5, 1), Vector2(970, 528), "mine.role.001", {"role_state": "idle"}),
		_element("mine.preset.decoration.rock-pile", "decoration", Vector2i(5, 3), Vector2(874, 576), "mine.decoration.008", {"decoration_state": "static"}),
		_element("mine.preset.resource.ore-vein", "resource", Vector2i(3, 4), Vector2(730, 552), "mine.decoration.012", {"resource_type": "ore", "resource_state": "available"}),
	]


static func _element(id: String, kind: String, cell: Vector2i, world_position: Vector2, asset_id: String, metadata: Dictionary) -> Dictionary:
	return {
		"id": id,
		"scenario": SCENARIO_ID,
		"kind": kind,
		"cell": cell,
		"world_position": world_position,
		"footprint": Vector2i.ONE,
		"asset_id": asset_id,
		"metadata": metadata,
	}


func _ready() -> void:
	_load_manifest_assets()
	_select("mine.building.001", "building", "矿区工坊", {"construction_state": "planned"})
	_initialize_registry()
	preview.modulate = Color(0.55, 0.95, 1.0, 0.45)
	queue_redraw()
	_update_preview()


func _draw() -> void:
	# 矿洞侧保持低透明菱形网格，右侧作业面清晰可读。
	for x in range(GRID_COLUMNS):
		for y in range(GRID_ROWS):
			var center := _cell_to_world(Vector2i(x, y))
			var points := PackedVector2Array([center + Vector2(0, -24), center + Vector2(48, 0), center + Vector2(0, 24), center + Vector2(-48, 0)])
			var blocked := BLOCKED_CELLS.has(Vector2i(x, y))
			draw_colored_polygon(points, Color(0.24, 0.1, 0.06, 0.16) if blocked else Color(0.32, 0.8, 0.9, 0.08))
			draw_polyline(points + PackedVector2Array([points[0]]), Color(0.9, 0.62, 0.24, 0.28) if blocked else Color(0.45, 0.9, 1.0, 0.23), 1.0)


func _process(_delta: float) -> void:
	hovered_cell = _screen_to_cell(get_global_mouse_position())
	_update_preview()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_1:
			_select("mine.building.001", "building", "矿区工坊", {"construction_state": "planned"})
		elif event.keycode == KEY_2:
			_select("mine.role.001", "role", "矿工", {"role_state": "idle"})
		elif event.keycode == KEY_3:
			_select("mine.decoration.008", "resource", "岩石堆", {"resource_type": "ore", "resource_state": "available"})
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if hint_panel.get_global_rect().has_point(event.position):
			return
		var clicked_sprite := _pick_sprite(event.position)
		if clicked_sprite:
			MapItemClickFeedbackClass.play(clicked_sprite)
			return
		if _can_place(hovered_cell):
			_place_selected()
		else:
			hint.text = "此处为矿洞、悬崖或已占用格"


func _initialize_registry() -> void:
	var load_result: Dictionary = registry.load(SAVE_PATH)
	if not load_result["ok"]:
		hint.text = "矿区存档无效，未写入新布局"
		return
	if load_result["loaded"]:
		_rebuild_saved_elements(true)
		return
	for element in preset_elements():
		var register_result: Dictionary = registry.register(element)
		if not register_result["ok"]:
			hint.text = "矿区预置注册失败"
			return
	preset_element_count = registry.snapshot().size()
	var save_result: Dictionary = registry.save(SAVE_PATH)
	if not save_result["ok"]:
		registry.clear()
		hint.text = "矿区预置保存失败"
		return
	_rebuild_saved_elements(false)


func _rebuild_saved_elements(is_restore: bool) -> void:
	occupied_cells.clear()
	for child in objects.get_children():
		child.queue_free()
	for element in registry.snapshot():
		if element["scenario"] != SCENARIO_ID:
			continue
		_create_visual(element)
		_occupy(element)
		if is_restore:
			restored_element_count += 1
	_derive_next_dynamic_index()


func _load_manifest_assets() -> void:
	var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if file == null:
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		file.close()
		return
	file.close()
	var document: Dictionary = json.data
	for item in document.get("items", []):
		asset_paths[item["id"]] = "res://%s" % item["output"]


func _select(asset_id: String, kind: String, label: String, metadata: Dictionary) -> void:
	var texture := _texture_for(asset_id)
	if texture == null:
		hint.text = "资源清单缺少%s" % asset_id
		return
	selected_texture = texture
	selected_asset_id = asset_id
	selected_kind = kind
	selected_metadata = metadata
	selected_label = label
	preview.texture = texture
	hint.text = "已选择%s：右侧空地可放置" % label


func _update_preview() -> void:
	var valid := selected_texture != null and _can_place(hovered_cell)
	preview.global_position = _cell_to_world(hovered_cell)
	preview.z_index = int(preview.global_position.y)
	preview.modulate = Color(0.55, 0.95, 1.0, 0.48) if valid else Color(1.0, 0.32, 0.2, 0.52)


func _place_selected() -> void:
	var element := _element(
		"%s%06d" % [DYNAMIC_ID_PREFIX, next_dynamic_index],
		selected_kind,
		hovered_cell,
		_cell_to_world(hovered_cell),
		selected_asset_id,
		selected_metadata,
	)
	var register_result: Dictionary = registry.register(element)
	if not register_result["ok"]:
		hint.text = "放置注册失败"
		return
	var sprite := _create_visual(register_result["element"])
	_occupy(register_result["element"])
	var save_result: Dictionary = registry.save(SAVE_PATH)
	if not save_result["ok"]:
		registry.remove(register_result["element"]["id"])
		_unoccupy(register_result["element"])
		sprite.queue_free()
		hint.text = "放置保存失败"
		return
	next_dynamic_index += 1
	hint.text = "已放置%s" % selected_label


func _create_visual(element: Dictionary) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = element["id"].replace(".", "_")
	sprite.texture = _texture_for(element["asset_id"])
	sprite.global_position = _position_from(element["world_position"])
	# 以脚点作为层级，保证斜俯视对象前后遮挡正确。
	sprite.z_index = int(sprite.global_position.y)
	objects.add_child(sprite)
	MapItemClickFeedbackClass.prepare(sprite)
	return sprite


func _texture_for(asset_id: String) -> Texture2D:
	if not asset_paths.has(asset_id):
		return null
	return load(asset_paths[asset_id]) as Texture2D


func _pick_sprite(position: Vector2) -> Sprite2D:
	var children := objects.get_children()
	for index in range(children.size() - 1, -1, -1):
		var sprite := children[index] as Sprite2D
		if sprite and sprite.visible and sprite.get_rect().has_point(sprite.to_local(position)):
			return sprite
	return null


func _occupy(element: Dictionary) -> void:
	var cell := _cell_from(element["cell"])
	var footprint := _cell_from(element["footprint"])
	for y in range(footprint.y):
		for x in range(footprint.x):
			occupied_cells[cell + Vector2i(x, y)] = element["id"]


func _unoccupy(element: Dictionary) -> void:
	var cell := _cell_from(element["cell"])
	var footprint := _cell_from(element["footprint"])
	for y in range(footprint.y):
		for x in range(footprint.x):
			occupied_cells.erase(cell + Vector2i(x, y))


func _cell_from(pair: Array) -> Vector2i:
	return Vector2i(int(pair[0]), int(pair[1]))


func _position_from(pair: Array) -> Vector2:
	return Vector2(float(pair[0]), float(pair[1]))


func _derive_next_dynamic_index() -> void:
	for element in registry.snapshot():
		if element["scenario"] != SCENARIO_ID:
			continue
		var id: String = element["id"]
		if id.begins_with(DYNAMIC_ID_PREFIX):
			next_dynamic_index = maxi(next_dynamic_index, id.trim_prefix(DYNAMIC_ID_PREFIX).to_int() + 1)


func _can_place(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < GRID_COLUMNS and cell.y >= 0 and cell.y < GRID_ROWS and not BLOCKED_CELLS.has(cell) and not occupied_cells.has(cell)


func _cell_to_world(cell: Vector2i) -> Vector2:
	return GRID_ORIGIN + Vector2((cell.x - cell.y) * TILE_SIZE.x * 0.5, (cell.x + cell.y) * TILE_SIZE.y * 0.5)


func _screen_to_cell(position: Vector2) -> Vector2i:
	var local := position - GRID_ORIGIN
	var x := (local.x / (TILE_SIZE.x * 0.5) + local.y / (TILE_SIZE.y * 0.5)) * 0.5
	var y := (local.y / (TILE_SIZE.y * 0.5) - local.x / (TILE_SIZE.x * 0.5)) * 0.5
	return Vector2i(roundi(x), roundi(y))


func get_preset_element_count() -> int:
	return preset_element_count


func get_restored_element_count() -> int:
	return restored_element_count


func get_registry_snapshot() -> Array:
	return registry.snapshot()
