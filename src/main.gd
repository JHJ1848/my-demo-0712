extends Node2D

const ASSET_ROOT := "res://assets/processed/main"
const BuildGridClass = preload("res://src/world/build_grid.gd")
const EconomyClass = preload("res://src/economy/economy.gd")
const RoadNetworkClass = preload("res://src/world/road_network.gd")
const RoadTrafficTrackerClass = preload("res://src/world/road_traffic_tracker.gd")
const WorkerManagerClass = preload("res://src/world/worker_manager.gd")
const WorksiteStatusPlateClass = preload("res://src/world/worksite_status_plate.gd")
const RegistryClass = preload("res://src/world/world_element_registry.gd")
const MapItemClickFeedbackClass = preload("res://src/world/map_item_click_feedback.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const TOWN_SQUARE_TEXTURE := preload("res://assets/processed/main/building/town-square.png")
const BUILDING_ASSET_PATHS := [
	ASSET_ROOT + "/building/item-001.png", ASSET_ROOT + "/building/item-002.png",
	ASSET_ROOT + "/building/item-003.png", ASSET_ROOT + "/building/item-004.png",
	ASSET_ROOT + "/building/item-005.png", ASSET_ROOT + "/building/item-006.png",
	ASSET_ROOT + "/building/item-007.png", ASSET_ROOT + "/building/item-008.png",
	ASSET_ROOT + "/building/item-009.png", ASSET_ROOT + "/building/item-010.png",
	ASSET_ROOT + "/building/item-011.png", ASSET_ROOT + "/building/item-012.png",
]
## One logical diamond represents one metre; grid geometry remains the source of truth.
const METERS_PER_CELL := 1.0
const RENDER_PIXELS_PER_METER := BuildGridClass.DEFAULT_CELL_SIZE
const ROLE_HEIGHT_METERS := 2.6
const DECORATION_CROWN_METERS := 4.5
const SCENARIO_ID := "main"
const DEFAULT_SAVE_PATH := "user://main-scenario-world.json"
const DECORATION_DENSITY_SQM := 400.0
const BASE_CLEAR_HALF_EXTENT := 12
const FRUIT_CROP_PER_TREE := 20
const GENERIC_RESOURCE_PER_NODE := 20
## 库存自动采集的滞回阈值：跌破下限自动标记资源点，补回到上限取消标记。
const AUTO_GATHER_LOW_STOCK := 30
const AUTO_GATHER_HIGH_STOCK := 120
const DECORATION_KINDS := ["tree", "stone", "grass"]
const STONE_RESOURCE_KEYS := ["iron_ore", "copper_ore", "coal"]
const DECORATION_HARVEST_YIELDS := {
	"tree": {"wood": 20},
	"stone": {"coal": 10},
	"grass": {"wood": 1},
}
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
const CATEGORY_PATHS := {
	"background": ASSET_ROOT + "/background",
	"building": ASSET_ROOT + "/building",
	"decoration": ASSET_ROOT + "/decoration",
	"road": ASSET_ROOT + "/road",
	"role": ASSET_ROOT + "/role",
}

@onready var background: Sprite2D = $World/Background
@onready var road_layer: Node2D = $World/Roads
@onready var building_layer: Node2D = $World/Buildings
@onready var decoration_layer: Node2D = $World/Decorations
@onready var role_layer: Node2D = $World/Roles
@onready var preview: Sprite2D = $World/PlacementPreview
@onready var grid: BuildGridClass = $World/BuildGrid
@onready var camera: Camera2D = $Camera2D
@onready var item_bar: HBoxContainer = $HUD/BottomPanel/Margin/Content/ItemBarScroller/ItemBar
@onready var hint_label: Label = $HUD/HintPanel/Hint
@onready var grid_status: Label = $HUD/TopBar/GridStatus
@onready var hud: CanvasLayer = $HUD

var _economy: EconomyClass
var _road_network: RoadNetworkClass
var _road_traffic_tracker: RoadTrafficTrackerClass
var _worker_manager: WorkerManagerClass
var _worksite_status_plates: Dictionary = {} # placement id -> world-space production status plate
var _town_square_elapsed := 0.0
var _town_square_placement_id := -1

var _assets: Dictionary = {}
var _building_choices: Array[Texture2D] = []
var _building_definitions: Array[Dictionary] = []
var _selected_index := 0
var _active_build_category := "基础"
var _map_rect := Rect2()
var _preview_enabled := false
var _card_buttons: Array[Button] = [] # 与 _building_definitions 同序，用于购买力置灰刷新
var _placed_buildings: Dictionary = {} # placement id -> Sprite2D
# setter：选中变化即刷新唯一的检视面板（无选中/建筑已不存在时清空）。
var _selected_placed_id := -1:
	set(value):
		_selected_placed_id = value
		_sync_building_detail()
		_sync_worksite_status_selection()
var _last_pointer_cell := Vector2i.ZERO
var _last_grid_status := ""
var _background_tiles: Node2D
var _moving_placement_id := -1
var _moving_origin := Vector2i.ZERO
var _moving_size := Vector2i.ONE
var _moving_metadata: Dictionary = {}
var _moving_sprite: Sprite2D
var _registry
var _registered_role_count := 0 # 已登记到注册表的 role_<index> 条目数量，用于回收多余 id
var _town_square_save_id := "" # 开局广场在注册表中的稳定 id，用于从存档恢复归属
var _save_timer: Timer # 脏检查节流：经济 tick 只标脏，由它统一落盘
var _pressed_worker_id := ""
var _pressed_worker_sprite: Sprite2D
var _worker_press_elapsed := 0.0
var _dragging_worker_id := ""
var _pressed_building_id := -1
var _pressed_building_sprite: Sprite2D
var _building_press_elapsed := 0.0
var _dragging_building := false
var _hovered_world_sprite: Sprite2D
var _selected_resource_element_id := ""
## 库存自动采集在标中的资源类型（滞回状态，随 signals 增减）。
var _auto_gather_keys: Dictionary = {}

@export var save_path := DEFAULT_SAVE_PATH
@export var generation_seed := 0
# 建筑几何占地仍由 main 持有，成本/产出等经济数据以 EconomyClass.BUILDING_CATALOG 为唯一数据源（下标一一对应）。
const BUILDING_FOOTPRINTS := [
	Vector2i(4, 4), Vector2i(5, 5), Vector2i(4, 4), Vector2i(4, 4),
	Vector2i(5, 5), Vector2i(4, 4), Vector2i(4, 4), Vector2i(4, 4),
	Vector2i(5, 5), Vector2i(5, 5), Vector2i(5, 5), Vector2i(4, 4), Vector2i(10, 10),
]
const PLAYER_BUILDING_COUNT := 12
const TOWN_SQUARE_BUILDING_INDEX := 12
const TOWN_SQUARE_ORIGIN := Vector2i(-5, -5)
const TOWN_SQUARE_FOOTPRINT := Vector2i(10, 10)
const TOWN_SQUARE_WORKER_CELLS: Array[Vector2i] = [Vector2i(5, 1), Vector2i(5, 2), Vector2i(5, 3), Vector2i(4, 5), Vector2i(3, 5)]
const WORKER_DRAG_HOLD_SECONDS := 0.35


func _ready() -> void:
	# 保持 1280x720 逻辑画布，仅限制用户拖拽窗口的最大物理尺寸。
	get_window().max_size = Vector2i(2560, 1440)
	_assets = _load_asset_library()
	if not _validate_library():
		return
	# 经济数据源先行创建：后续布设与建筑目录都要读取成本/产出。
	_economy = EconomyClass.new()
	_economy.name = "Economy"
	add_child(_economy)
	hud.bind_economy(_economy)
	# Recovery: this legacy empty override suppresses the new HUD nine-slice background; restore only after rollback.
	# ($HUD/BottomPanel as PanelContainer).add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_setup_world_grid()
	_road_network = RoadNetworkClass.new(road_layer, grid)
	_setup_worker_system()
	_registry = RegistryClass.new()
	# 数据驱动视图：注册表是唯一的持久化权威；有存档则整世界按记录重建，无存档才走新开局。
	var restored_from_save := _load_or_generate_decorations()
	if restored_from_save:
		if not _restore_from_registry():
			push_error("main scene: world restore failed")
			return
	elif not _setup_town_square():
		return
	_setup_background()
	_register_runtime_world_elements()
	if not restored_from_save:
		# 新开局：开局实体登记完成后补写经济/工位元数据槽并立即落盘。
		_mark_game_meta_dirty()
		_save_world_if_dirty()
	_setup_build_palette()
	# HUD 的延迟装饰完成后，锁定固定底图上的透明点击层，避免第三方按钮样式再缩放六槽。
	call_deferred("_lock_build_palette_geometry")
	_economy.resources_changed.connect(_on_resources_changed)
	_refresh_card_affordability(_economy.get_snapshot())
	_exit_build_mode()
	print("main scene: new item library loaded, background=%s buildings=%d roads=%d decorations=%d roles=%d" % [
		background.texture.get_size(),
		get_building_count(),
		get_road_count(),
		get_decoration_count(),
		get_role_count(),
	])


func _process(delta: float) -> void:
	_town_square_elapsed += delta
	_update_worker_drag(delta)
	_update_building_drag(delta)
	_update_item_hover()
	if not _dragging_worker_id.is_empty():
		return
	if not _preview_enabled:
		return
	var mouse_position := get_viewport().get_mouse_position()
	var footprint: Vector2i = _moving_size if _moving_placement_id > 0 else _building_definitions[_selected_index]["size"]
	var origin := _placement_origin_for_screen(mouse_position, footprint)
	grid.set_preview(origin, footprint, true)
	preview.position = _building_visible_bottom_anchor(preview.texture, origin, footprint, preview.scale)
	_last_pointer_cell = grid.clamp_origin(grid.world_to_cell(camera.screen_to_world(mouse_position)), Vector2i.ONE)
	_refresh_preview_construction_info()
	_update_grid_status()


## 屏幕坐标 → footprint origin 的唯一换算入口：预览与点击提交共用，避免两条坐标链脱节。
func _placement_origin_for_screen(screen_position: Vector2, footprint: Vector2i) -> Vector2i:
	var pointer_cell := grid.world_to_cell(camera.screen_to_world(screen_position))
	return grid.clamp_origin(pointer_cell - Vector2i(floori(footprint.x * 0.5), floori(footprint.y * 0.5)), footprint)


func _unhandled_input(event: InputEvent) -> void:
	# Ctrl+S belongs exclusively to the runtime HUD layout editor, never gameplay shortcuts.
	if event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed and event.keycode == KEY_S:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_B:
			# Tray visibility is presentation-only; category selection and placement preview stay intact.
			$HUD/BottomPanel.visible = not $HUD/BottomPanel.visible
			get_viewport().set_input_as_handled()
			return
		var category := _build_category_for_function_key(event.keycode)
		if not category.is_empty():
			_activate_ui_tab(category, {})
			get_viewport().set_input_as_handled()
			return
		var slot := int(event.keycode) - int(KEY_1)
		if slot >= 0 and slot <= 8:
			_select_active_build_card(slot)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_Q and _preview_enabled:
			_exit_build_mode()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_H and _preview_enabled:
			# Preview mirroring is visual feedback only; grid, cost and saved placement remain untouched.
			preview.flip_h = not preview.flip_h
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE:
			_exit_build_mode()
		elif event.keycode == KEY_DELETE and _selected_placed_id > 0:
			_remove_placed_building(_selected_placed_id)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed and not _dragging_worker_id.is_empty():
			_finish_worker_drag(event.position)
			get_viewport().set_input_as_handled()
			return
		if not event.pressed and not _pressed_worker_id.is_empty():
			_finish_worker_short_press()
			get_viewport().set_input_as_handled()
			return
		if not event.pressed and _dragging_building:
			_finish_building_drag(event.position)
			get_viewport().set_input_as_handled()
			return
		if not event.pressed and _pressed_building_id > 0:
			_finish_building_short_press()
			get_viewport().set_input_as_handled()
			return
		if event.pressed and not _is_pointer_over_ui(event.position):
			if not _preview_enabled:
				var building := _get_placed_building_at(grid.world_to_cell(camera.screen_to_world(event.position)))
				if not building.is_empty():
					_pressed_building_id = building["id"]
					_pressed_building_sprite = _placed_buildings.get(_pressed_building_id)
					_building_press_elapsed = 0.0
					get_viewport().set_input_as_handled()
					return
				var display_sprite := _pick_grid_item_at(grid.world_to_cell(camera.screen_to_world(event.position)))
				var worker_id := _worker_id_from_sprite(display_sprite)
				if not worker_id.is_empty():
					_pressed_worker_id = worker_id
					_pressed_worker_sprite = display_sprite
					_worker_press_elapsed = 0.0
					get_viewport().set_input_as_handled()
					return
			var clicked_sprite := _pick_grid_item_at(grid.world_to_cell(camera.screen_to_world(event.position)))
			if clicked_sprite and not _preview_enabled:
				MapItemClickFeedbackClass.play(clicked_sprite)
				_inspect_at_screen_position(event.position)
				return
			if _preview_enabled:
				# Hold the camera still during a build click so edge-scroll cannot shift
				# the target diamond between preview and placement confirmation.
				camera.set_input_blocked(true)
				_place_selected(event.position)
			else:
				# 浏览模式左键：拾取建筑/角色/装饰，驱动左下角详情面板；点空则清空。
				_inspect_at_screen_position(event.position)
		elif not event.pressed:
			camera.set_input_blocked(false)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if _dragging_worker_id.is_empty() and not _dragging_building and not _is_pointer_over_ui(event.position):
			_remove_at_screen_position(event.position)


func _build_category_for_function_key(keycode: Key) -> String:
	match keycode:
		KEY_F1:
			return "基础"
		KEY_F2:
			return "生产"
		KEY_F3:
			return "存储"
		KEY_F4:
			return "贸易"
		KEY_F5:
			return "装饰"
	return ""


func _update_worker_drag(delta: float) -> void:
	if _pressed_worker_id.is_empty():
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if not _dragging_worker_id.is_empty():
			_finish_worker_drag(get_viewport().get_mouse_position())
		else:
			_finish_worker_short_press()
		return
	if _dragging_worker_id.is_empty():
		_worker_press_elapsed += delta
		if _worker_press_elapsed < WORKER_DRAG_HOLD_SECONDS:
			return
		if not _worker_manager.begin_drag(_pressed_worker_id):
			_clear_worker_press()
			return
		_dragging_worker_id = _pressed_worker_id
		camera.set_input_blocked(true)
	_worker_manager.update_drag(_dragging_worker_id, camera.screen_to_world(get_viewport().get_mouse_position()))


func _finish_worker_drag(screen_position: Vector2) -> void:
	var target_cell := grid.world_to_cell(camera.screen_to_world(screen_position))
	_worker_manager.end_drag(_dragging_worker_id, target_cell)
	camera.set_input_blocked(false)
	_clear_worker_press()


func _finish_worker_short_press() -> void:
	_selected_placed_id = -1
	if is_instance_valid(_pressed_worker_sprite):
		MapItemClickFeedbackClass.play(_pressed_worker_sprite)
		hud.show_inspection(_worker_inspection_snapshot(_pressed_worker_id, _pressed_worker_sprite))
	_clear_worker_press()


func _clear_worker_press() -> void:
	_pressed_worker_id = ""
	_pressed_worker_sprite = null
	_worker_press_elapsed = 0.0
	_dragging_worker_id = ""


func _update_building_drag(delta: float) -> void:
	if _pressed_building_id <= 0:
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if _dragging_building:
			_finish_building_drag(get_viewport().get_mouse_position())
		else:
			_finish_building_short_press()
		return
	if _dragging_building:
		return
	_building_press_elapsed += delta
	if _building_press_elapsed < WORKER_DRAG_HOLD_SECONDS:
		return
	_selected_placed_id = _pressed_building_id
	_begin_selected_building_move()
	if _moving_placement_id != _pressed_building_id:
		_clear_building_press()
		return
	_dragging_building = true
	camera.set_input_blocked(true)


func _finish_building_drag(screen_position: Vector2) -> void:
	_place_selected(screen_position)
	camera.set_input_blocked(false)
	_clear_building_press()


func _finish_building_short_press() -> void:
	_selected_placed_id = _pressed_building_id
	if is_instance_valid(_pressed_building_sprite):
		MapItemClickFeedbackClass.play(_pressed_building_sprite)
	_clear_building_press()


func _clear_building_press() -> void:
	_pressed_building_id = -1
	_pressed_building_sprite = null
	_building_press_elapsed = 0.0
	_dragging_building = false


func _worker_id_from_sprite(sprite: Sprite2D) -> String:
	if not is_instance_valid(sprite) or not sprite.has_meta("worker_id"):
		return ""
	return str(sprite.get_meta("worker_id"))


func _load_asset_library() -> Dictionary:
	var library := {}
	for category in CATEGORY_PATHS:
		library[category] = _load_textures(CATEGORY_PATHS[category])
	return library


func _load_textures(directory_path: String) -> Array[Texture2D]:
	var textures: Array[Texture2D] = []
	var files := DirAccess.get_files_at(directory_path)
	files.sort()
	for file_name in files:
		if file_name.get_extension().to_lower() != "png":
			continue
		var texture := load(directory_path.path_join(file_name)) as Texture2D
		if texture:
			textures.append(texture)
	return textures


func _validate_library() -> bool:
	for category in CATEGORY_PATHS:
		if _assets[category].is_empty():
			push_error("main scene: processed item category is empty: %s" % CATEGORY_PATHS[category])
			return false
	return true


func _setup_background() -> void:
	background.texture = _assets["background"][0]
	background.visible = false
	background.scale = Vector2.ONE
	_map_rect = grid.get_world_bounds()
	# Tile the provided backdrop in both axes so camera panning never exposes a blank edge.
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


func _setup_world_grid() -> void:
	# Logical (0,0) is the village centre; coordinates expand equally in every direction.
	grid.z_index = -3
	grid.world_origin = Vector2.ZERO
	grid.configure(camera, BuildGridClass.DEFAULT_CELL_SIZE)
	var world_bounds := grid.get_world_bounds()
	_map_rect = world_bounds
	camera.configure_grid(world_bounds.position, BuildGridClass.DEFAULT_CELL_SIZE, BuildGridClass.WORLD_COLUMNS * 2, BuildGridClass.WORLD_ROWS)
	# The even-sized grid's centre is the shared vertex of cells around (0,0).
	# 用 focus_world_position 锚定出生点：同时清零平移速度与缩放状态，保证无输入时绝不漂移。
	camera.focus_world_position(grid.world_origin)
	camera.set_zoom_level(1.0)
	grid.configure(camera, BuildGridClass.DEFAULT_CELL_SIZE)
	_set_grid_status("WORLD 300×300 · 1格=1m · 中心原点 (0,0) · 浏览模式")


## 工人系统骨架：开局与存档恢复共用；工人在此之后由对应流程生成或重建。
func _setup_worker_system() -> void:
	_road_traffic_tracker = RoadTrafficTrackerClass.new()
	_worker_manager = WorkerManagerClass.new()
	_worker_manager.name = "WorkerManager"
	add_child(_worker_manager)
	_worker_manager.configure(grid, _economy, _road_traffic_tracker, _road_network, self)
	_economy.kitchen_supply_needed.connect(_worker_manager.request_kitchen_supply)
	_worker_manager.assignments_changed.connect(_refresh_worksite_status_plates)
	_worker_manager.worker_cells_changed.connect(_sync_role_cell_highlights)
	# 脏检查节流：经济 tick 等高频变更只标脏，每 5 秒统一落盘一次。
	_save_timer = Timer.new()
	_save_timer.wait_time = 5.0
	_save_timer.timeout.connect(_save_world_if_dirty)
	add_child(_save_timer)
	_save_timer.start()


## 统一落盘入口：注册表脏标记是唯一的"需要写盘"判据。
func _save_world_if_dirty() -> void:
	if _registry == null:
		return
	_registry.save_if_dirty(save_path)


## 游戏状态（经济账本 + 建筑状态 + 工位/交通）作为元数据槽写入注册表文档，
## 与元素记录同事务落盘；存档恢复时按稳定 save_id 反查运行时 placement id。
func _persist_game_meta() -> Dictionary:
	var slot := _game_meta_slot()
	var buildings: Dictionary = {}
	var economy_state: Dictionary = _economy.export_state()
	for id_key in economy_state["buildings"]:
		var placement_id := int(id_key)
		if placement_id == _town_square_placement_id:
			continue
		var save_id := _building_save_id(placement_id)
		if save_id.is_empty():
			continue
		buildings[save_id] = economy_state["buildings"][id_key]
	var worksites: Dictionary = {}
	var worker_state: Dictionary = _worker_manager.export_state()
	for id_key in worker_state["worksites"]:
		var placement_id := int(id_key)
		var save_id := _building_save_id(placement_id)
		if save_id.is_empty():
			continue
		worksites[save_id] = worker_state["worksites"][id_key]
	var metadata := {
		"resources": economy_state["resources"],
		"tick_count": economy_state["tick_count"],
		"buildings": buildings,
		"worksites": worksites,
		"traffic": worker_state["traffic"],
		"town_square_save_id": _town_square_save_id,
	}
	if _registry.has_element(slot):
		return _registry.update(slot, {"metadata": metadata})
	return _registry.register({
		"id": slot,
		"scenario": SCENARIO_ID,
		"kind": "system",
		"metadata": metadata,
	})


func _game_meta_slot() -> String:
	return "main.system.game_state"


## 运行时 placement id → 稳定存档 id：从注册表反查，避免维护第二份映射表。
func _building_save_id(placement_id: int) -> String:
	for element in _registry.elements_by_kind("building", SCENARIO_ID):
		if int(element.get("metadata", {}).get("placement_id", -1)) == placement_id:
			return str(element["id"])
	return ""


## 经济与工位状态变化后的统一持久化钩子：由调用点在一次完整事务成功后触发。
func _mark_game_meta_dirty() -> void:
	_persist_game_meta()


## The opening square uses only required catalog assets: no placeholder may replace them.
func _setup_town_square() -> bool:
	if _assets["role"].size() < TOWN_SQUARE_WORKER_CELLS.size():
		push_error("main scene: town-square assets are incomplete")
		return false
	var definition: Dictionary = EconomyClass.BUILDING_CATALOG[TOWN_SQUARE_BUILDING_INDEX]
	var footprint := TOWN_SQUARE_FOOTPRINT
	var placement_id := grid.place(TOWN_SQUARE_ORIGIN, footprint, {
		"definition_index": TOWN_SQUARE_BUILDING_INDEX,
		"name": definition["name"],
		"cost": definition["cost"],
		"production": definition["production"],
		"starter": true,
	})
	if placement_id < 0 or not _economy.place_starter_building(placement_id, TOWN_SQUARE_BUILDING_INDEX)["ok"]:
		push_error("main scene: town-square registration failed")
		return false
	var sprite := _add_building(TOWN_SQUARE_TEXTURE, TOWN_SQUARE_ORIGIN, footprint)
	_town_square_placement_id = placement_id
	sprite.set_meta("placement_id", placement_id)
	_placed_buildings[placement_id] = sprite
	# 开局广场以稳定 id 持久登记：恢复时据它识别归属，不参与玩家建筑枚举。
	_town_square_save_id = "main.building.town_square"
	_register_world_element(_town_square_save_id, "building", TOWN_SQUARE_ORIGIN, grid.footprint_anchor(TOWN_SQUARE_ORIGIN, footprint), {
		"footprint": footprint,
		"asset_id": TOWN_SQUARE_TEXTURE.resource_path,
		"metadata": {"name": definition["name"], "definition_index": TOWN_SQUARE_BUILDING_INDEX, "placement_id": placement_id},
	})
	for index in TOWN_SQUARE_WORKER_CELLS.size():
		var plaza_cell: Vector2i = TOWN_SQUARE_WORKER_CELLS[index]
		_spawn_worker("worker-%d" % (index + 1), index, plaza_cell)
	hud.bind_worker_manager(_worker_manager)
	_sync_role_cell_highlights(_worker_manager.get_highlight_cells())
	return true


## 生成一名工人精灵并登记到 WorkerManager；开局与存档恢复共用同一入口。
func _spawn_worker(worker_id: String, texture_index: int, cell: Vector2i) -> void:
	var worker_sprite := _add_role(_assets["role"][texture_index % _assets["role"].size()], grid.footprint_anchor(cell, Vector2i.ONE))
	worker_sprite.set_meta("worker_id", worker_id)
	_worker_manager.register_worker(worker_id, worker_sprite, cell)


## 存档驱动的世界恢复：数据是唯一权威，视觉节点全部按注册表记录重建。
## 顺序（core-building-loop 约定）：装饰恢复(调用方已完成) → 建筑占格+经济+视觉
## → 道路重建 → 工位/交通导入 → 工人重建。任务/运输状态不持久化，统一归为空闲。
func _restore_from_registry() -> bool:
	var meta_element: Dictionary = _registry.get_element(_game_meta_slot())
	var game_meta: Dictionary = meta_element.get("metadata", {})
	_town_square_save_id = str(game_meta.get("town_square_save_id", "main.building.town_square"))
	# 1) 建筑：稳定 save_id 排序保证确定性；place_with_id 还原原 placement id。
	var building_elements: Array = _registry.elements_by_kind("building", SCENARIO_ID)
	building_elements.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))
	var saved_buildings: Dictionary = game_meta.get("buildings", {})
	var economy_buildings: Dictionary = {}
	for element in building_elements:
		var cell_data: Array = element["cell"]
		var origin := Vector2i(int(cell_data[0]), int(cell_data[1]))
		var footprint_data: Array = element.get("footprint", [1, 1])
		var footprint := Vector2i(int(footprint_data[0]), int(footprint_data[1]))
		var metadata: Dictionary = element.get("metadata", {})
		var definition_index := int(metadata.get("definition_index", -1))
		if definition_index < 0:
			continue
		var placement_id := int(metadata.get("placement_id", -1))
		var definition: Dictionary = EconomyClass.BUILDING_CATALOG[definition_index]
		var placed_id := grid.place_with_id(placement_id, origin, footprint, {
			"definition_index": definition_index,
			"name": definition["name"],
			"cost": definition["cost"],
			"production": definition["production"],
			"starter": str(element["id"]) == _town_square_save_id,
		})
		if placed_id < 0:
			push_error("main scene: restore placement failed: %s" % element["id"])
			return false
		var texture := TOWN_SQUARE_TEXTURE if str(element["id"]) == _town_square_save_id else load(str(element.get("asset_id", ""))) as Texture2D
		if texture == null:
			push_error("main scene: restore building asset missing: %s" % element.get("asset_id", ""))
			return false
		var sprite := _add_building(texture, origin, footprint)
		sprite.set_meta("placement_id", placed_id)
		_placed_buildings[placed_id] = sprite
		if str(element["id"]) == _town_square_save_id:
			_town_square_placement_id = placed_id
		elif saved_buildings.has(str(element["id"])):
			economy_buildings[str(placed_id)] = saved_buildings[str(element["id"])]
	# 2) 经济整表导入：资源账本与建筑等级/库存一次性落地（开局广场不入 meta，补 starter 登记）。
	if not _economy.import_state({"resources": game_meta.get("resources", {}), "buildings": economy_buildings, "tick_count": game_meta.get("tick_count", 0)})["ok"]:
		push_error("main scene: economy restore failed")
		return false
	if _town_square_placement_id > 0 and _economy.get_building_snapshot(_town_square_placement_id).is_empty():
		_economy.place_starter_building(_town_square_placement_id, TOWN_SQUARE_BUILDING_INDEX)
	# 2.5) 版本兼容：存档里出现建筑元素但没有元数据槽（旧版存档）时，按等级 1 补齐登记。
	for element in building_elements:
		var save_id := str(element["id"])
		if save_id == _town_square_save_id or saved_buildings.has(save_id):
			continue
		var legacy_id := int(element.get("metadata", {}).get("placement_id", -1))
		var legacy_index := int(element.get("metadata", {}).get("definition_index", -1))
		if legacy_id > 0 and legacy_index >= 0 and _economy.get_building_snapshot(legacy_id).is_empty():
			_economy.place_starter_building(legacy_id, legacy_index)
	# 3) 道路：逐格走 RoadNetwork.place_road，自动完成 autotile 邻接刷新。
	for element in _registry.elements_by_kind("road", SCENARIO_ID):
		var cell_data: Array = element["cell"]
		_road_network.place_road(Vector2i(int(cell_data[0]), int(cell_data[1])))
	# 4) 工位与交通候选：placement id 与落盘时一致，直接导入。
	var worksites: Dictionary = {}
	for save_id in game_meta.get("worksites", {}):
		var element := _find_building_element_by_save_id(save_id)
		if element.is_empty():
			continue
		var placement_id := int(element.get("metadata", {}).get("placement_id", -1))
		if placement_id > 0:
			worksites[str(placement_id)] = game_meta["worksites"][save_id]
	_worker_manager.import_state({"worksites": worksites, "traffic": game_meta.get("traffic", {})})
	# 4.5) 工位元数据只作冗余：存档里缺失时按生产目录从建筑几何重建。
	for placement_id in _placed_buildings:
		var placement := grid.get_placement(placement_id)
		var definition_index := int(placement.get("metadata", {}).get("definition_index", -1))
		if definition_index < 0:
			continue
		var catalog: Dictionary = EconomyClass.BUILDING_CATALOG[definition_index]
		if int(catalog["required_workers"]) <= 0 or (catalog["production"] as Dictionary).is_empty():
			continue
		if worksites.has(str(placement_id)):
			continue
		var entry_cell: Vector2i = placement["origin"] + placement["size"]
		if _worker_manager.is_walkable_cell(entry_cell):
			_worker_manager.add_worksite(placement_id, entry_cell, int(catalog["required_workers"]))
	# 5) 生产建筑补齐状态牌（与 _register_new_worksite 的视觉部分一致）。
	for placement_id in _placed_buildings:
		var building := _economy.get_building_snapshot(placement_id)
		if int(building.get("required_workers", 0)) <= 0 or (building.get("output_per_second", {}) as Dictionary).is_empty():
			continue
		var sprite: Sprite2D = _placed_buildings[placement_id]
		var plate := WorksiteStatusPlateClass.new()
		building_layer.add_child(plate)
		plate.configure(sprite, _economy, placement_id)
		_worksite_status_plates[placement_id] = plate
	# 6) 工人：按稳定 worker_id 重建在各自 plaza_cell，任务状态归为空闲。
	var worker_elements: Array = _registry.elements_by_kind("worker", SCENARIO_ID)
	worker_elements.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))
	var texture_index := 0
	for element in worker_elements:
		var cell_data: Array = element["cell"]
		_spawn_worker(str(element.get("metadata", {}).get("worker_id", element["id"].get_file())), texture_index, Vector2i(int(cell_data[0]), int(cell_data[1])))
		texture_index += 1
	hud.bind_worker_manager(_worker_manager)
	_sync_role_cell_highlights(_worker_manager.get_highlight_cells())
	_refresh_worksite_status_plates()
	return true


