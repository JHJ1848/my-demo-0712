extends Node2D

const ASSET_ROOT := "res://assets/processed/main"
const MALE_RUN_SHEET := preload("res://assets/processed/main/role_anim/male-worker-run-8way.png")
const FEMALE_RUN_SHEET := preload("res://assets/processed/main/role_anim/female-worker-run-8way.png")
const BuildGridClass = preload("res://src/world/build_grid.gd")
const EconomyClass = preload("res://src/economy/economy.gd")
const RoadNetworkClass = preload("res://src/world/road_network.gd")
const RoadTrafficTrackerClass = preload("res://src/world/road_traffic_tracker.gd")
const WorkerManagerClass = preload("res://src/world/worker_manager.gd")
const WorksiteStatusPlateClass = preload("res://src/world/worksite_status_plate.gd")
const GatherMarkStatusIconClass = preload("res://src/world/gather_mark_status_icon.gd")
const RegistryClass = preload("res://src/world/world_element_registry.gd")
const ResourceNodeServiceClass = preload("res://src/world/resource_node_service.gd")
const AutoGatherCoordinatorClass = preload("res://src/world/auto_gather_coordinator.gd")
const TextureMetricsCacheClass = preload("res://src/world/texture_metrics_cache.gd")
const DecorationHitIndexClass = preload("res://src/world/decoration_hit_index.gd")
const MapItemClickFeedbackClass = preload("res://src/world/map_item_click_feedback.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const WorkerRecruitmentDialogClass = preload("res://src/ui/worker_recruitment_dialog.gd")
const WorkerNamePool = preload("res://src/economy/worker_name_pool.gd")
const MousePointerManagerClass = preload("res://src/ui/mouse_pointer_manager.gd")
const TOWN_SQUARE_TEXTURE := preload("res://assets/processed/main/building/town-square.png")
const CURSOR_DEFAULT_TEXTURE := preload("res://assets/ui/cursor_default.png")
const CURSOR_CLICK_TEXTURE := preload("res://assets/ui/cursor_click.png")
const CURSOR_GRAB_TEXTURE := preload("res://assets/ui/cursor_grab.png")
const CURSOR_POINTER_HOTSPOT := Vector2(7.0, 2.0)
const CURSOR_GRAB_HOTSPOT := Vector2(29.0, 30.0)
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
const ROLE_VISUAL_SCALE := 2.0 # 角色视觉放大倍率，独立于逻辑身高
const DECORATION_CROWN_METERS := 4.5
const SCENARIO_ID := "main"
const DEFAULT_SAVE_PATH := "user://main-scenario-world.json"
const RESOURCE_STOCK_SAVE_DEBOUNCE_SECONDS := 3.0
const DECORATION_TARGET_COUNT := 480
const DECORATION_CLUSTER_RADIUS := 3
const DECORATION_BLOCK_SIZE := 30
const BASE_CLEAR_HALF_EXTENT := 12
const FRUIT_CROP_PER_TREE := 200
const GENERIC_RESOURCE_PER_NODE := 1000
const TREE_RESOURCE_CAPACITY := 1000
const STONE_RESOURCE_CAPACITY := 1000
const FOOD_RESOURCE_CAPACITY := 200
## 库存自动采集的滞回阈值：跌破下限自动标记资源点，补回到上限取消标记。
const AUTO_GATHER_LOW_STOCK := 30
const AUTO_GATHER_HIGH_STOCK := 120
const KITCHEN_BUILDING_INDEX := 2
const KITCHEN_FOOD_THRESHOLD := 30
const KITCHEN_SITE_RADIUS := 24
const KITCHEN_SUGGESTION_ID := "build_kitchen"
const KITCHEN_SITE_BLOCKED := "找不到合法位置"
const DECORATION_KINDS := ["tree", "stone", "grass"]
const STONE_RESOURCE_KEYS := ["stone"]
const DECORATION_HARVEST_YIELDS := {
	"tree": {"wood": 20},
	"stone": {"stone": 10},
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
	"role_walk_front": ASSET_ROOT + "/role_anim/front",
	"role_walk_back": ASSET_ROOT + "/role_anim/back",
	"role_front_left": ASSET_ROOT + "/role_anim/front-left",
	"role_back_right": ASSET_ROOT + "/role_anim/back-right",
	"female_walk_front": ASSET_ROOT + "/role_anim/female-worker/front",
	"female_walk_back": ASSET_ROOT + "/role_anim/female-worker/back",
	"female_front_left": ASSET_ROOT + "/role_anim/female-worker/front-left",
	"female_back_right": ASSET_ROOT + "/role_anim/female-worker/back-right",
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
var _recruitment_dialog: WorkerRecruitmentDialogClass
var _worksite_status_plates: Dictionary = {} # placement id -> world-space production status plate
var _gather_mark_icons: Dictionary = {} # decoration registry id -> rotating gather-mark status icon
var _town_square_elapsed := 0.0
var _town_square_placement_id := -1

var _assets: Dictionary = {}
var _building_choices: Array[Texture2D] = []
var _building_definitions: Array[Dictionary] = []
var _selected_index := 0
var _active_build_category := "基础"
var _map_rect := Rect2()
var _preview_enabled := false
## 施工图集投影调整参数（可在 Inspector / 脚本顶部修改，或在运行时按 [ ] 调整偏置、按 - = 调整拉伸比）：
@export var anim_y_offset: float = 0.0 ## 相对施工帧可见底边的额外纵向偏移（贴图像素）
@export var anim_y_stretch: float = 0.8 ## 施工贴图纵轴拉伸比（scale.y 乘数）
var _card_buttons: Array[Button] = [] # 与 _building_definitions 同序，用于购买力置灰刷新
var _placed_buildings: Dictionary = {} # placement id -> Sprite2D
# setter：选中变化即刷新唯一的检视面板（无选中/建筑已不存在时清空）。
var _selected_placed_id := -1:
	set(value):
		_last_synced_building_snap_key = ""
		_selected_placed_id = value
		_sync_building_detail()
		_sync_worksite_status_selection()
var _building_removal_dialog: ConfirmationDialog
var _pending_removal_id := -1
var _last_pointer_cell := Vector2i.ZERO
var _last_grid_status := ""
var _background_tiles: Node2D
var _moving_placement_id := -1
var _moving_origin := Vector2i.ZERO
var _moving_size := Vector2i.ONE
var _moving_metadata: Dictionary = {}
var _moving_sprite: Sprite2D
var _registry
var _resource_nodes: ResourceNodeService
var _auto_gather: AutoGatherCoordinator
var _auto_build_enabled := false
var _automation_ready := false
var _automation_refresh_queued := false
var _building_transaction_active := false
var _kitchen_suggestion: Dictionary = {}
var _automation_material_goal: Dictionary = {}
var _texture_metrics := TextureMetricsCacheClass.new() # 帧循环禁用 get_image 回读，纹理指标统一走缓存
var _decoration_hit_index := DecorationHitIndexClass.new() # 装饰拾取格索引：hover 不再全层遍历
var _hover_dirty := true # hover 事件驱动：鼠标移动/摄像机变化/模式切换时置位，初始为 true 保证首帧拾取
var _hover_mouse_moved := true # 鼠标移动事件标记：用于区分鼠标主动位移与纯相机平移
var _camera_moving := false # 相机是否处于持续平移中
var _camera_hover_throttle := 0.0 # 相机平移期间 hover 拾取节流计时器
const CAMERA_HOVER_INTERVAL := 0.06 # 相机漫游时 hover 拾取间隔（约 16fps，降低 80%+ 逐像素开销）

var _last_preview_info_origin := Vector2i(-99999, -99999) # 预览悬浮窗上次 origin
var _last_preview_info_index := -1 # 预览悬浮窗上次建筑索引
var _last_preview_moving_id := -1 # 预览悬浮窗上次移动 placement id
var _preview_info_dirty := false # 预览悬浮窗脏标记（资源变动等唤醒）
var _last_synced_building_snap_key := "" # 选定建筑详情同步脏对比键
var _last_camera_position := Vector2.INF
var _last_camera_zoom := Vector2.INF
var _registered_role_count := 0 # 已登记到注册表的 role_<index> 条目数量，用于回收多余 id
var _save_id_by_placement: Dictionary = {} # placement_id -> 稳定 save_id：注册/移动/删除/恢复时同步维护
var _placement_by_save_id: Dictionary = {} # save_id -> placement_id（双向映射，消除注册表线性反查 O(B²)）
var _town_square_save_id := "" # 开局广场在注册表中的稳定 id，用于从存档恢复归属
var _save_timer: Timer # 脏检查节流：经济 tick 只标脏，由它统一落盘
var _resource_stock_save_timer: Timer # 连续部分采集合并为一次注册表落盘
var _is_restarting := false # 重载时阻止退出回调用旧内存覆盖已安装的存档。
var _loaded_save_slot := 0
var _pressed_worker_id := ""
var _pressed_worker_sprite: Sprite2D
var _worker_press_elapsed := 0.0
var _worker_press_screen_pos := Vector2.ZERO
var _dragging_worker_id := ""
var _worker_grabbed := false # true=提起模式(松开不放,再点放置) false=快速拖动(松开即放)
var _selected_worker_id := ""
var _selected_worker_sprite: Sprite2D
var _selected_worker_cargo_signature := ""
var _pressed_building_id := -1
var _pressed_building_sprite: Sprite2D
var _building_press_elapsed := 0.0
var _building_press_screen_pos := Vector2.ZERO
var _dragging_building := false
var _building_grabbed := false
var _hovered_world_sprite: Sprite2D
var _selected_resource_element_id := ""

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
const WORLD_CELL_BOUNDS := Rect2i(BuildGridClass.MIN_CELL, Vector2i(BuildGridClass.WORLD_COLUMNS, BuildGridClass.WORLD_ROWS))
const GRID_DEPTH_HALF_STEP_Z_STRIDE := 2
const GRID_DEPTH_STATIC_TIE_BREAK := 0
const GRID_DEPTH_WORKER_TIE_BREAK := 1
## Twice-depth preserves half-cell footprint centres; the base maps the legal range above ground/background layers.
const WORLD_MIN_DEPTH_TWICE := -BuildGridClass.WORLD_COLUMNS * 2
const WORLD_MAX_DEPTH_TWICE := (BuildGridClass.WORLD_COLUMNS - 2) * 2
const WORLD_DEPTH_Z_BASE := -WORLD_MIN_DEPTH_TWICE * GRID_DEPTH_HALF_STEP_Z_STRIDE
const WORLD_DEPTH_PREVIEW_Z_INDEX := WORLD_DEPTH_Z_BASE + WORLD_MAX_DEPTH_TWICE * GRID_DEPTH_HALF_STEP_Z_STRIDE + GRID_DEPTH_HALF_STEP_Z_STRIDE
# Task Plaza-only visual adjustment; keep its generic horizontal scale and trim height slightly.
const TASK_PLAZA_SCALE_MULTIPLIER := Vector2(1.07, 1.04)
const TOWN_SQUARE_WORKER_CELLS: Array[Vector2i] = [
	Vector2i(5, 1), Vector2i(5, 2), Vector2i(5, 3), Vector2i(4, 5), Vector2i(3, 5),
	Vector2i(2, 5), Vector2i(1, 5), Vector2i(0, 5), Vector2i(5, 0), Vector2i(5, -1)
]
const WORKER_DRAG_HOLD_SECONDS := 1.0 # 长按判定时长（提起模式）
const DRAG_MOVE_THRESHOLD_PIXELS := 12.0 # 按下后位移超过该值即判定为快速拖动

@onready var ui_sound_effects: UiSoundEffects = $UiSoundEffects


## 注册统一指针贴图；各热点均位于对应 PNG 内，拖拽形状供世界与运行时 UI 编辑器复用。
func _setup_custom_cursors() -> void:
	MousePointerManagerClass.setup_custom_cursors()


## 点击态只替换光标外观，不消费事件；原有 UI 与游戏输入链继续处理同一左键事件。
func _input(event: InputEvent) -> void:
	# hover 事件驱动：鼠标移动时标记主动位移
	if event is InputEventMouseMotion:
		_hover_mouse_moved = true
	var is_dragging: bool = not _dragging_worker_id.is_empty() or _dragging_building or (is_instance_valid(camera) and camera.is_dragging())
	MousePointerManagerClass.handle_mouse_button_event(event, is_dragging)


func _ready() -> void:
	# 保持 1280x720 逻辑画布，仅限制用户拖拽窗口的最大物理尺寸。
	get_window().max_size = Vector2i(2560, 1440)
	# 世界层抗混叠渲染过滤对齐：消除镜头缩放与平移时的像素抖动走样
	$World.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_setup_custom_cursors()
	_assets = _load_asset_library()
	if not _validate_library():
		return
	_warmup_texture_metrics()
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
	_setup_building_removal_dialog()
	_registry = RegistryClass.new()
	_resource_nodes = ResourceNodeServiceClass.new()
	_resource_nodes.configure(_registry, SCENARIO_ID)
	_auto_gather = AutoGatherCoordinatorClass.new()
	_auto_gather.configure(_resource_nodes, Callable(self, "_town_square_center_cell"), EconomyClass.RESOURCE_NAMES.keys(), AUTO_GATHER_LOW_STOCK, AUTO_GATHER_HIGH_STOCK)
	_worker_manager.set_auto_gather_coordinator(_auto_gather)
	# 数据驱动视图：注册表是唯一的持久化权威；有存档则整世界按记录重建，无存档才走新开局。
	var restored_from_save := _load_or_generate_decorations()
	if restored_from_save:
		if not _restore_from_registry():
			push_error("main scene: world restore failed")
			return
	elif not _setup_town_square():
		return
	else:
		# 新开局：开局实体登记完成后补写经济/工位元数据槽并立即落盘，
		# 保证存档从启动起就是完整世界，中途进程被杀也不会留下半份世界。
		# _save_world_if_dirty 内部已含元数据快照，单次事务只构建一次。
		_save_world_if_dirty()
	_setup_background()
	_register_runtime_world_elements()
	_setup_build_palette()
	_economy.resources_changed.connect(_on_resources_changed)
	_economy.production_ticked.connect(func(_delta: Dictionary, _snapshot: Dictionary): _refresh_selected_building_inspection())
	_economy.town_info_changed.connect(func(_snapshot: Dictionary): _queue_resource_stock_save())
	_exit_build_mode()
	var settings: Dictionary = _registry.get_element(_game_meta_slot()).get("metadata", {})
	_auto_build_enabled = bool(settings.get("auto_build_enabled", false))
	# Wait for the restored registry, ledger, workers and saved settings before evaluating stock.
	_auto_gather.set_enabled(bool(settings.get("auto_gather_enabled", true)))
	_auto_gather.commands_ready.connect(_apply_auto_gather_commands)
	_automation_ready = true
	_refresh_town_automation()
	hud.refresh_town_monitor()
	if _loaded_save_slot > 0:
		_report_save_slot_result("载入", _loaded_save_slot, {"ok": true})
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
	_sync_worker_detail()
	# hover 事件驱动：区分鼠标自身位移与纯相机平移。
	# 鼠标移动立即响应；WASD 漫游按 0.06s 节流，相机停稳那一帧精确补刷，大幅削减逐像素拾取开销。
	var camera_changed := false
	if is_instance_valid(camera) and (camera.position != _last_camera_position or camera.zoom != _last_camera_zoom):
		_last_camera_position = camera.position
		_last_camera_zoom = camera.zoom
		camera_changed = true

	var should_hover := false
	if _hover_dirty or _hover_mouse_moved:
		_hover_dirty = false
		_hover_mouse_moved = false
		_camera_hover_throttle = 0.0
		should_hover = true
	elif camera_changed:
		_camera_moving = true
		_camera_hover_throttle += delta
		if _camera_hover_throttle >= CAMERA_HOVER_INTERVAL:
			_camera_hover_throttle = 0.0
			should_hover = true
	elif _camera_moving:
		_camera_moving = false
		_camera_hover_throttle = 0.0
		should_hover = true

	if should_hover:
		_update_item_hover()

	# 提起模式(松开后仍跟随)或快速拖动中：工人/建筑都跟随光标。
	if not _dragging_worker_id.is_empty():
		var mouse_pos := get_viewport().get_mouse_position()
		_worker_manager.update_drag(_dragging_worker_id, camera.screen_to_world(mouse_pos))
		
		# 拖动悬浮在生产建筑上时高亮网格并给出工人情况 a/b
		var hover_cell := grid.world_to_cell(camera.screen_to_world(mouse_pos))
		var placement: Dictionary = grid.get_placement_at(hover_cell)
		if not placement.is_empty():
			var placement_id: int = int(placement.get("id", -1))
			var building: Dictionary = _economy.get_building_snapshot(placement_id)
			var required_workers: int = int(building.get("required_workers", 0))
			var assigned_workers: int = int(building.get("assigned_workers", 0))
			if required_workers > 0 and not building.get("is_constructing", false):
				var has_slot: bool = assigned_workers < required_workers
				grid.set_worksite_drag_highlight(placement["origin"], placement["size"], has_slot, true)
				var b_name: String = str(building.get("name", "生产建筑"))
				var status_str := "（有空位，松开可派遣）" if has_slot else "（岗位已满）"
				hint_label.text = "拖动工人 → 目标建筑：%s · 工人岗位：%d/%d %s" % [b_name, assigned_workers, required_workers, status_str]
				if has_slot:
					hint_label.add_theme_color_override("font_color", Color("5eff94"))
				else:
					hint_label.add_theme_color_override("font_color", TownUiTheme.TEXT_DANGER)
				return
		grid.set_worksite_drag_highlight(Vector2i.ZERO, Vector2i.ZERO, false, false)
		_reset_default_hint()
		return
	if not _preview_enabled:
		return
	var mouse_position := get_viewport().get_mouse_position()
	var footprint: Vector2i = _moving_size if _moving_placement_id > 0 else _building_definitions[_selected_index]["size"]
	var origin := _placement_origin_for_screen(mouse_position, footprint)
	grid.set_preview(origin, footprint, true, _moving_placement_id)
	if _moving_placement_id <= 0:
		preview.scale = _scale_for_width(preview.texture, _building_projection_width(footprint))
	elif _moving_sprite is AnimatedBuildingSprite and preview.frame != _moving_sprite.frame:
		preview.frame = _moving_sprite.frame
		preview.offset = _moving_sprite.offset
		_preview_info_dirty = true
	preview.position = grid.footprint_anchor(origin, footprint)
	_last_pointer_cell = grid.clamp_origin(grid.world_to_cell(camera.screen_to_world(mouse_position)), Vector2i.ONE)
	if origin != _last_preview_info_origin or _selected_index != _last_preview_info_index or _moving_placement_id != _last_preview_moving_id or _preview_info_dirty:
		_last_preview_info_origin = origin
		_last_preview_info_index = _selected_index
		_last_preview_moving_id = _moving_placement_id
		_preview_info_dirty = false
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
			hud.set_construction_tray_visible(not $HUD/BottomPanel.visible)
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
		if event.keycode == KEY_Q:
			if _moving_placement_id > 0:
				_cancel_moving_building()
			elif _preview_enabled:
				_exit_build_mode()
			elif not _dragging_worker_id.is_empty():
				_worker_manager.cancel_drag(_dragging_worker_id)
				_clear_worker_press()
				camera.set_input_blocked(false)
			else:
				var target_sprite: Sprite2D = _hovered_world_sprite
				var pid := -1
				if is_instance_valid(target_sprite) and target_sprite.has_meta("placement_id"):
					pid = int(target_sprite.get_meta("placement_id", -1))
				elif _selected_placed_id > 0:
					pid = _selected_placed_id
				
				if pid > 0:
					var placement: Dictionary = grid.get_placement(pid)
					if not placement.is_empty():
						var meta: Dictionary = placement.get("metadata", {})
						var def_index: int = int(meta.get("definition_index", -1))
						if def_index >= 0 and def_index < _building_choices.size():
							_select_building(def_index)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_H and _preview_enabled:
			# Preview mirroring is visual feedback only; grid, cost and saved placement remain untouched.
			preview.flip_h = not preview.flip_h
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_BRACKETLEFT:
			anim_y_offset -= 2.0
			_refresh_anim_building_projections()
			hint_label.text = "施工贴图微调 · 纵轴偏置 [ ]: %.1fpx · 纵轴拉伸 - =: %.2f" % [anim_y_offset, anim_y_stretch]
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_BRACKETRIGHT:
			anim_y_offset += 2.0
			_refresh_anim_building_projections()
			hint_label.text = "施工贴图微调 · 纵轴偏置 [ ]: %.1fpx · 纵轴拉伸 - =: %.2f" % [anim_y_offset, anim_y_stretch]
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_MINUS:
			anim_y_stretch = maxf(0.1, anim_y_stretch - 0.02)
			_refresh_anim_building_projections()
			hint_label.text = "施工贴图微调 · 纵轴偏置 [ ]: %.1fpx · 纵轴拉伸 - =: %.2f" % [anim_y_offset, anim_y_stretch]
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_EQUAL:
			anim_y_stretch += 0.02
			_refresh_anim_building_projections()
			hint_label.text = "施工贴图微调 · 纵轴偏置 [ ]: %.1fpx · 纵轴拉伸 - =: %.2f" % [anim_y_offset, anim_y_stretch]
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE:
			if _moving_placement_id > 0:
				_cancel_moving_building()
			else:
				_exit_build_mode()
		elif event.keycode == KEY_DELETE and _selected_placed_id > 0:
			_request_building_removal(_selected_placed_id)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# ---- 松开 ----
		if not event.pressed and not _dragging_worker_id.is_empty():
			if not _worker_grabbed:
				# 快速拖动：松开即放置。
				_finish_worker_drag(event.position)
			# 提起模式：松开仅停在当前光标处，等下一次左键放置。
			get_viewport().set_input_as_handled()
			return
		if not event.pressed and not _pressed_worker_id.is_empty():
			_finish_worker_short_press()
			get_viewport().set_input_as_handled()
			return
		if not event.pressed and _dragging_building:
			if not _building_grabbed:
				_finish_building_drag(event.position)
			get_viewport().set_input_as_handled()
			return
		if not event.pressed and _pressed_building_id > 0:
			_finish_building_short_press()
			get_viewport().set_input_as_handled()
			return
		# ---- 按下 ----
		if event.pressed and not _is_pointer_over_ui(event.position):
			# 提起模式：再次左键 = 放置。
			if not _dragging_worker_id.is_empty() and _worker_grabbed:
				_finish_worker_drag(event.position)
				get_viewport().set_input_as_handled()
				return
			if _dragging_building and _building_grabbed:
				_finish_building_drag(event.position)
				get_viewport().set_input_as_handled()
				return
			if not _preview_enabled:
				# 屏幕精确拾取，优先级：角色 > 建筑 > 装饰 > 道路（同格时角色可拖动）。
				var picked := _pick_item_at_screen(event.position)
				var worker_id := _worker_id_from_sprite(picked)
				if not worker_id.is_empty():
					_pressed_worker_id = worker_id
					_pressed_worker_sprite = picked
					_worker_press_elapsed = 0.0
					_worker_press_screen_pos = event.position
					get_viewport().set_input_as_handled()
					return
				var building := _building_at_screen(event.position, picked)
				if not building.is_empty():
					if event.double_click:
						_toggle_building_active_state(building["id"])
						get_viewport().set_input_as_handled()
						return
					_pressed_building_id = building["id"]
					_pressed_building_sprite = _placed_buildings.get(_pressed_building_id)
					_building_press_elapsed = 0.0
					_building_press_screen_pos = event.position
					get_viewport().set_input_as_handled()
					return
				if picked:
					if event.double_click and picked.has_meta("display_kind") and picked.get_meta("display_kind") in ["tree", "stone", "grass"]:
						var element_id: String = picked.get_meta("registry_id")
						var element: Dictionary = _registry.get_element(element_id)
						if not element.is_empty():
							var is_marked: bool = bool(element.get("metadata", {}).get("gather_marked", false))
							if is_marked:
								cancel_resource_collection(element_id)
								_show_ui_feedback("已取消资源点采集标记")
							else:
								toggle_resource_collection(element_id)
								_show_ui_feedback("资源点已标记，空闲工人将前往采集")
						get_viewport().set_input_as_handled()
						return
					# 装饰/道路：点击反馈 + 详情。
					MapItemClickFeedbackClass.play(picked)
					if picked.has_meta("registry_id"):
						ui_sound_effects.play_entity_selection()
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
		if _moving_placement_id > 0:
			_cancel_moving_building()
			get_viewport().set_input_as_handled()
			return
		if _preview_enabled:
			_exit_build_mode()
			get_viewport().set_input_as_handled()
			return
		if _dragging_worker_id.is_empty() and not _dragging_building and not _is_pointer_over_ui(event.position):
			var picked := _pick_item_at_screen(event.position)
			var building := _building_at_screen(event.position, picked)
			if picked and picked.has_meta("display_kind") and picked.get_meta("display_kind") in ["tree", "stone", "grass"]:
				cancel_resource_collection(picked.get_meta("registry_id"))
			elif not building.is_empty():
				_request_building_removal(building["id"])
			else:
				hint_label.text = "该格没有可删除的已放置建筑"
			get_viewport().set_input_as_handled()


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
		# 已抓起由 _unhandled_input 的松开分支处理；此处只兜底未抓起的短按。
		if not _dragging_worker_id.is_empty():
			return
		_finish_worker_short_press()
		return
	if _dragging_worker_id.is_empty():
		_worker_press_elapsed += delta
		var mouse_position := get_viewport().get_mouse_position()
		# 按住即拖动（无延迟）：位移超阈值立即抓起，标记为快速拖动。
		if mouse_position.distance_to(_worker_press_screen_pos) > DRAG_MOVE_THRESHOLD_PIXELS:
			if not _worker_manager.begin_drag(_pressed_worker_id):
				_clear_worker_press()
				return
			_dragging_worker_id = _pressed_worker_id
			_worker_grabbed = false
			camera.set_input_blocked(true)
			MousePointerManagerClass.set_drag_active(true)
			ui_sound_effects.play_entity_drag_start()
			return
		# 长按不动：达到时长判定为提起模式（松开后仍跟随，再点放置）。
		if _worker_press_elapsed < WORKER_DRAG_HOLD_SECONDS:
			return
		if not _worker_manager.begin_drag(_pressed_worker_id):
			_clear_worker_press()
			return
		_dragging_worker_id = _pressed_worker_id
		_worker_grabbed = true
		camera.set_input_blocked(true)
		MousePointerManagerClass.set_drag_active(true)
		ui_sound_effects.play_entity_drag_start()


func _finish_worker_drag(screen_position: Vector2) -> void:
	grid.set_worksite_drag_highlight(Vector2i.ZERO, Vector2i.ZERO, false, false)
	_reset_default_hint()
	
	var target_cell := grid.world_to_cell(camera.screen_to_world(screen_position))
	var placement: Dictionary = grid.get_placement_at(target_cell)
	if not placement.is_empty():
		var placement_id: int = int(placement.get("id", -1))
		var building: Dictionary = _economy.get_building_snapshot(placement_id)
		var required_workers: int = int(building.get("required_workers", 0))
		var assigned_workers: int = int(building.get("assigned_workers", 0))
		if required_workers > 0 and not building.get("is_constructing", false):
			if assigned_workers < required_workers:
				if _worker_manager.assign_worker_to_worksite(_dragging_worker_id, placement_id):
					ui_sound_effects.play_entity_drag_accepted()
					_show_ui_feedback("已将工人派遣至 %s（岗位：%d/%d）" % [building.get("name", "建筑"), assigned_workers + 1, required_workers])
					camera.set_input_blocked(false)
					_clear_worker_press()
					return
			else:
				_worker_manager.cancel_drag(_dragging_worker_id)
				_show_ui_feedback("%s 岗位已满（%d/%d），无法派遣" % [building.get("name", "建筑"), assigned_workers, required_workers])
				hint_label.add_theme_color_override("font_color", TownUiTheme.TEXT_DANGER)
				if ui_sound_effects.has_method("play_entity_action_rejected"):
					ui_sound_effects.play_entity_action_rejected()
				else:
					ui_sound_effects.play_entity_selection()
				camera.set_input_blocked(false)
				_clear_worker_press()
				return

	var drop_result := _worker_manager.end_drag(_dragging_worker_id, target_cell)
	# Rejected drops restore the worker and remain silent.
	if drop_result["ok"]:
		ui_sound_effects.play_entity_drag_accepted()
	camera.set_input_blocked(false)
	_clear_worker_press()


func _finish_worker_short_press() -> void:
	_clear_selected_worker_detail()
	_selected_placed_id = -1
	if is_instance_valid(_pressed_worker_sprite):
		MapItemClickFeedbackClass.play(_pressed_worker_sprite)
		ui_sound_effects.play_entity_selection()
		_select_worker_detail(_pressed_worker_id, _pressed_worker_sprite)
	_clear_worker_press()


func _clear_worker_press() -> void:
	if is_instance_valid(grid):
		grid.set_worksite_drag_highlight(Vector2i.ZERO, Vector2i.ZERO, false, false)
	_reset_default_hint()
	if not _dragging_worker_id.is_empty():
		_worker_manager.cancel_drag(_dragging_worker_id)
	_pressed_worker_id = ""
	_pressed_worker_sprite = null
	_worker_press_elapsed = 0.0
	_dragging_worker_id = ""
	_worker_grabbed = false
	MousePointerManagerClass.set_drag_active(false)


func _update_building_drag(delta: float) -> void:
	if _pressed_building_id <= 0:
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if not _dragging_building:
			_finish_building_short_press()
		return
	if _dragging_building:
		return
	_building_press_elapsed += delta
	var mouse_position := get_viewport().get_mouse_position()
	# 按住即拖动（无延迟）：位移超阈值立即进入移动模式，标记为快速拖动。
	if mouse_position.distance_to(_building_press_screen_pos) > DRAG_MOVE_THRESHOLD_PIXELS:
		if not _enter_building_move():
			return
		_building_grabbed = false
		return
	# 长按不动：达到时长判定为提起模式（松开后仍跟随，再点放置）。
	if _building_press_elapsed < WORKER_DRAG_HOLD_SECONDS:
		return
	if not _enter_building_move():
		return
	_building_grabbed = true


## 进入建筑移动模式（抓取跟随）。成功返回 true；失败已清理按压状态。
func _enter_building_move() -> bool:
	_selected_placed_id = _pressed_building_id
	_begin_selected_building_move()
	if _moving_placement_id != _pressed_building_id:
		_clear_building_press()
		return false
	_dragging_building = true
	camera.set_input_blocked(true)
	MousePointerManagerClass.set_drag_active(true)
	ui_sound_effects.play_entity_drag_start()
	return true


func _finish_building_drag(screen_position: Vector2) -> void:
	_place_selected(screen_position)
	camera.set_input_blocked(false)
	_clear_building_press()


func _finish_building_short_press() -> void:
	_select_building_for_inspection(_pressed_building_id)
	if is_instance_valid(_pressed_building_sprite):
		MapItemClickFeedbackClass.play(_pressed_building_sprite)
		ui_sound_effects.play_entity_selection()
	_clear_building_press()


func _clear_building_press() -> void:
	_pressed_building_id = -1
	_pressed_building_sprite = null
	_building_press_elapsed = 0.0
	_dragging_building = false
	_building_grabbed = false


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


## 启动阶段预热全部运行时纹理指标与逐像素位图缓存，确保运行期零 GPU get_image 回读
func _warmup_texture_metrics() -> void:
	_texture_metrics.register_texture(MALE_RUN_SHEET)
	_texture_metrics.register_texture(FEMALE_RUN_SHEET)
	if preview != null and preview.texture != null:
		_texture_metrics.register_texture(preview.texture)
	if ANIMATED_BUILDING_TEXTURE != null:
		_texture_metrics.register_texture(ANIMATED_BUILDING_TEXTURE)
	for category in _assets:
		var list = _assets[category]
		if list is Array:
			for tex in list:
				if tex is Texture2D:
					_texture_metrics.register_texture(tex)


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
			# 继承世界层线性 Mipmap 各向异性过滤，移除原硬编码 NEAREST
			_background_tiles.add_child(tile)


func _setup_world_grid() -> void:
	# Logical (0,0) is the village centre; coordinates expand equally in every direction.
	grid.z_index = -3
	preview.z_index = WORLD_DEPTH_PREVIEW_Z_INDEX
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
	_worker_manager.configure(grid, _economy, _road_traffic_tracker, _road_network, self, Callable(self, "_town_square_center_cell"), Callable(self, "_worker_render_z_index"))
	_economy.kitchen_supply_needed.connect(_worker_manager.request_kitchen_supply)
	_worker_manager.assignments_changed.connect(_refresh_worksite_status_plates)
	_worker_manager.worker_cells_changed.connect(_sync_role_cell_highlights)
	_recruitment_dialog = WorkerRecruitmentDialogClass.new()
	_recruitment_dialog.name = "WorkerRecruitmentDialog"
	_recruitment_dialog.visible = false
	hud.add_child(_recruitment_dialog)
	_recruitment_dialog.recruitment_requested.connect(_on_recruitment_requested)
	# 周期存档：高频变动（工人位置、经济 tick 等）只标脏，每 5 分钟统一全量落盘一次；
	# 运行期保存走异步后台落盘，彻底消除主线程磁盘 I/O 阻塞锁帧。
	_save_timer = Timer.new()
	_save_timer.wait_time = 300.0
	_save_timer.timeout.connect(_save_world_async_if_dirty)
	add_child(_save_timer)
	_save_timer.start()
	_resource_stock_save_timer = Timer.new()
	_resource_stock_save_timer.wait_time = RESOURCE_STOCK_SAVE_DEBOUNCE_SECONDS
	_resource_stock_save_timer.one_shot = true
	_resource_stock_save_timer.timeout.connect(_flush_pending_resource_stock)
	add_child(_resource_stock_save_timer)


## 同步落盘入口：退出场景、显式保存菜单或测试脚本使用，内部先排空异步队列并同步落盘。
func _save_world_if_dirty() -> void:
	if _is_restarting or _registry == null:
		return
	_mark_game_meta_dirty()
	_registry.save_if_dirty(save_path)


## 运行期异步落盘入口：在主线程提取不可变快照后，由后台线程执行 JSON 序列化与文件原子替换。
func _save_world_async_if_dirty() -> void:
	if _is_restarting or _registry == null:
		return
	_mark_game_meta_dirty()
	_registry.save_async_if_dirty(save_path)


## 部分采集只重启尾沿计时器；连续库存变化共用下一次注册表原子写。
func _queue_resource_stock_save() -> void:
	_resource_stock_save_timer.start()


func _flush_pending_resource_stock() -> void:
	_save_world_async_if_dirty()


## 场景正常卸载前捕获最终状态：元数据快照 + 注册表落盘（含尚未到期的库存脏数据）。
func _exit_tree() -> void:
	if _is_restarting:
		return
	_save_world_if_dirty()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _is_restarting:
		_save_world_if_dirty()


## 游戏状态（经济账本 + 建筑状态 + 工位/交通）作为元数据槽写入注册表文档，
## 与元素记录同事务落盘；存档恢复时按稳定 save_id 反查运行时 placement id。
func _persist_game_meta() -> Dictionary:
	var slot := _game_meta_slot()
	# 统一将每个建筑最新的施工与状态元数据同步写回注册表元素
	for pid in _placed_buildings.keys():
		_sync_building_element_construction_meta(int(pid))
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
	# 工人按稳定 worker_id 持久化：plaza_cell 是归属落点，cell 为周期存档时的实时位置；
	# 任务状态跨会话不保留，恢复后统一归为空闲并落在最后存档的位置；cargo 在途货物一并保存防丢失。
	var workers: Dictionary = {}
	for worker_id in _worker_manager.get_worker_ids():
		var snapshot := _worker_manager.get_worker_snapshot(worker_id, false)
		var sprite: Sprite2D = snapshot["sprite"]
		var plaza: Vector2i = snapshot["plaza_cell"]
		var cell: Vector2i = snapshot["cell"]
		workers[worker_id] = {
			"plaza_cell": [plaza.x, plaza.y],
			"cell": [cell.x, cell.y],
			"display_name": str(snapshot.get("display_name", "")),
			"avatar_index": int(sprite.get_meta("avatar_index", 0)),
			"cargo": snapshot.get("cargo", {}).duplicate(true),
			"fruit_cargo": snapshot.get("task_state") == "returning",
		}
	var metadata := {
		"resources": economy_state["resources"],
		"tick_count": economy_state["tick_count"],
		"town_name": economy_state["town_name"],
		"town_level": economy_state["town_level"],
		"town_exp": economy_state["town_exp"],
		"first_built_ids": economy_state["first_built_ids"],
		"buildings": buildings,
		"worksites": worksites,
		"workers": workers,
		"traffic": worker_state["traffic"],
		"town_square_save_id": _town_square_save_id,
		"auto_gather_enabled": _auto_gather.is_enabled(),
		"auto_build_enabled": _auto_build_enabled,
	}
	if _registry.has_element(slot):
		return _registry.update(slot, {"metadata": metadata})
	return _registry.register({
		"id": slot,
		"scenario": SCENARIO_ID,
		"kind": "system",
		"metadata": metadata,
	})


## 同步单个建筑的施工进度、建材交付与暂停状态回注册表建筑元素元数据
func _sync_building_element_construction_meta(placement_id: int) -> void:
	if _registry == null or placement_id <= 0:
		return
	var save_id := _building_save_id(placement_id)
	if save_id.is_empty() or not _registry.has_element(save_id):
		return
	var placement: Dictionary = grid.get_placement(placement_id)
	if placement.is_empty():
		return
	var p_meta: Dictionary = placement.get("metadata", {})
	var reg_elem: Dictionary = _registry.get_element(save_id)
	if reg_elem.is_empty():
		return
	var elem_meta: Dictionary = reg_elem.get("metadata", {}).duplicate(true)
	elem_meta["is_paused"] = p_meta.get("is_paused", false)
	elem_meta["is_constructing"] = p_meta.get("is_constructing", false)
	elem_meta["build_cost"] = p_meta.get("build_cost", {}).duplicate(true)
	elem_meta["delivered_materials"] = p_meta.get("delivered_materials", {}).duplicate(true)
	elem_meta["materials_complete"] = p_meta.get("materials_complete", false)
	elem_meta["construction_progress"] = float(p_meta.get("construction_progress", 0.0))
	_registry.update(save_id, {"metadata": elem_meta})


func _game_meta_slot() -> String:
	return "main.system.game_state"


## 运行时 placement id → 稳定存档 id：双向映射 O(1)，由注册/移动/删除/恢复同步维护。
func _building_save_id(placement_id: int) -> String:
	return str(_save_id_by_placement.get(placement_id, ""))


func _toggle_building_active_state(placement_id: int) -> void:
	var placement := grid.get_placement(placement_id)
	if placement.is_empty():
		return
	if placement_id == _town_square_placement_id:
		_show_ui_feedback("主广场不支持闲置")
		return
		
	var metadata: Dictionary = placement.get("metadata", {})
	var definition_index := int(metadata.get("definition_index", -1))
	if metadata.get("is_constructing", false):
		return
	if not _has_staffed_production(definition_index):
		_show_ui_feedback("该建筑不需要工人，无需调整状态")
		return
	var is_paused := not bool(metadata.get("is_paused", false))
	var entry_cell: Vector2i = placement["origin"] + placement["size"]
	if not is_paused and not _worker_manager.is_walkable_cell(entry_cell):
		_show_ui_feedback("入口被阻塞，无法恢复工作")
		return

	metadata["is_paused"] = is_paused
	if is_paused:
		_worker_manager.remove_worksite(placement_id)
		_economy.set_assigned_workers(placement_id, 0)
		_ensure_worksite_status_plate(placement_id).set_recruitment_check(Callable())
		_show_ui_feedback("已闲置该建筑，自动清空工人")
	else:
		_register_new_worksite(placement_id, placement["origin"], placement["size"], definition_index)
		_show_ui_feedback("已将建筑重新加入招募队列")

	var save_id := _building_save_id(placement_id)
	if not save_id.is_empty():
		var reg_elem: Dictionary = _registry.get_element(save_id)
		var reg_meta: Dictionary = reg_elem.get("metadata", {}).duplicate(true)
		reg_meta["is_paused"] = is_paused
		_registry.update(save_id, {"metadata": reg_meta})
	_save_world_async_if_dirty()
	if _selected_placed_id == placement_id:
		_sync_building_detail()


## 经济与工位状态变化后的统一持久化钩子：由调用点在一次完整事务成功后触发。
## 语义：把最新经济/工位/工人快照构建进注册表元数据槽（即标脏）；
## 磁盘写入由 _save_world_if_dirty 统一执行，禁止在一次事务内成对调用两者造成双快照。
func _mark_game_meta_dirty() -> void:
	_persist_game_meta()


## The opening square uses only required catalog assets: no placeholder may replace them.
func _setup_town_square() -> bool:
	if _assets["role"].is_empty():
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


func _is_cell_inside_town_square(cell: Vector2i) -> bool:
	var placement := get_town_square_placement()
	var origin := TOWN_SQUARE_ORIGIN
	var size := TOWN_SQUARE_FOOTPRINT
	if not placement.is_empty():
		origin = placement.get("origin", TOWN_SQUARE_ORIGIN)
		size = placement.get("size", TOWN_SQUARE_FOOTPRINT)
	return cell.x >= origin.x and cell.x < origin.x + size.x and cell.y >= origin.y and cell.y < origin.y + size.y


func _get_town_square_worker_spawn_cell(index: int = 0) -> Vector2i:
	var placement := get_town_square_placement()
	var origin := TOWN_SQUARE_ORIGIN
	var size := TOWN_SQUARE_FOOTPRINT
	if not placement.is_empty():
		origin = placement.get("origin", TOWN_SQUARE_ORIGIN)
		size = placement.get("size", TOWN_SQUARE_FOOTPRINT)

	var base_cell: Vector2i = TOWN_SQUARE_WORKER_CELLS[index % TOWN_SQUARE_WORKER_CELLS.size()]
	var candidate_cell := origin + (base_cell - TOWN_SQUARE_ORIGIN)

	if not _is_cell_inside_town_square(candidate_cell) and (not is_instance_valid(_worker_manager) or _worker_manager.is_walkable_cell(candidate_cell)):
		return candidate_cell

	for cell in TOWN_SQUARE_WORKER_CELLS:
		var c := origin + (cell - TOWN_SQUARE_ORIGIN)
		if not _is_cell_inside_town_square(c) and (not is_instance_valid(_worker_manager) or _worker_manager.is_walkable_cell(c)):
			return c

	if is_instance_valid(_worker_manager):
		return _worker_manager.get_construction_entry_cell(origin, size)
	return origin + Vector2i(size.x, size.y)


## 生成一名工人精灵并登记到 WorkerManager；开局与存档恢复共用同一入口，支持分离 plaza 归宿与初始站位。
func _spawn_worker(worker_id: String, texture_index: int, cell: Vector2i, display_name: String = "", initial_cell: Vector2i = Vector2i(999999, 999999)) -> void:
	var spawn_pos_cell := cell
	if initial_cell != Vector2i(999999, 999999):
		spawn_pos_cell = initial_cell
	elif _is_cell_inside_town_square(spawn_pos_cell):
		spawn_pos_cell = _get_town_square_worker_spawn_cell(texture_index)
	var avatar_index := posmod(texture_index, _assets["role"].size())
	# Both recruitment and restore supply the persistent avatar index.
	var bank := "female_" if avatar_index % 2 == 1 else "role_"
	var worker_sprite := _add_role(_assets[bank + "walk_front"][0], grid.cell_to_world_center(spawn_pos_cell))
	# 每名工人独立选取图集区域，底层纹理由相同外观的工人共享。
	var run_frame := AtlasTexture.new()
	run_frame.atlas = FEMALE_RUN_SHEET if avatar_index % 2 == 1 else MALE_RUN_SHEET
	run_frame.filter_clip = true
	worker_sprite.set_meta("run_frame", run_frame)
	# Shared prerender pivot (36,72.07) on the 72×84 canvas, measured from top left.
	worker_sprite.set_meta("prerender_offset", Vector2(0, -30.07))
	worker_sprite.set_meta("walk_frames_front_flipped", _assets[bank + "front_left"])
	worker_sprite.set_meta("walk_frames_back_flipped", _assets[bank + "back_right"])
	worker_sprite.set_meta("worker_id", worker_id)
	worker_sprite.set_meta("avatar_index", avatar_index)
	worker_sprite.set_meta("walk_frames_front", _assets[bank + "walk_front"])
	worker_sprite.set_meta("walk_frames_back", _assets[bank + "walk_back"])
	if display_name.is_empty():
		display_name = WorkerNamePool.get_random_name()
	_worker_manager.register_worker(worker_id, worker_sprite, cell, display_name, initial_cell)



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
	var fallback_next_id := 1
	for element in building_elements:
		fallback_next_id = maxi(fallback_next_id, int(element.get("metadata", {}).get("placement_id", -1)) + 1)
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
		if placement_id <= 0:
			placement_id = fallback_next_id
			fallback_next_id += 1
		var definition: Dictionary = EconomyClass.BUILDING_CATALOG[definition_index]
		var grid_meta := {
			"definition_index": definition_index,
			"name": definition["name"],
			"cost": definition["cost"],
			"production": definition["production"],
			"starter": str(element["id"]) == _town_square_save_id,
			"is_paused": bool(metadata.get("is_paused", false)),
		}
		var placed_id := grid.place_with_id(placement_id, origin, footprint, grid_meta)
		if placed_id < 0:
			push_error("main scene: restore placement failed: %s" % element["id"])
			return false
		if int(metadata.get("placement_id", -1)) != placed_id:
			metadata["placement_id"] = placed_id
			_registry.update(str(element["id"]), {"metadata": metadata})
		var texture := TOWN_SQUARE_TEXTURE if str(element["id"]) == _town_square_save_id else load(str(element.get("asset_id", ""))) as Texture2D
		if texture == null:
			push_error("main scene: restore building asset missing: %s" % element.get("asset_id", ""))
			return false
		var is_constructing := bool(element.get("metadata", {}).get("is_constructing", false))
		var sprite := _add_building(texture, origin, footprint, is_constructing)
		sprite.set_meta("placement_id", placed_id)
		_placed_buildings[placed_id] = sprite
		_save_id_by_placement[placed_id] = str(element["id"])
		_placement_by_save_id[str(element["id"])] = placed_id
		if is_constructing:
			var meta: Dictionary = grid.get_placement(placed_id).get("metadata", {})
			meta["is_constructing"] = true
			meta["build_cost"] = metadata.get("build_cost", definition.get("cost", {}).duplicate())
			meta["delivered_materials"] = metadata.get("delivered_materials", {})
			meta["materials_complete"] = metadata.get("materials_complete", false)
			meta["construction_progress"] = float(metadata.get("construction_progress", 0.0))
			meta["real_texture_path"] = str(element.get("asset_id", ""))
			(sprite as AnimatedBuildingSprite).set_construction_progress(meta["construction_progress"])
			get_construction_status(placed_id)
			_worker_manager.add_construction_task(placed_id, origin, footprint, self)
		if str(element["id"]) == _town_square_save_id:
			_town_square_placement_id = placed_id
		else:
			# 旧档可能只有建筑元素。保留旧档的 starter 语义，并按世界记录恢复施工状态。
			var building_state: Dictionary = saved_buildings.get(str(element["id"]), {
				"definition_index": definition_index, "level": 1, "starter": true,
				"assigned_workers": 0, "input_inventory": {}, "storage_inventory": {},
			})
			building_state["is_constructing"] = is_constructing
			economy_buildings[str(placed_id)] = building_state
	# 2) 用运行时 placement id 导入账本与成长；缺失的首建表由经济层按完工状态迁移。
	var economy_state := game_meta.duplicate()
	economy_state["buildings"] = economy_buildings
	if not _economy.import_state(economy_state)["ok"]:
		push_error("main scene: economy restore failed")
		return false
	if _town_square_placement_id > 0 and _economy.get_building_snapshot(_town_square_placement_id).is_empty():
		_economy.place_starter_building(_town_square_placement_id, TOWN_SQUARE_BUILDING_INDEX)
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
		var metadata: Dictionary = element.get("metadata", {})
		var placement_id := int(metadata.get("placement_id", -1))
		if placement_id <= 0 or metadata.get("is_paused", false) or metadata.get("is_constructing", false):
			continue
		if _has_staffed_production(int(metadata.get("definition_index", -1))):
			worksites[str(placement_id)] = game_meta["worksites"][save_id]
	_worker_manager.import_state({"worksites": worksites, "traffic": game_meta.get("traffic", {})})
	# 5) Restore plates for completed production buildings, using the same open entry as the worker manager.
	for placement_id in _placed_buildings:
		var placement := grid.get_placement(placement_id)
		var metadata: Dictionary = placement["metadata"]
		var definition_index := int(metadata.get("definition_index", -1))
		if metadata.get("is_constructing", false) or not _has_staffed_production(definition_index):
			continue
		if metadata.get("is_paused", false):
			_economy.set_assigned_workers(placement_id, 0)
			_ensure_worksite_status_plate(placement_id)
		elif worksites.has(str(placement_id)):
			var entry: Array = worksites[str(placement_id)]["entry_cell"]
			_ensure_worksite_status_plate(placement_id).set_recruitment_check(
				_worker_manager.is_walkable_cell.bind(Vector2i(int(entry[0]), int(entry[1]))))
		else:
			_register_new_worksite(placement_id, placement["origin"], placement["size"], definition_index)
	# 6) 工人：优先读元数据槽的 workers 表；旧存档没有时按开局配置补齐 5 人。
	var saved_workers: Dictionary = game_meta.get("workers", {})
	if saved_workers.is_empty():
		saved_workers = {}
		for index in TOWN_SQUARE_WORKER_CELLS.size():
			var plaza: Vector2i = TOWN_SQUARE_WORKER_CELLS[index]
			saved_workers["worker-%d" % (index + 1)] = {"plaza_cell": [plaza.x, plaza.y]}
	var worker_ids: Array = saved_workers.keys()
	worker_ids.sort()
	var texture_index := 0
	for worker_id in worker_ids:
		# 优先恢复到最后存档的实时位置；分离永久 plaza_cell 与初始坐标 initial_cell
		var worker_data: Dictionary = saved_workers[worker_id]
		var plaza_arr: Array = worker_data.get("plaza_cell", [0, 0])
		var plaza_cell := Vector2i(int(plaza_arr[0]), int(plaza_arr[1]))
		var cell_arr: Array = worker_data.get("cell", plaza_arr)
		var initial_cell := Vector2i(int(cell_arr[0]), int(cell_arr[1]))
		var display_name: String = str(worker_data.get("display_name", ""))
		_spawn_worker(str(worker_id), int(worker_data.get("avatar_index", texture_index)), plaza_cell, display_name, initial_cell)
		# 读档不恢复运输任务，货物归还全局库存；下次存档写入新工人的空货物。
		var in_flight_cargo: Dictionary = worker_data.get("cargo", {})
		if not in_flight_cargo.is_empty():
			_economy.refund(in_flight_cargo)
			# 果实此前尚未交付，恢复时转入全局库存才计经验。
			if worker_data.get("fruit_cargo", false):
				_economy.record_gather_exp(int(in_flight_cargo.get("crop", 0)))
				_queue_resource_stock_save()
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
	# 稳定 save_id 为空时按注册表现有规模生成，保证跨会话不重复。
	var generated_save_id := save_id.is_empty()
	if generated_save_id:
		save_id = "main.building.b%03d" % _next_building_save_index()
	var placement: Dictionary = grid.get_placement(placement_id)
	var meta: Dictionary = placement.get("metadata", {})
	_register_world_element(save_id, "building", origin, grid.footprint_anchor(origin, footprint), {
		"footprint": footprint,
		"asset_id": BUILDING_ASSET_PATHS[definition_index] if definition_index >= 0 and definition_index < PLAYER_BUILDING_COUNT else "",
		"metadata": {
			"name": building_name,
			"definition_index": definition_index,
			"placement_id": placement_id,
			"is_paused": bool(meta.get("is_paused", false)),
			"is_constructing": bool(meta.get("is_constructing", false)),
			"build_cost": meta.get("build_cost", {}),
			"delivered_materials": meta.get("delivered_materials", {}),
			"materials_complete": meta.get("materials_complete", false),
			"construction_progress": float(meta.get("construction_progress", 0.0)),
		},
	})
	_save_id_by_placement[placement_id] = save_id
	_placement_by_save_id[save_id] = placement_id
	if generated_save_id:
		# 先注册后统一保存：元数据槽引用的建筑元素必须先存在于注册表，且单次事务只构建一次快照。
		_save_world_async_if_dirty()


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


## 工人格变化 → 按索引对齐 role_<index> 小地图条目（transient，数量随 WorkerManager 变动）。
## 工人的持久化记录走元数据槽 workers 表（plaza_cell），此处不再单独写 worker 元素。
func _sync_worker_registry_cells(cells: Array) -> void:
	for index in cells.size():
		var cell: Vector2i = cells[index]
		_register_world_element("role_%d" % index, "role", cell, grid.cell_to_world_center(cell), {"transient": true})
	for index in range(cells.size(), _registered_role_count):
		_registry.remove("role_%d" % index)
	_registered_role_count = cells.size()


func _on_worker_road_built(cell: Vector2i) -> void:
	_register_world_element("main.road.%d_%d" % [cell.x, cell.y], "road", cell, grid.cell_to_world_center(cell))
	# 自动修路后台落盘：道路一旦落成即以注册表为权威，异步写盘防止工人铺路锁死主线程
	_save_world_async_if_dirty()
	if _kitchen_suggestion.get("status") == KITCHEN_SITE_BLOCKED:
		_queue_town_automation_refresh()


func _has_staffed_production(definition_index: int) -> bool:
	if definition_index < 0:
		return false
	var catalog: Dictionary = EconomyClass.BUILDING_CATALOG[definition_index]
	return int(catalog["required_workers"]) > 0 and not (catalog["production"] as Dictionary).is_empty()


## The manager keeps the worksite registered and only assigns workers while its entry is walkable.
func _register_new_worksite(placement_id: int, origin: Vector2i, footprint: Vector2i, definition_index: int) -> void:
	if not _has_staffed_production(definition_index):
		_worker_manager.refresh_assignments()
		return
	var entry_cell := origin + footprint
	var required_workers: int = EconomyClass.BUILDING_CATALOG[definition_index]["required_workers"]
	_worker_manager.add_worksite(placement_id, entry_cell, required_workers)
	_ensure_worksite_status_plate(placement_id).set_recruitment_check(_worker_manager.is_walkable_cell.bind(entry_cell))


func _ensure_worksite_status_plate(placement_id: int) -> WorksiteStatusPlateClass:
	if _worksite_status_plates.has(placement_id):
		return _worksite_status_plates[placement_id]
	var plate := WorksiteStatusPlateClass.new()
	building_layer.add_child(plate)
	plate.configure(_placed_buildings[placement_id], _economy, placement_id)
	plate.set_selected(placement_id == _selected_placed_id)
	_worksite_status_plates[placement_id] = plate
	return plate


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
	if load_result["loaded"] and _saved_elements_are_valid(_registry):
		_restore_decorations()
		var fruit_changed := _ensure_fruit_tree_states()
		var resource_changed := _ensure_resource_node_states()
		if fruit_changed or resource_changed:
			_registry.save_if_dirty(save_path)
		# Migration writes must finish before consumers query the incremental index.
		_resource_nodes.rebuild_index()
		_sync_gather_mark_icons()
		return true
	if load_result["loaded"]:
		_registry.clear()
	_generate_decorations()
	var save_result: Dictionary = _registry.save(save_path)
	if not save_result["ok"]:
		push_error("main scene: unable to save generated world: %s" % save_result["reason"])
	_resource_nodes.rebuild_index()
	return false


## 存档有效性：装饰约束保持原判据；其余 kind（building/road/worker/system）只校验基本字段，
## 由恢复流程自行跳过损坏条目，避免一条旧记录否决整份存档。
func _saved_elements_are_valid(registry: RegistryClass, manual_slot := false) -> bool:
	var decoration_count := 0
	for element in registry.snapshot():
		if element.get("scenario", "") != SCENARIO_ID or (manual_slot and element.get("transient", false)):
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
		var display_kind = element.get("metadata", {}).get("display_kind", "")
		var asset_id: String = element.get("asset_id", "")
		if not DECORATION_ASSETS.has(display_kind) or not DECORATION_ASSETS[display_kind].has(asset_id):
			return false
		if manual_slot and not ResourceLoader.exists(asset_id, "Texture2D"):
			return false
	return true


func _generate_decorations() -> void:
	var target_count := get_decoration_target_count()
	var rng := RandomNumberGenerator.new()
	if generation_seed == 0:
		rng.randomize()
	else:
		rng.seed = generation_seed
	# A few sparse groves keep early wood and fruit within reach of the plaza.
	var centers: Array[Vector2i] = []
	for near_center in [Vector2i(18, -6), Vector2i(-18, 6), Vector2i(-6, -18), Vector2i(6, 18)]:
		centers.append(near_center + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2)))
	# One cluster per distant block leaves wide gaps between clusters and more points per area.
	for y in range(BuildGridClass.MIN_CELL.y, BuildGridClass.MAX_CELL.y, DECORATION_BLOCK_SIZE):
		for x in range(BuildGridClass.MIN_CELL.x, BuildGridClass.MAX_CELL.x, DECORATION_BLOCK_SIZE):
			if x >= -60 and x < 60 and y >= -60 and y < 60:
				continue
			centers.append(Vector2i(x + rng.randi_range(5, 24), y + rng.randi_range(5, 24)))
	var index := 0
	for cluster_index in centers.size():
		var remaining_clusters := centers.size() - cluster_index - 1
		var remaining_nodes := target_count - index
		var count := rng.randi_range(maxi(3, remaining_nodes - remaining_clusters * 7),
			mini(7, remaining_nodes - remaining_clusters * 3))
		var cells: Array[Vector2i] = []
		for dy in range(-DECORATION_CLUSTER_RADIUS, DECORATION_CLUSTER_RADIUS + 1):
			for dx in range(-DECORATION_CLUSTER_RADIUS, DECORATION_CLUSTER_RADIUS + 1):
				cells.append(centers[cluster_index] + Vector2i(dx, dy))
		for node_index in count:
			var pick := rng.randi_range(0, cells.size() - 1)
			var cell := cells[pick]
			cells[pick] = cells.back()
			cells.pop_back()
			var kind: String = DECORATION_KINDS[node_index] if node_index < DECORATION_KINDS.size() else DECORATION_KINDS[rng.randi_range(0, DECORATION_KINDS.size() - 1)]
			var assets: Array = DECORATION_ASSETS[kind]
			var asset_id: String = assets.back() if cluster_index < 4 and node_index == 0 else assets[rng.randi_range(0, assets.size() - 1)]
			_register_decoration(index, kind, asset_id, cell)
			index += 1


