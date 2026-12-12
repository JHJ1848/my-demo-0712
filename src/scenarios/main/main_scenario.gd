extends Node2D
class_name MainScenario

const TownUiTheme = preload("res://src/ui/ui_theme.gd")

const ASSET_ROOT := "res://assets/processed/main"
const SCENARIO_ID := "main"
const DEFAULT_SAVE_PATH := "user://main-scenario-world.json"
const BuildGridClass = preload("res://src/world/build_grid.gd")
const RoadNetworkClass = preload("res://src/world/road_network.gd")
const RegistryClass = preload("res://src/world/world_element_registry.gd")
const MapItemClickFeedbackClass = preload("res://src/world/map_item_click_feedback.gd")

const METERS_PER_CELL := 1.0
const RENDER_PIXELS_PER_METER := BuildGridClass.DEFAULT_CELL_SIZE
const DECORATION_DENSITY_SQM := 400.0
const BASE_CLEAR_HALF_EXTENT := 12
const DECORATION_KINDS := ["tree", "stone", "grass"]
const DECORATION_ASSETS := {
	"tree": [
		ASSET_ROOT + "/decoration/item-001.png",
		ASSET_ROOT + "/decoration/item-002.png",
		ASSET_ROOT + "/decoration/item-003.png",
		ASSET_ROOT + "/decoration/item-004.png",
		ASSET_ROOT + "/decoration/item-005.png",
	],
	"stone": [
		ASSET_ROOT + "/decoration/item-016.png",
		ASSET_ROOT + "/decoration/item-017.png",
	],
	"grass": [
		ASSET_ROOT + "/decoration/item-006.png",
		ASSET_ROOT + "/decoration/item-007.png",
		ASSET_ROOT + "/decoration/item-008.png",
		ASSET_ROOT + "/decoration/item-009.png",
		ASSET_ROOT + "/decoration/item-010.png",
		ASSET_ROOT + "/decoration/item-011.png",
		ASSET_ROOT + "/decoration/item-012.png",
		ASSET_ROOT + "/decoration/item-013.png",
		ASSET_ROOT + "/decoration/item-014.png",
		ASSET_ROOT + "/decoration/item-015.png",
	],
}
const BUILDING_DEFINITIONS := [
	{"name": "农场", "asset": ASSET_ROOT + "/building/item-001.png", "size": Vector2i(5, 5)},
	{"name": "工厂", "asset": ASSET_ROOT + "/building/item-007.png", "size": Vector2i(6, 6)},
	{"name": "店铺", "asset": ASSET_ROOT + "/building/item-012.png", "size": Vector2i(4, 4)},
]

@export var save_path := DEFAULT_SAVE_PATH
@export var generation_seed := 0

@onready var background: Sprite2D = $World/Background
@onready var road_layer: Node2D = $World/Roads
@onready var building_layer: Node2D = $World/Buildings
@onready var decoration_layer: Node2D = $World/Decorations
@onready var role_layer: Node2D = $World/Roles
@onready var preview: Sprite2D = $World/PlacementPreview
@onready var grid: BuildGrid = $World/BuildGrid
@onready var camera: Camera2D = $Camera2D
@onready var top_bar: Panel = $HUD/TopBar
@onready var bottom_panel: Panel = $HUD/BottomPanel
@onready var status_label: Label = $HUD/TopBar/Margin/Flow/Status
@onready var selection_label: Label = $HUD/BottomPanel/Margin/Content/Selection
@onready var hint_label: Label = $HUD/BottomPanel/Margin/Content/Hint
@onready var build_bar: HFlowContainer = $HUD/BottomPanel/Margin/Content/BuildBar

var _assets: Dictionary = {}
var _registry
var _road_network
var _map_rect := Rect2()
var _background_tiles: Node2D
var _preview_enabled := false
var _selected_building_index := -1
var _placed_buildings: Dictionary = {}