func _find_building_element_by_save_id(save_id: String) -> Dictionary:
	var element: Dictionary = _registry.get_element(save_id)
	if element.is_empty() or element.get("kind", "") != "building":
		return {}
	return element


func _sync_role_cell_highlights(cells: Array) -> void:
	grid.set_role_highlight_cells(cells)


## 世界实体登记入口：工人/道路事件接入注册表持久化；开局广场已在 _setup_town_square 内登记。
func _register_runtime_world_elements() -> void:
	_worker_manager.worker_cells_changed.connect(_sync_worker_registry_cells)
	_worker_manager.road_built.connect(_on_worker_road_built)
	_sync_worker_registry_cells(_worker_manager.get_highlight_cells())
	hud.bind_registry(_registry, SCENARIO_ID)


## 持久化元素统一登记：已存在则 update，避免每帧移动重复 register 失败。
func _register_world_element(id: String, kind: String, cell: Vector2i, world_position: Vector2, extra: Dictionary = {}) -> void:
	var element: Dictionary = {
		"id": id,
		"scenario": SCENARIO_ID,
		"kind": kind,
		"cell": cell,
		"world_position": world_position,
	}
	element.merge(extra, true)
	if _registry.has_element(id):
		_registry.update(id, element)
	else:
		_registry.register(element)