func _register_decoration(index: int, kind: String, asset_id: String, cell: Vector2i) -> void:
	var resource_key := _resource_key_for_decoration("main.decoration.%03d" % (index + 1), kind)
	var capacity := _get_default_resource_capacity(kind, resource_key, asset_id)
	var is_food := (kind == "grass" or resource_key == "food" or asset_id.ends_with("item-005.png"))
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
			"crop_remaining": FOOD_RESOURCE_CAPACITY if (kind == "tree" or is_food) else 0,
			"resource_key": resource_key,
			"resource_remaining": capacity,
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
	var sprite := _add_decoration(load(asset_id) as Texture2D, grid.footprint_anchor(cell, Vector2i.ONE), cell)
	sprite.set_meta("registry_id", element_id)
	sprite.set_meta("display_kind", kind)
	sprite.set_meta("grid_cell", cell)
	sprite.set_meta("inspection", _decoration_inspection_snapshot(element_id, sprite.texture, cell))


## 资源点采集标记状态图标：锚定在装饰精灵正上方，与生产建筑状态牌同一世界层级。
func _sync_gather_mark_icon(element_id: String, sprite: Sprite2D, marked: bool) -> void:
	var existing: GatherMarkStatusIcon = _gather_mark_icons.get(element_id)
	if not marked:
		if is_instance_valid(existing):
			existing.queue_free()
		_gather_mark_icons.erase(element_id)
		return
	if is_instance_valid(existing):
		return
	# 多个资源点同时被标记时同名节点会被自动改名，name 仅作类型标识用，需在 add_child 后设置。
	var icon := GatherMarkStatusIconClass.new()
	icon.position = sprite.position + Vector2(0.0, -sprite.texture.get_height() * sprite.scale.y - 50.0)
	# force_readable_name=true 保持设置的原始 name，避免自动追加序号。
	decoration_layer.add_child(icon, true)
	icon.z_index = sprite.z_index + GRID_DEPTH_HALF_STEP_Z_STRIDE
	icon.name = "GatherMarkIcon"
	_gather_mark_icons[element_id] = icon