func _ready() -> void:
	_assets = _load_asset_library()
	if not _validate_library():
		return
	_setup_world_grid()
	_setup_background()
	# The backend stays available to future autonomous road systems; this scene never binds player input to it.
	_road_network = RoadNetworkClass.new(road_layer, grid)
	_registry = RegistryClass.new()
	_load_or_generate_decorations()
	_setup_build_palette()
	get_viewport().size_changed.connect(_update_hud_layout)
	call_deferred("_update_hud_layout")
	_exit_build_mode()
	_update_status()
	print("main scenario: buildings=%d roads=%d decorations=%d roles=%d target=%d" % [
		get_building_count(), get_road_count(), get_decoration_count(), get_role_count(), get_decoration_target_count(),
	])


func _process(_delta: float) -> void:
	if not _preview_enabled:
		return
	var definition: Dictionary = BUILDING_DEFINITIONS[_selected_building_index]
	var footprint: Vector2i = definition["size"]
	var origin := _placement_origin_for_screen(get_viewport().get_mouse_position(), footprint)
	grid.set_preview(origin, footprint, true)
	preview.position = grid.footprint_anchor(origin, footprint)
	_update_status()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var index := int(event.keycode) - int(KEY_1)
		if index >= 0 and index < BUILDING_DEFINITIONS.size():
			_select_building(index)
		elif event.keycode == KEY_ESCAPE:
			_exit_build_mode()
	if event is InputEventMouseButton and event.pressed and not _is_pointer_over_ui(event.position):
		if event.button_index == MOUSE_BUTTON_LEFT:
			var clicked_sprite: Sprite2D = _pick_sprite(event.position)
			if clicked_sprite:
				MapItemClickFeedbackClass.play(clicked_sprite)
				return
			if _preview_enabled:
				_place_selected(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_remove_building_at(event.position)


func _load_asset_library() -> Dictionary:
	return {
		"background": _load_textures(ASSET_ROOT + "/background"),
		"building": _load_textures(ASSET_ROOT + "/building"),
		"decoration": _load_textures(ASSET_ROOT + "/decoration"),
	}


func _load_textures(directory_path: String) -> Array[Texture2D]:
	var textures: Array[Texture2D] = []
	var files := ResourceLoader.list_directory(directory_path)
	files.sort()
	for file_name in files:
		if file_name.ends_with("/") or file_name.get_extension().to_lower() != "png":
			continue
		var texture := load(directory_path.path_join(file_name)) as Texture2D
		if texture:
			textures.append(texture)
	return textures


func _validate_library() -> bool:
	for category in _assets:
		if _assets[category].is_empty():
			push_error("main scenario: processed category is empty: %s" % category)
			return false
	return true


func _setup_world_grid() -> void:
	grid.world_origin = Vector2.ZERO
	grid.configure(camera, BuildGridClass.DEFAULT_CELL_SIZE)
	_map_rect = grid.get_world_bounds()
	camera.position = grid.world_origin
	camera.zoom = Vector2.ONE


func _setup_background() -> void:
	background.texture = _assets["background"][0]
	background.visible = false
	_background_tiles = Node2D.new()
	_background_tiles.name = "BackgroundTiles"
	_background_tiles.z_index = -20
	background.get_parent().add_child(_background_tiles)
	var texture_size := background.texture.get_size()
	var bounds := _map_rect.grow(texture_size.x)
	var start_x := floori(bounds.position.x / texture_size.x) - 1
	var end_x := ceili(bounds.end.x / texture_size.x) + 1
	var start_y := floori(bounds.position.y / texture_size.y) - 1
	var end_y := ceili(bounds.end.y / texture_size.y) + 1
	for tile_y in range(start_y, end_y + 1):
		for tile_x in range(start_x, end_x + 1):
			var tile := Sprite2D.new()
			tile.texture = background.texture
			tile.centered = false
			tile.position = Vector2(tile_x * texture_size.x, tile_y * texture_size.y)
			tile.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_background_tiles.add_child(tile)


func _load_or_generate_decorations() -> void:
	var load_result: Dictionary = _registry.load(save_path)
	if not load_result["ok"]:
		push_error("main scenario: unable to load world registry: %s" % load_result["reason"])
		return
	if load_result["loaded"]:
		_restore_decorations()
		return
	_generate_decorations()
	var save_result: Dictionary = _registry.save(save_path)
	if not save_result["ok"]:
		push_error("main scenario: unable to save generated world: %s" % save_result["reason"])


func _generate_decorations() -> void:
	var target_count := get_decoration_target_count()
	var rng := RandomNumberGenerator.new()
	if generation_seed == 0:
		rng.randomize()
	else:
		rng.seed = generation_seed
	var blocks_per_axis := ceili(sqrt(float(target_count)))
	var block_width := ceili(float(BuildGridClass.WORLD_COLUMNS) / blocks_per_axis)
	var used_cells: Dictionary = {}
	var block_index := 0
	var index := 0
	while index < target_count and block_index < blocks_per_axis * blocks_per_axis:
		var block_x := block_index % blocks_per_axis
		var block_y := floori(float(block_index) / blocks_per_axis)
		block_index += 1
		var origin_x := BuildGridClass.MIN_CELL.x + block_x * block_width
		var origin_y := BuildGridClass.MIN_CELL.y + block_y * block_width
		var end_x := mini(origin_x + block_width - 1, BuildGridClass.MAX_CELL.x)
		var end_y := mini(origin_y + block_width - 1, BuildGridClass.MAX_CELL.y)
		var cell := Vector2i.ZERO
		var found_cell := false
		for _attempt in 100:
			var candidate := Vector2i(rng.randi_range(origin_x, end_x), rng.randi_range(origin_y, end_y))
			if is_valid_decoration_cell(candidate) and not used_cells.has(candidate):
				cell = candidate
				found_cell = true
				break
		if not found_cell:
			continue
		used_cells[cell] = true
		var kind: String = DECORATION_KINDS[index] if index < DECORATION_KINDS.size() else DECORATION_KINDS[rng.randi_range(0, DECORATION_KINDS.size() - 1)]
		var assets: Array = DECORATION_ASSETS[kind]
		var asset_id: String = assets[rng.randi_range(0, assets.size() - 1)]
		_register_decoration(index, kind, asset_id, cell)
		index += 1
	if index != target_count:
		push_error("main scenario: valid land cannot satisfy decoration target")


func _register_decoration(index: int, kind: String, asset_id: String, cell: Vector2i) -> void:
	var element_id := "main.decoration.%03d" % (index + 1)
	var foot_position := grid.footprint_anchor(cell, Vector2i.ONE)
	var result: Dictionary = _registry.register({
		"id": element_id,
		"scenario": SCENARIO_ID,
		"kind": "decoration",
		"cell": cell,
		"world_position": foot_position,
		"asset_id": asset_id,
		"metadata": {"display_kind": kind, "footprint": "none", "generated": true},
	})
	if not result["ok"]:
		push_error("main scenario: decoration registration failed: %s" % result["reason"])
		return
	_add_decoration(element_id, kind, asset_id, cell)


func _restore_decorations() -> void:
	for element in _registry.snapshot():
		if element["scenario"] != SCENARIO_ID or element["kind"] != "decoration":
			continue
		if not element.has("cell") or not element.has("asset_id"):
			continue
		var cell_data: Array = element["cell"]
		var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
		var kind: String = element.get("metadata", {}).get("display_kind", "grass")
		_add_decoration(element["id"], kind, element["asset_id"], cell)


func _add_decoration(element_id: String, kind: String, asset_id: String, cell: Vector2i) -> void:
	var texture := load(asset_id) as Texture2D
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.position = grid.footprint_anchor(cell, Vector2i.ONE)
	sprite.offset = Vector2(0.0, -texture.get_height() * 0.5)
	sprite.scale = _scale_for_width(texture, 4.5 * RENDER_PIXELS_PER_METER / METERS_PER_CELL)
	sprite.set_meta("registry_id", element_id)
	sprite.set_meta("display_kind", kind)
	decoration_layer.add_child(sprite)
	MapItemClickFeedbackClass.prepare(sprite)


func _setup_build_palette() -> void:
	for child in build_bar.get_children():
		child.queue_free()
	for index in BUILDING_DEFINITIONS.size():
		var definition: Dictionary = BUILDING_DEFINITIONS[index]
		var button := Button.new()
		button.custom_minimum_size = Vector2(120.0, 56.0)
		button.text = "%s\n%d×%d格" % [definition["name"], definition["size"].x, definition["size"].y]
		TownUiTheme.apply_button_theme(button)
		button.icon = load(definition["asset"]) as Texture2D
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 34)
		button.pressed.connect(_select_building.bind(index))
		build_bar.add_child(button)