## 建筑元素登记。两种调用形态：
##   _register_building_element(placement_id, origin, footprint, name)         —— 旧式 transient id
##   _register_building_element(save_id, placement_id, origin, footprint, name) —— 持久化稳定 id
func _register_building_element(arg1, arg2, arg3, arg4, arg5 = "") -> void:
	var save_id := ""
	var placement_id: int
	var origin: Vector2i
	var footprint: Vector2i
	var building_name: String
	if arg1 is String:
		save_id = arg1
		placement_id = arg2
		origin = arg3
		footprint = arg4
		building_name = arg5
	else:
		placement_id = arg1
		origin = arg2
		footprint = arg3
		building_name = arg4
	var definition_index := int(_placement_definition_index(placement_id))
	# 稳定 save_id 为空时按注册表现有规模生成，保证跨会话不重复。
	if save_id.is_empty():
		save_id = "main.building.b%03d" % _next_building_save_index()
		_mark_game_meta_dirty()
		_save_world_if_dirty()
	_register_world_element(save_id, "building", origin, grid.footprint_anchor(origin, footprint), {
		"footprint": footprint,
		"asset_id": BUILDING_ASSET_PATHS[definition_index] if definition_index >= 0 and definition_index < PLAYER_BUILDING_COUNT else "",
		"metadata": {"name": building_name, "definition_index": definition_index, "placement_id": placement_id},
	})


func _placement_definition_index(placement_id: int) -> int:
	return int(grid.get_placement(placement_id).get("metadata", {}).get("definition_index", -1))


## 玩家建筑放置完成后的登记：save_id 取自注册表现有规模，保证跨会话稳定且不重复。
func _register_player_building(placement_id: int, origin: Vector2i, footprint: Vector2i, definition_index: int) -> String:
	var save_id := "main.building.b%03d" % _next_building_save_index()
	var asset_id: String = BUILDING_ASSET_PATHS[definition_index] if definition_index >= 0 and definition_index < PLAYER_BUILDING_COUNT else ""
	var building_name := str(EconomyClass.BUILDING_CATALOG[definition_index]["name"]) if definition_index >= 0 else "建筑"
	_register_world_element(save_id, "building", origin, grid.footprint_anchor(origin, footprint), {
		"footprint": footprint,
		"asset_id": asset_id,
		"metadata": {"name": building_name, "definition_index": definition_index, "placement_id": placement_id},
	})
	return save_id


func _next_building_save_index() -> int:
	var highest := 0
	for element in _registry.elements_by_kind("building", SCENARIO_ID):
		var id_text := str(element["id"])
		if id_text.begins_with("main.building.b"):
			highest = maxi(highest, int(id_text.trim_prefix("main.building.b")))
	return highest + 1


## 工人格变化 → 按索引对齐 role_<index> 小地图条目（transient，数量随 WorkerManager 变动）；
## 同时把落盘的 worker 元素同步到当前格，保持存档里的位置最新。
func _sync_worker_registry_cells(cells: Array) -> void:
	for index in cells.size():
		var cell: Vector2i = cells[index]
		_register_world_element("role_%d" % index, "role", cell, grid.cell_to_world_center(cell), {"transient": true})
	for index in range(cells.size(), _registered_role_count):
		_registry.remove("role_%d" % index)
	_registered_role_count = cells.size()
	for element in _registry.elements_by_kind("worker", SCENARIO_ID):
		_sync_persisted_worker_cell(str(element.get("metadata", {}).get("worker_id", "")))