func _sync_gather_mark_icons() -> void:
	var marked_ids := {}
	for element_id in _resource_nodes.marked_ids():
		marked_ids[element_id] = true
	for child in decoration_layer.get_children():
		if child is Sprite2D and child.has_meta("registry_id"):
			var element_id := str(child.get_meta("registry_id"))
			_sync_gather_mark_icon(element_id, child, marked_ids.has(element_id))
	# 清理已移除装饰残留的图标。
	for element_id in _gather_mark_icons.keys():
		if not marked_ids.has(element_id):
			var icon: GatherMarkStatusIcon = _gather_mark_icons[element_id]
			if is_instance_valid(icon):
				icon.queue_free()
			_gather_mark_icons.erase(element_id)


## Tree crop is a persisted world resource. Existing saves acquire the first harvest
## stock once, while already depleted trees retain their explicit zero.
func _ensure_fruit_tree_states() -> bool:
	var changed := false
	for element in get_decoration_snapshot():
		var metadata: Dictionary = element.get("metadata", {})
		if metadata.get("display_kind", "") != "tree":
			continue
		var old_crop: int = int(metadata.get("crop_remaining", -1))
		if old_crop < 0:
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
		var resource_key := str(metadata.get("resource_key", ""))
		if not EconomyClass.RESOURCE_NAMES.has(resource_key):
			resource_key = _resource_key_for_decoration(str(element["id"]), kind)
		if resource_key.is_empty():
			continue
		var element_changed := false
		if metadata.get("resource_key", "") != resource_key:
			metadata["resource_key"] = resource_key
			element_changed = true
		var asset_id := str(element.get("asset_id", ""))
		var target_capacity := _get_default_resource_capacity(kind, resource_key, asset_id)
		var old_rem: int = int(metadata.get("resource_remaining", -1))
		if old_rem < 0:
			metadata["resource_remaining"] = target_capacity
			element_changed = true
		if not metadata.has("gather_marked"):
			metadata["gather_marked"] = false
			element_changed = true
		# 兼容旧存档：清理"已标记但已耗尽"的残留标记（旧版采集不清标记所致）。
		if metadata.get("gather_marked", false) and int(metadata.get("resource_remaining", 0)) <= 0:
			metadata["gather_marked"] = false
			metadata["gather_mark_auto"] = false
			element_changed = true
		if element_changed:
			_registry.update(element["id"], {"metadata": metadata})
			changed = true
	return changed