func _select_building(index: int) -> void:
	_selected_building_index = clampi(index, 0, BUILDING_DEFINITIONS.size() - 1)
	var definition: Dictionary = BUILDING_DEFINITIONS[_selected_building_index]
	var texture := load(definition["asset"]) as Texture2D
	preview.texture = texture
	preview.offset = Vector2(0.0, -texture.get_height() * 0.5)
	preview.scale = _scale_for_width(texture, _building_projection_width(definition["size"]))
	preview.modulate = Color(0.75, 1.0, 0.78, 0.64)
	preview.visible = true
	_preview_enabled = true
	selection_label.text = "当前选择：%s · 占地 %d×%d格" % [definition["name"], definition["size"].x, definition["size"].y]
	hint_label.text = "左键落格 · 右键拆除 · Esc退出"
	_update_status()


func _exit_build_mode() -> void:
	_preview_enabled = false
	_selected_building_index = -1
	preview.visible = false
	grid.set_preview(Vector2i.ZERO, Vector2i.ONE, false)
	selection_label.text = "空白世界 · 中央主基地区已清空"
	hint_label.text = "选择农场、工厂或店铺开始建造"
	_update_status()


func _place_selected(screen_position: Vector2) -> void:
	var definition: Dictionary = BUILDING_DEFINITIONS[_selected_building_index]
	var footprint: Vector2i = definition["size"]
	var origin := _placement_origin_for_screen(screen_position, footprint)
	grid.set_preview(origin, footprint, true)
	preview.position = grid.footprint_anchor(origin, footprint)
	if not grid.can_place(origin, footprint):
		hint_label.text = "这里不能建造"
		return
	var placement_id := grid.place(origin, footprint, {"kind": "building", "name": definition["name"]})
	if placement_id < 0:
		return
	var texture := load(definition["asset"]) as Texture2D
	var sprite := _add_building(texture, grid.footprint_anchor(origin, footprint), footprint)
	sprite.set_meta("placement_id", placement_id)
	_placed_buildings[placement_id] = sprite
	hint_label.text = "%s已放置" % definition["name"]