func _sync_persisted_worker_cell(worker_id: String) -> void:
	var snapshot := _worker_manager.get_worker_snapshot(worker_id)
	if snapshot.is_empty():
		return
	var cell: Vector2i = snapshot["cell"]
	_register_world_element("main.worker.%s" % worker_id, "worker", cell, grid.cell_to_world_center(cell), {
		"metadata": {"worker_id": worker_id},
	})


func _on_worker_road_built(cell: Vector2i) -> void:
	_register_world_element("main.road.%d_%d" % [cell.x, cell.y], "road", cell, grid.cell_to_world_center(cell))
	# 自动修路即时落盘：道路一旦落成即以注册表为唯一权威。
	_save_world_if_dirty()


## Production buildings use one deterministic exterior entry: the first cell beyond their lower-right corner.
func _register_new_worksite(placement_id: int, origin: Vector2i, footprint: Vector2i, definition_index: int) -> void:
	var catalog: Dictionary = EconomyClass.BUILDING_CATALOG[definition_index]
	var production: Dictionary = catalog["production"]
	# Worksites are defined by their staffed production recipe, not their palette category.
	if int(catalog["required_workers"]) <= 0 or production.is_empty():
		_worker_manager.refresh_assignments()
		return
	var entry_cell := origin + footprint
	if not _worker_manager.is_walkable_cell(entry_cell):
		_worker_manager.refresh_assignments()
		return
	var required_workers: int = catalog["required_workers"]
	_worker_manager.add_worksite(placement_id, entry_cell, required_workers)
	var sprite: Sprite2D = _placed_buildings.get(placement_id)
	if is_instance_valid(sprite):
		var plate := WorksiteStatusPlateClass.new()
		building_layer.add_child(plate)
		plate.configure(sprite, _economy, placement_id)
		_worksite_status_plates[placement_id] = plate


func _remove_worksite(placement_id: int) -> void:
	_worker_manager.remove_worksite(placement_id)
	var plate: Node2D = _worksite_status_plates.get(placement_id)
	if is_instance_valid(plate):
		plate.queue_free()
	_worksite_status_plates.erase(placement_id)


func _refresh_worksite_status_plates() -> void:
	for placement_id in _worksite_status_plates:
		var plate = _worksite_status_plates[placement_id]
		if is_instance_valid(plate):
			plate.set_selected(placement_id == _selected_placed_id)
			plate.refresh()


func _sync_worksite_status_selection() -> void:
	for placement_id in _worksite_status_plates:
		var plate = _worksite_status_plates[placement_id]
		if is_instance_valid(plate):
			plate.set_selected(placement_id == _selected_placed_id)


func get_worksite_status_plate(placement_id: int) -> Node2D:
	return _worksite_status_plates.get(placement_id)


func _load_or_generate_decorations() -> bool:
	var load_result: Dictionary = _registry.load(save_path)
	if not load_result["ok"]:
		push_error("main scene: unable to load world registry: %s" % load_result["reason"])
		return false
	if load_result["loaded"] and _saved_elements_are_valid():
		_restore_decorations()
		if _ensure_fruit_tree_states() or _ensure_resource_node_states():
			_registry.save_if_dirty(save_path)
		return true
	if load_result["loaded"]:
		_registry.clear()
	_generate_decorations()
	var save_result: Dictionary = _registry.save(save_path)
	if not save_result["ok"]:
		push_error("main scene: unable to save generated world: %s" % save_result["reason"])
	return false


## 存档有效性：装饰约束保持原判据；其余 kind（building/road/worker/system）只校验基本字段，
## 由恢复流程自行跳过损坏条目，避免一条旧记录否决整份存档。
func _saved_elements_are_valid() -> bool:
	var decoration_count := 0
	for element in _registry.snapshot():
		if element.get("scenario", "") != SCENARIO_ID:
			return false
		var kind: String = element.get("kind", "")
		if kind != "decoration":
			continue
		decoration_count += 1
		if decoration_count > get_decoration_target_count():
			return false
		var cell_data: Array = element.get("cell", [])
		if cell_data.size() != 2:
			return false
		var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
		if not is_valid_decoration_cell(cell):
			return false
		var display_kind: String = element.get("metadata", {}).get("display_kind", "")
		var asset_id: String = element.get("asset_id", "")
		if not DECORATION_ASSETS.has(display_kind) or not DECORATION_ASSETS[display_kind].has(asset_id):
			return false
	return true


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
		push_error("main scene: valid land cannot satisfy decoration target")


func _register_decoration(index: int, kind: String, asset_id: String, cell: Vector2i) -> void:
	var result: Dictionary = _registry.register({
		"id": "main.decoration.%03d" % (index + 1),
		"scenario": SCENARIO_ID,
		"kind": "decoration",
		"cell": cell,
		"world_position": grid.footprint_anchor(cell, Vector2i.ONE),
		"asset_id": asset_id,
		"metadata": {
			"display_kind": kind,
			"footprint": "none",
			"generated": true,
			"crop_remaining": FRUIT_CROP_PER_TREE if kind == "tree" else 0,
			"resource_key": _resource_key_for_decoration("main.decoration.%03d" % (index + 1), kind),
			"resource_remaining": GENERIC_RESOURCE_PER_NODE,
			"gather_marked": false,
		},
	})
	if not result["ok"]:
		push_error("main scene: decoration registration failed: %s" % result["reason"])
		return
	_add_registered_decoration(result["element"]["id"], kind, asset_id, cell)


func _restore_decorations() -> void:
	for element in _registry.snapshot():
		if element["scenario"] != SCENARIO_ID or element["kind"] != "decoration":
			continue
		var cell_data: Array = element["cell"]
		var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
		var kind: String = element.get("metadata", {}).get("display_kind", "grass")
		_add_registered_decoration(element["id"], kind, element["asset_id"], cell)


func _add_registered_decoration(element_id: String, kind: String, asset_id: String, cell: Vector2i) -> void:
	var sprite := _add_decoration(load(asset_id) as Texture2D, grid.footprint_anchor(cell, Vector2i.ONE))
	sprite.set_meta("registry_id", element_id)
	sprite.set_meta("display_kind", kind)
	sprite.set_meta("grid_cell", cell)
	sprite.set_meta("inspection", _decoration_inspection_snapshot(element_id, sprite.texture, cell))


## Tree crop is a persisted world resource. Existing saves acquire the first harvest
## stock once, while already depleted trees retain their explicit zero.
func _ensure_fruit_tree_states() -> bool:
	var changed := false
	for element in get_decoration_snapshot():
		var metadata: Dictionary = element.get("metadata", {})
		if metadata.get("display_kind", "") != "tree" or metadata.has("crop_remaining"):
			continue
		metadata["crop_remaining"] = FRUIT_CROP_PER_TREE
		_registry.update(element["id"], {"metadata": metadata})
		changed = true
	return changed


## Existing saves receive deterministic generic resource metadata without touching fruit crop stock.
func _ensure_resource_node_states() -> bool:
	var changed := false
	for element in get_decoration_snapshot():
		var metadata: Dictionary = element.get("metadata", {}).duplicate()
		var kind: String = metadata.get("display_kind", "")
		var resource_key := _resource_key_for_decoration(str(element["id"]), kind)
		if resource_key.is_empty():
			continue
		var element_changed := false
		if not metadata.has("resource_key"):
			metadata["resource_key"] = resource_key
			element_changed = true
		if not metadata.has("resource_remaining"):
			metadata["resource_remaining"] = GENERIC_RESOURCE_PER_NODE
			element_changed = true
		if not metadata.has("gather_marked"):
			metadata["gather_marked"] = false
			element_changed = true
		if element_changed:
			_registry.update(element["id"], {"metadata": metadata})
			changed = true
	return changed


func _resource_key_for_decoration(element_id: String, kind: String) -> String:
	if kind == "tree":
		return "wood"
	if kind == "grass":
		return "food"
	if kind == "stone":
		var suffix := element_id.get_slice(".", -1)
		var index := maxi(int(suffix) - 1, 0)
		return STONE_RESOURCE_KEYS[index % STONE_RESOURCE_KEYS.size()]
	return ""


## Discrete worker task lookup. The worker manager calls this only when a mark is made or a task ends.
func find_nearest_marked_resource(origin: Vector2i, excluded_resource_ids: Dictionary = {}) -> Dictionary:
	var nearest := {}
	var nearest_distance := 1 << 30
	for element in get_decoration_snapshot():
		var metadata: Dictionary = element.get("metadata", {})
		if excluded_resource_ids.has(element["id"]) or not metadata.get("gather_marked", false) or int(metadata.get("resource_remaining", 0)) <= 0:
			continue
		var resource_key := str(metadata.get("resource_key", ""))
		if not EconomyClass.RESOURCE_NAMES.has(resource_key):
			continue
		var cell_data: Array = element["cell"]
		var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
		var distance := absi(cell.x - origin.x) + absi(cell.y - origin.y)
		if distance < nearest_distance or (distance == nearest_distance and (nearest.is_empty() or str(element["id"]) < str(nearest["id"]))):
			nearest = {"id": element["id"], "cell": cell, "resource_key": resource_key}
			nearest_distance = distance
	return nearest


## Generic source stock is independent from fruit crop stock and must persist before cargo changes hands.
func harvest_marked_resource(element_id: String, capacity: int) -> Dictionary:
	for element in get_decoration_snapshot():
		if element["id"] != element_id:
			continue
		var original_metadata: Dictionary = element.get("metadata", {}).duplicate()
		var metadata := original_metadata.duplicate()
		var resource_key := str(metadata.get("resource_key", ""))
		var remaining := int(metadata.get("resource_remaining", 0))
		if not metadata.get("gather_marked", false) or remaining <= 0 or capacity <= 0 or not EconomyClass.RESOURCE_NAMES.has(resource_key):
			return {"ok": false, "amount": 0}
		var amount := mini(remaining, capacity)
		metadata["resource_remaining"] = remaining - amount
		var update: Dictionary = _registry.update(element_id, {"metadata": metadata})
		if not update["ok"] or not _registry.save_if_dirty(save_path)["ok"]:
			_registry.update(element_id, {"metadata": original_metadata})
			return {"ok": false, "amount": 0}
		if element_id == _selected_resource_element_id:
			_refresh_selected_resource_inspection()
		return {"ok": true, "amount": amount, "resource_key": resource_key, "remaining": remaining - amount}
	return {"ok": false, "amount": 0}


func toggle_resource_collection(element_id: String) -> bool:
	return _set_gather_mark(element_id, true, true)


## 库存低于下限 → 自动标记该类型的未认领资源点；回到上限 → 取消自动标记并中止对应采集。
## 手动标记（auto=false）不受上限取消影响。带源标志的写入共用同一事务与持久化。
func _apply_auto_gather(snapshot: Dictionary) -> void:
	var marks_changed := false
	for resource_key in EconomyClass.RESOURCE_NAMES:
		var stock := int(snapshot.get(resource_key, 0))
		if _auto_gather_keys.get(resource_key, false):
			if stock >= AUTO_GATHER_HIGH_STOCK:
				_auto_gather_keys.erase(resource_key)
				marks_changed = _unmark_auto_gathered(resource_key) or marks_changed
		elif stock < AUTO_GATHER_LOW_STOCK:
			_auto_gather_keys[resource_key] = true
			marks_changed = _mark_available_resources(resource_key) or marks_changed
	if marks_changed:
		_registry.save_if_dirty(save_path)
		_worker_manager.assign_marked_resource_tasks()


func _mark_available_resources(resource_key: String) -> bool:
	var changed := false
	for element in get_decoration_snapshot():
		var metadata: Dictionary = element.get("metadata", {})
		if str(metadata.get("resource_key", "")) != resource_key or int(metadata.get("resource_remaining", 0)) <= 0:
			continue
		changed = _set_gather_mark(str(element["id"]), true, false) or changed
	return changed


func _unmark_auto_gathered(resource_key: String) -> bool:
	var changed := false
	for element in get_decoration_snapshot():
		var metadata: Dictionary = element.get("metadata", {})
		if str(metadata.get("resource_key", "")) != resource_key or not metadata.get("gather_marked", false) or not metadata.get("gather_mark_auto", false):
			continue
		if _set_gather_mark(str(element["id"]), false, false):
			_worker_manager.cancel_marked_resource_task(str(element["id"]))
			changed = true
	return changed