func _get_default_resource_capacity(kind: String, resource_key: String, asset_id: String = "") -> int:
	if resource_key == "food" or kind == "grass" or asset_id.ends_with("item-005.png"):
		return FOOD_RESOURCE_CAPACITY
	if kind == "tree" or resource_key == "wood":
		return TREE_RESOURCE_CAPACITY
	if kind == "stone" or STONE_RESOURCE_KEYS.has(resource_key):
		return STONE_RESOURCE_CAPACITY
	return 1000


## 资源库存已在注册表扣除，随后拆除对应的视觉和选中状态。
func _remove_resource_visual(element_id: String) -> void:
	for child in decoration_layer.get_children():
		if child is Sprite2D and str(child.get_meta("registry_id", "")) == element_id:
			child.queue_free()
	_sync_gather_mark_icon(element_id, null, false)
	if element_id == _selected_resource_element_id:
		_selected_resource_element_id = ""
		hud.clear_inspection()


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
	return _resource_nodes.find_nearest_marked(origin, excluded_resource_ids)


## WorkerManager 任务调度器查询：已标记资源点 id 列表，供 gather 任务入队与失效清理。
func marked_ids() -> Array[String]:
	return _resource_nodes.marked_ids()


## WorkerManager 任务调度器查询：资源点快照，供 gather 任务派发定位。
## 命名为 get_resource_node：旧名 get_node 会遮蔽 Node 原生方法，Godot 4.7 直接解析报错。
func get_resource_node(node_id: String) -> Dictionary:
	return _resource_nodes.get_node(node_id)


## 普通采集以注册表库存为准，部分采集延迟合并，采尽后立即排队保存。
func harvest_marked_resource(element_id: String, capacity: int) -> Dictionary:
	var element: Dictionary = _registry.get_element(element_id)
	if element.is_empty():
		return {"ok": false, "amount": 0}
	var original_metadata: Dictionary = element.get("metadata", {}).duplicate()
	var resource_key := str(original_metadata.get("resource_key", ""))
	var remaining := int(original_metadata.get("resource_remaining", 0))
	if not original_metadata.get("gather_marked", false) or remaining <= 0 or capacity <= 0 or not EconomyClass.RESOURCE_NAMES.has(resource_key):
		return {"ok": false, "amount": 0}
	var amount := mini(remaining, capacity)
	if amount >= remaining:
		# 耗尽走单次注销事务，后台异步写盘，防止工人采尽资源瞬时锁帧
		var removal: Dictionary = _registry.remove(element_id)
		if not removal["ok"]:
			return {"ok": false, "amount": 0}
		_economy.record_gather_exp(amount)
		# 返回后工人才登记在途货物，等本轮调用结束再截取完整快照。
		_save_world_async_if_dirty.call_deferred()
		_worker_manager.cancel_marked_resource_task(element_id)
		_remove_resource_visual(element_id)
		_auto_gather.queue_resource(resource_key)
		return {"ok": true, "amount": amount, "resource_key": resource_key, "remaining": 0}
	var metadata := original_metadata.duplicate()
	metadata["resource_remaining"] = remaining - amount
	if not _registry.update(element_id, {"metadata": metadata})["ok"]:
		return {"ok": false, "amount": 0}
	_economy.record_gather_exp(amount)
	if element_id == _selected_resource_element_id:
		_refresh_selected_resource_inspection()
	return {"ok": true, "amount": amount, "resource_key": resource_key, "remaining": remaining - amount}


func toggle_resource_collection(element_id: String) -> bool:
	if _persist_gather_mark_change(element_id, true, true):
		_worker_manager.mark_dispatch_pending()
		_sync_gather_mark_icons()
		if element_id == _selected_resource_element_id:
			_refresh_selected_resource_inspection()
		return true
	return false


func mark_auto_resource_collection(element_id: String) -> bool:
	if not _automation_ready or not _auto_gather.is_enabled():
		return false
	if _persist_gather_mark_change(element_id, true, false):
		_worker_manager.mark_dispatch_pending()
		_sync_gather_mark_icons()
		if element_id == _selected_resource_element_id:
			_refresh_selected_resource_inspection()
		return true
	return false


## 取消资源点采集标记：手动/自动标记均可取消，已认领的工人任务同步中止。
func cancel_resource_collection(element_id: String) -> bool:
	if not _persist_gather_mark_change(element_id, false, true):
		return false
	# Worker state changes only after the registry write commits.
	_worker_manager.cancel_marked_resource_task(element_id)
	_sync_gather_mark_icons()
	if _kitchen_suggestion.get("status") == KITCHEN_SITE_BLOCKED:
		_queue_town_automation_refresh()
	if element_id == _selected_resource_element_id:
		_refresh_selected_resource_inspection()
	return true


func _apply_auto_gather(snapshot: Dictionary) -> void:
	_auto_gather.apply_snapshot(snapshot)


func get_town_automation_state() -> Dictionary:
	var suggestions: Array[Dictionary] = []
	if not _kitchen_suggestion.is_empty():
		suggestions.append(_kitchen_suggestion.duplicate())
	return {
		"auto_gather_enabled": _auto_gather == null or _auto_gather.is_enabled(),
		"auto_build_enabled": _auto_build_enabled,
		"suggestions": suggestions,
	}


func _queue_town_automation_refresh() -> void:
	if not _automation_ready or _is_restarting or _automation_refresh_queued:
		return
	_automation_refresh_queued = true
	_refresh_town_automation.call_deferred()


func _kitchen_placement() -> Dictionary:
	var site := {}
	for placement_id in _placed_buildings:
		var placement := grid.get_placement(placement_id)
		var metadata: Dictionary = placement["metadata"]
		if metadata["definition_index"] == KITCHEN_BUILDING_INDEX:
			if not metadata.get("is_constructing", false):
				return placement
			site = placement
	return site


## Run the single kitchen decision against the settled ledger and registered buildings.
func _refresh_town_automation() -> void:
	_automation_refresh_queued = false
	if not _automation_ready or _is_restarting:
		return
	var snapshot := _economy.get_snapshot()
	var food := int(snapshot["food"])
	_kitchen_suggestion = {}
	var material_goal := {}
	if food < KITCHEN_FOOD_THRESHOLD:
		var kitchen := _kitchen_placement()
		if kitchen.is_empty() or kitchen["metadata"].get("is_constructing", false):
			var definition: Dictionary = _building_definitions[KITCHEN_BUILDING_INDEX]
			var cost: Dictionary = definition["cost"]
			var status := "已有工地"
			if kitchen.is_empty():
				status = "待放置" if _economy.validate_affordability(cost)["ok"] else "缺建材"
				if _auto_build_enabled:
					if status == "缺建材":
						material_goal = cost
					else:
						var origin = _find_auto_kitchen_origin(definition["size"])
						status = KITCHEN_SITE_BLOCKED
						if origin is Vector2i:
							var result := _commit_building_placement(KITCHEN_BUILDING_INDEX, origin, false)
							if result["ok"]:
								hud.append_log("居民已在主广场附近开工建造厨房")
								status = "已有工地"
								snapshot = _economy.get_snapshot()
							else:
								status = str(result["reason"])
			_kitchen_suggestion = {
				"id": KITCHEN_SUGGESTION_ID,
				"definition_index": KITCHEN_BUILDING_INDEX,
				"title": "建造厨房",
				"reason": "食物库存 %d，低于 %d" % [food, KITCHEN_FOOD_THRESHOLD],
				"status": status,
			}
	if _automation_material_goal != material_goal:
		_automation_material_goal = material_goal
		_auto_gather.set_required_stock(material_goal)
		_worker_manager.mark_dispatch_pending()
	_apply_auto_gather(snapshot)


## Try origins in stable distance order and leave existing roads and marked nodes untouched.
func _find_auto_kitchen_origin(footprint: Vector2i) -> Variant:
	var protected_cells := {}
	for node_id in _resource_nodes.marked_ids():
		protected_cells[_resource_nodes.get_node(node_id)["cell"]] = true
	if not _selected_resource_element_id.is_empty():
		var selected := _resource_nodes.get_node(_selected_resource_element_id)
		if not selected.is_empty():
			protected_cells[selected["cell"]] = true
	var square := get_town_square_placement()
	var center: Vector2i = square["origin"] + square["size"] / 2
	for distance in range(1, KITCHEN_SITE_RADIUS + 1):
		for dx in range(-distance, distance + 1):
			var dy := distance - absi(dx)
			var origin := center + Vector2i(dx, -dy)
			if _can_auto_place_kitchen(origin, footprint, protected_cells):
				return origin
			if dy > 0:
				origin.y += dy * 2
				if _can_auto_place_kitchen(origin, footprint, protected_cells):
					return origin
	return null


func _can_auto_place_kitchen(origin: Vector2i, footprint: Vector2i, protected_cells: Dictionary) -> bool:
	if not grid.can_place(origin, footprint):
		return false
	for y in footprint.y:
		for x in footprint.x:
			if protected_cells.has(origin + Vector2i(x, y)):
				return false
	# Construction uses the first open perimeter cell; completed kitchens use the fixed worksite entry.
	return _worker_manager.is_walkable_cell(origin + footprint) and _worker_manager.is_walkable_cell(
		_worker_manager.get_construction_entry_cell(origin, footprint))


func _town_square_center_cell() -> Vector2i:
	var placement := get_town_square_placement()
	if not placement.is_empty():
		var origin: Vector2i = placement["origin"]
		var size: Vector2i = placement["size"]
		if is_instance_valid(_worker_manager):
			return _worker_manager.get_construction_entry_cell(origin, size)
		return origin + Vector2i(size.x / 2, size.y / 2)
	return Vector2i.ZERO


## Isometric ground depth is projected Y: increasing x + y is closer to the camera.
## Static footprints use their exact grid centre in twice-depth units, so even footprints have no truncation bias.
## Workers use their actual or live drag target cell and win only an exact static-depth tie.
func _worker_render_z_index(cell: Vector2i) -> int:
	return _grid_depth_z_index(cell, GRID_DEPTH_WORKER_TIE_BREAK)


func _grid_depth_z_index(cell: Vector2i, tie_break: int) -> int:
	return _depth_z_index(_cell_depth_twice(cell), tie_break)


func _cell_depth_twice(cell: Vector2i) -> int:
	return (cell.x + cell.y) * 2


func _footprint_depth_twice(origin: Vector2i, footprint: Vector2i) -> int:
	return (origin.x + origin.y) * 2 + footprint.x - 1 + footprint.y - 1