func _remove_building_at(screen_position: Vector2) -> void:
	var cell := grid.world_to_cell(_screen_to_world(screen_position))
	var placement := grid.remove_at(cell)
	if placement.is_empty() or placement.get("metadata", {}).get("kind", "") != "building":
		return
	var placement_id: int = placement["id"]
	var sprite: Sprite2D = _placed_buildings.get(placement_id)
	if is_instance_valid(sprite):
		sprite.queue_free()
	_placed_buildings.erase(placement_id)
	hint_label.text = "建筑已拆除"


func _pick_sprite(screen_position: Vector2) -> Sprite2D:
	var world_pos := _screen_to_world(screen_position)
	for layer in [building_layer, role_layer, decoration_layer, road_layer]:
		if not is_instance_valid(layer):
			continue
		var children: Array = layer.get_children()
		for index in range(children.size() - 1, -1, -1):
			var sprite := children[index] as Sprite2D
			if sprite and sprite.visible and sprite.get_rect().has_point(sprite.to_local(world_pos)):
				return sprite
	return null


func _add_building(texture: Texture2D, foot_position: Vector2, footprint: Vector2i) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.position = foot_position
	sprite.offset = Vector2(0.0, -texture.get_height() * 0.5)
	sprite.scale = _scale_for_width(texture, _building_projection_width(footprint))
	building_layer.add_child(sprite)
	MapItemClickFeedbackClass.prepare(sprite)
	return sprite