## 写入 gather_marked/gather_mark_auto 并落注册表；未真正改动时返回 false 且不触发持久化。
func _set_gather_mark(element_id: String, marked: bool, manual: bool) -> bool:
	for element in get_decoration_snapshot():
		if element["id"] != element_id:
			continue
		var metadata: Dictionary = element.get("metadata", {}).duplicate()
		if not EconomyClass.RESOURCE_NAMES.has(str(metadata.get("resource_key", ""))) or int(metadata.get("resource_remaining", 0)) <= 0:
			return false
		var auto := bool(metadata.get("gather_mark_auto", false))
		if marked:
			if metadata.get("gather_marked", false):
				# 已标记不覆盖既有来源：手动标记优先，避免被自动标记降级。
				return false
			metadata["gather_marked"] = true
			metadata["gather_mark_auto"] = not manual
		else:
			if not metadata.get("gather_marked", false):
				return false
			metadata["gather_marked"] = false
			metadata["gather_mark_auto"] = false
		var update: Dictionary = _registry.update(element_id, {"metadata": metadata})
		if not update["ok"]:
			return false
		return true
	return false


## WorkerManager asks only on a discrete kitchen-shortage tick, never during frame updates.
func find_nearest_fruit_tree(origin: Vector2i, max_distance: int, excluded_tree_ids: Dictionary = {}) -> Dictionary:
	var nearest := {}
	var nearest_distance := max_distance + 1
	for element in get_decoration_snapshot():
		var metadata: Dictionary = element.get("metadata", {})
		if excluded_tree_ids.has(element["id"]) or metadata.get("display_kind", "") != "tree" or int(metadata.get("crop_remaining", 0)) <= 0:
			continue
		var cell_data: Array = element["cell"]
		var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
		var distance := absi(cell.x - origin.x) + absi(cell.y - origin.y)
		if distance > max_distance:
			continue
		if distance < nearest_distance or (distance == nearest_distance and (nearest.is_empty() or str(element["id"]) < str(nearest["id"]))):
			nearest = {"id": element["id"], "cell": cell, "remaining_crop": int(metadata["crop_remaining"])}
			nearest_distance = distance
	return nearest


func harvest_fruit_crop(element_id: String, capacity: int) -> Dictionary:
	for element in get_decoration_snapshot():
		if element["id"] != element_id:
			continue
		var metadata: Dictionary = element.get("metadata", {}).duplicate()
		if metadata.get("display_kind", "") != "tree":
			return {"ok": false, "amount": 0}
		var remaining: int = int(metadata.get("crop_remaining", 0))
		var amount := mini(remaining, capacity)
		if amount <= 0:
			return {"ok": false, "amount": 0}
		metadata["crop_remaining"] = remaining - amount
		var update: Dictionary = _registry.update(element_id, {"metadata": metadata})
		if not update["ok"] or not _registry.save_if_dirty(save_path)["ok"]:
			_registry.update(element_id, {"metadata": element.get("metadata", {})})
			return {"ok": false, "amount": 0}
		return {"ok": true, "amount": amount, "remaining_crop": remaining - amount}
	return {"ok": false, "amount": 0}


func return_fruit_crop(element_id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	for element in get_decoration_snapshot():
		if element["id"] != element_id:
			continue
		var original_metadata: Dictionary = element.get("metadata", {}).duplicate()
		var metadata: Dictionary = original_metadata.duplicate()
		metadata["crop_remaining"] = int(metadata.get("crop_remaining", 0)) + amount
		var update: Dictionary = _registry.update(element_id, {"metadata": metadata})
		if not update["ok"] or not _registry.save_if_dirty(save_path)["ok"]:
			_registry.update(element_id, {"metadata": original_metadata})
			return false
		return true
	return false


func _clear_decorations_in_footprint(origin: Vector2i, footprint: Vector2i) -> Dictionary:
	var harvested := {}
	var removed: Array = []
	for element in get_decoration_snapshot():
		var cell_data: Array = element["cell"]
		var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
		if cell.x < origin.x or cell.x >= origin.x + footprint.x or cell.y < origin.y or cell.y >= origin.y + footprint.y:
			continue
		var removal: Dictionary = _registry.remove(element["id"])
		if not removal["ok"]:
			continue
		removed.append(removal["element"])
		var yields: Dictionary = DECORATION_HARVEST_YIELDS[element["metadata"]["display_kind"]]
		for resource in yields:
			harvested[resource] = int(harvested.get(resource, 0)) + yields[resource]
	if not removed.is_empty():
		var save_result: Dictionary = _registry.save_if_dirty(save_path)
		if not save_result["ok"]:
			for element in removed:
				_registry.register(element)
			push_error("main scene: unable to save cleared decorations: %s" % save_result["reason"])
			return {"ok": false, "removed": [], "harvested": {}}
		var removed_ids := {}
		for element in removed:
			removed_ids[element["id"]] = true
		for child in decoration_layer.get_children():
			if child is Sprite2D and removed_ids.has(child.get_meta("registry_id", "")):
				child.queue_free()
	return {"ok": true, "removed": removed, "harvested": harvested}


func _setup_build_palette() -> void:
	if EconomyClass.BUILDING_CATALOG.size() != BUILDING_FOOTPRINTS.size() or BUILDING_ASSET_PATHS.size() != PLAYER_BUILDING_COUNT:
		push_error("main scene: building catalog, footprints and asset paths must stay aligned")
		return
	_building_choices.clear()
	for asset_path in BUILDING_ASSET_PATHS:
		var texture := load(asset_path) as Texture2D
		if texture == null:
			push_error("main scene: missing building asset: %s" % asset_path)
			return
		_building_choices.append(texture)
	_building_definitions.clear()
	for index in _building_choices.size():
		var catalog_entry: Dictionary = EconomyClass.BUILDING_CATALOG[index]
		_building_definitions.append({
			"definition_index": index,
			"name": catalog_entry["name"],
			"category": catalog_entry["category"],
			"size": BUILDING_FOOTPRINTS[index],
			"cost": catalog_entry["cost"],
			"production": catalog_entry["production"],
			"texture": _building_choices[index],
		})
	_rebuild_build_palette(_active_build_category)


## 分类仅筛选既有固定槽位内的内容；不改变 HUD 底图、尺寸或布局几何。
func _rebuild_build_palette(category: String) -> void:
	for child in item_bar.get_children():
		child.queue_free()
	_card_buttons.clear()
	item_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	for definition in _building_definitions:
		if definition["category"] != category:
			continue
		var definition_index: int = definition["definition_index"]
		var button := Button.new()
		# 卡片槽位与 HUD 侧 BUILD_CARD_SIZE（104×96）一致，几何只由 hud_controller.configure_build_card 掌管。
		button.custom_minimum_size = Vector2(104.0, 96.0)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.flat = true
		button.clip_contents = true
		button.tooltip_text = "%s · 占地 %d×%dm（1格=1m）· 成本 %s" % [definition["name"], definition["size"].x, definition["size"].y, _format_cost(definition["cost"])]
		_add_build_card_content(button, definition)
		button.set_meta("definition_index", definition_index)
		button.pressed.connect(_select_building.bind(definition_index))
		button.button_down.connect(_set_build_card_pressed.bind(button, true))
		button.button_up.connect(_set_build_card_pressed.bind(button, false))
		button.mouse_exited.connect(_set_build_card_pressed.bind(button, false))
		item_bar.add_child(button)
		_card_buttons.append(button)
	# 空分类（如暂未接入的装饰）给明确占位，不再呈现一条无提示的空白托盘。
	if _card_buttons.is_empty():
		var placeholder := Label.new()
		placeholder.text = "该分类暂无建筑"
		TownUiTheme.apply_label(placeholder, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_CENTER)
		placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		placeholder.custom_minimum_size = Vector2(240.0, 96.0)
		placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item_bar.add_child(placeholder)
	_lock_build_palette_geometry()


func _add_build_card_content(button: Button, definition: Dictionary) -> void:
	var content := MarginContainer.new()
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.add_theme_constant_override("margin_left", 3)
	content.add_theme_constant_override("margin_top", 2)
	content.add_theme_constant_override("margin_right", 3)
	content.add_theme_constant_override("margin_bottom", 2)
	content.clip_contents = true
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(content)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 0)
	stack.clip_contents = true
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(stack)
	var summary := Label.new()
	summary.custom_minimum_size = Vector2(0.0, 14.0)
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.text = definition["name"]
	TownUiTheme.apply_label(summary, TownUiTheme.FONT_CARD, TownUiTheme.TEXT_CARD, HORIZONTAL_ALIGNMENT_CENTER)
	summary.clip_text = true
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(summary)
	var image_center := CenterContainer.new()
	image_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	image_center.clip_contents = true
	image_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(image_center)
	var image := TextureRect.new()
	image.texture = definition["texture"]
	image.custom_minimum_size = Vector2(66.0, 42.0)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image_center.add_child(image)


func _set_build_card_pressed(button: Button, is_pressed: bool) -> void:
	# 按压只改变亮度，不改变控件几何，避免六槽点击层与固定底图错位。
	button.scale = Vector2.ONE
	button.modulate = Color(0.82, 0.82, 0.82, 1.0) if is_pressed else Color.WHITE


func _lock_build_palette_geometry() -> void:
	for button in _card_buttons:
		button.custom_minimum_size = Vector2(104.0, 96.0)
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.scale = Vector2.ONE


## Numeric shortcuts target the visible category list, never the old global catalog.
func _select_active_build_card(slot: int) -> void:
	if slot < 0 or slot >= _card_buttons.size():
		return
	_select_building(int(_card_buttons[slot].get_meta("definition_index")))


func _select_building(index: int) -> void:
	if index < 0 or index >= _building_choices.size():
		return
	_selected_index = index
	var definition: Dictionary = _building_definitions[_selected_index]
	preview.texture = _building_choices[_selected_index]
	preview.flip_h = false
	preview.flip_v = false
	var used_rect := preview.texture.get_image().get_used_rect()
	var transparent_bottom := float(preview.texture.get_height() - used_rect.end.y)
	preview.offset = Vector2(0.0, -preview.texture.get_height() * 0.5 + transparent_bottom)
	preview.scale = _scale_for_width(preview.texture, _building_projection_width(definition["size"]))
	preview.modulate = Color(1.0, 1.0, 1.0, 0.58)
	preview.visible = true
	_preview_enabled = true
	_set_card_selection(_selected_index)
	hint_label.text = "建造模式 · 左键放置 · H 镜像预览 · Q/Esc 取消"
	hud.clear_inspection()
	_update_grid_status()


func _exit_build_mode() -> void:
	if _moving_placement_id > 0:
		_restore_moving_building()
	camera.set_input_blocked(false)
	_preview_enabled = false
	preview.flip_h = false
	preview.flip_v = false
	preview.visible = false
	grid.set_preview(Vector2i.ZERO, Vector2i.ONE, false)
	_set_card_selection(-1)
	hint_label.text = "浏览模式 · 1格=1m · 中心原点 (0,0) · 点击下方建筑进入建造"
	hud.clear_inspection()
	hud.hide_construction_info()
	_set_grid_status("WORLD 300×300 · 1格=1m · 中心原点 (0,0) · 浏览模式")