func _depth_z_index(depth_twice: int, tie_break: int) -> int:
	return WORLD_DEPTH_Z_BASE + depth_twice * GRID_DEPTH_HALF_STEP_Z_STRIDE + tie_break


func _footprint_render_z_index(origin: Vector2i, footprint: Vector2i) -> int:
	return _depth_z_index(_footprint_depth_twice(origin, footprint), GRID_DEPTH_STATIC_TIE_BREAK)


func _apply_static_render_depth(sprite: Sprite2D, origin: Vector2i, footprint: Vector2i) -> void:
	sprite.z_index = _footprint_render_z_index(origin, footprint)


## 写入 gather_marked/gather_mark_auto 并落注册表；未真正改动时返回 false 且不触发持久化。
func _set_gather_mark(element_id: String, marked: bool, manual: bool) -> bool:
	var element: Dictionary = _registry.get_element(element_id)
	if element.is_empty():
		return false
	var metadata: Dictionary = element.get("metadata", {}).duplicate()
	if not EconomyClass.RESOURCE_NAMES.has(str(metadata.get("resource_key", ""))):
		return false
	if marked:
		if int(metadata.get("resource_remaining", 0)) <= 0 or metadata.get("gather_marked", false):
			return false
		metadata["gather_marked"] = true
		metadata["gather_mark_auto"] = not manual
	else:
		if not metadata.get("gather_marked", false):
			return false
		metadata["gather_marked"] = false
		metadata["gather_mark_auto"] = false
	return _registry.update(element_id, {"metadata": metadata})["ok"]


## Direct actions restore their original metadata if persistence fails.
func _persist_gather_mark_change(element_id: String, marked: bool, manual: bool) -> bool:
	var element: Dictionary = _registry.get_element(element_id)
	if element.is_empty():
		return false
	var original_metadata: Dictionary = element.get("metadata", {}).duplicate()
	if not _set_gather_mark(element_id, marked, manual):
		return false
	_mark_game_meta_dirty()
	if _registry.save_if_dirty(save_path)["ok"]:
		return true
	_registry.update(element_id, {"metadata": original_metadata})
	return false


## Coordinator commands mutate memory first, then persist one registry document.
func _apply_auto_gather_commands(commands: Array) -> void:
	if not _automation_ready or _is_restarting:
		return
	var changed: Array[Dictionary] = []
	for command in commands:
		var element_id := str(command.get("id", ""))
		var element: Dictionary = _registry.get_element(element_id)
		if element.is_empty():
			continue
		var original_metadata: Dictionary = element.get("metadata", {}).duplicate()
		var metadata := original_metadata.duplicate()
		var operation := str(command.get("op", ""))
		if operation == "mark" and _auto_gather.is_enabled() and not metadata.get("gather_marked", false) and int(metadata.get("resource_remaining", 0)) > 0:
			metadata["gather_marked"] = true
			metadata["gather_mark_auto"] = true
		elif operation == "unmark" and metadata.get("gather_marked", false) and metadata.get("gather_mark_auto", false):
			metadata["gather_marked"] = false
			metadata["gather_mark_auto"] = false
		else:
			continue
		if not _registry.update(element_id, {"metadata": metadata})["ok"]:
			for entry in changed:
				_registry.update(entry["id"], {"metadata": entry["metadata"]})
			return
		changed.append({"id": element_id, "metadata": original_metadata, "unmarked": operation == "unmark"})
	if changed.is_empty():
		return
	for entry in changed:
		if entry["unmarked"]:
			_worker_manager.cancel_marked_resource_task(entry["id"])
	# 自动标记可能由卸货中的账本通知触发，待工人清空货物后再取快照。
	_save_world_async_if_dirty.call_deferred()
	_sync_gather_mark_icons()
	_refresh_selected_resource_inspection()
	_worker_manager.mark_dispatch_pending()
	if _kitchen_suggestion.get("status") == KITCHEN_SITE_BLOCKED:
		_queue_town_automation_refresh()


## WorkerManager asks only on a discrete kitchen-shortage tick, never during frame updates.
func find_nearest_fruit_tree(origin: Vector2i, max_distance: int, excluded_tree_ids: Dictionary = {}) -> Dictionary:
	return _resource_nodes.find_nearest_fruit_tree(origin, max_distance, excluded_tree_ids)


func harvest_fruit_crop(element_id: String, capacity: int) -> Dictionary:
	var element: Dictionary = _registry.get_element(element_id)
	if element.is_empty():
		return {"ok": false, "amount": 0}
	var original_metadata: Dictionary = element.get("metadata", {}).duplicate()
	if original_metadata.get("display_kind", "") != "tree":
		return {"ok": false, "amount": 0}
	var remaining: int = int(original_metadata.get("crop_remaining", 0))
	var amount := mini(remaining, capacity)
	if amount <= 0:
		return {"ok": false, "amount": 0}
	var metadata := original_metadata.duplicate()
	metadata["crop_remaining"] = remaining - amount
	if not _registry.update(element_id, {"metadata": metadata})["ok"]:
		return {"ok": false, "amount": 0}
	if metadata["crop_remaining"] <= 0:
		_registry.remove(element_id)
		_remove_resource_visual(element_id)
	_save_world_async_if_dirty.call_deferred()
	return {"ok": true, "amount": amount, "remaining_crop": remaining - amount}