func _placement_origin_for_screen(screen_position: Vector2, footprint: Vector2i) -> Vector2i:
	var pointer_cell := grid.world_to_cell(_screen_to_world(screen_position))
	return grid.clamp_origin(pointer_cell - Vector2i(floori(footprint.x * 0.5), floori(footprint.y * 0.5)), footprint)


func _screen_to_world(screen_position: Vector2) -> Vector2:
	return camera.global_position + (screen_position - get_viewport_rect().size * 0.5) / camera.zoom.x


func _is_pointer_over_ui(screen_position: Vector2) -> bool:
	return top_bar.get_global_rect().has_point(screen_position) or bottom_panel.get_global_rect().has_point(screen_position)


func _update_hud_layout() -> void:
	# Flow containers wrap on narrow viewports; keep both HUD bands tall enough for their content.
	top_bar.offset_bottom = maxf(76.0, top_bar.get_combined_minimum_size().y + 20.0)
	# bottom_panel 的位置由 hud_controller._layout_bottom_panel 精确设置（含托盘缩放），
	# 此处不再覆盖 offset_top，避免切换分类时因瞬时 combined_minimum_size 变化导致标签列上下位移。


func _building_projection_width(footprint: Vector2i) -> float:
	return float(footprint.x + footprint.y) * METERS_PER_CELL * RENDER_PIXELS_PER_METER


func _scale_for_width(texture: Texture2D, display_width: float) -> Vector2:
	return Vector2.ONE * display_width / maxf(float(texture.get_width()), 1.0)


func is_valid_decoration_cell(cell: Vector2i) -> bool:
	if not grid.is_footprint_in_bounds(cell, Vector2i.ONE):
		return false
	return not (abs(cell.x) <= BASE_CLEAR_HALF_EXTENT and abs(cell.y) <= BASE_CLEAR_HALF_EXTENT)


func get_effective_land_area_sqm() -> int:
	var base_clear_side := BASE_CLEAR_HALF_EXTENT * 2 + 1
	return BuildGridClass.WORLD_COLUMNS * BuildGridClass.WORLD_ROWS - base_clear_side * base_clear_side


func get_decoration_target_count() -> int:
	return floori(float(get_effective_land_area_sqm()) / DECORATION_DENSITY_SQM)


func get_decoration_snapshot() -> Array:
	var result: Array = []
	for element in _registry.snapshot():
		if element["scenario"] == SCENARIO_ID and element["kind"] == "decoration":
			result.append(element)
	return result


func get_decoration_kind_counts() -> Dictionary:
	var counts := {"tree": 0, "stone": 0, "grass": 0}
	for element in get_decoration_snapshot():
		var kind: String = element.get("metadata", {}).get("display_kind", "")
		if counts.has(kind):
			counts[kind] += 1
	return counts


func get_decoration_count() -> int:
	return get_decoration_snapshot().size()


func get_building_count() -> int:
	return _placed_buildings.size()


func get_road_count() -> int:
	return road_layer.get_child_count()


func get_role_count() -> int:
	return role_layer.get_child_count()


func get_road_network():
	return _road_network


func _update_status() -> void:
	if not status_label:
		return
	if _preview_enabled:
		var definition: Dictionary = BUILDING_DEFINITIONS[_selected_building_index]
		status_label.text = "建造 · %s %d×%d格 · 建筑 %d · 道路 %d" % [definition["name"], definition["size"].x, definition["size"].y, get_building_count(), get_road_count()]
		return
	status_label.text = "建筑 %d · 道路 %d · 角色 %d · 自然物 %d" % [get_building_count(), get_road_count(), get_role_count(), get_decoration_count()]