func _place_selected(screen_position: Vector2) -> void:
	var definition: Dictionary = _building_definitions[_selected_index]
	var footprint: Vector2i = _moving_size if _moving_placement_id > 0 else definition["size"]
	# 落点以本次点击事件的坐标为准：_process 里的预览基于 get_mouse_position()，
	# 在注入点击（无前置 mouse move）或快速点击时会滞后一帧，导致建筑落到旧光标处。
	var origin := _placement_origin_for_screen(screen_position, footprint)
	grid.set_preview(origin, footprint, true)
	preview.position = _building_visible_bottom_anchor(preview.texture, origin, footprint, preview.scale)
	if not grid.is_preview_valid() or not grid.can_place(origin, footprint):
		_reject_placement("当前位置不可放置 · 请避开边界或已占用格")
		return
	if _moving_placement_id > 0:
		_complete_building_move(origin)
		return
	# 经济校验为纯函数：资源不足即拒绝放置，不产生任何状态变化。
	var afford: Dictionary = _economy.validate_affordability(definition["cost"])
	if not afford["ok"]:
		_reject_placement(afford["reason"])
		return
	var sprite := _add_building(definition["texture"], origin, footprint)
	var placement_id := grid.place(origin, footprint, {
		"definition_index": _selected_index,
		"name": definition["name"],
		"cost": definition["cost"],
		"production": definition["production"],
	})
	if placement_id < 0:
		sprite.queue_free()
		return
	# 占地锁定后由经济服务原子完成扣费与生产状态登记。
	var placement_result := _economy.place_building(placement_id, _selected_index)
	if not placement_result["ok"]:
		grid.remove_at(origin)
		sprite.queue_free()
		_reject_placement(placement_result["reason"])
		return
	# Decorative state must persist before this placement becomes visible or earns yield.
	var clear_result := _clear_decorations_in_footprint(origin, footprint)
	if not clear_result["ok"]:
		grid.remove_at(origin)
		_economy.rollback_placed_building(placement_id)
		sprite.queue_free()
		_reject_placement("装饰清理保存失败 · 本次放置已取消")
		return
	sprite.set_meta("placement_id", placement_id)
	_placed_buildings[placement_id] = sprite
	_register_building_element(placement_id, origin, footprint, definition["name"])
	_register_new_worksite(placement_id, origin, footprint, _selected_index)
	_selected_placed_id = placement_id
	var harvested: Dictionary = clear_result["harvested"]
	if not harvested.is_empty():
		_economy.refund(harvested)
		hint_label.text = "%s 已放置（%d×%d）· 扣费 %s · 收获 %s · 右键或 Delete 删除" % [definition["name"], footprint.x, footprint.y, _format_cost(definition["cost"]), _format_cost_delta(harvested, "+")]
		hud.append_log("%s 放置成功，%s；清理装饰并收获 %s" % [definition["name"], _format_cost_delta(definition["cost"], "-"), _format_cost_delta(harvested, "+")])
	else:
		hint_label.text = "%s 已放置（%d×%d）· 扣费 %s · 右键或 Delete 删除" % [definition["name"], footprint.x, footprint.y, _format_cost(definition["cost"])]
		hud.append_log("%s 放置成功，%s" % [definition["name"], _format_cost_delta(definition["cost"], "-")])
	hud.hide_construction_info()


## 放置被拒反馈：复用底部 Hint 控件，红色闪现 1.6 秒；同时写一条操作日志。
func _reject_placement(reason: String) -> void:
	hint_label.text = reason
	hint_label.add_theme_color_override("font_color", TownUiTheme.TEXT_DANGER)
	hud.append_log(reason)
	get_tree().create_timer(1.6).timeout.connect(_clear_reject_flash)


func _clear_reject_flash() -> void:
	hint_label.remove_theme_color_override("font_color")