## 任务取消时优先返还果树。返还失败后 WorkerManager 会将这批果实转入全局库存。
func return_fruit_crop(element_id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	var element: Dictionary = _registry.get_element(element_id)
	if element.is_empty():
		_economy.record_gather_exp(amount)
		return false
	var metadata: Dictionary = element.get("metadata", {})
	metadata["crop_remaining"] = int(metadata.get("crop_remaining", 0)) + amount
	if not _registry.update(element_id, {"metadata": metadata})["ok"]:
		_economy.record_gather_exp(amount)
		return false
	# 返还与清空工人货物写入同一份快照。
	_save_world_async_if_dirty.call_deferred()
	return true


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
		_mark_game_meta_dirty()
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
		item_bar.remove_child(child)
		child.queue_free()
	_card_buttons.clear()
	item_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	for definition in _building_definitions:
		if definition["category"] != category:
			continue
		var definition_index: int = definition["definition_index"]
		var button := Button.new()
		button.name = "BuildCard_%d" % definition_index
		button.accessibility_name = definition["name"]
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.clip_contents = true
		# 悬浮提示走 HUD 自制面板（无延迟、ICON 成本、避开光标），不再用系统 tooltip。
		button.mouse_entered.connect(hud.show_build_card_tooltip.bind(definition, button))
		button.mouse_exited.connect(hud.hide_build_card_tooltip)
		# 切换分类会释放旧卡片、按下进入放置模式，两种时机都必须收起提示。
		button.tree_exited.connect(hud.hide_build_card_tooltip)
		button.pressed.connect(hud.hide_build_card_tooltip)
		button.set_meta("definition_index", definition_index)
		button.pressed.connect(_select_building.bind(definition_index))
		hud.configure_build_card(button)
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
	preview.texture = _building_choices[index]
	preview.hframes = 1
	preview.vframes = 1
	preview.frame = 0
	preview.flip_h = false
	preview.flip_v = false
	var transparent_bottom := _texture_metrics.get_bottom_padding(preview.texture)
	preview.offset = Vector2(0.0, -preview.texture.get_height() * 0.5 + transparent_bottom)
	preview.scale = _scale_for_width(preview.texture, _building_projection_width(definition["size"]))
	preview.modulate = Color(1.0, 1.0, 1.0, 0.58)
	preview.visible = true
	_preview_enabled = true
	_hover_dirty = true # 进入建造模式后 hover 立即清空一次
	_set_card_selection(_selected_index)
	hint_label.text = "建造模式 · 左键放置 · H 镜像预览 · Q/Esc 取消"
	_clear_selected_worker_detail()
	hud.clear_inspection()
	_update_grid_status()


func _exit_build_mode() -> void:
	if _moving_placement_id > 0:
		_restore_moving_building()
	camera.set_input_blocked(false)
	_preview_enabled = false
	_hover_dirty = true # 退出建造模式后 hover 立即恢复一次
	_last_preview_info_origin = Vector2i(-99999, -99999)
	_last_preview_info_index = -1
	_last_preview_moving_id = -1
	_preview_info_dirty = false
	preview.hframes = 1
	preview.vframes = 1
	preview.flip_h = false
	preview.flip_v = false
	preview.visible = false
	grid.set_preview(Vector2i.ZERO, Vector2i.ONE, false)
	_set_card_selection(-1)
	hint_label.text = "浏览模式 · 1格=1m · 中心原点 (0,0) · 点击下方建筑进入建造"
	_clear_selected_worker_detail()
	hud.clear_inspection()
	hud.hide_construction_info()
	_set_grid_status("WORLD 300×300 · 1格=1m · 中心原点 (0,0) · 浏览模式")


func _place_selected(screen_position: Vector2) -> void:
	var definition: Dictionary = _building_definitions[_selected_index]
	var footprint: Vector2i = _moving_size if _moving_placement_id > 0 else definition["size"]
	# 落点以本次点击事件的坐标为准：_process 里的预览基于 get_mouse_position()，
	# 在注入点击（无前置 mouse move）或快速点击时会滞后一帧，导致建筑落到旧光标处。
	var origin := _placement_origin_for_screen(screen_position, footprint)
	grid.set_preview(origin, footprint, true, _moving_placement_id)
	preview.position = grid.footprint_anchor(origin, footprint)
	# 确认沿用预览规则：允许覆盖道路，移动时忽略本建筑的原占地。
	if not grid.is_preview_valid() or not grid.can_place(origin, footprint, true, _moving_placement_id):
		_reject_placement("当前位置不可放置 · 请避开边界或非道路占用格")
		return
	if _moving_placement_id > 0:
		_complete_building_move(origin)
		return
	var result := _commit_building_placement(_selected_index, origin, true)
	if not result["ok"]:
		_reject_placement(result["reason"])
		return
	_select_building_for_inspection(result["placement_id"])
	var harvested: Dictionary = result["harvested"]
	if not harvested.is_empty():
		hint_label.text = "%s 已放置（%d×%d）· 扣费 %s · 收获 %s · 右键或 Delete 删除" % [definition["name"], footprint.x, footprint.y, _format_cost(definition["cost"]), _format_cost_delta(harvested, "+")]
		hud.append_log("%s 放置成功，%s；清理装饰并收获 %s" % [definition["name"], _format_cost_delta(definition["cost"], "-"), _format_cost_delta(harvested, "+")])
	else:
		hint_label.text = "%s 已放置（%d×%d）· 扣费 %s · 右键或 Delete 删除" % [definition["name"], footprint.x, footprint.y, _format_cost(definition["cost"])]
		hud.append_log("%s 放置成功，%s" % [definition["name"], _format_cost_delta(definition["cost"], "-")])
	if result["removed_roads"] > 0:
		hint_label.text += " · 覆盖并拆除 %d 格道路" % result["removed_roads"]
	hud.hide_construction_info()
	ui_sound_effects.play_building_placed()


## Shared placement transaction. Worker pickup charges the catalog cost after registration.
func _commit_building_placement(definition_index: int, origin: Vector2i, allow_road_override: bool) -> Dictionary:
	var definition: Dictionary = _building_definitions[definition_index]
	var footprint: Vector2i = definition["size"]
	if not grid.can_place(origin, footprint, allow_road_override):
		return {"ok": false, "reason": "当前位置不可放置"}
	var removed_road_cells: Array[Vector2i] = []
	if allow_road_override:
		removed_road_cells = _remove_roads_in_footprint(origin, footprint)
	var sprite := _add_building(definition["texture"], origin, footprint)
	var placement_id := grid.place(origin, footprint, {
		"definition_index": definition_index,
		"name": definition["name"],
		"cost": definition["cost"],
		"production": definition["production"],
	})
	if placement_id < 0:
		sprite.queue_free()
		_restore_roads(removed_road_cells)
		return {"ok": false, "reason": "当前位置不可放置"}
	# 占地锁定后由经济服务原子完成扣费与生产状态登记。
	var placement_result := _economy.place_building(placement_id, definition_index)
	if not placement_result["ok"]:
		grid.remove_at(origin)
		sprite.queue_free()
		_restore_roads(removed_road_cells)
		return placement_result
	# Decorative state must persist before this placement becomes visible or earns yield.
	var clear_result := _clear_decorations_in_footprint(origin, footprint)
	if not clear_result["ok"]:
		grid.remove_at(origin)
		_economy.rollback_placed_building(placement_id)
		sprite.queue_free()
		_restore_roads(removed_road_cells)
		return {"ok": false, "reason": "装饰清理保存失败 · 本次放置已取消"}
	# 放置成功：被拆道路同步从注册表注销，避免读档后在建筑占地内复活。
	_unregister_roads(removed_road_cells)
	sprite.set_meta("placement_id", placement_id)
	_placed_buildings[placement_id] = sprite
	var placement: Dictionary = grid.get_placement(placement_id)
	if not placement.is_empty() and definition_index != TOWN_SQUARE_BUILDING_INDEX:
		var meta: Dictionary = placement.get("metadata", {})
		meta["is_constructing"] = true
		meta["construction_progress"] = 0.0
		meta["definition_index"] = definition_index
		meta["real_texture_path"] = BUILDING_ASSET_PATHS[definition_index]
		var cost: Dictionary = definition.get("cost", {})
		meta["build_cost"] = cost.duplicate()
		meta["delivered_materials"] = {}
		meta["materials_complete"] = cost.is_empty()
		_worker_manager.add_construction_task(placement_id, origin, footprint, self)
	if not placement.get("metadata", {}).get("is_constructing", false):
		_register_new_worksite(placement_id, origin, footprint, definition_index)
	var harvested: Dictionary = clear_result["harvested"]
	if not harvested.is_empty():
		_building_transaction_active = true
		_economy.refund(harvested)
		_building_transaction_active = false
	_register_building_element(placement_id, origin, footprint, definition["name"])
	_queue_town_automation_refresh()
	return {"ok": true, "placement_id": placement_id, "harvested": harvested, "removed_roads": removed_road_cells.size()}


## 建筑占地覆盖道路的事务化处理：返回被拆道路格列表，失败时按列表完整回滚（含注册表）。
func _remove_roads_in_footprint(origin: Vector2i, footprint: Vector2i) -> Array[Vector2i]:
	var removed: Array[Vector2i] = []
	for y in footprint.y:
		for x in footprint.x:
			var cell := Vector2i(origin.x + x, origin.y + y)
			if _road_network.has_road(cell):
				_road_network.remove_road(cell)
				removed.append(cell)
	return removed


func _restore_roads(cells: Array[Vector2i]) -> void:
	for cell in cells:
		_road_network.place_road(cell)
		_register_world_element("main.road.%d_%d" % [cell.x, cell.y], "road", cell, grid.cell_to_world_center(cell))


func _unregister_roads(cells: Array[Vector2i]) -> void:
	for cell in cells:
		_registry.remove("main.road.%d_%d" % [cell.x, cell.y])


## 放置被拒反馈：复用底部 Hint 控件，红色闪现 1.6 秒；同时写一条操作日志。
func _reject_placement(reason: String) -> void:
	hint_label.text = reason
	hint_label.add_theme_color_override("font_color", TownUiTheme.TEXT_DANGER)
	hud.append_log(reason)
	get_tree().create_timer(1.6).timeout.connect(_clear_reject_flash)


func _clear_reject_flash() -> void:
	hint_label.remove_theme_color_override("font_color")


func _format_cost(cost: Dictionary) -> String:
	if cost.is_empty():
		return "无"
	var parts: Array[String] = []
	for resource in cost:
		parts.append("%d" % [cost[resource]])
	return " · ".join(parts)


func _format_cost_progress(cost: Dictionary, delivered: Dictionary) -> String:
	if cost.is_empty():
		return "无"
	var parts: Array[String] = []
	for resource in cost:
		var req: int = int(cost[resource])
		var del: int = int(delivered.get(resource, 0))
		parts.append("%d/%d" % [del, req])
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


## 资源快照变化：按需更新自动采集与详情面板，避免每秒 tick 冗余刷新
func _on_resources_changed(snapshot: Dictionary) -> void:
	if _automation_ready and not _is_restarting:
		# The coordinator can handle ordinary stock notifications immediately. Kitchen orders
		# and stock emitted inside building transactions use the settled ledger instead.
		if not _building_transaction_active and not _auto_build_enabled:
			_apply_auto_gather(snapshot)
		_queue_town_automation_refresh()
	if _preview_enabled:
		_preview_info_dirty = true
	_refresh_selected_building_inspection()


func _refresh_selected_building_inspection() -> void:
	if _selected_placed_id > 0:
		var current_snap := _economy.get_building_snapshot(_selected_placed_id)
		if not current_snap.is_empty():
			var upkeep: Dictionary = current_snap["upkeep_per_second"]
			var snap_key := str([upkeep, current_snap["output_per_second"], current_snap["assigned_workers"],
				current_snap["present_workers"], current_snap["storage_inventory"], _economy.validate_affordability(upkeep)["ok"]])
			if snap_key != _last_synced_building_snap_key:
				_last_synced_building_snap_key = snap_key
				_sync_building_detail()


func _add_item(parent: Node2D, texture: Texture2D, foot_position: Vector2, display_scale: Vector2 = Vector2.ONE) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.position = foot_position
	# Offset visually shifts the sprite so its lowest non-transparent pixel touches foot_position
	var transparent_bottom := _texture_metrics.get_bottom_padding(texture)
	sprite.offset = Vector2(0.0, -texture.get_height() * 0.5 + transparent_bottom)
	sprite.scale = display_scale
	parent.add_child(sprite)
	MapItemClickFeedbackClass.prepare(sprite)
	return sprite


const ANIMATED_BUILDING_TEXTURE = preload("res://assets/processed/main/building/building_anim.png")
const AnimatedBuildingSprite = preload("res://src/world/animated_building_sprite.gd")

func _anim_building_scale(texture: Texture2D, footprint: Vector2i, hframes: int = 4, vframes: int = 2) -> Vector2:
	var frame_w := float(texture.get_width() / hframes)
	var display_width := _building_projection_width(footprint)
	var scale_x := display_width / maxf(frame_w, 1.0)
	var scale_y := scale_x * anim_y_stretch
	return Vector2(scale_x, scale_y)


func _refresh_anim_building_projections() -> void:
	for placement_id in _placed_buildings:
		var sprite := _placed_buildings[placement_id] as AnimatedBuildingSprite
		if not is_instance_valid(sprite):
			continue
		var placement := grid.get_placement(placement_id)
		var origin: Vector2i = placement["origin"]
		var footprint: Vector2i = placement["size"]
		sprite.scale = _anim_building_scale(sprite.texture, footprint, sprite.hframes, sprite.vframes)
		sprite.position = grid.footprint_anchor(origin, footprint)
		sprite.set_alignment_adjustment(anim_y_offset)
		MapItemClickFeedbackClass.prepare(sprite)
		if sprite == _moving_sprite:
			preview.scale = sprite.scale
			preview.frame = sprite.frame
			preview.offset = sprite.offset
			_preview_info_dirty = true


func _add_building(texture: Texture2D, origin: Vector2i, footprint: Vector2i, is_constructing: bool = true) -> Sprite2D:
	if texture == TOWN_SQUARE_TEXTURE:
		var display_scale := _scale_for_width(texture, _building_projection_width(footprint))
		display_scale *= TASK_PLAZA_SCALE_MULTIPLIER
		var sprite := _add_item(role_layer, texture, _building_visible_bottom_anchor(texture, origin, footprint, display_scale), display_scale)
		_apply_static_render_depth(sprite, origin, footprint)
		return sprite
	if not is_constructing:
		var display_scale := _scale_for_width(texture, _building_projection_width(footprint))
		var sprite := _add_item(building_layer, texture, _building_visible_bottom_anchor(texture, origin, footprint, display_scale), display_scale)
		_apply_static_render_depth(sprite, origin, footprint)
		return sprite
		
	var use_texture := ANIMATED_BUILDING_TEXTURE
	var hframes := 4
	var vframes := 2
	var display_scale := _anim_building_scale(use_texture, footprint, hframes, vframes)
	
	var sprite := AnimatedBuildingSprite.new()
	sprite.texture = use_texture
	sprite.hframes = hframes
	sprite.vframes = vframes
	sprite.scale = display_scale
	sprite.setup_alignment(anim_y_offset)
	sprite.position = grid.footprint_anchor(origin, footprint)
	_apply_static_render_depth(sprite, origin, footprint)
	building_layer.add_child(sprite)
	MapItemClickFeedbackClass.prepare(sprite)
	return sprite


func get_construction_status(placement_id: int) -> Dictionary:
	var placement: Dictionary = grid.get_placement(placement_id)
	if placement.is_empty():
		return {}
	var meta: Dictionary = placement.get("metadata", {})
	if not meta.get("is_constructing", false):
		return {}
	var cost: Dictionary = meta.get("build_cost", {})
	var delivered: Dictionary = meta.get("delivered_materials", {})
	var materials_needed: Dictionary = {}
	var complete := true
	for key in cost:
		var req: int = int(cost[key])
		var del: int = int(delivered.get(key, 0))
		if del < req:
			materials_needed[key] = req - del
			complete = false
	meta["materials_complete"] = complete
	
	var total_req := 0
	var total_del := 0
	for key in cost:
		total_req += int(cost[key])
		total_del += mini(int(delivered.get(key, 0)), int(cost[key]))
	var mat_ratio := 1.0 if total_req <= 0 else float(total_del) / float(total_req)

	var sprite: Sprite2D = _placed_buildings.get(placement_id)
	if is_instance_valid(sprite) and (sprite is AnimatedBuildingSprite):
		var anim_sprite: AnimatedBuildingSprite = sprite as AnimatedBuildingSprite
		if not complete:
			anim_sprite.update_status_bar(true, mat_ratio, "收集建材 %d%%" % int(mat_ratio * 100.0))
			anim_sprite.set_frame_by_ratio(mat_ratio * 0.5)
		else:
			anim_sprite.update_status_bar(false, anim_sprite.progress, "建造中 %d%%" % int(anim_sprite.progress * 100.0))
			anim_sprite.set_frame_by_ratio(0.5 + anim_sprite.progress * 0.5)

	return {
		"is_constructing": true,
		"materials_needed": materials_needed,
		"materials_complete": complete,
		"materials_ratio": mat_ratio,
		"progress": meta.get("construction_progress", 0.0),
	}


func pickup_construction_material(placement_id: int, max_amount: int) -> Dictionary:
	var status := get_construction_status(placement_id)
	var needed: Dictionary = status.get("materials_needed", {})
	if needed.is_empty():
		return {}
	var snapshot: Dictionary = _economy.get_snapshot()
	for key in needed:
		var need_amount: int = int(needed[key])
		var avail_amount: int = int(snapshot.get(key, 0))
		var pickup_amount := mini(mini(need_amount, max_amount), avail_amount)
		if pickup_amount > 0:
			if _economy.charge({key: pickup_amount}):
				return {key: pickup_amount}
	return {}


func refund_construction_material(cargo: Dictionary) -> void:
	for key in cargo:
		var amount: int = int(cargo[key])
		if amount > 0:
			_economy.refund({key: amount})


func deliver_construction_material(placement_id: int, cargo: Dictionary) -> void:
	var placement: Dictionary = grid.get_placement(placement_id)
	if placement.is_empty():
		return
	var meta: Dictionary = placement.get("metadata", {})
	var delivered: Dictionary = meta.get("delivered_materials", {})
	var cost: Dictionary = meta.get("build_cost", {})
	var surplus := {}
	# Several haulers may pick up before any one delivers. Credit only the remaining cost.
	for key in cargo:
		var current := int(delivered.get(key, 0))
		var amount := int(cargo[key])
		var accepted := mini(amount, maxi(0, int(cost.get(key, 0)) - current))
		if accepted > 0:
			delivered[key] = current + accepted
		if accepted < amount:
			surplus[key] = amount - accepted
	meta["delivered_materials"] = delivered
	if not surplus.is_empty():
		_economy.refund(surplus)
	get_construction_status(placement_id)
	_sync_building_element_construction_meta(placement_id)
	_mark_game_meta_dirty()
	if placement_id == _selected_placed_id:
		_sync_building_detail()


func advance_building_construction(placement_id: int, delta: float) -> bool:
	var sprite: Sprite2D = _placed_buildings.get(placement_id)
	if not is_instance_valid(sprite) or not (sprite is AnimatedBuildingSprite):
		return true
	var status := get_construction_status(placement_id)
	if not status.get("materials_complete", false):
		return false
	var anim_sprite: AnimatedBuildingSprite = sprite as AnimatedBuildingSprite
	var finished: bool = anim_sprite.advance_construction(delta)
	var placement: Dictionary = grid.get_placement(placement_id)
	if not placement.is_empty():
		var meta: Dictionary = placement.get("metadata", {})
		meta["construction_progress"] = anim_sprite.progress
		_sync_building_element_construction_meta(placement_id)
		if placement_id == _selected_placed_id:
			_sync_building_detail()
	if finished:
		_complete_building_construction(placement_id)
		return true
	return false


func _complete_building_construction(placement_id: int) -> void:
	var sprite: Sprite2D = _placed_buildings.get(placement_id)
	var placement: Dictionary = grid.get_placement(placement_id)
	if placement.is_empty():
		return
	var origin: Vector2i = placement["origin"]
	var footprint: Vector2i = placement["size"]
	var definition_index: int = int(placement.get("metadata", {}).get("definition_index", 0))
	var real_texture_path: String = str(placement.get("metadata", {}).get("real_texture_path", BUILDING_ASSET_PATHS[mini(definition_index, BUILDING_ASSET_PATHS.size() - 1)]))
	var real_texture: Texture2D = load(real_texture_path) as Texture2D
	
	var display_scale := _scale_for_width(real_texture, _building_projection_width(footprint))
	var foot_position := _building_visible_bottom_anchor(real_texture, origin, footprint, display_scale)
	var static_sprite := _add_item(building_layer, real_texture, foot_position, display_scale)
	_apply_static_render_depth(static_sprite, origin, footprint)
	static_sprite.set_meta("placement_id", placement_id)
	
	_placed_buildings[placement_id] = static_sprite
	if is_instance_valid(sprite):
		sprite.queue_free()
		
	var metadata: Dictionary = placement.get("metadata", {})
	metadata["is_constructing"] = false
	metadata["construction_progress"] = 1.0
	var save_id := _building_save_id(placement_id)
	if not save_id.is_empty():
		_register_building_element(save_id, placement_id, origin, footprint, str(metadata.get("name", "建筑")))
	_economy.complete_construction(placement_id)
	_register_new_worksite(placement_id, origin, footprint, definition_index)
	_queue_town_automation_refresh()
	ui_sound_effects.play_construction_complete()
	
	hud.append_log("%s 建造完成！" % metadata.get("name", "建筑"))
	if placement_id == _selected_placed_id:
		_sync_building_detail()


func _add_decoration(texture: Texture2D, foot_position: Vector2, cell: Vector2i) -> Sprite2D:
	var sprite := _add_item(decoration_layer, texture, foot_position, _scale_for_width(texture, DECORATION_CROWN_METERS * RENDER_PIXELS_PER_METER / METERS_PER_CELL))
	_apply_static_render_depth(sprite, cell, Vector2i.ONE)
	# 按可视矩形覆盖的全部格子注册：树冠向上溢出数格，单格注册会导致树冠像素拾取不到。
	_decoration_hit_index.insert(sprite, _cells_covered_by_sprite(sprite, cell))
	sprite.set_meta("inspection", _display_inspection_snapshot(texture, "装饰", foot_position))
	return sprite


## 计算精灵可视矩形（贴图 AABB）覆盖的格子集合，必然包含脚下格。
## 逐格用“格菱形的外接矩形”与贴图 AABB 做相交测试，少量过注册无害（最终由逐像素命中裁决）。
func _cells_covered_by_sprite(sprite: Sprite2D, foot_cell: Vector2i) -> Array[Vector2i]:
	if sprite.texture == null:
		return [foot_cell]
	var tex_size := Vector2(sprite.texture.get_size())
	var local_top_left: Vector2 = sprite.offset - (tex_size * 0.5 if sprite.centered else Vector2.ZERO)
	var local_rect := Rect2(local_top_left, tex_size)
	# 贴图 AABB（世界坐标）：四角经 to_global 变换后取包围盒。
	var aabb := Rect2(sprite.to_global(local_rect.position), Vector2.ZERO)
	for corner in [local_rect.position + Vector2(tex_size.x, 0.0), local_rect.position + Vector2(0.0, tex_size.y), local_rect.end]:
		aabb = aabb.expand(sprite.to_global(corner))
	# 格菱形外接矩形半径：相邻格中心偏移即 (半宽, 半高)。
	var step: Vector2 = grid.cell_to_world_center(foot_cell + Vector2i(1, 0)) - grid.cell_to_world_center(foot_cell)
	var half := Vector2(absf(step.x), absf(step.y))
	# 等距变换是线性可逆的：AABB 覆盖的格必在四角格坐标的包围盒内。
	var corner_cells: Array[Vector2i] = [
		grid.world_to_cell(aabb.position),
		grid.world_to_cell(Vector2(aabb.end.x, aabb.position.y)),
		grid.world_to_cell(Vector2(aabb.position.x, aabb.end.y)),
		grid.world_to_cell(aabb.end),
	]
	var min_cell := corner_cells[0]
	var max_cell := corner_cells[0]
	for corner_cell in corner_cells:
		min_cell = Vector2i(mini(min_cell.x, corner_cell.x), mini(min_cell.y, corner_cell.y))
		max_cell = Vector2i(maxi(max_cell.x, corner_cell.x), maxi(max_cell.y, corner_cell.y))
	var cells: Array[Vector2i] = []
	for y in range(min_cell.y, max_cell.y + 1):
		for x in range(min_cell.x, max_cell.x + 1):
			var candidate := Vector2i(x, y)
			var cell_rect := Rect2(grid.cell_to_world_center(candidate) - half, half * 2.0)
			if cell_rect.intersects(aabb):
				cells.append(candidate)
	if not cells.has(foot_cell):
		cells.append(foot_cell)
	return cells


func _add_role(texture: Texture2D, foot_position: Vector2) -> Sprite2D:
	var display_scale := _scale_for_height(texture, ROLE_HEIGHT_METERS * ROLE_VISUAL_SCALE * RENDER_PIXELS_PER_METER / METERS_PER_CELL)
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
	return grid.footprint_anchor(origin, footprint)


func _building_center_anchor(origin: Vector2i, footprint: Vector2i) -> Vector2:
	var diamond_bottom := grid.footprint_anchor(origin, footprint)
	return diamond_bottom - Vector2(0.0, float(footprint.x + footprint.y) * grid._half_height * 0.5)


## The construction HUD lives in canvas space, so project the sprite's visible top through Camera2D.
func _preview_visible_top_screen_position() -> Vector2:
	var top := preview.get_rect().position.y
	if _moving_sprite is AnimatedBuildingSprite:
		top += (_moving_sprite as AnimatedBuildingSprite).get_frame_visible_top()
	return camera.world_to_screen(preview.to_global(Vector2(0.0, top)))


func _refresh_preview_construction_info() -> void:
	var footprint: Vector2i = _moving_size if _moving_placement_id > 0 else _building_definitions[_selected_index]["size"]
	var definition: Dictionary = _building_definitions[_selected_index]
	hud.show_construction_info(
		definition,
		footprint,
		grid.is_preview_valid(),
		_preview_visible_top_screen_position(),
	)


func _scale_for_height(texture: Texture2D, display_height: float) -> Vector2:
	return Vector2.ONE * display_height / maxf(float(texture.get_height()), 1.0)


## Stable bridge for HUD controls. Action names stay English so UI art/localization
## can change without altering gameplay behavior; Chinese aliases are accepted too.
## 三个手动位都读取已提交的快照；空位和损坏档案仍可覆盖保存。
func get_save_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	for slot in range(1, 4):
		var path := _save_slot_path(slot)
		var committed_path := RegistryClass.committed_save_path(path)
		var exists := FileAccess.file_exists(committed_path)
		var candidate := RegistryClass.new()
		var result := _read_save_slot(candidate, path) if exists else {"ok": false}
		slots.append({
			"slot": slot,
			"exists": exists,
			"valid": result["ok"],
			"town_name": result.get("town_name", ""),
			"modified_at": int(FileAccess.get_modified_time(committed_path)) if exists else 0,
		})
	return slots


func save_game_slot(slot: int) -> Dictionary:
	if slot < 1 or slot > 3:
		return {"ok": false, "reason": "无效的存档位"}
	if _registry == null or _is_restarting:
		return {"ok": false, "reason": "游戏状态尚未就绪"}
	var metadata_result := _persist_game_meta()
	if not metadata_result["ok"]:
		return metadata_result
	return _registry.save_snapshot(_save_slot_path(slot))


func load_game_slot(slot: int) -> Dictionary:
	if slot < 1 or slot > 3:
		return {"ok": false, "reason": "无效的存档位"}
	var tree := get_tree()
	if _registry == null or _is_restarting or tree == null or tree.current_scene != self:
		return {"ok": false, "reason": "游戏状态尚未就绪"}
	var candidate := RegistryClass.new()
	var result := _read_save_slot(candidate, _save_slot_path(slot))
	if not result["ok"]:
		return result
	var next_scene := _instantiate_main_scene()
	if next_scene == null:
		return {"ok": false, "reason": "无法创建主场景"}
	next_scene._loaded_save_slot = slot
	# 预检通过后先排空旧写入，再安装快照。切换场景时旧节点不得执行退出保存。
	_registry.flush_async_saves()
	result = candidate.save_snapshot(save_path)
	if not result["ok"]:
		next_scene.free()
		return result
	_switch_main_scene(next_scene)
	return {"ok": true}


func _instantiate_main_scene() -> Node:
	var packed := load(scene_file_path) as PackedScene
	var next_scene := packed.instantiate() if packed != null else null
	if next_scene != null:
		next_scene.save_path = save_path
		next_scene.generation_seed = generation_seed
	return next_scene


func _switch_main_scene(next_scene: Node) -> void:
	_is_restarting = true
	_save_timer.stop()
	_resource_stock_save_timer.stop()
	get_tree().change_scene_to_node(next_scene)


func _save_slot_path(slot: int) -> String:
	return "%s.slot-%d.json" % [save_path.get_basename(), slot]


func _read_save_slot(candidate: RegistryClass, path: String) -> Dictionary:
	var result := candidate.load(path)
	if not result["ok"]:
		return result
	if not result["loaded"]:
		return {"ok": false, "reason": "存档位为空"}
	var metadata_element := candidate.get_element(_game_meta_slot())
	var metadata: Dictionary = metadata_element.get("metadata", {})
	if metadata_element.get("kind") != "system" or not _saved_elements_are_valid(candidate, true) or not _valid_slot_world(candidate, metadata):
		return {"ok": false, "reason": "存档内容损坏"}
	return {"ok": true, "town_name": metadata.get("town_name", "开拓者小镇")}


## 只读校验恢复流程会使用的几何、资产与账本引用，避免坏档进入新场景后才失败。
func _valid_slot_world(candidate: RegistryClass, metadata: Dictionary) -> bool:
	if not _valid_slot_ledger(metadata.get("resources")):
		return false
	var town_square_id = metadata.get("town_square_save_id", "main.building.town_square")
	if not town_square_id is String or not metadata.get("town_name", "") is String:
		return false
	for key in ["auto_gather_enabled", "auto_build_enabled"]:
		if not metadata.get(key, false) is bool:
			return false
	if not _slot_integer_in_range(metadata.get("town_level", 1), 1, EconomyClass.MAX_TOWN_LEVEL):
		return false
	for key in ["town_exp", "tick_count"]:
		if not _slot_integer_in_range(metadata.get(key, 0), 0):
			return false
	var first_built = metadata.get("first_built_ids", [])
	if not first_built is Array and not first_built is Dictionary:
		return false
	for id in first_built:
		if not id is String or (first_built is Dictionary and not first_built[id] is bool):
			return false
	var building_states = metadata.get("buildings")
	var worksites = metadata.get("worksites")
	var workers = metadata.get("workers")
	var traffic = metadata.get("traffic")
	if not building_states is Dictionary or not worksites is Dictionary or not workers is Dictionary or not traffic is Dictionary:
		return false
	for element in candidate.elements_by_kind("decoration", SCENARIO_ID):
		var attributes: Dictionary = element["metadata"]
		for key in ["resource_remaining", "crop_remaining"]:
			if not _slot_integer_in_range(attributes.get(key, 0), 0):
				return false
		for key in ["gather_marked", "gather_mark_auto"]:
			if not attributes.get(key, false) is bool:
				return false
	var placements := {}
	var building_indices := {}
	var occupied := {}
	for element in candidate.elements_by_kind("building", SCENARIO_ID):
		var id: String = element["id"]
		var attributes: Dictionary = element.get("metadata", {})
		var index = attributes.get("definition_index")
		var placement_id = attributes.get("placement_id")
		var is_square: bool = id == town_square_id
		if not _slot_integer_in_range(index, 0, TOWN_SQUARE_BUILDING_INDEX) or is_square != (int(index) == TOWN_SQUARE_BUILDING_INDEX):
			return false
		if not _slot_integer_in_range(placement_id, 1) or placements.has(int(placement_id)):
			return false
		if not is_square and (element.get("asset_id", "") != BUILDING_ASSET_PATHS[int(index)] or not ResourceLoader.exists(element["asset_id"], "Texture2D")):
			return false
		if not _claim_slot_cells(element, BUILDING_FOOTPRINTS[int(index)], occupied):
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
	if not building_indices.has(town_square_id) or building_states.size() != building_indices.size() - 1:
		return false
	for id in building_states:
		var state = building_states[id]
		if not state is Dictionary or not building_indices.has(id) or id == town_square_id:
			return false
		if not _slot_integer_in_range(state.get("definition_index"), building_indices[id], building_indices[id]):
			return false
		if not _slot_integer_in_range(state.get("level"), 1, EconomyClass.MAX_BUILDING_LEVEL):
			return false
		for key in ["input_inventory", "storage_inventory"]:
			if not _valid_slot_ledger(state.get(key, {})):
				return false
		for key in ["assigned_workers", "present_workers"]:
			if not _slot_integer_in_range(state.get(key, 0), 0):
				return false
	for element in candidate.elements_by_kind("road", SCENARIO_ID):
		if not _claim_slot_cells(element, Vector2i.ONE, occupied):
			return false
	for id in worksites:
		var worksite = worksites[id]
		if not building_indices.has(id) or not worksite is Dictionary or not _valid_slot_cell(worksite.get("entry_cell")) or not _slot_integer_in_range(worksite.get("required_workers"), 1):
			return false
	for worker in workers.values():
		if not worker is Dictionary or not _valid_slot_cell(worker.get("plaza_cell")) or not _valid_slot_cell(worker.get("cell", worker.get("plaza_cell"))) or not _valid_slot_ledger(worker.get("cargo", {})):
			return false
		if not worker.get("fruit_cargo", false) is bool:
			return false
		if not _slot_integer_in_range(worker.get("avatar_index", 0), 0, _assets["role"].size() - 1):
			return false
	for key in ["candidates", "claimed"]:
		var cells = traffic.get(key)
		if not cells is Array:
			return false
		for cell in cells:
			if not _valid_slot_cell(cell):
				return false
	return _slot_integer_in_range(traffic.get("total_steps"), 0)


func _claim_slot_cells(element: Dictionary, size: Vector2i, occupied: Dictionary) -> bool:
	var cell = element.get("cell")
	if not _valid_slot_cell(cell):
		return false
	var saved_size: Array = element.get("footprint", [1, 1])
	if Vector2i(saved_size[0], saved_size[1]) != size:
		return false
	var origin := Vector2i(cell[0], cell[1])
	if not WORLD_CELL_BOUNDS.encloses(Rect2i(origin, size)):
		return false
	for x in range(origin.x, origin.x + size.x):
		for y in range(origin.y, origin.y + size.y):
			var point := Vector2i(x, y)
			if occupied.has(point):
				return false
			occupied[point] = true
	return true


func _valid_slot_cell(value: Variant) -> bool:
	return value is Array and value.size() == 2 \
		and _slot_integer_in_range(value[0], BuildGridClass.MIN_CELL.x, BuildGridClass.MAX_CELL.x) \
		and _slot_integer_in_range(value[1], BuildGridClass.MIN_CELL.y, BuildGridClass.MAX_CELL.y)


func _valid_slot_ledger(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key in value:
		if not EconomyClass.RESOURCE_NAMES.has(key) or not _slot_integer_in_range(value[key], 0):
			return false
	return true


func _slot_integer_in_range(value: Variant, minimum: int, maximum: int = 9007199254740991) -> bool:
	# JSON 读取数值为 float；只接受能无损转回整数的值。
	return (value is int or value is float) and value >= minimum and value <= maximum and value == floor(value)


func _report_save_slot_result(verb: String, slot: int, result: Dictionary) -> void:
	var message := "%s存档位 %d 成功" % [verb, slot] if result["ok"] else "%s失败：%s" % [verb, result["reason"]]
	_show_ui_feedback(message)
	hud.append_log(message)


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
		"restart", "重新开始":
			if _registry == null or _is_restarting or get_tree().current_scene != self:
				return
			var next_scene := _instantiate_main_scene()
			if next_scene == null:
				_show_ui_feedback("无法重新开始")
				return
			_registry.flush_async_saves()
			for suffix in ["", ".tmp", ".commit"]:
				var path: String = save_path + suffix
				if FileAccess.file_exists(path):
					DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			_switch_main_scene(next_scene)
		"save_slot":
			var value = payload.get("slot")
			var slot := int(value) if _slot_integer_in_range(value, 1, 3) else 0
			_report_save_slot_result("保存", slot, save_game_slot(slot))
		"load_slot":
			var value = payload.get("slot")
			var slot := int(value) if _slot_integer_in_range(value, 1, 3) else 0
			var result := load_game_slot(slot)
			if not result["ok"]:
				_report_save_slot_result("载入", slot, result)
		"save_game", "保存游戏":
			if is_instance_valid(_resource_stock_save_timer):
				_resource_stock_save_timer.stop()
			_mark_game_meta_dirty()
			var target_save := save_path if not save_path.is_empty() else DEFAULT_SAVE_PATH
			var res: Dictionary = _registry.save(target_save) if _registry != null else {"ok": false, "reason": "注册表未初始化"}
			if res.get("ok", false):
				_show_ui_feedback("游戏进度已保存")
				hud.append_log("手动保存成功")
			else:
				var reason: String = str(res.get("reason", "未知错误"))
				_show_ui_feedback("保存失败: %s" % reason)
				hud.append_log("手动保存失败: %s" % reason)
		"recruit_worker", "recruit", "招聘", "招聘工人":
			_open_recruitment_dialog()
		"detail_upgrade", "upgrade", "升级":
			_upgrade_selected_building()
		"detail_move", "move", "移动":
			_begin_selected_building_move()
		"detail_delete", "delete", "remove", "删除":
			if _selected_placed_id > 0:
				_request_building_removal(_selected_placed_id)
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
		"detail_cancel_collect", "cancel_collect", "取消采集":
			if _selected_resource_element_id.is_empty() or not cancel_resource_collection(_selected_resource_element_id):
				_show_ui_feedback("请先选择已标记的资源点")
			else:
				_refresh_selected_resource_inspection()
				_show_ui_feedback("已取消采集标记")
		"toggle_auto_gather":
			var enabled := bool(payload.get("enabled", true))
			if _automation_ready and not _is_restarting and _auto_gather.is_enabled() != enabled:
				if enabled:
					_apply_auto_gather(_economy.get_snapshot())
				_auto_gather.set_enabled(enabled)
				_worker_manager.mark_dispatch_pending()
				_save_world_async_if_dirty()
				_queue_town_automation_refresh()
		"toggle_auto_build":
			var enabled := bool(payload.get("enabled", false))
			if _automation_ready and not _is_restarting and _auto_build_enabled != enabled:
				_auto_build_enabled = enabled
				_save_world_async_if_dirty()
				_queue_town_automation_refresh()
		"build_suggestion":
			if (_automation_ready and not _is_restarting and int(payload.get("definition_index", -1)) == KITCHEN_BUILDING_INDEX
					and int(_economy.get_snapshot()["food"]) < KITCHEN_FOOD_THRESHOLD and _kitchen_placement().is_empty()):
				var category: String = _building_definitions[KITCHEN_BUILDING_INDEX]["category"]
				_activate_ui_tab(category, {"building_index": KITCHEN_BUILDING_INDEX})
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


func _open_recruitment_dialog() -> void:
	if _recruitment_dialog == null:
		return
	var gold: int = int(_economy.get_snapshot().get("gold", 0))
	var current_workers: int = _worker_manager.get_worker_count()
	var max_workers: int = _economy.get_housing_capacity()
	var used_names: Array = []
	for w_id in _worker_manager.get_worker_ids():
		var snap := _worker_manager.get_worker_snapshot(w_id)
		var name_str := str(snap.get("display_name", ""))
		if not name_str.is_empty():
			used_names.append(name_str)
	_recruitment_dialog.open_dialog(gold, current_workers, max_workers, used_names)


func _on_recruitment_requested(candidate: Dictionary) -> void:
	var cost: int = int(candidate.get("cost", 50))
	var current_workers: int = _worker_manager.get_worker_count()
	var max_workers: int = _economy.get_housing_capacity()
	if current_workers >= max_workers:
		_show_ui_feedback("招聘失败：已达工人上限 (%d/%d)" % [current_workers, max_workers])
		return
	if not _economy.charge({"gold": cost}):
		_show_ui_feedback("招聘失败：金币不足 (需要 %d 金币)" % cost)
		return
	var worker_name: String = str(candidate.get("name", "工人"))
	var new_index := current_workers
	var plaza_cell := _get_town_square_worker_spawn_cell(new_index)
	var worker_id := "worker-%d-%d" % [Time.get_ticks_msec(), new_index + 1]
	_spawn_worker(worker_id, new_index, plaza_cell, worker_name)
	_show_ui_feedback("成功招聘工人 [%s]！" % worker_name)
	_mark_game_meta_dirty()
	if is_instance_valid(_recruitment_dialog):
		_recruitment_dialog.update_data(int(_economy.get_snapshot().get("gold", 0)), _worker_manager.get_worker_count(), _economy.get_housing_capacity())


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
	_select_building_for_inspection(placement_id)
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
	_save_world_async_if_dirty()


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
	_save_world_async_if_dirty()


## 选中变化时刷新唯一检视面板：等级、产出和升级成本只读自经济服务快照。
func _select_building_for_inspection(placement_id: int) -> void:
	_selected_resource_element_id = ""
	_clear_selected_worker_detail()
	# The setter refreshes even when the same building is clicked again.
	_selected_placed_id = placement_id
	hud.open_inspection()


func _sync_building_detail() -> void:
	var placement := grid.get_placement(_selected_placed_id) if _selected_placed_id > 0 else {}
	if placement.is_empty() or not _placed_buildings.has(_selected_placed_id):
		hud.clear_inspection()
		return
	var building := _economy.get_building_snapshot(_selected_placed_id)
	if building.is_empty():
		hud.clear_inspection()
		return
	hud.show_inspection(_building_inspection_snapshot(placement), false)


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
	# 原建筑保持在网格、工位与经济系统中正常占位与运作，仅降低半透明度作为待迁移提示
	_moving_sprite.modulate.a = 0.5
	_selected_placed_id = -1
	_clear_selected_worker_detail()
	hud.clear_inspection()
	var definition_index := clampi(int(_moving_metadata.get("definition_index", _selected_index)), 0, _building_choices.size() - 1)
	_selected_index = definition_index
	preview.texture = _moving_sprite.texture
	preview.hframes = _moving_sprite.hframes
	preview.vframes = _moving_sprite.vframes
	preview.frame = _moving_sprite.frame
	preview.scale = _moving_sprite.scale
	preview.offset = _moving_sprite.offset
	preview.flip_h = _moving_sprite.flip_h
	preview.flip_v = _moving_sprite.flip_v
	preview.modulate.a = 0.5
	preview.visible = true
	_preview_enabled = true
	grid.set_preview(_moving_origin, _moving_size, true, _moving_placement_id)
	preview.position = grid.footprint_anchor(_moving_origin, _moving_size)
	_show_ui_feedback("移动模式 · 左键点击合法位置确认 · 右键或 Q 取消")


func _complete_building_move(origin: Vector2i) -> void:
	if _moving_placement_id <= 0:
		return
	if not grid.can_place(origin, _moving_size, true, _moving_placement_id):
		_show_ui_feedback("该位置不可移动，请避开除道路外的占用格")
		return

	# 若原地点击确认，直接视为取消移动恢复原状
	if origin == _moving_origin:
		_cancel_moving_building()
		return

	# 1) 强拆被建筑新占地覆盖的道路
	var removed_road_cells := _remove_roads_in_footprint(origin, _moving_size)

	# 2) 原子网格迁移：腾出旧网格，以相同 placement_id 占入新网格
	grid.remove_at(_moving_origin)
	var placed_ok := grid.place_with_id(_moving_placement_id, origin, _moving_size, _moving_metadata)
	if placed_ok < 0:
		grid.place_with_id(_moving_placement_id, _moving_origin, _moving_size, _moving_metadata)
		_restore_roads(removed_road_cells)
		_show_ui_feedback("移动失败，原建筑已恢复原位")
		return

	# 3) 注销被拆除道路与清理新位置装饰
	_unregister_roads(removed_road_cells)
	_clear_decorations_in_footprint(origin, _moving_size)

	# 4) 迁移建筑精灵坐标并恢复完全不透明
	_moving_sprite.position = grid.footprint_anchor(origin, _moving_size)
	_apply_static_render_depth(_moving_sprite, origin, _moving_size)
	_moving_sprite.modulate.a = 1.0
	_moving_sprite.visible = true

	# 5) 迁移工位入口或刷新在建施工任务
	if _moving_metadata.get("is_constructing", false):
		_worker_manager.add_construction_task(_moving_placement_id, origin, _moving_size, self)
	else:
		var entry_cell := _worker_manager.get_construction_entry_cell(origin, _moving_size)
		_worker_manager.relocate_worksite(_moving_placement_id, entry_cell)
		var plate: WorksiteStatusPlateClass = _worksite_status_plates.get(_moving_placement_id)
		if plate and not _moving_metadata.get("is_paused", false):
			plate.set_recruitment_check(_worker_manager.is_walkable_cell.bind(entry_cell))
		_refresh_worksite_status_plates()

	# 6) 注册表原子更新坐标与 cell（保持稳定 save_id）
	var moved_save_id := _building_save_id(_moving_placement_id)
	var b_name := str(_moving_metadata.get("name", "建筑"))
	if not moved_save_id.is_empty():
		_register_building_element(moved_save_id, _moving_placement_id, origin, _moving_size, b_name)

	# 7) 界面反馈与日志
	ui_sound_effects.play_entity_drag_accepted()
	hint_label.text = "建筑已移动 · 新占地已锁定 · 右键或 Delete 删除"
	hud.append_log("%s 已移动至 (%d, %d)" % [b_name, origin.x, origin.y])
	_show_ui_feedback("%s 已移动至 (%d, %d)" % [b_name, origin.x, origin.y])

	# 8) 清理移动状态并退出建造模式
	var target_placed_id := _moving_placement_id
	_moving_placement_id = -1
	_moving_sprite = null
	_moving_metadata.clear()
	_moving_origin = Vector2i.ZERO
	_moving_size = Vector2i.ZERO
	_exit_build_mode()
	_select_building_for_inspection(target_placed_id)
	_save_world_async_if_dirty()
	_queue_town_automation_refresh()


func _cancel_moving_building() -> void:
	if _moving_placement_id <= 0:
		return
	var orig_id := _moving_placement_id
	if is_instance_valid(_moving_sprite):
		_moving_sprite.modulate.a = 1.0
	_moving_placement_id = -1
	_moving_sprite = null
	_moving_metadata.clear()
	_moving_origin = Vector2i.ZERO
	_moving_size = Vector2i.ZERO
	_exit_build_mode()
	_select_building_for_inspection(orig_id)
	_show_ui_feedback("已取消移动，建筑保持原位")


func _restore_moving_building() -> void:
	_cancel_moving_building()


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


func _reset_default_hint() -> void:
	if not is_instance_valid(hint_label):
		return
	hint_label.remove_theme_color_override("font_color")
	if _preview_enabled:
		hint_label.text = "建造模式 · 左键放置 · H 镜像预览 · Q/Esc 取消"
	else:
		hint_label.text = "浏览模式 · 1格=1m · 中心原点 (0,0) · 点击下方建筑进入建造"


func _show_ui_feedback(message: String) -> void:
	if not is_instance_valid(hint_label):
		return
	hint_label.text = message
	var timer := get_tree().create_timer(2.5)
	timer.timeout.connect(func():
		if is_instance_valid(hint_label) and hint_label.text == message:
			_reset_default_hint()
	)


func _setup_building_removal_dialog() -> void:
	_building_removal_dialog = ConfirmationDialog.new()
	_building_removal_dialog.name = "BuildingRemovalDialog"
	_building_removal_dialog.title = "删除建筑"
	_building_removal_dialog.ok_button_text = "确认删除"
	TownUiTheme.configure_confirmation(_building_removal_dialog)
	_building_removal_dialog.confirmed.connect(_confirm_building_removal)
	_building_removal_dialog.canceled.connect(func() -> void: _pending_removal_id = -1)
	hud.add_child(_building_removal_dialog)


func _request_building_removal(placement_id: int) -> void:
	if _building_removal_dialog.visible or _pending_removal_id > 0:
		return
	if _pressed_building_id > 0 or not _pressed_worker_id.is_empty():
		return
	if placement_id == _town_square_placement_id:
		_show_ui_feedback("主广场不可删除")
		return
	var placement := grid.get_placement(placement_id)
	if placement.is_empty():
		return
	# Capture the world target before the dialog takes focus, independently of selection.
	_pending_removal_id = placement_id
	_building_removal_dialog.dialog_text = "确定删除「%s」？" % placement["metadata"]["name"]
	_building_removal_dialog.popup_centered(Vector2i(360, 130))
	_building_removal_dialog.get_cancel_button().grab_focus()


func _confirm_building_removal() -> void:
	var placement_id := _pending_removal_id
	_pending_removal_id = -1
	if placement_id > 0 and not grid.get_placement(placement_id).is_empty():
		_remove_placed_building(placement_id)


func _remove_placed_building(placement_id: int) -> void:
	if placement_id == _town_square_placement_id:
		_show_ui_feedback("主广场不可删除")
		return
	var placement := grid.get_placement(placement_id)
	if placement.is_empty():
		_selected_placed_id = -1
		hud.clear_inspection()
		return
	_building_transaction_active = true
	var removal_result := _economy.remove_building(placement_id)
	if not removal_result["ok"]:
		_building_transaction_active = false
		_show_ui_feedback(removal_result["reason"])
		return
	var is_constructing: bool = placement.get("metadata", {}).get("is_constructing", false)
	var delivered: Dictionary = placement.get("metadata", {}).get("delivered_materials", {})
	if is_constructing and not delivered.is_empty():
		_economy.refund(delivered)
		for k in delivered:
			removal_result["refund"][k] = int(removal_result["refund"].get(k, 0)) + int(delivered[k])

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
		_placement_by_save_id.erase(removed_save_id)
	_save_id_by_placement.erase(placement_id)
	_building_transaction_active = false
	if _selected_placed_id == placement_id:
		_selected_placed_id = -1
	_save_world_async_if_dirty()
	_queue_town_automation_refresh()
	
	var b_name: String = str(removed.get("metadata", {}).get("name", "建筑"))
	if is_constructing:
		hud.append_log("%s(未完工)已取消，返还 %s" % [b_name, _format_cost_delta(removal_result["refund"], "+")])
		hint_label.text = "已取消 %s 建造 · 返还已投入材料 · 占地已释放" % b_name
	else:
		hud.append_log("%s 已删除，返还 %s" % [b_name, _format_cost_delta(removal_result["refund"], "+")])
		hint_label.text = "已删除 %s · 返还 50%% 成本 · 占地已释放" % b_name


## O(1) 占格查询：直接走 Grid 的 cell -> placement_id 索引，不再线性扫描全部建筑。
func _get_placed_building_at(cell: Vector2i) -> Dictionary:
	return grid.get_placement_at(cell)


func _building_at_screen(screen_position: Vector2, picked: Sprite2D) -> Dictionary:
	if is_instance_valid(picked) and picked.has_meta("placement_id"):
		return grid.get_placement(int(picked.get_meta("placement_id")))
	return _get_placed_building_at(grid.world_to_cell(camera.screen_to_world(screen_position)))


## 浏览模式点击拾取：建筑 > 角色/装饰；命中展示详情快照，点空清空选中与面板。
func _inspect_at_screen_position(screen_position: Vector2) -> void:
	var sprite := _pick_item_at_screen(screen_position)
	var placement := _building_at_screen(screen_position, sprite)
	if not placement.is_empty():
		_select_building_for_inspection(placement["id"])
		return
	if sprite:
		_selected_placed_id = -1
		var worker_id := _worker_id_from_sprite(sprite)
		if not worker_id.is_empty():
			_selected_resource_element_id = ""
			_select_worker_detail(worker_id, sprite)
		else:
			_clear_selected_worker_detail()
			if sprite.has_meta("registry_id"):
				_selected_resource_element_id = str(sprite.get_meta("registry_id"))
				hud.show_inspection(_decoration_inspection_snapshot(_selected_resource_element_id, sprite.texture, sprite.get_meta("grid_cell")))
			elif sprite.has_meta("inspection"):
				_selected_resource_element_id = ""
				hud.show_inspection(sprite.get_meta("inspection"))
			elif _road_network.get_road_cell(sprite) is Vector2i:
				# 道路没有详情快照：仅保留点击反馈，不开详情面板。
				pass
		return
	_selected_placed_id = -1
	_selected_resource_element_id = ""
	_clear_selected_worker_detail()
	hud.clear_inspection()


func _refresh_selected_resource_inspection() -> void:
	if _selected_resource_element_id.is_empty():
		return
	for child in decoration_layer.get_children():
		var sprite := child as Sprite2D
		if is_instance_valid(sprite) and str(sprite.get_meta("registry_id", "")) == _selected_resource_element_id:
			hud.show_inspection(_decoration_inspection_snapshot(_selected_resource_element_id, sprite.texture, sprite.get_meta("grid_cell")), false)
			return


func _decoration_inspection_snapshot(element_id: String, texture: Texture2D, cell: Vector2i) -> Dictionary:
	var element: Dictionary = _registry.get_element(element_id)
	if not element.is_empty():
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
				["存储", str(remaining)],
				["状态", mark_status],
				["位置", "%d, %d" % [cell.x, cell.y]],
			]),
			"actions": [{"label": "取消标记" if marked else "采集", "action": "取消采集" if marked else "采集", "enabled": marked or remaining > 0, "tooltip": "取消后工人停止前往该资源点" if marked else "空闲工人自动采集"}],
		}
	return _display_inspection_snapshot(texture, "装饰", grid.cell_to_world_center(cell))

## 角色详情在点击时读取 WorkerManager 的载荷，避免把运输中的库存固化在精灵元数据。
## HUD polling reads task labels without copying worker routes or reading animation textures.
func get_worker_monitor_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if _worker_manager == null:
		return rows
	var worker_ids := _worker_manager.get_worker_ids()
	worker_ids.sort()
	for worker_id in worker_ids:
		var worker := _worker_manager.get_worker_snapshot(worker_id, false)
		var sprite: Sprite2D = worker["sprite"]
		rows.append({
			"id": worker_id,
			"display_name": worker["display_name"],
			"avatar_index": int(sprite.get_meta("avatar_index")),
			"task": _worker_monitor_task(worker),
		})
	return rows


func _worker_monitor_task(worker: Dictionary) -> String:
	if worker["dragging"]:
		return "暂离岗位"
	match worker["task_state"]:
		"worksite":
			var placement_id := int(worker["worksite_id"])
			if placement_id < 0:
				return "待命"
			var worksite := _economy.get_building_snapshot(placement_id)
			var activity := "前往岗位"
			if worker["at_worksite"]:
				activity = "生产" if worksite.get("is_operational", false) else "岗位待命"
			return "%s · %s" % [activity, worksite.get("name", "工位")]
		"to_resource", "gathering":
			var activity := "前往采果" if worker["task_state"] == "to_resource" else "采集果实"
			return _worker_resource_task(activity, str(worker["fruit_tree_id"]))
		"to_marked_resource", "gathering_marked_resource":
			var activity := "前往采集" if worker["task_state"] == "to_marked_resource" else "采集"
			return _worker_resource_task(activity, str(worker["resource_node_id"]))
		"returning_marked_resource":
			var cargo: Dictionary = worker["cargo"]
			if cargo.is_empty():
				return "返回仓库"
			var resource_key: String = cargo.keys()[0]
			return "运送资源 · %s" % EconomyClass.RESOURCE_NAMES.get(resource_key, resource_key)
		"returning":
			return _worker_building_task("运送果实", int(worker["kitchen_id"]))
		"unloading":
			return _worker_building_task("卸载果实", int(worker["kitchen_id"]))
		"to_material_pickup":
			return _worker_building_task("领取建材", int(worker["construction_placement_id"]))
		"to_construction_delivery":
			return _worker_building_task("运送建材", int(worker["construction_placement_id"]))
		"to_construction":
			return _worker_building_task("前往工地", int(worker["construction_placement_id"]))
		"constructing_building":
			return _worker_building_task("施工", int(worker["construction_placement_id"]))
	return "待命"