func _format_cost(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for resource in cost:
		parts.append("%s %d" % [EconomyClass.RESOURCE_NAMES[resource], cost[resource]])
	return " · ".join(parts)


## 卡片上的紧凑成本写法（如 木260 / 木500 煤100），资源名取 RESOURCE_NAMES 首字。
func _format_cost_short(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for resource in cost:
		parts.append("%s%d" % [EconomyClass.RESOURCE_NAMES[resource].left(1), cost[resource]])
	return " ".join(parts)


func _set_card_selection(selected_index: int) -> void:
	for button in _card_buttons:
		button.set_pressed_no_signal(int(button.get_meta("definition_index", -1)) == selected_index)


## 操作日志用的带符号成本写法（如 -260 木材 / +130 木材）。
func _format_cost_delta(cost: Dictionary, sign: String) -> String:
	var parts: Array[String] = []
	for resource in cost:
		parts.append("%s%d %s" % [sign, cost[resource], EconomyClass.RESOURCE_NAMES[resource]])
	return " ".join(parts)


## 资源快照变化时刷新建筑卡：成本超过存量的卡片整体置灰，恢复后立即还原。
## 可用性统一走 economy 的纯校验（单一数据源），快照参数仅作触发时机。
func _refresh_card_affordability(_snapshot: Dictionary) -> void:
	for button in _card_buttons:
		var definition_index: int = int(button.get_meta("definition_index", -1))
		var affordable: bool = _economy.validate_affordability(_building_definitions[definition_index]["cost"])["ok"]
		button.modulate = Color.WHITE if affordable else Color(0.45, 0.45, 0.45, 0.75)


func _on_resources_changed(snapshot: Dictionary) -> void:
	_apply_auto_gather(snapshot)
	_refresh_card_affordability(snapshot)
	if _selected_placed_id > 0 and not _economy.get_building_snapshot(_selected_placed_id).is_empty():
		_sync_building_detail()


func _add_item(parent: Node2D, texture: Texture2D, foot_position: Vector2, display_scale: Vector2 = Vector2.ONE) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.position = foot_position
	# Offset visually shifts the sprite so its lowest non-transparent pixel touches foot_position
	var used_rect := texture.get_image().get_used_rect()
	var transparent_bottom := float(texture.get_height() - used_rect.end.y)
	sprite.offset = Vector2(0.0, -texture.get_height() * 0.5 + transparent_bottom)
	sprite.scale = display_scale
	parent.add_child(sprite)
	MapItemClickFeedbackClass.prepare(sprite)
	return sprite


func _add_building(texture: Texture2D, origin: Vector2i, footprint: Vector2i) -> Sprite2D:
	var display_scale := _scale_for_width(texture, _building_projection_width(footprint))
	return _add_item(building_layer, texture, _building_visible_bottom_anchor(texture, origin, footprint, display_scale), display_scale)


func _add_decoration(texture: Texture2D, foot_position: Vector2) -> Sprite2D:
	var sprite := _add_item(decoration_layer, texture, foot_position, _scale_for_width(texture, DECORATION_CROWN_METERS * RENDER_PIXELS_PER_METER / METERS_PER_CELL))
	sprite.set_meta("inspection", _display_inspection_snapshot(texture, "装饰", foot_position))
	return sprite


func _add_role(texture: Texture2D, foot_position: Vector2) -> Sprite2D:
	var display_scale := _scale_for_height(texture, ROLE_HEIGHT_METERS * RENDER_PIXELS_PER_METER / METERS_PER_CELL)
	var sprite := _add_item(role_layer, texture, foot_position, display_scale)
	sprite.set_meta("inspection", _display_inspection_snapshot(texture, "角色", foot_position))
	return sprite


## 角色/装饰详情快照：名称派生自贴图文件名（如 item-003），属性只放真实数据（落点格子）。
func _display_inspection_snapshot(texture: Texture2D, category: String, foot_position: Vector2) -> Dictionary:
	var cell := grid.world_to_cell(foot_position)
	return {
		"name": texture.resource_path.get_file().get_basename(),
		"category": category,
		"texture": texture,
		"rows": [["位置", "%d, %d" % [cell.x, cell.y]]],
	}


func _building_projection_width(footprint: Vector2i) -> float:
	# An isometric footprint spans (width + depth) half-diamond widths on screen.
	return (footprint.x + footprint.y) * METERS_PER_CELL * RENDER_PIXELS_PER_METER


func _scale_for_width(texture: Texture2D, display_width: float, use_texture_width: bool = true) -> Vector2:
	var source_width := texture.get_width() if use_texture_width else mini(texture.get_width(), texture.get_height())
	return Vector2.ONE * display_width / maxf(float(source_width), 1.0)


func _building_visible_bottom_anchor(texture: Texture2D, origin: Vector2i, footprint: Vector2i, display_scale: Vector2) -> Vector2:
	# Keep the footprint authoritative while ignoring any transparent source-art padding below it.
	var used_rect := texture.get_image().get_used_rect()
	var transparent_bottom := texture.get_height() - used_rect.end.y
	return grid.footprint_anchor(origin, footprint) + Vector2.DOWN * transparent_bottom * display_scale.y


## The construction HUD lives in canvas space, so project the sprite's visible top through Camera2D.
func _preview_visible_top_screen_position() -> Vector2:
	var texture_size := Vector2(preview.texture.get_size())
	var used_rect := preview.texture.get_image().get_used_rect()
	var texture_origin := -texture_size * 0.5 if preview.centered else Vector2.ZERO
	var visible_top := texture_origin + preview.offset + Vector2(
		float(used_rect.position.x) + float(used_rect.size.x) * 0.5,
		float(used_rect.position.y),
	)
	return camera.world_to_screen(preview.to_global(visible_top))


func _refresh_preview_construction_info() -> void:
	var footprint: Vector2i = _moving_size if _moving_placement_id > 0 else _building_definitions[_selected_index]["size"]
	var definition: Dictionary = _building_definitions[_selected_index]
	hud.show_construction_info(
		str(definition["name"]),
		_format_cost(definition["cost"]),
		footprint,
		grid.is_preview_valid(),
		_preview_visible_top_screen_position(),
	)


func _scale_for_height(texture: Texture2D, display_height: float) -> Vector2:
	return Vector2.ONE * display_height / maxf(float(texture.get_height()), 1.0)


## Stable bridge for HUD controls. Action names stay English so UI art/localization
## can change without altering gameplay behavior; Chinese aliases are accepted too.
func handle_ui_action(action: String, payload: Dictionary = {}) -> void:
	var key := action.strip_edges().to_lower()
	match key:
		"tab_base", "base", "basic", "基础", "tab_buildings", "building", "buildings", "建筑":
			_activate_ui_tab("基础", payload)
		"tab_production", "production", "生产":
			_activate_ui_tab("生产", payload)
		"tab_storage", "storage", "存储":
			_activate_ui_tab("存储", payload)
		"tab_trade", "trade", "贸易":
			_activate_ui_tab("贸易", payload)
		"tab_decoration", "decoration", "decorations", "装饰":
			_activate_ui_tab("装饰", payload)
		"detail_upgrade", "upgrade", "升级":
			_upgrade_selected_building()
		"detail_move", "move", "移动":
			_begin_selected_building_move()
		"detail_delete", "delete", "删除":
			if _selected_placed_id > 0:
				_remove_placed_building(_selected_placed_id)
			else:
				_show_ui_feedback("请先选择一个已放置建筑")
		"detail_select_production":
			_select_building_production(str(payload.get("production_id", "")))
		"detail_collect", "collect", "采集":
			if _selected_resource_element_id.is_empty() or not toggle_resource_collection(_selected_resource_element_id):
				_show_ui_feedback("请先选择可采集的资源点")
			else:
				_refresh_selected_resource_inspection()
				_show_ui_feedback("资源点已标记，空闲工人将前往采集")
		"map_center", "map_home", "地图中心":
			_focus_camera_cell(Vector2i.ZERO)
		"map_focus", "map_goto", "地图定位":
			_focus_camera_cell(_payload_to_cell(payload))
		"select_placement":
			_select_placement_from_payload(payload)
		_:
			_show_ui_feedback("未识别的 HUD 操作：%s" % action)


## Compatibility alias for HUD implementations that use the longer callback name.
func handle_hud_action(action: String, payload: Dictionary = {}) -> void:
	handle_ui_action(action, payload)


func _activate_ui_tab(tab_name: String, payload: Dictionary) -> void:
	if tab_name == "基础" or tab_name == "生产" or tab_name == "存储" or tab_name == "贸易" or tab_name == "装饰":
		if _moving_placement_id > 0:
			_restore_moving_building()
		_active_build_category = tab_name
		_rebuild_build_palette(_active_build_category)
		hud.call("select_build_tab", tab_name)
		var requested_index := int(payload.get("building_index", payload.get("index", _first_building_index_for_category(tab_name))))
		if requested_index < 0 or requested_index >= _building_definitions.size() or _building_definitions[requested_index]["category"] != tab_name:
			requested_index = _first_building_index_for_category(tab_name)
		if requested_index >= 0:
			_select_building(requested_index)
		else:
			# An empty category must not retain the previous category's placement preview.
			_preview_enabled = false
			preview.visible = false
			grid.set_preview(Vector2i.ZERO, Vector2i.ONE, false)
			_set_card_selection(-1)
			hud.hide_construction_info()
		return
	_exit_build_mode()
	hint_label.text = "%s 页签已打开 · 建筑占地、道路和世界数据仍使用同一 300×300 网格" % tab_name


func _first_building_index_for_category(category: String) -> int:
	for definition in _building_definitions:
		if definition["category"] == category:
			return int(definition["definition_index"])
	return -1


func _select_placement_from_payload(payload: Dictionary) -> void:
	var placement_id := int(payload.get("placement_id", payload.get("id", -1)))
	if grid.get_placement(placement_id).is_empty() or not _placed_buildings.has(placement_id):
		_show_ui_feedback("该建筑已不存在或不可选择")
		return
	_selected_placed_id = placement_id
	hint_label.text = "建筑详情 · 可升级、移动或删除"


func _upgrade_selected_building() -> void:
	if _selected_placed_id <= 0:
		_show_ui_feedback("请先选择一个已放置建筑")
		return
	if _selected_placed_id == _town_square_placement_id:
		_show_ui_feedback("主广场不可升级")
		return
	var placement := grid.get_placement(_selected_placed_id)
	if placement.is_empty():
		_show_ui_feedback("该建筑已不存在")
		return
	var upgrade_result := _economy.upgrade_building(_selected_placed_id)
	if not upgrade_result["ok"]:
		_reject_placement(upgrade_result["reason"])
		return
	var building: Dictionary = upgrade_result["building"]
	var cost: Dictionary = upgrade_result["cost"]
	var building_name: String = placement.get("metadata", {}).get("name", "建筑")
	_show_ui_feedback("%s 已升级至等级 %d" % [building_name, building["level"]])
	hud.append_log("%s 升级至 %d 级，%s" % [building_name, building["level"], _format_cost_delta(cost, "-")])
	_worker_manager.refresh_assignments()
	_refresh_worksite_status_plates()
	_sync_building_detail()
	_mark_game_meta_dirty()
	_save_world_if_dirty()


## The inspection panel emits only a recipe id; Economy validates and owns the state change.
func _select_building_production(production_id: String) -> void:
	if _selected_placed_id <= 0:
		_show_ui_feedback("请先选择一个生产建筑")
		return
	var result := _economy.select_production_option(_selected_placed_id, production_id)
	if not result["ok"]:
		_show_ui_feedback(str(result["reason"]))
		return
	_show_ui_feedback("已切换为 %s" % _format_per_second(result["building"].get("output_per_second", {})))
	_refresh_worksite_status_plates()
	_sync_building_detail()
	_mark_game_meta_dirty()
	_save_world_if_dirty()


## 选中变化时刷新唯一检视面板：等级、产出和升级成本只读自经济服务快照。
func _sync_building_detail() -> void:
	var placement := grid.get_placement(_selected_placed_id) if _selected_placed_id > 0 else {}
	if placement.is_empty() or not _placed_buildings.has(_selected_placed_id):
		hud.clear_inspection()
		return
	var building := _economy.get_building_snapshot(_selected_placed_id)
	if building.is_empty():
		hud.clear_inspection()
		return
	hud.show_inspection(_building_inspection_snapshot(placement))


func _begin_selected_building_move() -> void:
	if _selected_placed_id <= 0:
		_show_ui_feedback("请先选择一个已放置建筑")
		return
	if _selected_placed_id == _town_square_placement_id:
		_show_ui_feedback("主广场不可移动")
		return
	var placement := grid.get_placement(_selected_placed_id)
	var sprite: Sprite2D = _placed_buildings.get(_selected_placed_id)
	if placement.is_empty() or not is_instance_valid(sprite):
		_show_ui_feedback("该建筑已不存在")
		return
	_moving_placement_id = _selected_placed_id
	_moving_origin = placement["origin"]
	_moving_size = placement["size"]
	_moving_metadata = placement.get("metadata", {}).duplicate(true)
	_moving_sprite = sprite
	_remove_worksite(_moving_placement_id)
	grid.remove_at(_moving_origin)
	_placed_buildings.erase(_moving_placement_id)
	_selected_placed_id = -1
	hud.clear_inspection()
	_moving_sprite.visible = false
	var definition_index := clampi(int(_moving_metadata.get("definition_index", _selected_index)), 0, _building_choices.size() - 1)
	_selected_index = definition_index
	preview.texture = _moving_sprite.texture
	preview.flip_h = false
	preview.flip_v = false
	var used_rect := preview.texture.get_image().get_used_rect()
	var transparent_bottom := float(preview.texture.get_height() - used_rect.end.y)
	preview.offset = Vector2(0.0, -preview.texture.get_height() * 0.5 + transparent_bottom)
	preview.scale = _scale_for_width(preview.texture, _building_projection_width(_moving_size))
	preview.visible = true
	_preview_enabled = true
	grid.set_preview(_moving_origin, _moving_size, true)
	preview.position = _building_visible_bottom_anchor(preview.texture, _moving_origin, _moving_size, preview.scale)
	_show_ui_feedback("移动模式 · 左键确认新位置 · Esc 取消并还原")


func _complete_building_move(origin: Vector2i) -> void:
	if not grid.can_place(origin, _moving_size):
		_show_ui_feedback("该位置不可移动，请避开占用格")
		return
	var new_id := grid.place(origin, _moving_size, _moving_metadata)
	if new_id < 0:
		_show_ui_feedback("移动失败，原建筑仍可取消还原")
		return
	var move_result := _economy.move_building(_moving_placement_id, new_id)
	if not move_result["ok"]:
		grid.remove_at(origin)
		_show_ui_feedback("移动失败，原建筑仍可取消还原")
		return
	_moving_sprite.position = _building_visible_bottom_anchor(_moving_sprite.texture, origin, _moving_size, _moving_sprite.scale)
	_moving_sprite.visible = true
	_moving_sprite.set_meta("placement_id", new_id)
	_placed_buildings[new_id] = _moving_sprite
	# 移动产生新 placement id：注册表条目保留稳定 save_id，仅更新坐标与 placement_id。
	var moved_save_id := _building_save_id(_moving_placement_id)
	if not moved_save_id.is_empty():
		_register_building_element(moved_save_id, new_id, origin, _moving_size, str(_moving_metadata.get("name", "建筑")))
	_register_new_worksite(new_id, origin, _moving_size, int(_moving_metadata.get("definition_index", 0)))
	_selected_placed_id = new_id
	_moving_placement_id = -1
	_moving_sprite = null
	_moving_metadata.clear()
	_mark_game_meta_dirty()
	_save_world_if_dirty()
	hint_label.text = "建筑已移动 · 新占地已锁定 · 右键或 Delete 删除"
	hud.hide_construction_info()


func _restore_moving_building() -> void:
	if _moving_placement_id <= 0 or not is_instance_valid(_moving_sprite):
		return
	var restored_id := grid.place(_moving_origin, _moving_size, _moving_metadata)
	if restored_id < 0:
		push_error("main scene: failed to restore a cancelled building move")
		return
	var move_result := _economy.move_building(_moving_placement_id, restored_id)
	if not move_result["ok"]:
		grid.remove_at(_moving_origin)
		push_error("main scene: failed to restore building economy state")
		return
	_moving_sprite.position = _building_visible_bottom_anchor(_moving_sprite.texture, _moving_origin, _moving_size, _moving_sprite.scale)
	_moving_sprite.visible = true
	_moving_sprite.set_meta("placement_id", restored_id)
	_placed_buildings[restored_id] = _moving_sprite
	# 取消移动同样产生新 placement id，注册表条目保留稳定 save_id。
	var restored_save_id := _building_save_id(_moving_placement_id)
	if not restored_save_id.is_empty():
		_register_building_element(restored_save_id, restored_id, _moving_origin, _moving_size, str(_moving_metadata.get("name", "建筑")))
	_register_new_worksite(restored_id, _moving_origin, _moving_size, int(_moving_metadata.get("definition_index", 0)))
	_selected_placed_id = restored_id
	_moving_placement_id = -1
	_moving_sprite = null
	_moving_metadata.clear()
	_mark_game_meta_dirty()
	_save_world_if_dirty()
	hint_label.text = "已取消移动，建筑已还原"


func _focus_camera_cell(cell: Vector2i) -> void:
	var bounded_cell := grid.clamp_origin(cell, Vector2i.ONE)
	camera.focus_world_position(grid.cell_to_world_center(bounded_cell))
	_show_ui_feedback("地图已定位到 Cell %d, %d" % [bounded_cell.x, bounded_cell.y])


func _payload_to_cell(payload: Dictionary) -> Vector2i:
	var cell_value = payload.get("cell", null)
	if cell_value is Vector2i:
		return cell_value
	if cell_value is Vector2:
		return Vector2i(roundi(cell_value.x), roundi(cell_value.y))
	if cell_value is Array and cell_value.size() >= 2:
		return Vector2i(int(cell_value[0]), int(cell_value[1]))
	return Vector2i(int(payload.get("x", 0)), int(payload.get("y", 0)))


func _show_ui_feedback(message: String) -> void:
	hint_label.text = message


func _remove_at_screen_position(screen_position: Vector2) -> void:
	var cell := grid.world_to_cell(camera.screen_to_world(screen_position))
	var placement := _get_placed_building_at(cell)
	if placement.is_empty():
		hint_label.text = "该格没有可删除的已放置建筑"
		return
	var placement_id: int = placement["id"]
	if placement_id == _town_square_placement_id:
		_show_ui_feedback("主广场不可删除")
		return
	var removal_result := _economy.remove_building(placement_id)
	if not removal_result["ok"]:
		_show_ui_feedback(removal_result["reason"])
		return
	_remove_worksite(placement_id)
	grid.remove_at(cell)
	var sprite: Sprite2D = _placed_buildings.get(placement_id)
	if is_instance_valid(sprite):
		sprite.queue_free()
	_placed_buildings.erase(placement_id)
	var removed_save_id := _building_save_id(placement_id)
	if not removed_save_id.is_empty():
		_registry.remove(removed_save_id)
	if _selected_placed_id == placement_id:
		_selected_placed_id = -1
		hud.clear_inspection()
	_mark_game_meta_dirty()
	_save_world_if_dirty()
	hud.append_log("%s 已删除，返还 %s" % [placement.get("metadata", {}).get("name", "建筑"), _format_cost_delta(removal_result["refund"], "+")])
	hint_label.text = "已删除 %s · 返还 50%% 成本 · 占地已释放" % placement.get("metadata", {}).get("name", "建筑")


func _remove_placed_building(placement_id: int) -> void:
	if placement_id == _town_square_placement_id:
		_show_ui_feedback("主广场不可删除")
		return
	var placement := grid.get_placement(placement_id)
	if placement.is_empty():
		_selected_placed_id = -1
		hud.clear_inspection()
		return
	var removal_result := _economy.remove_building(placement_id)
	if not removal_result["ok"]:
		_show_ui_feedback(removal_result["reason"])
		return
	_remove_worksite(placement_id)
	var origin: Vector2i = placement["origin"]
	var removed := grid.remove_at(origin)
	var sprite: Sprite2D = _placed_buildings.get(placement_id)
	if is_instance_valid(sprite):
		sprite.queue_free()
	_placed_buildings.erase(placement_id)
	var removed_save_id := _building_save_id(placement_id)
	if not removed_save_id.is_empty():
		_registry.remove(removed_save_id)
	_selected_placed_id = -1
	hud.clear_inspection()
	_mark_game_meta_dirty()
	_save_world_if_dirty()
	hud.append_log("%s 已删除，返还 %s" % [removed.get("metadata", {}).get("name", "建筑"), _format_cost_delta(removal_result["refund"], "+")])
	hint_label.text = "已删除 %s · 返还 50%% 成本 · 占地已释放" % removed.get("metadata", {}).get("name", "建筑")


func _get_placed_building_at(cell: Vector2i) -> Dictionary:
	for placement_id in _placed_buildings:
		var placement := grid.get_placement(placement_id)
		if placement.is_empty():
			continue
		var origin: Vector2i = placement["origin"]
		var footprint: Vector2i = placement["size"]
		if cell.x >= origin.x and cell.x < origin.x + footprint.x \
			and cell.y >= origin.y and cell.y < origin.y + footprint.y:
			return placement
	return {}


## 浏览模式点击拾取：建筑 > 角色/装饰；命中展示详情快照，点空清空选中与面板。
func _inspect_at_screen_position(screen_position: Vector2) -> void:
	var cell := grid.world_to_cell(camera.screen_to_world(screen_position))
	var placement := _get_placed_building_at(cell)
	if not placement.is_empty():
		_selected_resource_element_id = ""
		_selected_placed_id = placement["id"]
		return
	var sprite := _pick_grid_item_at(cell)
	if sprite:
		_selected_placed_id = -1
		var worker_id := _worker_id_from_sprite(sprite)
		if not worker_id.is_empty():
			_selected_resource_element_id = ""
			hud.show_inspection(_worker_inspection_snapshot(worker_id, sprite))
		elif sprite.has_meta("registry_id"):
			_selected_resource_element_id = str(sprite.get_meta("registry_id"))
			hud.show_inspection(_decoration_inspection_snapshot(_selected_resource_element_id, sprite.texture, sprite.get_meta("grid_cell")))
		else:
			_selected_resource_element_id = ""
			hud.show_inspection(sprite.get_meta("inspection"))
		return
	_selected_placed_id = -1
	_selected_resource_element_id = ""
	hud.clear_inspection()


func _refresh_selected_resource_inspection() -> void:
	if _selected_resource_element_id.is_empty():
		return
	for child in decoration_layer.get_children():
		var sprite := child as Sprite2D
		if is_instance_valid(sprite) and str(sprite.get_meta("registry_id", "")) == _selected_resource_element_id:
			hud.show_inspection(_decoration_inspection_snapshot(_selected_resource_element_id, sprite.texture, sprite.get_meta("grid_cell")))
			return


func _decoration_inspection_snapshot(element_id: String, texture: Texture2D, cell: Vector2i) -> Dictionary:
	for element in get_decoration_snapshot():
		if element["id"] != element_id:
			continue
		var metadata: Dictionary = element.get("metadata", {})
		var remaining := int(metadata.get("resource_remaining", 0))
		var resource_key := str(metadata.get("resource_key", ""))
		var resource_name: String = str(EconomyClass.RESOURCE_NAMES.get(resource_key, "无"))
		var marked: bool = metadata.get("gather_marked", false)
		var auto: bool = metadata.get("gather_mark_auto", false)
		var mark_status := "已标记·自动" if (marked and auto) else ("已标记" if marked else "")
		return {
			"name": _resource_node_name(element_id, metadata),
			"category": "资源点",
			"texture": texture,
			"rows": _compact_rows([
				["资源", resource_name],
				["存量", str(remaining)],
				["状态", mark_status],
				["位置", "%d, %d" % [cell.x, cell.y]],
			]),
			"actions": [{"label": "已标记" if marked else "采集", "action": "采集", "enabled": not marked and remaining > 0, "tooltip": "空闲工人自动采集"}],
		}
	return _display_inspection_snapshot(texture, "装饰", grid.cell_to_world_center(cell))

## 角色详情在点击时读取 WorkerManager 的载荷，避免把运输中的库存固化在精灵元数据。
func _worker_inspection_snapshot(worker_id: String, sprite: Sprite2D) -> Dictionary:
	var worker := _worker_manager.get_worker_snapshot(worker_id)
	var cell := grid.world_to_cell(sprite.global_position)
	return {
		"name": "工人 %s" % worker_id.trim_prefix("worker-"),
		"category": "角色",
		"texture": sprite.texture,
		"rows": [
			["位置", "%d, %d" % [cell.x, cell.y]],
		],
		"storage": _storage_grid_payload(_worker_manager.get_cargo_capacity(), worker.get("cargo", {})),
	}


## 建筑详情快照：面板只消费 LOOP-008 经济快照和主场景的几何投影。
func _building_inspection_snapshot(placement: Dictionary) -> Dictionary:
	var placement_id: int = placement["id"]
	var metadata: Dictionary = placement.get("metadata", {})
	var sprite: Sprite2D = _placed_buildings.get(placement_id)
	var building := _economy.get_building_snapshot(placement_id)
	var level: int = building.get("level", 1)
	var is_town_square := placement_id == _town_square_placement_id
	var can_upgrade := not is_town_square and level < EconomyClass.MAX_BUILDING_LEVEL
	var upgrade_text := "已达最高等级 %d" % EconomyClass.MAX_BUILDING_LEVEL
	if is_town_square:
		upgrade_text = "主广场不可升级"
	elif can_upgrade:
		upgrade_text = _format_cost(building.get("upgrade_cost", {}))
	var required_workers: int = building.get("required_workers", 0)
	var assigned_workers: int = building.get("assigned_workers", 0)
	var worker_text := "不需要" if required_workers == 0 else "%d / %d" % [assigned_workers, required_workers]
	var upkeep: Dictionary = building.get("upkeep_per_second", {})
	var output: Dictionary = building.get("output_per_second", {})
	var status := "运行中"
	if assigned_workers < required_workers:
		status = "缺工"
	elif not _economy.validate_affordability(upkeep)["ok"]:
		status = "维护不足"
	return {
		"name": metadata.get("name", "建筑"),
		"category": "建筑",
		"texture": sprite.texture if is_instance_valid(sprite) else null,
		# "无"值与禁用态不占贴纸：面板只渲染玩家需要决策的行。
		"rows": _compact_rows([
		["等级", str(building.get("level", 1))],
		["建造消耗", _format_per_second(building.get("build_cost", metadata.get("cost", {})))],
		["工人", worker_text],
		["每秒消耗", _format_per_second(upkeep)],
		["每秒产出", _format_per_second(output)],
		["运行状态", status],
		["升级", upgrade_text if can_upgrade else ""],
			["占地", "%d×%dm" % [placement["size"].x, placement["size"].y]],
		]),
		"storage": _storage_grid_payload(building.get("storage_capacity", 0), building.get("storage_inventory", {})),
		"actions": [
			{"label": "升级", "action": "升级", "enabled": can_upgrade, "tooltip": upgrade_text},
			{"label": "移动", "action": "移动", "enabled": not is_town_square, "tooltip": "主广场不可移动" if is_town_square else "移动建筑"},
			{"label": "删除", "action": "删除", "enabled": not is_town_square, "tooltip": "主广场不可删除" if is_town_square else "删除建筑"},
		],
	}


func _format_per_second(amounts: Dictionary) -> String:
	if amounts.is_empty():
		return "无"
	return _format_cost(amounts)


## 过滤空值与"无"值行：快照承载全量数据，空行由面板前的这一道统一剔除。
func _compact_rows(rows: Array) -> Array:
	var kept: Array = []
	for row: Array in rows:
		var value := str(row[1])
		if value.is_empty() or value == "无":
			continue
		kept.append(row)
	return kept


## 资源点展示名：优先装饰元数据自定义名，其次按资源类型给通用名，最后退回贴图文件名。
func _resource_node_name(element_id: String, metadata: Dictionary) -> String:
	var custom := str(metadata.get("display_name", ""))
	if not custom.is_empty():
		return custom
	var resource_name := str(EconomyClass.RESOURCE_NAMES.get(str(metadata.get("resource_key", "")), ""))
	match str(metadata.get("display_kind", "")):
		"tree":
			return "%s树" % resource_name if not resource_name.is_empty() else "树木"
		"stone":
			return "%s矿" % resource_name if not resource_name.is_empty() else "岩石"
		"grass":
			return "草丛"
	return element_id.get_file()


## 统一存储载荷：建筑库存与角色背包都展开成逐单位的资源 id 列表，供面板按网格逐格放置。
func _storage_grid_payload(capacity: int, inventory: Dictionary) -> Dictionary:
	var items: Array[String] = []
	var resource_ids: Array = inventory.keys()
	resource_ids.sort()
	for resource_id in resource_ids:
		for _unit in range(int(inventory[resource_id])):
			items.append(str(resource_id))
	return {"capacity": capacity, "items": items}


## All world-item hit tests resolve through their logical grid cells, never sprite bounds.
func _pick_grid_item_at(cell: Vector2i) -> Sprite2D:
	var placement := _get_placed_building_at(cell)
	if not placement.is_empty():
		return _placed_buildings.get(placement["id"])
	if _road_network.has_road(cell):
		return _road_network.get_road_sprite(cell)
	for layer in [role_layer, decoration_layer]:
		for child in layer.get_children():
			var sprite := child as Sprite2D
			if not is_instance_valid(sprite) or not sprite.visible:
				continue
			if _grid_cells_for_item(sprite).has(cell):
				return sprite
	return null


func _grid_cells_for_item(sprite: Sprite2D) -> Array[Vector2i]:
	var placement_id: int = int(sprite.get_meta("placement_id", -1))
	if placement_id > 0:
		var placement := grid.get_placement(placement_id)
		if not placement.is_empty():
			var cells: Array[Vector2i] = []
			var origin: Vector2i = placement["origin"]
			var footprint: Vector2i = placement["size"]
			for row in footprint.y:
				for column in footprint.x:
					cells.append(origin + Vector2i(column, row))
			return cells
	if sprite.has_meta("grid_cell"):
		return [sprite.get_meta("grid_cell")]
	var road_cell: Variant = _road_network.get_road_cell(sprite)
	if road_cell is Vector2i:
		return [road_cell]
	if not _worker_id_from_sprite(sprite).is_empty():
		return [grid.world_to_cell(sprite.global_position)]
	return []


func _update_item_hover() -> void:
	if _preview_enabled or not _dragging_worker_id.is_empty() or _dragging_building or _is_pointer_over_ui(get_viewport().get_mouse_position()):
		_set_hovered_world_item(null)
		return
	var cell := grid.world_to_cell(camera.screen_to_world(get_viewport().get_mouse_position()))
	_set_hovered_world_item(_pick_grid_item_at(cell))


func _set_hovered_world_item(sprite: Sprite2D) -> void:
	if _hovered_world_sprite == sprite:
		return
	if is_instance_valid(_hovered_world_sprite):
		MapItemClickFeedbackClass.set_hovered(_hovered_world_sprite, false)
	_hovered_world_sprite = sprite
	grid.set_item_hover_highlight_cells(_grid_cells_for_item(sprite) if is_instance_valid(sprite) else [])
	if is_instance_valid(_hovered_world_sprite):
		MapItemClickFeedbackClass.set_hovered(_hovered_world_sprite, true)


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


func get_town_square_placement() -> Dictionary:
	return grid.get_placement(_town_square_placement_id)


func get_road_network():
	return _road_network


func _update_grid_status() -> void:
	if not grid_status or not grid:
		return
	if not _preview_enabled:
		_set_grid_status("WORLD 300×300 · 1格=1m · 中心原点 (0,0) · 浏览模式")
		return
	var footprint: Vector2i = _moving_size if _moving_placement_id > 0 else _building_definitions[_selected_index]["size"]
	var validity := "可放置" if grid.is_preview_valid() else "不可放置"
	_set_grid_status("WORLD 300×300 · 1格=1m · 中心原点 (0,0) · 建造模式 · Cell %d,%d · 占地 %d×%dm · %s · RMB 删除" % [
		_last_pointer_cell.x, _last_pointer_cell.y, footprint.x, footprint.y, validity,
	])


func _set_grid_status(status: String) -> void:
	if _last_grid_status == status:
		return
	_last_grid_status = status
	grid_status.text = status


func _point(normalized_position: Vector2) -> Vector2:
	return _map_rect.position + normalized_position * _map_rect.size


func _cell_ground_point(cell: Vector2i) -> Vector2:
	return grid.cell_to_world_center(cell)


func _is_pointer_over_ui(screen_position: Vector2) -> bool:
	# 场景未接 HUD（如 headless 冒烟）时直接放行世界拾取，避免对空 CanvasLayer 调用崩溃。
	if not is_instance_valid(hud) or not hud.has_method("is_pointer_over_ui"):
		return false
	return hud.is_pointer_over_ui(screen_position)