func _worker_building_task(activity: String, placement_id: int) -> String:
	var placement := grid.get_placement(placement_id)
	return activity if placement.is_empty() else "%s · %s" % [activity, placement["metadata"]["name"]]


func _worker_resource_task(activity: String, resource_id: String) -> String:
	var element: Dictionary = _registry.get_element(resource_id)
	if element.is_empty():
		return activity
	var metadata: Dictionary = element["metadata"].duplicate()
	metadata["asset_id"] = element["asset_id"]
	return "%s · %s" % [activity, _resource_node_name(resource_id, metadata)]


func _worker_inspection_snapshot(worker_id: String, sprite: Sprite2D) -> Dictionary:
	var worker := _worker_manager.get_worker_snapshot(worker_id)
	var cell: Vector2i = worker["cell"]
	return {
		"name": "工人 %s" % worker_id.trim_prefix("worker-"),
		"category": "角色",
		"texture": sprite.texture,
		"rows": [
			["位置", "%d, %d" % [cell.x, cell.y]],
		],
		"storage": _storage_grid_payload(_worker_manager.get_cargo_capacity(), worker.get("cargo", {})),
	}


func _select_worker_detail(worker_id: String, sprite: Sprite2D) -> void:
	_selected_worker_id = worker_id
	_selected_worker_sprite = sprite
	_selected_worker_cargo_signature = ""
	_sync_worker_detail(true)


func _clear_selected_worker_detail() -> void:
	_selected_worker_id = ""
	_selected_worker_sprite = null
	_selected_worker_cargo_signature = ""


## Worker cargo changes during autonomous hauling, so refresh the open detail only when cargo changes.
func _sync_worker_detail(reveal: bool = false) -> void:
	if _selected_worker_id.is_empty() or not is_instance_valid(_selected_worker_sprite):
		return
	var worker := _worker_manager.get_worker_snapshot(_selected_worker_id)
	if worker.is_empty():
		_clear_selected_worker_detail()
		return
	var cargo: Dictionary = worker.get("cargo", {})
	var cargo_signature := str(cargo)
	if cargo_signature == _selected_worker_cargo_signature:
		return
	_selected_worker_cargo_signature = cargo_signature
	hud.show_inspection(_worker_inspection_snapshot(_selected_worker_id, _selected_worker_sprite), reveal)


## 建筑详情快照：面板只消费 LOOP-008 经济快照和主场景的几何投影。
func _building_inspection_snapshot(placement: Dictionary) -> Dictionary:
	var placement_id: int = placement["id"]
	var metadata: Dictionary = placement.get("metadata", {})
	var sprite: Sprite2D = _placed_buildings.get(placement_id)
	var building := _economy.get_building_snapshot(placement_id)

	var definition_index: int = int(metadata.get("definition_index", 0))
	var real_texture_path: String = str(metadata.get("real_texture_path", BUILDING_ASSET_PATHS[mini(definition_index, BUILDING_ASSET_PATHS.size() - 1)]))
	var icon_texture: Texture2D = null
	if not real_texture_path.is_empty() and ResourceLoader.exists(real_texture_path):
		icon_texture = load(real_texture_path) as Texture2D
	elif is_instance_valid(sprite):
		icon_texture = sprite.texture

	var level: int = building.get("level", 1)
	var is_town_square := placement_id == _town_square_placement_id
	var is_constructing: bool = metadata.get("is_constructing", false)
	var can_upgrade := not is_town_square and not is_constructing and level < EconomyClass.MAX_BUILDING_LEVEL
	var upgrade_text := "已达最高等级 %d" % EconomyClass.MAX_BUILDING_LEVEL
	if is_town_square:
		upgrade_text = "主广场不可升级"
	elif is_constructing:
		upgrade_text = "建造中..."
	elif can_upgrade:
		upgrade_text = _format_cost(building.get("upgrade_cost", {}))
	var required_workers: int = building.get("required_workers", 0)
	var assigned_workers: int = building.get("assigned_workers", 0)
	var worker_text := "不需要" if required_workers == 0 else "%d / %d" % [assigned_workers, required_workers]
	var upkeep: Dictionary = building.get("upkeep_per_second", {})
	var output: Dictionary = building.get("output_per_second", {})
	var status := "运行中"
	if is_constructing:
		var cost: Dictionary = metadata.get("build_cost", {})
		var delivered: Dictionary = metadata.get("delivered_materials", {})
		var materials_complete: bool = metadata.get("materials_complete", false)
		if not materials_complete:
			var mat_strs: Array[String] = []
			for key in cost:
				var req: int = int(cost[key])
				var del: int = int(delivered.get(key, 0))
				mat_strs.append("%d/%d" % [del, req])
			status = "收集建材 (%s)" % ", ".join(mat_strs)
		else:
			var prog := float(metadata.get("construction_progress", 0.0))
			status = "建造中 (%d%%)" % int(prog * 100.0)

		return {
			"name": metadata.get("name", "建筑") + " (在建)",
			"category": "建造中",
			"texture": icon_texture,
			"build_cost": cost,
			"rows": _compact_rows([
				["运行状态", status],
				["建造消耗", _format_cost_progress(cost, delivered)],
			]),
			"actions": [
				{
					"label": "删除",
					"action": "remove",
					"id": placement_id,
					"disabled": false,
					"tooltip": "删除未完工的建筑",
				}
			]
		}
	
	var is_paused := bool(metadata.get("is_paused", false))
	var present_workers := int(building.get("present_workers", 0))
	if is_paused:
		status = "已闲置"
	elif assigned_workers < required_workers:
		status = "缺工"
	elif present_workers < required_workers:
		status = "前往中"
	elif not _economy.validate_affordability(upkeep)["ok"]:
		status = "维护不足"

	var build_cost_dict: Dictionary = building.get("build_cost", metadata.get("cost", {}))
	return {
		"name": metadata.get("name", "建筑"),
		"category": "建筑",
		"texture": icon_texture,
		"build_cost": build_cost_dict,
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
			{"label": "招聘" if is_town_square else "升级", "action": "recruit_worker" if is_town_square else "升级", "enabled": true if is_town_square else can_upgrade, "tooltip": "花费50金币招聘新工人" if is_town_square else upgrade_text},
			{"label": "移动", "action": "移动", "enabled": not is_town_square and not is_constructing, "tooltip": "主广场不可移动" if is_town_square else "移动建筑"},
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


## 资源点展示名：优先装饰元数据自定义名，其次按具体贴图/规范名称展示。
func _resource_node_name(element_id: String, metadata: Dictionary) -> String:
	var custom := str(metadata.get("display_name", ""))
	if not custom.is_empty():
		return custom
	var resource_key := str(metadata.get("resource_key", ""))
	var resource_name := str(EconomyClass.RESOURCE_NAMES.get(resource_key, ""))
	var asset_id := str(metadata.get("asset_id", ""))
	match str(metadata.get("display_kind", "")):
		"tree":
			if asset_id.ends_with("item-001.png"):
				return "树桩"
			elif asset_id.ends_with("item-002.png"):
				return "松树"
			elif asset_id.ends_with("item-003.png"):
				return "杨树"
			elif asset_id.ends_with("item-004.png"):
				return "常青树"
			elif asset_id.ends_with("item-005.png") or resource_key == "food" or metadata.has("crop_remaining"):
				return "果树"
			return "%s树" % resource_name if not resource_name.is_empty() else "树木"
		"stone":
			return "岩石"
		"grass":
			return "灌木"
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
	# 角色数量小保持直扫；装饰走格索引候选，不再全层遍历。
	for child in role_layer.get_children():
		var sprite := child as Sprite2D
		if not is_instance_valid(sprite) or not sprite.visible:
			continue
		if _grid_cells_for_item(sprite).has(cell):
			return sprite
	for sprite in _decoration_hit_index.candidates(cell):
		if is_instance_valid(sprite) and sprite.visible:
			return sprite
	return null


## 屏幕坐标先拾取角色和建筑可见像素（包括占地外的屋顶），最后回退到网格。
func _pick_item_at_screen(screen_position: Vector2) -> Sprite2D:
	var world_position: Vector2 = camera.screen_to_world(screen_position)
	for child in role_layer.get_children():
		var sprite := child as Sprite2D
		if _sprite_hit_at(sprite, world_position):
			return sprite
	var building_hit: Sprite2D
	for placement_id in _placed_buildings:
		var sprite: Sprite2D = _placed_buildings[placement_id]
		if _sprite_hit_at(sprite, world_position) and (building_hit == null or sprite.z_index >= building_hit.z_index):
			building_hit = sprite
	# 装饰候选来自格索引（含上方向邻格，覆盖树冠溢出），逐个 BitMap 命中。
	for sprite in _decoration_hit_index.candidates_near(grid.world_to_cell(world_position)):
		if _sprite_hit_at(sprite, world_position) and (building_hit == null or sprite.z_index > building_hit.z_index):
			return sprite
	if building_hit:
		return building_hit
	return _pick_grid_item_at(grid.world_to_cell(world_position))


## 判定屏幕点是否落在精灵可见像素上（含 offset/scale/flip，跳过透明区）。
func _sprite_hit_at(sprite: Sprite2D, world_position: Vector2) -> bool:
	if not is_instance_valid(sprite) or not sprite.visible or sprite.texture == null:
		return false
	var frame_rect := sprite.get_rect()
	var local := sprite.to_local(world_position)
	if not frame_rect.has_point(local):
		return false
	var pixel := Vector2i(local - frame_rect.position)
	var frame_size := Vector2i(frame_rect.size)
	if sprite.flip_h:
		pixel.x = frame_size.x - 1 - pixel.x
	if sprite.flip_v:
		pixel.y = frame_size.y - 1 - pixel.y
	# 跑步裁区逐帧变化，拾取共用整张图集的透明遮罩。
	if sprite.texture is AtlasTexture and sprite.has_meta("run_frame"):
		var frame := sprite.texture as AtlasTexture
		return _texture_metrics.alpha_hit(frame.atlas, Vector2i(frame.region.position) + pixel)
	# 逐像素命中走 BitMap 缓存：帧循环禁止 get_image 回读。
	return _texture_metrics.alpha_hit(sprite.texture, sprite.frame_coords * frame_size + pixel)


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
		var snap: Dictionary = _worker_manager.get_worker_snapshot(_worker_id_from_sprite(sprite))
		if snap.has("cell") and snap["cell"] is Vector2i:
			return [snap["cell"]]
	return []


func _update_item_hover() -> void:
	if _preview_enabled or not _dragging_worker_id.is_empty() or _dragging_building or _is_pointer_over_ui(get_viewport().get_mouse_position()):
		_set_hovered_world_item(null)
		return
	_set_hovered_world_item(_pick_item_at_screen(get_viewport().get_mouse_position()))


func _set_hovered_world_item(sprite: Sprite2D) -> void:
	if _hovered_world_sprite == sprite:
		return
	if is_instance_valid(_hovered_world_sprite):
		MapItemClickFeedbackClass.set_hovered(_hovered_world_sprite, false)
	_hovered_world_sprite = sprite
	grid.set_item_hover_highlight_cells(_grid_cells_for_item(sprite) if is_instance_valid(sprite) else [])
	if is_instance_valid(_hovered_world_sprite):
		MapItemClickFeedbackClass.set_hovered(_hovered_world_sprite, true)
		if not camera.is_dragging():
			MousePointerManagerClass.set_cursor_shape(Input.CURSOR_POINTING_HAND)
	else:
		if not camera.is_dragging():
			MousePointerManagerClass.set_cursor_shape(Input.CURSOR_ARROW)


func is_valid_decoration_cell(cell: Vector2i) -> bool:
	if not WORLD_CELL_BOUNDS.has_point(cell):
		return false
	return not (abs(cell.x) <= BASE_CLEAR_HALF_EXTENT and abs(cell.y) <= BASE_CLEAR_HALF_EXTENT)


func get_effective_land_area_sqm() -> int:
	var base_clear_side := BASE_CLEAR_HALF_EXTENT * 2 + 1
	return BuildGridClass.WORLD_COLUMNS * BuildGridClass.WORLD_ROWS - base_clear_side * base_clear_side


func get_decoration_target_count() -> int:
	return DECORATION_TARGET_COUNT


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
