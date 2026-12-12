extends Node2D

const ASSET_ROOT := "res://assets/processed/main"
const MALE_RUN_SHEET := preload("res://assets/processed/main/role_anim/male-worker-run-8way.png")
const FEMALE_RUN_SHEET := preload("res://assets/processed/main/role_anim/female-worker-run-8way.png")
const MALE_IDLE_SHEET := preload("res://assets/processed/main/role_anim/male-worker-idle-8way.png")
const FEMALE_IDLE_SHEET := preload("res://assets/processed/main/role_anim/female-worker-idle-8way.png")
const WorkerSounds := preload("res://src/audio/worker-sounds.gd")
const BuildingSoundsClass := preload("res://src/audio/building_sounds.gd")
const BuildGridClass = preload("res://src/world/build_grid.gd")
const TownRiver := preload("res://src/world/town_river.gd")
const EconomyClass = preload("res://src/economy/economy.gd")
const Facing := preload("res://src/world/building_facing.gd")
const EntryArrow := preload("res://src/world/building_entry_arrow.gd")
const BuildingActivity = preload("res://src/world/building_activity.gd")
const FoundationArt = preload("res://src/world/foundation_art.gd")
const RoadNetworkClass = preload("res://src/world/road_network.gd")
const RoadTrafficTrackerClass = preload("res://src/world/road_traffic_tracker.gd")
const WorkerManagerClass = preload("res://src/world/worker_manager.gd")
const SimulationSpeed = preload("res://src/world/simulation_speed.gd")
const SimulationSpeedBar = preload("res://src/ui/simulation_speed_bar.gd")
const WorksiteStatusPlateClass = preload("res://src/world/worksite_status_plate.gd")
const ProductionPopup = preload("res://src/world/production_popup.gd")
const GatherMarkStatusIconClass = preload("res://src/world/gather_mark_status_icon.gd")
const RegistryClass = preload("res://src/world/world_element_registry.gd")
const SaveSlotValidator = preload("res://src/world/save_slot_validator.gd")
const SaveCatalog = preload("res://src/world/save_catalog.gd")
const WaterworksController = preload("res://src/world/waterworks_controller.gd")
const ResourceNodeServiceClass = preload("res://src/world/resource_node_service.gd")
const AutoGatherCoordinatorClass = preload("res://src/world/auto_gather_coordinator.gd")
const ResourceArt = preload("res://src/world/resource_art.gd")
const ResourceTreeMotion = preload("res://src/world/resource_tree_motion.gd")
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
const DEFAULT_SAVE_PATH := SaveCatalog.DEFAULT_PATH
const LEGACY_SAVE_PATH := SaveCatalog.LEGACY_PATH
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
const KITCHEN_BUILDING_INDEX := 2
const KITCHEN_FOOD_THRESHOLD := 30
const KITCHEN_SITE_RADIUS := 24
const KITCHEN_SUGGESTION_ID := "build_kitchen"
const KITCHEN_SITE_BLOCKED := "找不到合法位置"
const DECORATION_KINDS := ["tree", "stone", "grass"]
const FOUNDATION_DECORATION_KINDS := ["tree", "stone"]
## 资源点按贴图占格分级(1x1/2x2/4x4)对应的基础储量映射
const RESOURCE_CAPACITIES_BY_FOOTPRINT := {
	1: {"wood": 200, "stone": 200},
	2: {"wood": 2000, "stone": 2000},
	4: {"wood": 50000, "stone": 20000},
}
const FOUNDATION_RESOURCE_CAPACITIES := {"wood": 80, "stone": 40}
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
var _simulation_speed: SimulationSpeed
var _waterworks: WaterworksController
var _recruitment_dialog: WorkerRecruitmentDialogClass
var _worksite_status_plates: Dictionary = {} # placement id -> world-space production status plate
var _decoration_sprites := {}
var _tree_motion := ResourceTreeMotion.new()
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
var _preview_turns := 0
var _preview_mirrored := false
var _entry_arrow: EntryArrow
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
		if value <= 0 and is_instance_valid(_building_sounds):
			_building_sounds.stop_preview()
		_sync_building_detail()
		_sync_worksite_status_selection()
var _building_removal_dialog: ConfirmationDialog
var _pending_removal_id := -1
var _road_removal_dialog: ConfirmationDialog
var _pending_road_removal_cells: Array[Vector2i] = []
var _road_drag_mode := "" # "" / "build"(左键拖路修建) / "delete"(右键拖路删除)
var _road_drag_active := false
var _road_drag_start_cell := Vector2i.ZERO
var _road_drag_press_screen_pos := Vector2.ZERO
var _road_drag_hover_cell := Vector2i(-99999, -99999)
var _road_drag_route: Array[Vector2i] = []
var _road_drag_revision := -1
var _building_sounds: BuildingSoundsClass
var _ambient_sound_timer := 0.0
var _ambient_sound_cursor := 0
var _ambient_rng := RandomNumberGenerator.new()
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
const GameOptions := preload("res://src/world/town_game_options.gd")
var _options_revision := -1
var _auto_gather: AutoGatherCoordinator
var _auto_supply_paths := {}
var _auto_build_enabled := false
var _foundation_mode := true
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
var _river_layout := TownRiver.CURRENT
var _pressed_worker_id := ""
var _pressed_worker_sprite: Sprite2D
var _worker_press_elapsed := 0.0
var _worker_press_screen_pos := Vector2.ZERO
var _dragging_worker_id := ""
var _worker_grabbed := false # true=提起模式(松开不放,再点放置) false=快速拖动(松开即放)
var _selected_worker_id := ""
var _selected_worker_sprite: Sprite2D
var _selected_worker_cargo := {}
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
var pending_town_name := ""
# 建筑几何占地仍由 main 持有，成本/产出等经济数据以 EconomyClass.BUILDING_CATALOG 为唯一数据源（下标一一对应）。
const BUILDING_FOOTPRINTS := [
	Vector2i(4, 4), Vector2i(5, 5), Vector2i(5, 5), Vector2i(4, 4),
	Vector2i(5, 5), Vector2i(4, 4), Vector2i(4, 4), Vector2i(4, 4),
	Vector2i(5, 5), Vector2i(5, 5), Vector2i(5, 5), Vector2i(4, 4), Vector2i(10, 10),
	Vector2i(5, 5), Vector2i(5, 5), Vector2i(5, 5), Vector2i(5, 5), Vector2i(5, 5),
]
const PLAYER_BUILDING_COUNT := 12
const TOWN_SQUARE_BUILDING_INDEX := 12
const SAWMILL_BUILDING_INDEX := 13
const MINE_BUILDING_INDEX := 10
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
# 伐木场贴图四周裁切后的等比显示补偿乘数，确保预览、施工与完工三态尺寸位置严格一致
const SAWMILL_SCALE_MULTIPLIER := Vector2(1.05, 1.05)
const TOWN_SQUARE_WORKER_CELLS: Array[Vector2i] = [
	Vector2i(5, 1), Vector2i(5, 2), Vector2i(5, 3), Vector2i(4, 5), Vector2i(3, 5),
	Vector2i(2, 5), Vector2i(1, 5), Vector2i(0, 5), Vector2i(5, 0), Vector2i(5, -1)
]
const WORKER_DRAG_HOLD_SECONDS := 1.0 # 长按判定时长（提起模式）
const DRAG_MOVE_THRESHOLD_PIXELS := 12.0 # 按下后位移超过该值即判定为快速拖动
const BUILDING_AMBIENT_MIN_INTERVAL := 7.0
const BUILDING_AMBIENT_MAX_INTERVAL := 12.0

@onready var ui_sound_effects: UiSoundEffects = $UiSoundEffects


## 注册统一指针贴图；各热点均位于对应 PNG 内，拖拽形状供世界与运行时 UI 编辑器复用。
func _setup_custom_cursors() -> void:
	MousePointerManagerClass.setup_custom_cursors()


## 光标外观观察所有鼠标事件。已按下的道路手势须在 UI 消费松键前处理取消。
func _input(event: InputEvent) -> void:
	# hover 事件驱动：鼠标移动时标记主动位移
	if event is InputEventMouseMotion:
		_hover_mouse_moved = true
	var is_dragging: bool = not _dragging_worker_id.is_empty() or _dragging_building or _road_drag_active or (is_instance_valid(camera) and camera.is_dragging())
	MousePointerManagerClass.handle_mouse_button_event(event, is_dragging)
	if not _dragging_worker_id.is_empty():
		if (event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE, KEY_Q]) \
				or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
			_clear_worker_press()
			get_viewport().set_input_as_handled()
			return
		# 列表行会捕获鼠标至松键。在 GUI 分发前完成落点判定，仍让源控件收到松键。
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			if event.is_canceled() or _worker_drop_blocked(event.position):
				_clear_worker_press()
			elif not _worker_grabbed:
				_finish_worker_drag(event.position)
			return
	if _road_drag_mode.is_empty() or not event is InputEventMouseButton:
		return
	var button := MOUSE_BUTTON_LEFT if _road_drag_mode == "build" else MOUSE_BUTTON_RIGHT
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and _road_drag_mode == "build":
		_cancel_road_drag()
		get_viewport().set_input_as_handled()
	elif event.button_index == button and (event.is_canceled() or (not event.pressed and _road_pointer_blocked(event.position))):
		_cancel_road_drag()
		get_viewport().set_input_as_handled()
	elif event.button_index == MOUSE_BUTTON_LEFT and _road_drag_mode == "delete":
		get_viewport().set_input_as_handled()


func _ready() -> void:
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
	_simulation_speed = SimulationSpeed.new(_economy, _worker_manager, building_layer)
	add_child(_simulation_speed)
	hud.add_child(SimulationSpeedBar.new(_simulation_speed, hud.get_node("TownProgress")))
	hud.town_map_visibility_changed.connect(_on_town_map_visibility_changed)
	_setup_building_sounds()
	_setup_building_removal_dialog()
	_setup_road_removal_dialog()
	_registry = RegistryClass.new()
	_waterworks = WaterworksController.new()
	_waterworks.name = "WaterworksController"
	add_child(_waterworks)
	_waterworks.configure(self)
	_resource_nodes = ResourceNodeServiceClass.new()
	_resource_nodes.configure(_registry, SCENARIO_ID)
	_auto_gather = AutoGatherCoordinatorClass.new()
	_auto_gather.configure(_resource_nodes, _town_square_center_cell, EconomyClass.RESOURCE_NAMES.keys(), _select_auto_source)
	_worker_manager.set_auto_gather_coordinator(_auto_gather)
	# 数据驱动视图：注册表是唯一的持久化权威；有存档则整世界按记录重建，无存档才走新开局。
	var restored_from_save := _load_or_generate_decorations()
	if _is_restarting:
		return
	if _river_layout == TownRiver.INVALID:
		# 直接进入 Main 也不能把河道冲突当成新镇，退出时须保留原档。
		_is_restarting = true
		push_error("main scene: saved river conflicts with occupied terrain")
		return
	if restored_from_save:
		if not _restore_from_registry():
			_is_restarting = true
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
	_economy.production_ticked.connect(_on_town_production_tick)
	_economy.production_output.connect(_on_production_output)
	_economy.materials_delivered.connect(_on_site_delivery)
	_economy.upgrade_completed.connect(_on_upgrade_completed)
	_economy.warehouse_storage_blocked.connect(_on_warehouse_storage_blocked)
	_economy.town_info_changed.connect(func(_snapshot: Dictionary): _queue_resource_stock_save())
	_exit_build_mode()
	_auto_build_enabled = false
	# 恢复在途货物后再撤旧自动标记，已装包物资仍可送回广场。
	_auto_gather.commands_ready.connect(_apply_auto_gather_commands)
	_automation_ready = true
	if restored_from_save:
		var saved: Dictionary = _registry.get_element(_game_meta_slot()).get("metadata", {})
		_auto_gather.set_enabled(saved.get("auto_gather_enabled", true))
	_refresh_town_automation()
	hud.refresh_town_monitor()
	if _loaded_save_slot > 0:
		_report_save_slot_result("载入", _loaded_save_slot, {"ok": true})
	elif _loaded_save_slot < 0:
		_show_ui_feedback("已载入自动存档")
	print("main scene: new item library loaded, background=%s buildings=%d roads=%d decorations=%d roles=%d" % [
		background.texture.get_size(),
		get_building_count(),
		get_road_count(),
		get_decoration_count(),
		get_role_count(),
	])


func _process(delta: float) -> void:
	if _automation_ready and _options_revision != GameOptions.revision:
		_options_revision = GameOptions.revision
		grid.queue_redraw()
		_worker_manager.mark_dispatch_pending()
	_town_square_elapsed += delta * _simulation_speed.rate
	_tree_motion.advance(delta * _simulation_speed.rate)
	_update_worker_drag(delta)
	_update_building_drag(delta)
	_update_road_drag()
	_update_building_ambient_sounds(delta)
	_sync_worker_detail()
	if hud.is_town_map_open():
		return
	if _automation_ready and not _waterworks.kind.is_empty():
		if hud._layout_editor.is_editing_mode() or get_last_exclusive_window() != get_window():
			select_waterwork("")
		else:
			_waterworks.update_preview(get_viewport().get_mouse_position())
		return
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
		var site := {} if _worker_drop_blocked(mouse_pos) else _worker_drop_site(mouse_pos)
		if not site.is_empty():
			grid.set_worksite_drag_highlight(site.origin, site.size, site.available, true)
			var status_str := "可固定驻岗" if site.available else "岗位已满"
			hint_label.text = "%s · 工人岗位 %d/%d · %s" % [site.name, site.count, site.capacity, status_str]
			hint_label.add_theme_color_override("font_color", Color("5eff94") if site.available else TownUiTheme.TEXT_DANGER)
			return
		grid.set_worksite_drag_highlight(Vector2i.ZERO, Vector2i.ZERO, false, false)
		_reset_default_hint()
		return
	if not _preview_enabled:
		return
	var mouse_position := get_viewport().get_mouse_position()
	var footprint := _preview_footprint()
	var origin := _placement_origin_for_screen(mouse_position, footprint)
	grid.set_placement_cursor(grid.world_to_cell(camera.screen_to_world(mouse_position)))
	_position_building_preview(origin)
	if _moving_sprite is AnimatedBuildingSprite and preview.frame != _moving_sprite.frame:
		preview.frame = _moving_sprite.frame
		if not _moving_sprite.fixed_base:
			preview.offset = _moving_sprite.offset
		_preview_info_dirty = true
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


## 全图接管输入前撤销未完成的世界手势；地图自身仍可通过 map_focus 定位。
func select_waterwork(kind: String) -> void:
	if not _automation_ready or _is_restarting:
		return
	if not kind.is_empty():
		if hud.is_town_map_open() or hud._layout_editor.is_editing_mode() or get_last_exclusive_window() != get_window():
			return
		_cancel_world_gestures()
		if _preview_enabled:
			_exit_build_mode()
		_selected_placed_id = -1
		_selected_resource_element_id = ""
		hud.clear_inspection()
		_clear_selected_worker_detail()
	_waterworks.select(kind)


func waterwork_status() -> Dictionary:
	return _waterworks.status() if _automation_ready else {"kind": "", "message": "", "ok": false}


func _cancel_world_gestures() -> void:
	camera.cancel_empty_pan()
	_cancel_road_drag()
	if not _pressed_worker_id.is_empty() or not _dragging_worker_id.is_empty():
		_clear_worker_press()
	_clear_building_press()
	_set_hovered_world_item(null)
	MousePointerManagerClass.reset_to_default()


func _on_town_map_visibility_changed(open: bool) -> void:
	if open:
		select_waterwork("")
		_cancel_world_gestures()
		if _preview_enabled:
			_exit_build_mode()
	camera.set_input_blocked(open)
	_hover_dirty = true


func _unhandled_input(event: InputEvent) -> void:
	if not _automation_ready or _is_restarting or hud.is_town_map_open() or hud._layout_editor.is_editing_mode() or get_last_exclusive_window() != get_window():
		return
	if not _dragging_worker_id.is_empty() and event is InputEventKey:
		return
	if _waterworks.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	# Ctrl+S belongs exclusively to the runtime HUD layout editor, never gameplay shortcuts.
	if event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed and event.keycode == KEY_S:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ESCAPE, KEY_Q]:
			camera.cancel_empty_pan()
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
			if not _road_drag_mode.is_empty():
				_cancel_road_drag()
			elif _moving_placement_id > 0:
				_cancel_moving_building()
			elif _preview_enabled:
				_exit_build_mode()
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
		if event.keycode == KEY_H or (_preview_enabled and event.keycode == KEY_R):
			var focus := get_viewport().gui_get_focus_owner()
			if focus is LineEdit or focus is TextEdit:
				return
			if event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed:
				return
			if not _preview_enabled:
				if _world_press_active() or camera.is_input_blocked():
					return
				_focus_town_square()
				get_viewport().set_input_as_handled()
				return
			if event.keycode == KEY_H:
				_preview_mirrored = not _preview_mirrored
			else:
				# 贴图先转后镜像，镜像状态下反向取帧才能让地面始终顺时针。
				_preview_turns = posmod(_preview_turns + (-1 if _preview_mirrored else 1), 4)
			_refresh_facing_preview()
			_position_building_preview(_placement_origin_for_screen(get_viewport().get_mouse_position(), _preview_footprint()))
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
			if not _road_drag_mode.is_empty():
				_cancel_road_drag()
				get_viewport().set_input_as_handled()
				return
			if is_instance_valid(_road_removal_dialog) and _road_removal_dialog.visible:
				_road_removal_dialog.hide()
				_cancel_road_removal()
				get_viewport().set_input_as_handled()
				return
			if _moving_placement_id > 0:
				_cancel_moving_building()
			else:
				_exit_build_mode()
		elif event.keycode == KEY_DELETE and _selected_placed_id > 0:
			_request_building_removal(_selected_placed_id)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion and not _road_drag_mode.is_empty():
		_handle_road_drag_motion(event.position)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# ---- 松开 ----
		if not event.pressed and _road_drag_mode == "build":
			_finish_road_build_press(event.position)
			get_viewport().set_input_as_handled()
			return
		if not event.pressed and not _dragging_worker_id.is_empty():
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
				if picked and not picked.has_meta("road_cell"):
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
					# 装饰点击反馈和详情。
					MapItemClickFeedbackClass.play(picked)
					if picked.has_meta("registry_id"):
						ui_sound_effects.play_entity_selection()
					_inspect_at_screen_position(event.position)
					return
				# 实体路和未占格的踩踏层共用起点判断，只有未命中时才交给空地平移。
				var press_cell := grid.world_to_cell(camera.screen_to_world(event.position))
				if _road_network.can_start_extension(press_cell) and not _is_road_removal_dialog_open():
					_begin_road_build_press(press_cell, event.position)
					get_viewport().set_input_as_handled()
					return
				# 在空点清空详情之前判定，已有选择时这次按下只取消选择。
				if picked == null and not _world_press_active() and _selected_placed_id <= 0 \
						and _selected_worker_id.is_empty() and _selected_resource_element_id.is_empty() \
						and grid.can_place(press_cell, Vector2i.ONE):
					camera.begin_empty_pan(event.position)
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
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if _road_drag_mode == "delete":
			_finish_road_delete_drag(event.position)
			get_viewport().set_input_as_handled()
			return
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
			if not _world_press_active() and not camera.is_dragging() and _waterworks.request_removal(event.position):
				get_viewport().set_input_as_handled()
				return
			var picked := _pick_item_at_screen(event.position)
			var building := _building_at_screen(event.position, picked)
			if picked and picked.has_meta("display_kind") and picked.get_meta("display_kind") in ["tree", "stone", "grass"]:
				cancel_resource_collection(picked.get_meta("registry_id"))
			elif not building.is_empty():
				_request_building_removal(building["id"])
			else:
				var road_cell: Variant = _road_network.get_road_cell(picked) if is_instance_valid(picked) else null
				var press_cell := road_cell as Vector2i if road_cell is Vector2i else grid.world_to_cell(camera.screen_to_world(event.position))
				if _road_network.has_road(press_cell) and not _is_road_removal_dialog_open():
					_begin_road_delete_drag(press_cell, event.position)
				else:
					hint_label.text = "该格没有可删除的已放置建筑"
			get_viewport().set_input_as_handled()


func _world_press_active() -> bool:
	return not _road_drag_mode.is_empty() or _pressed_building_id > 0 or _dragging_building \
		or not _pressed_worker_id.is_empty() or not _dragging_worker_id.is_empty()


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
	return ""


func begin_monitor_worker_drag(worker_id: String) -> bool:
	if not _automation_ready or _is_restarting or _world_press_active() or camera.is_dragging() \
			or _preview_enabled or not _waterworks.kind.is_empty() or _worker_input_blocked():
		return false
	return _begin_worker_drag(worker_id, false)


func _worker_input_blocked() -> bool:
	return get_tree().paused or hud.is_town_map_open() or hud._layout_editor.is_editing_mode() \
		or get_last_exclusive_window() != get_window()


func _worker_drop_blocked(screen_position: Vector2) -> bool:
	return _worker_input_blocked() or not get_viewport().get_visible_rect().has_point(screen_position) \
		or _is_pointer_over_ui(screen_position)


func _update_worker_drag(delta: float) -> void:
	if _pressed_worker_id.is_empty() or not _dragging_worker_id.is_empty():
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_finish_worker_short_press()
		return
	_worker_press_elapsed += delta
	var moved := get_viewport().get_mouse_position().distance_to(_worker_press_screen_pos) > DRAG_MOVE_THRESHOLD_PIXELS
	if moved or _worker_press_elapsed >= WORKER_DRAG_HOLD_SECONDS:
		if not _begin_worker_drag(_pressed_worker_id, not moved):
			_clear_worker_press()


func _begin_worker_drag(worker_id: String, grabbed: bool) -> bool:
	if not _worker_manager.begin_drag(worker_id):
		return false
	_dragging_worker_id = worker_id
	_worker_grabbed = grabbed
	camera.set_input_blocked(true)
	MousePointerManagerClass.set_drag_active(true)
	ui_sound_effects.play_entity_drag_start()
	return true


func _worker_drop_site(screen_position: Vector2) -> Dictionary:
	var placement := _get_placed_building_at(grid.world_to_cell(camera.screen_to_world(screen_position)))
	if placement.is_empty():
		return {}
	var building := _economy.get_building_snapshot(placement.id)
	var capacity := int(building.get("worker_capacity", 0))
	if capacity == 0:
		return {}
	var staff := _worker_manager.get_worksite_staff(placement.id)
	# 同厂兼职转固定沿用原位。外出取料的固定工人仍占名额。
	var available := staff.size() < capacity or staff.any(func(row): return row.id == _dragging_worker_id)
	return {"id": placement.id, "name": building.name, "origin": placement.origin, "size": placement.size,
		"capacity": capacity, "count": staff.size(), "available": available}


func _finish_worker_drag(screen_position: Vector2) -> void:
	var site := _worker_drop_site(screen_position)
	if not site.is_empty():
		if not site.available or not _worker_manager.assign_worker_to_worksite(_dragging_worker_id, site.id):
			_clear_worker_press()
			ui_sound_effects.play_entity_action_rejected()
			_reject_placement("%s 岗位已满（%d/%d）" % [site.name, site.count, site.capacity] if not site.available else "暂时无法驻岗，已回到原位")
			return
		_clear_worker_press(false)
		ui_sound_effects.play_entity_drag_accepted()
		_show_ui_feedback("已固定驻岗 · %s" % site.name)
		_save_world_async_if_dirty()
		return
	var target_cell := grid.world_to_cell(camera.screen_to_world(screen_position))
	var drop_result := _worker_manager.end_drag(_dragging_worker_id, target_cell)
	_clear_worker_press(false)
	if drop_result["ok"]:
		ui_sound_effects.play_entity_drag_accepted()


func release_fixed_worker(worker_id: String) -> bool:
	if not _automation_ready or _is_restarting or not _worker_manager.release_fixed_worker(worker_id):
		return false
	_save_world_async_if_dirty()
	_show_ui_feedback("已解除固定驻岗")
	return true


func _finish_worker_short_press() -> void:
	_clear_selected_worker_detail()
	_selected_placed_id = -1
	if is_instance_valid(_pressed_worker_sprite):
		MapItemClickFeedbackClass.play(_pressed_worker_sprite)
		_select_worker_detail(_pressed_worker_id, _pressed_worker_sprite)
	_clear_worker_press()


func _clear_worker_press(cancel_drag := true) -> void:
	if is_instance_valid(grid):
		grid.set_worksite_drag_highlight(Vector2i.ZERO, Vector2i.ZERO, false, false)
	_reset_default_hint()
	if not _dragging_worker_id.is_empty():
		if cancel_drag:
			_worker_manager.cancel_drag(_dragging_worker_id)
		camera.set_input_blocked(false)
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
	if _selected_placed_id != _pressed_building_id:
		_select_building_for_inspection(_pressed_building_id)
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
	# 导出后的 PCK 仍按原始资源名读取，避免将 .png.import 当作素材文件名。
	var files := ResourceLoader.list_directory(directory_path)
	files.sort()
	for file_name in files:
		# 工作图集按已建工厂的朝向加载，避免把整张多帧图当作独立建筑预热。
		if file_name.ends_with("/") or file_name.get_extension().to_lower() != "png" or file_name.ends_with("-working.png"):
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
	_texture_metrics.register_texture(MALE_IDLE_SHEET)
	_texture_metrics.register_texture(FEMALE_IDLE_SHEET)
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
	_entry_arrow = EntryArrow.new()
	_entry_arrow.name = "BuildingEntryArrow"
	_entry_arrow.z_index = 4090
	_entry_arrow.hide()
	$World.add_child(_entry_arrow)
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
	var sounds := WorkerSounds.new()
	sounds.name = "WorkerSounds"
	add_child(sounds)
	_worker_manager.chatter.connect(sounds.chatter)
	_worker_manager.plaza_material_picked.connect(sounds.plaza_material_picked)
	_worker_manager.resource_gathered.connect(sounds.resource_gathered)
	_worker_manager.tree_chop_impact.connect(_on_tree_chop_impact)
	_worker_manager.configure(grid, _economy, _road_traffic_tracker, _road_network, self, Callable(self, "_town_square_center_cell"), Callable(self, "_worker_render_z_index"))
	_economy.kitchen_supply_needed.connect(_worker_manager.request_kitchen_supply)
	_worker_manager.assignments_changed.connect(_refresh_worksite_status_plates)
	_worker_manager.assignments_changed.connect(_refresh_selected_building_inspection)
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
	_save_timer.timeout.connect(_save_periodic_snapshot)
	add_child(_save_timer)
	_save_timer.start()
	_resource_stock_save_timer = Timer.new()
	_resource_stock_save_timer.wait_time = RESOURCE_STOCK_SAVE_DEBOUNCE_SECONDS
	_resource_stock_save_timer.one_shot = true
	_resource_stock_save_timer.timeout.connect(_flush_pending_resource_stock)
	add_child(_resource_stock_save_timer)


## 同步落盘入口：退出场景、显式保存菜单或测试脚本使用，内部先排空异步队列并同步落盘。
func _save_world_if_dirty() -> bool:
	if _is_restarting or _registry == null:
		return false
	return _persist_game_meta().ok and _registry.save_if_dirty(save_path).ok


## 主线程发布已编码的元素，后台组装不可变快照并原子写盘。
func _save_world_async_if_dirty() -> void:
	if _is_restarting or _registry == null:
		return
	if _persist_game_meta().ok:
		_registry.save_async_if_dirty(save_path)


## 即使事件保存已清除脏标记，也要独立保留这五分钟的进度。
func _save_periodic_snapshot() -> void:
	if not _is_restarting and _registry != null and _persist_game_meta().ok:
		_registry.save_async_if_dirty(save_path)
		_registry.save_history_async(save_path)


## 连续采集与模拟秒共用一次待写快照，持续变化时仍定期落盘。
func _queue_resource_stock_save() -> void:
	if _resource_stock_save_timer.is_stopped():
		_resource_stock_save_timer.start()


func _flush_pending_resource_stock() -> void:
	_save_world_async_if_dirty()


## 场景正常卸载前捕获最终状态：元数据快照 + 注册表落盘（含尚未到期的库存脏数据）。
func _exit_tree() -> void:
	if is_instance_valid(_building_sounds):
		_building_sounds.stop_preview()
	if _is_restarting:
		return
	_save_world_if_dirty()
	if _registry != null:
		_registry.flush_async_saves()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_PAUSED] and (not _pressed_worker_id.is_empty() or not _dragging_worker_id.is_empty()):
		_clear_worker_press()
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and not _road_drag_mode.is_empty():
		_cancel_road_drag()
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _is_restarting:
		_save_world_if_dirty()


## 游戏状态（经济账本 + 建筑状态 + 工位/交通）作为元数据槽写入注册表文档，
## 与元素记录同事务落盘；存档恢复时按稳定 save_id 反查运行时 placement id。
func _persist_game_meta() -> Dictionary:
	var slot := _game_meta_slot()
	# 领料、施工、暂停和完工已在各自变更处更新建筑元素，保存时只抓取动态账本。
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
		if buildings[save_id].has("entry_cell"):
			worksites[save_id]["entry_cell"] = buildings[save_id]["entry_cell"]
	var metadata := economy_state.duplicate()
	var waterworks := _waterworks.export_state()
	if not waterworks.is_empty():
		metadata["waterworks"] = waterworks
	# 注册表沿用经济导出的完整结构，只有建筑编号需映射成稳定的世界元素 id。
	metadata.merge({
		"foundation_mode": _foundation_mode,
		"west_river": _river_layout != TownRiver.DRY,
		"west_river_version": _river_layout,
		"town_square_state": economy_state["buildings"].get(str(_town_square_placement_id), {}),
		"buildings": buildings,
		"worksites": worksites,
		"workers": _worker_manager.export_workers_for_save(),
		"town_square_save_id": _town_square_save_id,
		"auto_gather_enabled": _auto_gather.enabled,
		"auto_build_enabled": _auto_build_enabled,
	}, true)
	return _registry.store_game_state(slot, SCENARIO_ID, metadata, worker_state["traffic"])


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
	var entry_cell := _economy.get_logistics_cell(placement_id)
	if not is_paused and not _worker_manager.is_walkable_cell(entry_cell):
		_show_ui_feedback("入口被阻塞，无法恢复工作")
		return

	metadata["is_paused"] = is_paused
	_set_worksite_recruitment(placement_id, not is_paused)
	_show_ui_feedback("已停止招募兼职，保留固定岗位" if is_paused else "已呼叫空闲工人兼职")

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
func _spawn_worker(worker_id: String, texture_index: int, cell: Vector2i, display_name: String = "", initial_cell: Vector2i = Vector2i(999999, 999999), facing_row: int = 0) -> void:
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
	var idle_frame := AtlasTexture.new()
	idle_frame.atlas = FEMALE_IDLE_SHEET if avatar_index % 2 == 1 else MALE_IDLE_SHEET
	idle_frame.filter_clip = true
	worker_sprite.set_meta("idle_frame", idle_frame)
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
	_worker_manager.register_worker(worker_id, worker_sprite, cell, display_name, initial_cell, facing_row)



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
		# 老农场大门朝 +Y。只在替换旧资产 ID 时转一次，保留工人原入口。
		var legacy_model: bool = definition_index in [1, 2] and element.asset_id == BUILDING_ASSET_PATHS[definition_index]
		var original_cost: Dictionary = EconomyClass.LEGACY_COSTS[definition_index] if legacy_model else definition.cost
		var recorded: Dictionary = saved_buildings.get(str(element.id), {})
		var bill: Dictionary = recorded.get("construction_cost", original_cost)
		if not metadata.get("build_cost", {}).is_empty() and not recorded.has("construction_cost"):
			bill = metadata.build_cost
		if legacy_model:
			if definition_index == 1:
				metadata["quarter_turns"] = posmod(int(metadata.get("quarter_turns", 0)) + 1, 4)
			_registry.update(str(element.id), {"asset_id": _building_asset_path(definition_index), "metadata": metadata})
		var grid_meta := {
			"definition_index": definition_index,
			"name": definition["name"],
			"cost": definition["cost"],
			"production": definition["production"],
			"starter": str(element["id"]) == _town_square_save_id,
			"quarter_turns": posmod(int(metadata.get("quarter_turns", 0)), 4),
			"mirrored": bool(metadata.get("mirrored", false)),
			"is_paused": bool(metadata.get("is_paused", false)),
		}
		var placed_id := grid.place_with_id(placement_id, origin, footprint, grid_meta)
		if placed_id < 0:
			push_error("main scene: restore placement failed: %s" % element["id"])
			return false
		if int(metadata.get("placement_id", -1)) != placed_id:
			metadata["placement_id"] = placed_id
			_registry.update(str(element["id"]), {"metadata": metadata})
		var production_id := str(saved_buildings.get(str(element["id"]), {}).get("selected_production_id", ""))
		var asset_path := _building_asset_path(definition_index, production_id) if definition_index in EconomyClass.FOUNDATION_BUILDING_INDICES else str(element.get("asset_id", ""))
		var texture := _oriented_texture(asset_path, grid_meta.quarter_turns)
		if texture == null:
			push_error("main scene: restore building asset missing: %s" % element.get("asset_id", ""))
			return false
		var is_constructing := bool(element.get("metadata", {}).get("is_constructing", false))
		var sprite := _add_building(texture, origin, footprint, is_constructing, definition_index)
		_apply_building_mirror(sprite, grid_meta)
		sprite.set_meta("placement_id", placed_id)
		_placed_buildings[placed_id] = sprite
		_save_id_by_placement[placed_id] = str(element["id"])
		_placement_by_save_id[str(element["id"])] = placed_id
		if is_constructing:
			var meta: Dictionary = grid.get_placement(placed_id).get("metadata", {})
			meta["is_constructing"] = true
			meta["build_cost"] = bill.duplicate()
			meta["delivered_materials"] = metadata.get("delivered_materials", {})
			meta["materials_complete"] = metadata.get("materials_complete", false)
			meta["construction_progress"] = float(metadata.get("construction_progress", 0.0))
			meta["real_texture_path"] = asset_path
			(sprite as AnimatedBuildingSprite).set_construction_progress(meta["construction_progress"])
		if str(element["id"]) == _town_square_save_id:
			_town_square_placement_id = placed_id
			var square_state: Dictionary = game_meta.get("town_square_state", {})
			if not square_state.is_empty():
				economy_buildings[str(placed_id)] = square_state
		else:
			# 旧档可能只有建筑元素。保留旧档的 starter 语义，并按世界记录恢复施工状态。
			var building_state: Dictionary = saved_buildings.get(str(element["id"]), {
				"definition_index": definition_index, "level": 1, "starter": true,
				"assigned_workers": 0, "input_inventory": {}, "storage_inventory": {},
			})
			building_state["construction_cost"] = bill
			building_state["is_constructing"] = is_constructing
			# 旧建筑元素的 is_paused 只控制兼职招募，不冻结固定工人的生产和领料。
			building_state["is_paused"] = false if _has_staffed_production(definition_index) else bool(metadata.get("is_paused", false))
			if is_constructing and not building_state.has("materials"):
				building_state["materials"] = metadata.get("delivered_materials", {}).duplicate()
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
	# 保留旧档中已有的重叠道路，再让资源阻挡生效，所有工位和工地从此刻起选入口。
	_sync_resource_hotspots()
	# 4) 通过建筑稳定 ID 恢复工位和固定工号。工人、背包与运单在第 6 步恢复。
	var worksites: Dictionary = {}
	for save_id in game_meta.get("worksites", {}):
		var element := _find_building_element_by_save_id(save_id)
		if element.is_empty():
			continue
		var metadata: Dictionary = element.get("metadata", {})
		var placement_id := int(metadata.get("placement_id", -1))
		if placement_id <= 0 or metadata.get("is_constructing", false):
			continue
		if _has_staffed_production(int(metadata.get("definition_index", -1))):
			var placement := grid.get_placement(placement_id)
			var door := _worker_manager.get_construction_entry_cell(placement.origin, placement.size)
			var site: Dictionary = game_meta["worksites"][save_id].duplicate()
			site["entry_cell"] = [door.x, door.y]
			site["required_workers"] = _economy.get_building_snapshot(placement_id).worker_capacity
			worksites[str(placement_id)] = site
	_worker_manager.import_state({"worksites": worksites, "traffic": game_meta.get("traffic", {})})
	if not _waterworks.import_state(game_meta.get("waterworks", {})):
		return false
	# 5) Restore plates for completed production buildings, using the same open entry as the worker manager.
	for placement_id in _placed_buildings:
		var placement := grid.get_placement(placement_id)
		var metadata: Dictionary = placement["metadata"]
		var definition_index := int(metadata.get("definition_index", -1))
		_economy.set_logistics_cell(placement_id, _worker_manager.get_construction_entry_cell(placement["origin"], placement["size"]))
		if metadata.get("is_constructing", false):
			metadata["delivered_materials"] = _economy.get_building_snapshot(placement_id)["materials"]
			get_construction_status(placement_id)
			_worker_manager.add_construction_task(placement_id, placement.origin, placement.size, self)
			continue
		if not _has_staffed_production(definition_index):
			continue
		if not worksites.has(str(placement_id)):
			_worker_manager.add_worksite(placement_id, _economy.get_logistics_cell(placement_id),
				_economy.get_building_snapshot(placement_id).worker_capacity)
		_set_worksite_recruitment(placement_id, not metadata.get("is_paused", false))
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
		var initial_cell := _restore_worker_cell(Vector2i(int(cell_arr[0]), int(cell_arr[1])))
		var display_name: String = str(worker_data.get("display_name", ""))
		_spawn_worker(str(worker_id), int(worker_data.get("avatar_index", texture_index)), plaza_cell, display_name, initial_cell, clampi(int(worker_data.get("facing_row", 0)), 0, 7))
		# 先恢复撤离用的门，再按运单重建路线。
		_worker_manager.restore_worker_door(str(worker_id), worker_data.get("work_door", {}))
		var cargo: Dictionary = worker_data.get("cargo", {})
		if not game_meta.has("in_transit"):
			# 旧档仅有工人背包，把期初货物登记一次，不产生本期收入。
			for resource in cargo:
				_economy.register_carried_goods(resource, int(cargo[resource]))
		if worker_data.has("logistics"):
			_worker_manager.restore_worker_logistics(str(worker_id), worker_data["logistics"])
		elif not cargo.is_empty():
			# 老档没有起讫点，保留背包及当前位置，抵达广场后才卸货。
			_worker_manager.restore_marked_delivery(str(worker_id), cargo)
		texture_index += 1
	hud.bind_worker_manager(_worker_manager)
	_sync_role_cell_highlights(_worker_manager.get_highlight_cells())
	_refresh_worksite_status_plates()
	return true


## 旧版允许穿过资源。能自行一步走出的起点保持原位，仅将困在内部的工人移到
## 同一片资源最近且与广场连通的外围格。永久归宿、门、背包与运单仍按原记录恢复。
func _restore_worker_cell(saved: Vector2i) -> Vector2i:
	if not grid.is_resource_cell(saved):
		return saved
	const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	for step: Vector2i in DIRECTIONS:
		if _worker_manager.is_walkable_cell(saved + step):
			return saved
	var square := _town_square_center_cell()
	var queue: Array[Vector2i] = [saved]
	var visited := {saved: true}
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		for step: Vector2i in DIRECTIONS:
			var adjacent := cell + step
			if visited.has(adjacent):
				continue
			visited[adjacent] = true
			if grid.is_resource_cell(adjacent):
				queue.append(adjacent)
			elif _worker_manager.is_walkable_cell(adjacent) and not grid.find_worker_path(adjacent, square).is_empty():
				return adjacent
	return saved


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


## 新落位省略 save_id 以分配稳定 ID，完工与移动传入原 ID 更新同一条记录。
func _register_building_element(placement_id: int, origin: Vector2i, footprint: Vector2i, building_name: String, save_id: String = "") -> void:
	var definition_index := int(_placement_definition_index(placement_id))
	if save_id.is_empty():
		save_id = "main.building.b%03d" % _next_building_save_index()
	var placement: Dictionary = grid.get_placement(placement_id)
	var meta: Dictionary = placement.get("metadata", {})
	_register_world_element(save_id, "building", origin, grid.footprint_anchor(origin, footprint), {
		"footprint": footprint,
		"asset_id": _building_asset_path(definition_index, str(_economy.get_building_snapshot(placement_id).get("selected_production_id", ""))),
		"metadata": {
			"name": building_name,
			"definition_index": definition_index,
			"placement_id": placement_id,
			"quarter_turns": int(meta.get("quarter_turns", 0)),
			"mirrored": bool(meta.get("mirrored", false)),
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


func _placement_definition_index(placement_id: int) -> int:
	return int(grid.get_placement(placement_id).get("metadata", {}).get("definition_index", -1))


## 玩家建筑放置完成后的登记：save_id 取自注册表现有规模，保证跨会话稳定且不重复。
func _register_player_building(placement_id: int, origin: Vector2i, footprint: Vector2i, definition_index: int) -> String:
	var save_id := "main.building.b%03d" % _next_building_save_index()
	var asset_id: String = _building_asset_path(definition_index, str(_economy.get_building_snapshot(placement_id).get("selected_production_id", "")))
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
	return EconomyClass.worker_capacity(definition_index, 1) > 0


func _set_worksite_recruitment(id: int, enabled: bool) -> void:
	_worker_manager.set_recruitment_enabled(id, enabled)
	var check := _worker_manager.is_walkable_cell.bind(_economy.get_logistics_cell(id)) if enabled else Callable()
	_ensure_worksite_status_plate(id).set_recruitment_check(check)


## The manager keeps the worksite registered and only assigns workers while its entry is walkable.
func _register_new_worksite(placement_id: int, origin: Vector2i, footprint: Vector2i, definition_index: int) -> void:
	if not _has_staffed_production(definition_index):
		_worker_manager.refresh_assignments()
		return
	var entry_cell := _worker_manager.get_construction_entry_cell(origin, footprint)
	var capacity: int = _economy.get_building_snapshot(placement_id).worker_capacity
	_worker_manager.add_worksite(placement_id, entry_cell, capacity)
	_ensure_worksite_status_plate(placement_id).set_recruitment_check(_worker_manager.is_walkable_cell.bind(entry_cell))


# 相邻建筑可能挡住或让出门口。先将受影响的交接格纳入本次存档，成功后再改工人的路线。
func _stage_neighbor_entries(changed: Rect2i, exclude: int, old_area := Rect2i()) -> Dictionary:
	var previous := {}
	for id: int in _placed_buildings:
		if id == exclude or id == _town_square_placement_id:
			continue
		var placement := grid.get_placement(id)
		var perimeter := Rect2i(placement.origin, placement.size).grow(1)
		if not perimeter.intersects(changed) and not perimeter.intersects(old_area):
			continue
		var entry := _worker_manager.get_construction_entry_cell(placement.origin, placement.size)
		var old_entry := _economy.get_logistics_cell(id)
		if entry != old_entry:
			previous[id] = old_entry
			_economy.set_logistics_cell(id, entry)
	return previous


func _redirect_entry(id: int) -> void:
	var entry := _economy.get_logistics_cell(id)
	_worker_manager.relocate_worksite(id, entry, _economy.get_building_snapshot(id).worker_capacity)
	var plate: WorksiteStatusPlateClass = _worksite_status_plates.get(id)
	if plate and not grid.get_placement(id).metadata.get("is_paused", false):
		plate.set_recruitment_check(_worker_manager.is_walkable_cell.bind(entry))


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


## 在自然物和工人进场前确定水岸。旧镇按原地形恢复，不能让新河道淹没已有占地。
func _setup_west_river() -> void:
	var river := TownRiver.new()
	river.build(grid, _river_layout)
	$World.add_child(river)


func _load_or_generate_decorations() -> bool:
	var load_result: Dictionary = _registry.load(save_path)
	if not load_result["ok"]:
		push_error("main scene: unable to load world registry: %s" % load_result["reason"])
		return false
	var metadata: Dictionary = {}
	if load_result["loaded"]:
		metadata = _registry.get_element(_game_meta_slot()).get("metadata", {})
		_river_layout = TownRiver.resolve_layout(_registry, metadata)
		# 直接运行主场景也要在地物迁移和任何写盘前拒绝损坏的水利档。
		if metadata.has("waterworks") and (_river_layout == TownRiver.INVALID or not _valid_saved_world(_registry, metadata) \
				or not SaveSlotValidator.valid_waterworks(_registry, metadata, SCENARIO_ID, WORLD_CELL_BOUNDS, _river_layout)):
			_river_layout = TownRiver.INVALID
		if _river_layout == TownRiver.INVALID:
			return false
		# 水利档已做过完整预检。直接启动若驻岗引用损坏，不得按新镇初始化或在退出时覆盖。
		if not metadata.has("waterworks") and SaveSlotValidator.needs_roster_check(metadata) and not _valid_saved_world(_registry, metadata):
			_is_restarting = true
			push_error("main scene: invalid saved world with worker reservations")
			return false
	if load_result["loaded"] and _saved_elements_are_valid(_registry):
		_foundation_mode = bool(metadata.get("foundation_mode", false))
		if _river_layout != TownRiver.DRY:
			_setup_west_river()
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
	elif not pending_town_name.is_empty():
		# 只有确认没有存档时才使用首页命名，随首份完整世界快照一起落盘。
		_economy.set_town_name(pending_town_name)
	_river_layout = TownRiver.CURRENT
	_setup_west_river()
	_generate_decorations()
	var save_result: Dictionary = _registry.save(save_path)
	if not save_result["ok"]:
		push_error("main scene: unable to save generated world: %s" % save_result["reason"])
	_resource_nodes.rebuild_index()
	_sync_resource_hotspots()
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
		if element.has("footprint"):
			var raw_fp = element.get("footprint")
			if not (raw_fp is Array and raw_fp.size() == 2 and int(raw_fp[0]) > 0 and int(raw_fp[1]) > 0):
				return false
		var footprint := _decoration_footprint(element)
		if not is_valid_decoration_footprint(cell, footprint):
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

	# 记录已占用的单元格集合，确保 1x1/2x2/4x4 任意两点占地矩形完全不重叠
	var occupied_cells := {}
	var is_area_available := func(origin: Vector2i, fp: Vector2i) -> bool:
		if not is_valid_decoration_footprint(origin, fp):
			return false
		for fy in fp.y:
			for fx in fp.x:
				var cell := origin + Vector2i(fx, fy)
				if grid.water_cells.has(cell) or occupied_cells.has(cell):
					return false
		return true

	var occupy_area := func(origin: Vector2i, fp: Vector2i) -> void:
		for fy in fp.y:
			for fx in fp.x:
				occupied_cells[origin + Vector2i(fx, fy)] = true

	var index := 0

	# 1. 出生点首屏黄金可视近郊保底生成：1 个 4x4 大型木材(50000)与 1 个 4x4 大型石矿(20000)
	var wood_guarantee_placed := false
	for r in range(0, 12):
		if wood_guarantee_placed:
			break
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var cand := Vector2i(18, -6) + Vector2i(dx, dy)
				if maxi(absi(cand.x), absi(cand.y)) <= 25 and is_area_available.call(cand, Vector2i(4, 4)):
					occupy_area.call(cand, Vector2i(4, 4))
					# 大型木材避开树桩素材 item-001.png，选用完整大树
					var full_trees := [
						ASSET_ROOT + "/decoration/item-002.png",
						ASSET_ROOT + "/decoration/item-003.png",
						ASSET_ROOT + "/decoration/item-004.png",
						ASSET_ROOT + "/decoration/item-005.png",
					]
					var asset_id: String = full_trees[rng.randi_range(0, full_trees.size() - 1)]
					_register_decoration(index, "tree", asset_id, cand, Vector2i(4, 4))
					index += 1
					wood_guarantee_placed = true
					break
			if wood_guarantee_placed:
				break

	var stone_guarantee_placed := false
	for r in range(0, 12):
		if stone_guarantee_placed:
			break
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var cand := Vector2i(-18, 6) + Vector2i(dx, dy)
				if maxi(absi(cand.x), absi(cand.y)) <= 25 and is_area_available.call(cand, Vector2i(4, 4)):
					occupy_area.call(cand, Vector2i(4, 4))
					var stone_assets: Array = DECORATION_ASSETS["stone"]
					var asset_id: String = stone_assets[rng.randi_range(0, stone_assets.size() - 1)]
					_register_decoration(index, "stone", asset_id, cand, Vector2i(4, 4))
					index += 1
					stone_guarantee_placed = true
					break
			if stone_guarantee_placed:
				break

	# 2. 全图近郊与远区簇中心
	var centers: Array[Vector2i] = []
	for near_center in [Vector2i(18, -6), Vector2i(-18, 6), Vector2i(-6, -18), Vector2i(6, 18)]:
		centers.append(near_center + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2)))
	for y in range(BuildGridClass.MIN_CELL.y, BuildGridClass.MAX_CELL.y, DECORATION_BLOCK_SIZE):
		for x in range(BuildGridClass.MIN_CELL.x, BuildGridClass.MAX_CELL.x, DECORATION_BLOCK_SIZE):
			if x >= -60 and x < 60 and y >= -60 and y < 60:
				continue
			centers.append(Vector2i(x + rng.randi_range(5, 24), y + rng.randi_range(5, 24)))

	# 3. 按距家切比雪夫距离分梯度采样 1x1 / 2x2 / 4x4
	for cluster_index in centers.size():
		if index >= target_count:
			break
		var remaining_clusters := centers.size() - cluster_index - 1
		var remaining_nodes := target_count - index
		var count := rng.randi_range(
			maxi(1, remaining_nodes - remaining_clusters * 7),
			mini(7, remaining_nodes - remaining_clusters * 1) if remaining_clusters > 0 else remaining_nodes
		)
		count = mini(count, remaining_nodes)
		if count <= 0:
			continue
		var center := centers[cluster_index]
		var dist := maxi(absi(center.x), absi(center.y))

		# 采样簇内节点规格与类型
		var cluster_items: Array[Dictionary] = []
		for node_index in count:
			var kind: String = FOUNDATION_DECORATION_KINDS[node_index] if node_index < FOUNDATION_DECORATION_KINDS.size() else FOUNDATION_DECORATION_KINDS[rng.randi_range(0, FOUNDATION_DECORATION_KINDS.size() - 1)]
			var roll := rng.randf()
			var fp_size := 1
			if dist < 50:
				fp_size = 2 if roll < 0.15 else 1
			elif dist < 85:
				if roll < 0.05:
					fp_size = 4
				elif roll < 0.55:
					fp_size = 2
				else:
					fp_size = 1
			elif dist < 115:
				if roll < 0.35:
					fp_size = 4
				elif roll < 0.90:
					fp_size = 2
				else:
					fp_size = 1
			else:
				fp_size = 4 if roll < 0.75 else 2
			cluster_items.append({"kind": kind, "size": fp_size})

		# 簇内先大后小排列，提升大资源点放置成功率
		cluster_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a["size"] > b["size"]
		)

		for item in cluster_items:
			if index >= target_count:
				break
			var kind: String = item["kind"]
			var fp_size: int = item["size"]
			var footprint := Vector2i(fp_size, fp_size)
			var placed := false

			# 扩圈搜索可用格（半径从 3 扩展至 22）
			for search_r in [3, 6, 10, 15, 22]:
				var candidates: Array[Vector2i] = []
				for dy in range(-search_r, search_r + 1):
					for dx in range(-search_r, search_r + 1):
						var cand := center + Vector2i(dx, dy)
						if is_area_available.call(cand, footprint):
							candidates.append(cand)
				if not candidates.is_empty():
					var picked_cell: Vector2i = candidates[rng.randi_range(0, candidates.size() - 1)]
					occupy_area.call(picked_cell, footprint)
					var assets: Array = DECORATION_ASSETS[kind]
					var asset_id: String = ""
					if kind == "tree" and fp_size == 4:
						var full_trees := [
							ASSET_ROOT + "/decoration/item-002.png",
							ASSET_ROOT + "/decoration/item-003.png",
							ASSET_ROOT + "/decoration/item-004.png",
							ASSET_ROOT + "/decoration/item-005.png",
						]
						asset_id = full_trees[rng.randi_range(0, full_trees.size() - 1)]
					else:
						asset_id = assets[rng.randi_range(0, assets.size() - 1)]
					_register_decoration(index, kind, asset_id, picked_cell, footprint)
					index += 1
					placed = true
					break

			# 若大规格在搜索范围内未找到空位，平滑降级尺寸兜底
			if not placed and fp_size > 1:
				for fallback_size in ([2, 1] if fp_size == 4 else [1]):
					var fb_footprint := Vector2i(fallback_size, fallback_size)
					var fb_candidates: Array[Vector2i] = []
					for search_r in [6, 12, 20]:
						for dy in range(-search_r, search_r + 1):
							for dx in range(-search_r, search_r + 1):
								var cand := center + Vector2i(dx, dy)
								if is_area_available.call(cand, fb_footprint):
									fb_candidates.append(cand)
						if not fb_candidates.is_empty():
							break
					if not fb_candidates.is_empty():
						var picked_cell: Vector2i = fb_candidates[rng.randi_range(0, fb_candidates.size() - 1)]
						occupy_area.call(picked_cell, fb_footprint)
						var assets: Array = DECORATION_ASSETS[kind]
						var asset_id: String = assets[rng.randi_range(0, assets.size() - 1)]
						_register_decoration(index, kind, asset_id, picked_cell, fb_footprint)
						index += 1
						placed = true
						break

	# 4. 全局空位兜底填补，严格保证点位达成 target_count (480)
	while index < target_count:
		var cand := Vector2i(rng.randi_range(BuildGridClass.MIN_CELL.x + 5, BuildGridClass.MAX_CELL.x - 5), rng.randi_range(BuildGridClass.MIN_CELL.y + 5, BuildGridClass.MAX_CELL.y - 5))
		if is_area_available.call(cand, Vector2i.ONE):
			occupy_area.call(cand, Vector2i.ONE)
			var kind: String = FOUNDATION_DECORATION_KINDS[rng.randi_range(0, FOUNDATION_DECORATION_KINDS.size() - 1)]
			var assets: Array = DECORATION_ASSETS[kind]
			_register_decoration(index, kind, assets[rng.randi_range(0, assets.size() - 1)], cand, Vector2i.ONE)
			index += 1


func _register_decoration(index: int, kind: String, asset_id: String, cell: Vector2i, footprint: Vector2i = Vector2i.ONE) -> void:
	var resource_key := _resource_key_for_decoration("main.decoration.%03d" % (index + 1), kind)
	var capacity := _get_default_resource_capacity(kind, resource_key, asset_id, footprint)
	var result: Dictionary = _registry.register({
		"id": "main.decoration.%03d" % (index + 1),
		"scenario": SCENARIO_ID,
		"kind": "decoration",
		"cell": cell,
		"footprint": [footprint.x, footprint.y],
		"world_position": grid.footprint_anchor(cell, footprint),
		"asset_id": asset_id,
		"metadata": {
			"display_kind": kind,
			"footprint": "%dx%d" % [footprint.x, footprint.y],
			"generated": true,
			"crop_remaining": 0,
			"resource_key": resource_key,
			"resource_capacity": capacity,
			"resource_remaining": capacity,
			"gather_marked": false,
		},
	})
	if not result["ok"]:
		push_error("main scene: decoration registration failed: %s" % result["reason"])
		return
	_add_registered_decoration(result["element"]["id"], kind, asset_id, cell, footprint)


func _restore_decorations() -> void:
	for element in _registry.snapshot():
		if element["scenario"] != SCENARIO_ID or element["kind"] != "decoration":
			continue
		var cell_data: Array = element["cell"]
		var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
		var kind: String = element.get("metadata", {}).get("display_kind", "grass")
		var footprint := _decoration_footprint(element)
		_add_registered_decoration(element["id"], kind, element["asset_id"], cell, footprint)


func _on_tree_chop_impact(element_id: String) -> void:
	_tree_motion.strike(_decoration_sprites.get(element_id))


func _add_registered_decoration(element_id: String, kind: String, asset_id: String, cell: Vector2i, footprint: Vector2i = Vector2i.ONE) -> void:
	var sprite := _add_decoration(load(asset_id) as Texture2D, grid.footprint_anchor(cell, footprint), cell, footprint)
	sprite.set_meta("registry_id", element_id)
	sprite.set_meta("display_kind", kind)
	MapItemClickFeedbackClass.prepare(sprite)
	sprite.set_meta("grid_cell", cell)
	sprite.set_meta("footprint", footprint)
	sprite.set_meta("inspection", _decoration_inspection_snapshot(element_id, sprite.texture, cell))
	_decoration_sprites[element_id] = sprite
	sprite.tree_exiting.connect(func():
		_tree_motion.remove(sprite)
		if _decoration_sprites.get(element_id) == sprite:
			_decoration_sprites.erase(element_id)
	, CONNECT_ONE_SHOT)


## 资源点采集标记状态图标：锚定在装饰精灵正上方，与生产建筑状态牌同一世界层级。
func _sync_gather_mark_icon(element_id: String, sprite: Sprite2D, marked: bool) -> void:
	var existing = _gather_mark_icons.get(element_id)
	if not marked:
		if is_instance_valid(existing):
			existing.queue_free()
		_gather_mark_icons.erase(element_id)
		return
	if is_instance_valid(existing):
		return
	# 多个资源点同时被标记时同名节点会被自动改名，name 仅作类型标识用，需在 add_child 后设置。
	var icon := GatherMarkStatusIconClass.new()
	var used := TextureMetricsCacheClass.get_frame_used_rects(sprite.texture, 1, 1)[0]
	var top := sprite.get_rect().position + Vector2(used.get_center().x, used.position.y)
	var gap := GatherMarkStatusIconClass.ICON_WORLD_SIZE * 0.5 + GatherMarkStatusIconClass.BOB_AMPLITUDE + 4.0
	# 双击标记时第一击的缩放可能尚未结束，红标按复位后的树冠顶部定位。
	var base_scale: Vector2 = sprite.get_meta(MapItemClickFeedbackClass.BASE_SCALE_META)
	icon.position = sprite.position + base_scale * top - Vector2(0.0, gap)
	# force_readable_name=true 保持设置的原始 name，避免自动追加序号。
	decoration_layer.add_child(icon, true)
	icon.z_index = sprite.z_index + GRID_DEPTH_HALF_STEP_Z_STRIDE
	icon.name = "GatherMarkIcon"
	_gather_mark_icons[element_id] = icon
	# 装饰或图层被移除时同步释放图标；旧图标延迟退出不能擦除同 id 的新标记。
	sprite.tree_exiting.connect(icon.queue_free, CONNECT_ONE_SHOT)
	icon.tree_exiting.connect(_on_gather_mark_exiting.bind(element_id, icon), CONNECT_ONE_SHOT)


func _on_gather_mark_exiting(element_id: String, icon: Node) -> void:
	if _gather_mark_icons.get(element_id) == icon:
		_gather_mark_icons.erase(element_id)


func _sync_gather_mark_icons() -> void:
	var marked_ids := {}
	for element_id in _resource_nodes.marked_ids():
		marked_ids[element_id] = true
		var sprite = _decoration_sprites.get(element_id)
		if is_instance_valid(sprite):
			_sync_gather_mark_icon(element_id, sprite, true)
	# 清理已移除装饰残留的图标。
	for element_id in _gather_mark_icons.keys():
		if not marked_ids.has(element_id):
			_sync_gather_mark_icon(element_id, null, false)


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
		var footprint := _decoration_footprint(element)
		var target_capacity := _get_default_resource_capacity(kind, resource_key, asset_id, footprint)
		var old_rem: int = int(metadata.get("resource_remaining", -1))
		if old_rem < 0:
			metadata["resource_remaining"] = target_capacity
			element_changed = true
		if int(metadata.get("resource_capacity", 0)) <= 0:
			metadata["resource_capacity"] = target_capacity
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


func _get_default_resource_capacity(kind: String, resource_key: String, asset_id: String = "", footprint: Vector2i = Vector2i.ONE) -> int:
	var size_key := footprint.x
	if not RESOURCE_CAPACITIES_BY_FOOTPRINT.has(size_key):
		size_key = 1
	var capacities: Dictionary = RESOURCE_CAPACITIES_BY_FOOTPRINT[size_key]
	if resource_key == "wood" or kind == "tree":
		return int(capacities.get("wood", 200))
	if resource_key == "stone" or kind == "stone" or STONE_RESOURCE_KEYS.has(resource_key):
		return int(capacities.get("stone", 200))
	if resource_key == "food" or kind == "grass" or asset_id.ends_with("item-005.png"):
		return FOOD_RESOURCE_CAPACITY
	return 1000


## 资源库存已在注册表扣除，随后拆除对应的视觉和选中状态。
func _remove_resource_visual(element_id: String) -> void:
	var sprite = _decoration_sprites.get(element_id)
	if is_instance_valid(sprite):
		grid.remove_resource_hotspot(element_id, sprite.get_meta("grid_cell"), sprite.get_meta("footprint"))
		sprite.queue_free()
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
	if amount >= remaining and int(original_metadata.get("crop_remaining", 0)) <= 0:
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
	if remaining == amount:
		metadata["gather_marked"] = false
		metadata["gather_mark_auto"] = false
	if not _registry.update(element_id, {"metadata": metadata})["ok"]:
		return {"ok": false, "amount": 0}
	_economy.record_gather_exp(amount)
	if remaining == amount:
		_sync_gather_mark_icon(element_id, null, false)
		_auto_gather.queue_resource(resource_key)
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
	if not _automation_ready or not _auto_gather.enabled:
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
	# 保留已有背包，改选其它可达资源点继续自主采集。
	_worker_manager.cancel_marked_resource_task(element_id)
	var node := _resource_nodes.get_node(element_id)
	_auto_gather.queue_resource(str(node.get("resource_key", "")), element_id)
	_sync_gather_mark_icons()
	if _kitchen_suggestion.get("status") == KITCHEN_SITE_BLOCKED:
		_queue_town_automation_refresh()
	if element_id == _selected_resource_element_id:
		_refresh_selected_resource_inspection()
	return true


func _apply_auto_gather(snapshot: Dictionary) -> void:
	_auto_gather.apply_snapshot(snapshot, grid.get_navigation_revision())


## 通常只查询最近的已索引节点。取消或入口封闭时，才按距离尝试其它有货节点。
func _select_auto_source(resource: String, nearest: Dictionary, anchor: Vector2i, skip_id: String) -> Dictionary:
	if nearest.is_empty() or not _worker_manager.is_walkable_cell(anchor):
		return {}
	for id in _resource_nodes.auto_marked_ids(resource):
		var active := _resource_nodes.get_node(id)
		if id != skip_id and _can_haul_from_resource(active, anchor):
			return active
	if nearest["id"] != skip_id and _can_haul_from_resource(nearest, anchor):
		return nearest
	var alternatives: Array[Dictionary] = []
	for element in get_decoration_snapshot():
		var id: String = element["id"]
		if id == skip_id or id == nearest["id"]:
			continue
		var candidate := _resource_nodes.get_node(id)
		if candidate.get("resource_key") == resource and int(candidate.get("remaining", 0)) > 0:
			var offset: Vector2i = (candidate["cell"] - anchor).abs()
			candidate["distance"] = offset.x + offset.y
			alternatives.append(candidate)
	alternatives.sort_custom(func(a, b): return a.distance < b.distance or (a.distance == b.distance and a.id < b.id))
	for candidate in alternatives:
		if _can_haul_from_resource(candidate, anchor):
			return candidate
	return {}


func _can_haul_from_resource(node: Dictionary, anchor: Vector2i) -> bool:
	var entry := _worker_manager.get_construction_entry_cell(node["cell"], node["footprint"])
	if not _worker_manager.is_walkable_cell(entry):
		return false
	# 当前目标只需证明可达。远处新建建筑时，仍可行走的旧路线已足以证明。
	var key: String = node.resource_key
	var path: Array = _auto_supply_paths.get(key, [])
	if not path.is_empty() and path.front() == anchor and path.back() == entry:
		if path.all(_worker_manager.is_walkable_cell):
			return true
	path = _worker_manager._find_route(anchor, entry)
	if path.back() != entry:
		return false
	_auto_supply_paths[key] = path
	return true


func get_town_automation_state() -> Dictionary:
	var suggestions: Array[Dictionary] = []
	if not _kitchen_suggestion.is_empty():
		suggestions.append(_kitchen_suggestion.duplicate())
	return {
		"auto_gather_enabled": _auto_gather.enabled,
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


## 本轮只由玩家放置基础链建筑，旧厨房自动决策保留在 Git 历史中。
func _refresh_town_automation() -> void:
	_automation_refresh_queued = false
	if not _automation_ready or _is_restarting:
		return
	_kitchen_suggestion = {}
	_refresh_foundation_cards()
	_apply_auto_gather(_economy.get_snapshot())


## Try origins in stable distance order and leave existing roads and marked nodes untouched.
func _find_auto_kitchen_origin(footprint: Vector2i) -> Variant:
	var protected_cells := {}
	for node_id in _resource_nodes.marked_ids():
		var node := _resource_nodes.get_node(node_id)
		var cell: Vector2i = node.get("cell", Vector2i.ZERO)
		var fp: Vector2i = node.get("footprint", Vector2i.ONE)
		for fy in fp.y:
			for fx in fp.x:
				protected_cells[cell + Vector2i(fx, fy)] = true
	if not _selected_resource_element_id.is_empty():
		var selected := _resource_nodes.get_node(_selected_resource_element_id)
		if not selected.is_empty():
			var cell: Vector2i = selected.get("cell", Vector2i.ZERO)
			var fp: Vector2i = selected.get("footprint", Vector2i.ONE)
			for fy in fp.y:
				for fx in fp.x:
					protected_cells[cell + Vector2i(fx, fy)] = true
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
	var result := _persist_game_meta()
	if result.ok and _registry.save_if_dirty(save_path)["ok"]:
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
		if operation == "mark" and _auto_gather.enabled and not metadata.get("gather_marked", false) and int(metadata.get("resource_remaining", 0)) > 0:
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
	_worker_manager.mark_dispatch_pending()
	# 采空后的补标发生在采集回调内，待物资写入背包再取快照。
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
	if metadata["crop_remaining"] <= 0 and int(metadata.get("resource_remaining", 0)) <= 0:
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


func _clear_decorations_in_footprint(origin: Vector2i, footprint: Vector2i, commit_building := false) -> Dictionary:
	var harvested := {}
	var removed: Array = []
	var building_rect := Rect2i(origin, footprint)
	for element in _registry.elements_by_kind_readonly("decoration", SCENARIO_ID):
		var cell_data: Array = element["cell"]
		var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
		var deco_footprint := _decoration_footprint(element)
		var deco_rect := Rect2i(cell, deco_footprint)
		if not building_rect.intersects(deco_rect):
			continue
		var removal: Dictionary = _registry.remove(element["id"])
		if not removal["ok"]:
			continue
		removed.append(removal["element"])
		# 清场只转移该点仍持有的实物。曾被工人背走的数量已在资源点扣除。
		var meta: Dictionary = element["metadata"]
		var resource := str(meta.get("resource_key", ""))
		var remaining := int(meta.get("resource_remaining", 0))
		if remaining > 0 and EconomyClass.RESOURCE_NAMES.has(resource):
			harvested[resource] = int(harvested.get(resource, 0)) + remaining
		var crop := int(meta.get("crop_remaining", 0))
		if crop > 0:
			harvested["crop"] = int(harvested.get("crop", 0)) + crop
	if commit_building or not removed.is_empty():
		var pile := _economy.add_ground_goods(_worker_manager.get_construction_entry_cell(origin, footprint), harvested, true)
		var save_result := _persist_game_meta()
		if save_result.ok:
			save_result = _registry.save_if_dirty(save_path)
		if not save_result["ok"]:
			_economy.rollback_ground_goods(pile)
			for element in removed:
				_registry.register(element)
			push_error("main scene: unable to save cleared decorations: %s" % save_result["reason"])
			return {"ok": false, "removed": [], "harvested": {}}
	if not removed.is_empty():
		var affected_resources := {}
		for element in removed:
			_remove_resource_visual(element.id)
			_worker_manager.cancel_marked_resource_task(str(element["id"]))
			affected_resources[str(element["metadata"].get("resource_key", ""))] = true
		for resource in affected_resources:
			_auto_gather.queue_resource(resource)
		_sync_gather_mark_icons()
	return {"ok": true, "removed": removed, "harvested": harvested}


func _setup_build_palette() -> void:
	if EconomyClass.BUILDING_CATALOG.size() != BUILDING_FOOTPRINTS.size() or BUILDING_ASSET_PATHS.size() != PLAYER_BUILDING_COUNT:
		push_error("main scene: building catalog, footprints and asset paths must stay aligned")
		return
	_building_choices.clear()
	for index in EconomyClass.BUILDING_CATALOG.size():
		var asset_path := _building_asset_path(index)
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
			"id": catalog_entry.id,
			"upkeep_per_second": catalog_entry.upkeep_per_second,
			"output_per_second": catalog_entry.output_per_second,
			"name": catalog_entry["name"],
			"category": catalog_entry["category"],
			"size": BUILDING_FOOTPRINTS[index],
			"cost": catalog_entry["cost"],
			"production": catalog_entry["production"],
			"texture": _building_choices[index],
		})
	_rebuild_build_palette(_active_build_category)


## 世界、预览、详情与注册表共用同一个资产解析入口，旧目录编号不重排。
## 基础目录内未配置专属四向原画的建筑（如索引 5 独立仓库）自动回退到 BUILDING_ASSET_PATHS。
func _building_asset_path(definition_index: int, production_id := "") -> String:
	if definition_index == TOWN_SQUARE_BUILDING_INDEX:
		return TOWN_SQUARE_TEXTURE.resource_path
	if definition_index in EconomyClass.FOUNDATION_BUILDING_INDICES:
		var foundation_path := FoundationArt.building_path(definition_index, production_id)
		if not foundation_path.is_empty():
			return foundation_path
	return BUILDING_ASSET_PATHS[definition_index]


func _is_sawmill_texture(texture: Texture2D) -> bool:
	if texture == null:
		return false
	return texture.resource_path.get_file().begins_with("lumberjack")


func _foundation_card_status(index: int) -> String:
	var unlock := _economy.validate_building_unlock(index)
	if not unlock["ok"]:
		return str(unlock["reason"])
	var stock := _economy.get_snapshot()
	var missing: Array[String] = []
	for key in _building_definitions[index]["cost"]:
		var amount := maxi(int(_building_definitions[index]["cost"][key]) - int(stock.get(key, 0)), 0)
		if amount > 0:
			missing.append("%s %d" % [EconomyClass.RESOURCE_NAMES[key], amount])
	return "可放置" if missing.is_empty() else "可放置 · 缺" + "、".join(missing)


func _foundation_card_definition(index: int) -> Dictionary:
	var definition: Dictionary = _building_definitions[index].duplicate()
	var unlock := _economy.validate_building_unlock(index)
	definition["lock_reason"] = "" if unlock.ok else unlock.reason
	return definition


## 完工与库存变化只更新按钮状态，避免频繁销毁卡片或改变 HUD 布局。
func _refresh_foundation_cards() -> void:
	for button in _card_buttons:
		var index: int = button.get_meta("definition_index")
		button.disabled = not _economy.validate_building_unlock(index)["ok"]
		button.get_node("ProgressLabel").text = _building_definitions[index]["name"]
		hud.refresh_build_card_art(button)
	if not _preview_enabled:
		_reset_default_hint()


func _foundation_next_step() -> String:
	var completed: Array = _economy.get_town_snapshot()["completed_building_ids"]
	for index: int in EconomyClass.FOUNDATION_BUILDING_INDICES:
		# 索引 5 仓库为可选仓储建筑，不作为生产前置强引导（生产厂房/工坊产物直接存入本建筑自带独立货仓）。
		if index == EconomyClass.WAREHOUSE_INDEX:
			continue
		var definition: Dictionary = _building_definitions[index]
		if completed.has(EconomyClass.BUILDING_CATALOG[index]["id"]) or not _economy.is_building_unlocked(index):
			continue
		for placement_id in _placed_buildings:
			var metadata: Dictionary = grid.get_placement(placement_id)["metadata"]
			if metadata["definition_index"] == index and metadata.get("is_constructing", false):
				return "%s施工中 · 工人自动运送建材并施工" % definition["name"]
		var hint := "工人自动采集木石、送料和施工"
		if definition.id in ["foundry", "workshop"]:
			hint = "炼钢需要铁矿和煤，可在矿井详情选择矿种"
		elif definition.id == "market":
			hint = "市场会自动出售富余物资，金币由工人运回广场"
		return "在%s页放置%s · %s · %s" % [definition["category"], definition["name"], _foundation_card_status(index), hint]
	return "基础生产已接通 · 工人自动采集和运货，可在矿井详情切换矿种"


## 分类仅筛选既有固定槽位内的内容；不改变 HUD 底图、尺寸或布局几何。
func _rebuild_build_palette(category: String) -> void:
	for child in item_bar.get_children():
		item_bar.remove_child(child)
		child.queue_free()
	_card_buttons.clear()
	item_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	# 旧目录保留给存档，页签只从基础链目录筛选。
	for definition_index: int in EconomyClass.FOUNDATION_BUILDING_INDICES:
		var definition: Dictionary = _building_definitions[definition_index]
		if definition["category"] != category:
			continue
		var button := Button.new()
		button.name = "BuildCard_%d" % definition_index
		button.accessibility_name = definition["name"]
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.clip_contents = true
		# 悬浮提示走 HUD 自制面板（无延迟、ICON 成本、避开光标），不再用系统 tooltip。
		button.mouse_entered.connect(func(): hud.show_build_card_tooltip(_foundation_card_definition(definition_index), button))
		button.mouse_exited.connect(hud.hide_build_card_tooltip)
		# 切换分类会释放旧卡片、按下进入放置模式，两种时机都必须收起提示。
		button.tree_exited.connect(hud.hide_build_card_tooltip)
		button.pressed.connect(hud.hide_build_card_tooltip)
		button.set_meta("definition_index", definition_index)
		button.pressed.connect(_select_building.bind(definition_index))
		hud.configure_build_card(button)
		var progress_label := Label.new()
		progress_label.name = "ProgressLabel"
		progress_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		progress_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		progress_label.offset_top = -24.0
		progress_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		TownUiTheme.apply_label(progress_label, 12, TownUiTheme.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_CENTER)
		progress_label.add_theme_color_override("font_shadow_color", Color.BLACK)
		progress_label.add_theme_constant_override("shadow_outline_size", 3)
		button.add_child(progress_label)
		item_bar.add_child(button)
		_card_buttons.append(button)
	_refresh_foundation_cards()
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
	# 水利页只隐藏原卡片栏，数字键须按当前水利卡的显示顺序分派。
	if not _waterworks.kind.is_empty() or hud._waterMenu.is_visible_in_tree():
		var cards: Dictionary = hud._waterMenu.cards
		if slot >= 0 and slot < cards.size():
			cards.values()[slot].pressed.emit()
		return
	if slot < 0 or slot >= _card_buttons.size():
		return
	_select_building(int(_card_buttons[slot].get_meta("definition_index")))


# 世界存档始终记录正面资源 ID。背向的三个矿井共用看不到矿车的同一外观。
func _oriented_texture(path: String, turns: int) -> Texture2D:
	var mine := path.begins_with(FoundationArt.MINE_ART_DIR)
	if turns == 0 or (not mine and not FoundationArt.is_model(path) and path.get_file() != "lumberjack.png"):
		return BuildingActivity.still(path)
	if turns == 2 and mine:
		path = FoundationArt.building_path(MINE_BUILDING_INDEX)
	return load("%s-r%d.png" % [path.get_basename(), turns * 90])


func _view_flip(index: int, turns: int, mirrored: bool) -> bool:
	if index in EconomyClass.FOUNDATION_BUILDING_INDICES and not FoundationArt.building_path(index).is_empty():
		return mirrored
	# 历史建筑（及复用单正面图的独立仓库）保持直立并把可见立面映射到入口所在的屏幕侧。
	var facing := Facing.direction(index, turns, mirrored)
	return (facing.x < facing.y) != (Facing.base_direction(index) == Vector2i.DOWN)


func _apply_building_mirror(sprite: Sprite2D, metadata: Dictionary) -> void:
	sprite.flip_h = _view_flip(metadata.definition_index, metadata.quarter_turns, metadata.mirrored)
	if not sprite is AnimatedBuildingSprite:
		BuildingActivity.attach(sprite, metadata.definition_index, metadata.quarter_turns)
	MapItemClickFeedbackClass.prepare(sprite)


func _preview_footprint() -> Vector2i:
	if _moving_placement_id > 0 and _selected_index == 2:
		return _moving_size  # 老厨房搬迁仍占原有的四格边长。
	return Facing.footprint(_building_definitions[_selected_index].size, _preview_turns, _preview_mirrored)


func _position_building_preview(origin: Vector2i) -> void:
	var size := _preview_footprint()
	grid.set_preview(origin, size, true, _moving_placement_id)
	preview.position = grid.footprint_anchor(origin, size)
	var door := Facing.door(origin, size, _selected_index, _preview_turns, _preview_mirrored)
	_entry_arrow.show_entry(grid, door, Facing.direction(_selected_index, _preview_turns, _preview_mirrored))


func _refresh_facing_preview() -> void:
	var production := ""
	if _moving_placement_id > 0:
		production = str(_economy.get_building_snapshot(_moving_placement_id).get("selected_production_id", ""))
	preview.hframes = 1
	preview.vframes = 1
	preview.texture = _oriented_texture(_building_asset_path(_selected_index, production), _preview_turns)
	preview.flip_h = _view_flip(_selected_index, _preview_turns, _preview_mirrored)
	preview.scale = _anim_building_scale(preview.texture, _preview_footprint(), 1, 1)
	preview.offset = _building_offset(preview.texture, _preview_footprint(), preview.scale)
	if _moving_sprite is AnimatedBuildingSprite:
		ConstructionView.preview_site(preview, _moving_sprite, _selected_index, anim_y_offset)
	_preview_info_dirty = true


func _select_building(index: int) -> void:
	if index not in EconomyClass.FOUNDATION_BUILDING_INDICES:
		return
	var unlock := _economy.validate_building_unlock(index)
	if not unlock["ok"]:
		_show_ui_feedback(str(unlock["reason"]))
		return
	select_waterwork("")
	camera.cancel_empty_pan()
	if _moving_placement_id > 0:
		_cancel_moving_building()
	if not _road_drag_mode.is_empty():
		_cancel_road_drag()
	if is_instance_valid(_building_sounds):
		_building_sounds.stop_preview()
	_selected_index = index
	_preview_turns = 0
	_preview_mirrored = false
	_refresh_facing_preview()
	_position_building_preview(_placement_origin_for_screen(get_viewport().get_mouse_position(), _preview_footprint()))
	preview.modulate = Color(1.0, 1.0, 1.0, 0.58)
	preview.visible = true
	_preview_enabled = true
	_hover_dirty = true # 进入建造模式后 hover 立即清空一次
	_set_card_selection(_selected_index)
	hint_label.text = "建造模式 · 左键放置 · R 顺时针转 90° · H 左右镜像 · Q/Esc 取消"
	_clear_selected_worker_detail()
	hud.clear_inspection()
	_sync_build_cost_highlight(_building_definitions[index].get("cost", {}))
	_update_grid_status()


## 同步右上角资源栏的建造消耗高亮：仅新建选址时高亮即将消耗资源，移动或退出选址立即清空。
func _sync_build_cost_highlight(cost: Dictionary) -> void:
	if is_instance_valid(hud) and hud.has_method("set_build_cost_highlight"):
		hud.set_build_cost_highlight(cost)


func _exit_build_mode(keep_inspection := false) -> void:
	if _moving_placement_id > 0:
		_cancel_moving_building()
		return
	camera.set_input_blocked(false)
	_preview_enabled = false
	_sync_build_cost_highlight({})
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
	_entry_arrow.hide()
	grid.set_preview(Vector2i.ZERO, Vector2i.ONE, false)
	_set_card_selection(-1)
	hint_label.text = _foundation_next_step()
	if not keep_inspection:
		_clear_selected_worker_detail()
		hud.clear_inspection()
	hud.hide_construction_info()
	_set_grid_status("WORLD 300×300 · 1格=1m · 中心原点 (0,0) · 浏览模式")


func _place_selected(screen_position: Vector2) -> void:
	var definition: Dictionary = _building_definitions[_selected_index]
	var footprint := _preview_footprint()
	# 落点以本次点击事件的坐标为准：_process 里的预览基于 get_mouse_position()，
	# 在注入点击（无前置 mouse move）或快速点击时会滞后一帧，导致建筑落到旧光标处。
	var origin := _placement_origin_for_screen(screen_position, footprint)
	grid.set_placement_cursor(grid.world_to_cell(camera.screen_to_world(screen_position)))
	_position_building_preview(origin)
	# 确认沿用预览规则：允许覆盖道路，移动时忽略本建筑的原占地。
	if not grid.is_preview_valid() or not grid.can_place(origin, footprint, true, _moving_placement_id):
		_reject_placement("当前位置不可放置 · 请避开边界或非道路占用格")
		return
	if _moving_placement_id > 0:
		_complete_building_move(origin)
		return
	var result := _commit_building_placement(_selected_index, origin, true, _preview_turns, _preview_mirrored)
	if not result["ok"]:
		_reject_placement(result["reason"])
		return
	_exit_build_mode(true)
	_select_building_for_inspection(result["placement_id"])
	var harvested: Dictionary = result["harvested"]
	var cost_text := _format_cost_delta(definition["cost"], "")
	hint_label.text = "%s 已设工地（%d×%d）· 需 %s · 工人将领料施工" % [definition["name"], footprint.x, footprint.y, cost_text]
	hud.append_log("%s 已设工地，需 %s，工人将领料施工" % [definition["name"], cost_text])
	if not harvested.is_empty():
		hint_label.text += " · 原址待搬 %s" % _format_cost_delta(harvested, "+")
		hud.append_log("清场物资留在原址，工人将搬运 %s" % _format_cost_delta(harvested, "+"))
	if result["removed_roads"] > 0:
		hint_label.text += " · 覆盖并拆除 %d 格道路" % result["removed_roads"]
	hud.hide_construction_info()
	ui_sound_effects.play_building_placed()


## 登记工地并发布运料需求，完工时消耗现场材料。
func _commit_building_placement(definition_index: int, origin: Vector2i, allow_road_override: bool, turns := 0, mirrored := false) -> Dictionary:
	if definition_index not in EconomyClass.FOUNDATION_BUILDING_INDICES:
		return {"ok": false, "reason": "请从基础建造栏选择建筑"}
	var unlock := _economy.validate_building_unlock(definition_index)
	if not unlock["ok"]:
		return unlock
	var definition: Dictionary = _building_definitions[definition_index]
	var footprint := Facing.footprint(definition["size"], turns, mirrored)
	if not grid.can_place(origin, footprint, allow_road_override):
		return {"ok": false, "reason": "当前位置不可放置"}
	var removed_road_cells: Array[Vector2i] = []
	if allow_road_override:
		removed_road_cells = _remove_roads_in_footprint(origin, footprint)
	var texture := _oriented_texture(_building_asset_path(definition_index), turns)
	var sprite := _add_building(texture, origin, footprint, true, definition_index)
	var placement_id := grid.place(origin, footprint, {
		"quarter_turns": turns,
		"mirrored": mirrored,
		"definition_index": definition_index,
		"name": definition["name"],
		"cost": definition["cost"],
		"production": definition["production"],
	})
	if placement_id < 0:
		sprite.queue_free()
		_restore_roads(removed_road_cells)
		return {"ok": false, "reason": "当前位置不可放置"}
	# 占地锁定后由经济服务登记工地，工料可分批运达。
	var placement_result := _economy.place_building(placement_id, definition_index)
	if not placement_result["ok"]:
		grid.remove_at(origin)
		sprite.queue_free()
		_restore_roads(removed_road_cells)
		return placement_result
	# 建筑、道路、清场物资和工地需求在同一份原子快照提交。
	_unregister_roads(removed_road_cells)
	sprite.set_meta("placement_id", placement_id)
	_placed_buildings[placement_id] = sprite
	var placement: Dictionary = grid.get_placement(placement_id)
	if not placement.is_empty() and definition_index != TOWN_SQUARE_BUILDING_INDEX:
		var meta: Dictionary = placement.get("metadata", {})
		_apply_building_mirror(sprite, meta)
		meta["is_constructing"] = true
		meta["construction_progress"] = 0.0
		meta["definition_index"] = definition_index
		meta["real_texture_path"] = _building_asset_path(definition_index)
		var cost: Dictionary = definition.get("cost", {})
		meta["build_cost"] = cost.duplicate()
		meta["delivered_materials"] = {}
		meta["materials_complete"] = cost.is_empty()
		get_construction_status(placement_id)
	_economy.set_logistics_cell(placement_id, _worker_manager.get_construction_entry_cell(origin, footprint))
	_register_building_element(placement_id, origin, footprint, definition["name"])
	var neighbors := _stage_neighbor_entries(Rect2i(origin, footprint), placement_id)
	var clear_result := _clear_decorations_in_footprint(origin, footprint, true)
	if not clear_result.ok:
		for id in neighbors:
			_economy.set_logistics_cell(id, neighbors[id])
		var save_id := _building_save_id(placement_id)
		_registry.remove(save_id)
		_save_id_by_placement.erase(placement_id)
		_placement_by_save_id.erase(save_id)
		_placed_buildings.erase(placement_id)
		grid.remove_at(origin)
		_economy.rollback_placed_building(placement_id)
		sprite.queue_free()
		_restore_roads(removed_road_cells)
		_mark_game_meta_dirty()
		return {"ok": false, "reason": "装饰清理保存失败 · 本次放置已取消"}
	for id in neighbors:
		_redirect_entry(id)
	var harvested: Dictionary = clear_result.harvested
	_worker_manager.add_construction_task(placement_id, origin, footprint, self)
	_refresh_foundation_cards()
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


## 纯文本提示与操作日志共用，sign 为空时只显示数量和材料名。
func _format_cost_delta(cost: Dictionary, sign: String) -> String:
	var parts: Array[String] = []
	for resource in cost:
		parts.append("%s%d %s" % [sign, cost[resource], EconomyClass.RESOURCE_NAMES[resource]])
	return " ".join(parts)


## 资源快照变化：按需更新自动采集与详情面板，避免每秒 tick 冗余刷新
func _on_resources_changed(_snapshot: Dictionary) -> void:
	if _automation_ready and not _is_restarting:
		_worker_manager.mark_dispatch_pending()
		_queue_resource_stock_save()
		_queue_town_automation_refresh()
	if _preview_enabled:
		_preview_info_dirty = true
	_refresh_foundation_cards()
	_refresh_selected_building_inspection()


func _on_town_production_tick(_delta: Dictionary, _snapshot: Dictionary) -> void:
	_refresh_selected_building_inspection()


func _on_production_output(placement_id: int, output: Dictionary) -> void:
	var sprite: Sprite2D = _placed_buildings.get(placement_id)
	if is_instance_valid(sprite) and sprite.is_visible_in_tree():
		sprite.add_child(ProductionPopup.new(output))


func _on_site_delivery(id: int) -> void:
	var placement := grid.get_placement(id)
	if placement.is_empty() or not placement.metadata.get("is_constructing", false):
		return
	placement.metadata["delivered_materials"] = _economy.get_building_snapshot(id)["materials"]
	get_construction_status(id)
	_sync_building_element_construction_meta(id)
	if id == _selected_placed_id:
		_sync_building_detail()


func _on_upgrade_completed(id: int) -> void:
	var building := _economy.get_building_snapshot(id)
	if building.worker_capacity > 0:
		# 最后一车还在卸货，无需重铺运单路线或清空已登记的工人。
		_worker_manager.add_worksite(id, _economy.get_logistics_cell(id), building.worker_capacity)
	hud.append_log("%s 升至 %d 级" % [building["name"], building["level"]])
	_worker_manager.mark_dispatch_pending()
	if id == _selected_placed_id:
		_sync_building_detail()


## 建筑自带独立货仓剩余空间不足导致停产时，向日志和底部提示栏醒目预警。
func _on_warehouse_storage_blocked(placement_id: int, building_name: String, reason: String) -> void:
	var message := "【%s】%s，请等待工人搬空货仓或升级建筑扩容" % [building_name, reason]
	_reject_placement(message)
	if placement_id == _selected_placed_id:
		_sync_building_detail()


## 生成、读档和资源占地变化才更新热点，逐件采集时保留既有索引。
func _sync_resource_hotspots() -> void:
	var entries := []
	for element in get_decoration_snapshot():
		var meta: Dictionary = element["metadata"]
		if int(meta.get("resource_remaining", 0)) <= 0 and int(meta.get("crop_remaining", 0)) <= 0:
			continue
		var coords: Array = element["cell"]
		entries.append({"id": element["id"], "origin": Vector2i(int(coords[0]), int(coords[1])), "size": _decoration_footprint(element)})
	grid.set_resource_hotspots(entries)


func _refresh_selected_building_inspection() -> void:
	if _selected_placed_id > 0:
		var current_snap := _economy.get_building_snapshot(_selected_placed_id)
		if not current_snap.is_empty():
			var upkeep: Dictionary = current_snap["upkeep_per_second"]
			var snap_key := str([upkeep, current_snap["output_per_second"], current_snap["operation_reason"], current_snap["assigned_workers"],
				_worker_manager.get_worksite_staff(_selected_placed_id) if current_snap.worker_capacity > 0 else [],
				current_snap["present_workers"], current_snap["input_inventory"], current_snap["output_inventory"], current_snap["storage_inventory"], current_snap["upgrade_pending"], current_snap["level"], current_snap.materials, current_snap.last_sale, current_snap.can_upgrade_by_town,
				_economy.get_snapshot() if _selected_placed_id == _town_square_placement_id else {}])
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
	# 资源点在底座对齐、种类确定后再初始化点击缩放和光晕。
	if parent != decoration_layer:
		MapItemClickFeedbackClass.prepare(sprite)
	return sprite


const ANIMATED_BUILDING_TEXTURE = preload("res://assets/processed/main/building/building_anim.png")
const AnimatedBuildingSprite = preload("res://src/world/animated_building_sprite.gd")
const ConstructionStages = preload("res://src/world/construction_stages.gd")
const ConstructionView = preload("res://src/world/construction_view.gd")

# 四向模型按底座中心定位，忽略屋顶、阴影和机械动作造成的透明边界变化。
func _building_offset(texture: Texture2D, footprint: Vector2i, display_scale: Vector2) -> Vector2:
	if FoundationArt.is_model(texture.resource_path):
		var half_height := float(footprint.x + footprint.y) * grid._half_height * 0.5
		return Vector2(0, 160.0 - 202.16 - half_height / display_scale.y)
	return Vector2(0, -texture.get_height() * 0.5 + _texture_metrics.get_bottom_padding(texture))


func _anim_building_scale(texture: Texture2D, footprint: Vector2i, hframes: int = 4, vframes: int = 2) -> Vector2:
	var frame_w := float(texture.get_width() / hframes)
	var display_width := _building_projection_width(footprint)
	if FoundationArt.is_model(texture.resource_path):
		return Vector2.ONE * display_width / 284.0
	var scale_x := display_width / maxf(frame_w, 1.0)
	# 单帧静态原画施工态保持 1:1 等比缩放，避免被压扁；仅多帧通用施工序列帧应用纵轴拉伸比
	var scale_y := scale_x if (hframes == 1 and vframes == 1) else (scale_x * anim_y_stretch)
	var result := Vector2(scale_x, scale_y)
	if _is_sawmill_texture(texture):
		result *= SAWMILL_SCALE_MULTIPLIER
	return result


func _refresh_anim_building_projections() -> void:
	for placement_id in _placed_buildings:
		var sprite := _placed_buildings[placement_id] as AnimatedBuildingSprite
		if not is_instance_valid(sprite):
			continue
		var placement := grid.get_placement(placement_id)
		var origin: Vector2i = placement["origin"]
		var footprint: Vector2i = placement["size"]
		if ConstructionStages.is_staged(placement.metadata.definition_index):
			# 试点固定在成品投影，不能按图集总宽或当前帧的可见底边重新计算。
			if sprite == _moving_sprite:
				_refresh_facing_preview()
			continue
		sprite.scale = _anim_building_scale(sprite.texture, footprint, sprite.hframes, sprite.vframes)
		sprite.position = grid.footprint_anchor(origin, footprint)
		sprite.set_alignment_adjustment(anim_y_offset)
		MapItemClickFeedbackClass.prepare(sprite)
		if sprite == _moving_sprite:
			preview.scale = sprite.scale
			preview.frame = sprite.frame
			preview.offset = sprite.offset
			_preview_info_dirty = true


func _add_building(texture: Texture2D, origin: Vector2i, footprint: Vector2i, is_constructing := true, definition_index := -1) -> Sprite2D:
	if texture == TOWN_SQUARE_TEXTURE:
		var display_scale := _scale_for_width(texture, _building_projection_width(footprint))
		display_scale *= TASK_PLAZA_SCALE_MULTIPLIER
		var sprite := _add_item(role_layer, texture, _building_visible_bottom_anchor(texture, origin, footprint, display_scale), display_scale)
		_apply_static_render_depth(sprite, origin, footprint)
		return sprite
	if not is_constructing:
		var display_scale := _anim_building_scale(texture, footprint, 1, 1)
		var sprite := _add_item(building_layer, texture, grid.footprint_anchor(origin, footprint), display_scale)
		sprite.offset = _building_offset(texture, footprint, display_scale)
		_apply_static_render_depth(sprite, origin, footprint)
		return sprite
		
	var sprite := AnimatedBuildingSprite.new()
	var staged := ConstructionStages.is_staged(definition_index)
	var base := texture.resource_path.get_file().get_basename().trim_suffix("-r90").trim_suffix("-r180").trim_suffix("-r270")
	sprite.fixed_base = staged or FoundationArt.is_model(texture.resource_path)
	if sprite.fixed_base or base in ["lumberjack", "stone-mine", "iron-mine", "coal-mine"]:
		sprite.texture = ConstructionView.sheet(texture) if staged else texture
		sprite.scale = _anim_building_scale(texture, footprint, 1, 1)
		if sprite.fixed_base:
			sprite.offset = _building_offset(texture, footprint, sprite.scale)
	else:
		sprite.texture = ANIMATED_BUILDING_TEXTURE
		sprite.hframes = 4
		sprite.vframes = 2
		sprite.scale = _anim_building_scale(sprite.texture, footprint, sprite.hframes, sprite.vframes)
	sprite.setup_construction(definition_index)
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
	var total_req := 0
	var total_del := 0
	for key in cost:
		var req: int = int(cost[key])
		var del: int = int(delivered.get(key, 0))
		total_req += req
		total_del += mini(del, req)
		if del < req:
			materials_needed[key] = req - del
	var complete := materials_needed.is_empty()
	meta["materials_complete"] = complete
	var mat_ratio := 1.0 if total_req <= 0 else float(total_del) / float(total_req)

	var sprite := _placed_buildings.get(placement_id) as AnimatedBuildingSprite
	if sprite:
		sprite.set_material_status(delivered, cost, mat_ratio, complete)

	return {
		"is_constructing": true,
		"materials_needed": materials_needed,
		"materials_complete": complete,
		"materials_ratio": mat_ratio,
		"progress": meta.get("construction_progress", 0.0),
	}


func pickup_construction_material(placement_id: int, max_amount: int) -> Dictionary:
	var needed: Dictionary = get_construction_status(placement_id).get("materials_needed", {})
	for resource in needed:
		var amount := _economy.take_logistics_goods(0, resource, mini(max_amount, needed[resource]))
		if amount > 0:
			return {resource: amount}
	return {}


func refund_construction_material(cargo: Dictionary) -> void:
	# 仅在工人抵达广场时使用的卸货入口。
	for resource in cargo:
		_economy.put_logistics_goods(0, resource, int(cargo[resource]))


func deliver_construction_material(placement_id: int, cargo: Dictionary) -> void:
	for resource in cargo:
		_economy.put_logistics_goods(placement_id, resource, int(cargo[resource]))


func advance_building_construction(placement_id: int, delta: float) -> bool:
	var sprite: Sprite2D = _placed_buildings.get(placement_id)
	if not is_instance_valid(sprite) or not (sprite is AnimatedBuildingSprite):
		return true
	# 到货信号与读档已同步收料状态。到岗工人只推进工时，不重复计算材料或刷新相同百分比。
	var placement := grid.get_placement(placement_id)
	var meta: Dictionary = placement.metadata
	if not meta.materials_complete or delta <= 0.0:
		return false
	var anim_sprite: AnimatedBuildingSprite = sprite as AnimatedBuildingSprite
	var previous_percent := ConstructionStages.display_percent(anim_sprite.progress)
	var finished: bool = anim_sprite.advance_construction(delta)
	meta["construction_progress"] = anim_sprite.progress
	if finished:
		_complete_building_construction(placement_id)
		return true
	_sync_building_element_construction_meta(placement_id)
	if placement_id == _selected_placed_id and ConstructionStages.display_percent(anim_sprite.progress) != previous_percent:
		_sync_building_detail()
	return false


func _complete_building_construction(placement_id: int) -> void:
	var sprite: Sprite2D = _placed_buildings.get(placement_id)
	var placement: Dictionary = grid.get_placement(placement_id)
	if placement.is_empty() or not _economy.has_construction_materials(placement_id):
		return
	var origin: Vector2i = placement["origin"]
	var footprint: Vector2i = placement["size"]
	var definition_index: int = int(placement.get("metadata", {}).get("definition_index", 0))
	var real_texture_path: String = _building_asset_path(definition_index, str(_economy.get_building_snapshot(placement_id).get("selected_production_id", "")))
	var real_texture := _oriented_texture(real_texture_path, int(placement.metadata.get("quarter_turns", 0)))
	
	var static_sprite := _add_building(real_texture, origin, footprint, false)
	static_sprite.set_meta("placement_id", placement_id)
	
	_placed_buildings[placement_id] = static_sprite
	_apply_building_mirror(static_sprite, placement.metadata)
	if placement_id == _moving_placement_id:
		# 工人在拖动期间也能完工，预览继续跟随新建筑精灵。
		_moving_sprite = static_sprite
		static_sprite.modulate.a = 0.5
		_refresh_facing_preview()
	if is_instance_valid(sprite):
		sprite.queue_free()
		
	var metadata: Dictionary = placement.get("metadata", {})
	metadata["is_constructing"] = false
	metadata["construction_progress"] = 1.0
	var save_id := _building_save_id(placement_id)
	if not save_id.is_empty():
		_register_building_element(placement_id, origin, footprint, str(metadata.get("name", "建筑")), save_id)
	_economy.complete_construction(placement_id)
	if ConstructionStages.is_staged(definition_index):
		var half_height := float(footprint.x + footprint.y) * grid._half_height * 0.5
		ConstructionView.settle(static_sprite, Vector2(_building_projection_width(footprint) * 0.5, half_height))
	_register_new_worksite(placement_id, origin, footprint, definition_index)
	_queue_town_automation_refresh()
	ui_sound_effects.play_construction_complete()
	
	hud.append_log("%s 建造完成！" % metadata.get("name", "建筑"))
	# 日志也写状态提示栏，完工后再刷新可直接看到下一座建筑所在页签。
	_refresh_foundation_cards()
	if placement_id == _selected_placed_id:
		_sync_building_detail()


func _add_decoration(texture: Texture2D, foot_position: Vector2, cell: Vector2i, footprint: Vector2i = Vector2i.ONE) -> Sprite2D:
	var display_width := _building_projection_width(footprint)
	var ground_width := ResourceArt.ground_width(texture)
	var width := ground_width if ground_width > 0.0 else float(texture.get_width())
	var sprite := _add_item(decoration_layer, texture, foot_position, Vector2.ONE * (display_width / width))
	if ground_width > 0.0:
		# 地皮对格，树干入土点供工具接触。保留脚点与深度，树冠允许伸出占地。
		var source := ResourceArt.ground_center(texture)
		var center := grid.cell_to_world_center(cell).lerp(grid.cell_to_world_center(cell + footprint - Vector2i.ONE), 0.5)
		sprite.offset = texture.get_size() * 0.5 - source + (center - foot_position) / sprite.scale
		sprite.set_meta("ground_center", center)
		var root := ResourceArt.tree_root(texture)
		if root != Vector2.INF:
			sprite.set_meta("tree_root", sprite.to_global(sprite.get_rect().position + root))
	_apply_static_render_depth(sprite, cell, footprint)
	sprite.set_meta("footprint", footprint)
	# 按贴图 AABB 覆盖格与占地全部格子合并注册，确保整块占地与大树冠各部分均能被拾取
	var covered_cells := _cells_covered_by_sprite(sprite, cell)
	for fy in footprint.y:
		for fx in footprint.x:
			var occupied := cell + Vector2i(fx, fy)
			if not covered_cells.has(occupied):
				covered_cells.append(occupied)
	_decoration_hit_index.insert(sprite, covered_cells)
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
	# 点击回弹绕脚点缩放。索引一次覆盖最大回弹及树冠摆幅，逐像素检测仍按当前帧。
	if sprite.has_meta("tree_root"):
		var margin := tex_size.x * sprite.scale.x * ResourceTreeMotion.MAX_SWAY
		aabb = aabb.grow_individual(margin, 0.0, margin, 0.0)
	var pivot := sprite.global_position
	aabb = aabb.merge(Rect2(pivot + (aabb.position - pivot) * 1.1, aabb.size * 1.1))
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
	# Animation canvases target the previous worker's on-map size at half resolution.
	var display_scale := Vector2.ONE * 0.5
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
		top = AnimatedBuildingSprite.visible_top_local_y(preview)
	return camera.world_to_screen(preview.to_global(Vector2(0.0, top)))


func _refresh_preview_construction_info() -> void:
	var footprint := _preview_footprint()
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
	return SaveCatalog.manual_slots(save_path)


func get_auto_save_slots() -> Array[Dictionary]:
	return SaveCatalog.auto_slots(save_path)


func save_game_slot(slot: int) -> Dictionary:
	if slot < 1 or slot > SaveCatalog.MANUAL_COUNT:
		return {"ok": false, "reason": "无效的存档位"}
	if _registry == null or _is_restarting:
		return {"ok": false, "reason": "游戏状态尚未就绪"}
	var metadata_result := _persist_game_meta()
	if not metadata_result["ok"]:
		return metadata_result
	return _registry.save_snapshot(_save_slot_path(slot))


func load_game_slot(slot: int) -> Dictionary:
	if slot < 1 or slot > SaveCatalog.MANUAL_COUNT:
		return {"ok": false, "reason": "无效的存档位"}
	return _install_save(_save_slot_read_path(slot), slot)


func load_auto_slot(path: String) -> Dictionary:
	for row in get_auto_save_slots():
		if row.path == path:
			return _install_save(path, -1)
	return {"ok": false, "reason": "自动存档已失效"}


func _install_save(path: String, slot: int) -> Dictionary:
	var tree := get_tree()
	if _registry == null or _is_restarting or tree == null or tree.current_scene != self:
		return {"ok": false, "reason": "游戏状态尚未就绪"}
	var candidate := RegistryClass.new()
	var result := _read_save_slot(candidate, path)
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
	# 手动读档与重新开始也沿用玩家当前的曲目、静音和暂停状态。
	$BackgroundMusic.capture_handoff()
	get_tree().change_scene_to_node(next_scene)


func _save_slot_path(slot: int) -> String:
	return SaveCatalog.manual_path(save_path, slot)


## 默认新世界使用独立路径，旧手动位仅在对应新位尚不存在时显示和载入。
## 自定义测试路径始终只访问自身，避免接触用户正式存档。
func _save_slot_read_path(slot: int) -> String:
	return SaveCatalog.manual_path(save_path, slot, true)


func _read_save_slot(candidate: RegistryClass, path: String) -> Dictionary:
	var result := candidate.load(path)
	if not result["ok"]:
		return result
	if not result["loaded"]:
		return {"ok": false, "reason": "存档位为空"}
	var metadata_element := candidate.get_element(_game_meta_slot())
	var metadata: Dictionary = metadata_element.get("metadata", {})
	if metadata_element.get("kind") != "system" or not _valid_saved_world(candidate, metadata):
		return {"ok": false, "reason": "存档内容损坏"}
	var layout := TownRiver.resolve_layout(candidate, metadata)
	if layout == TownRiver.INVALID:
		return {"ok": false, "reason": "河道版本或地物占地冲突"}
	if not SaveSlotValidator.valid_waterworks(candidate, metadata, SCENARIO_ID, WORLD_CELL_BOUNDS, layout):
		return {"ok": false, "reason": "水利设施编号、进度或线路损坏"}
	return {"ok": true, "town_name": metadata.get("town_name", "开拓者小镇")}


func _valid_saved_world(candidate: RegistryClass, metadata: Dictionary) -> bool:
	return _saved_elements_are_valid(candidate, true) and SaveSlotValidator.is_world_valid(
			candidate, metadata, SCENARIO_ID, WORLD_CELL_BOUNDS, BUILDING_FOOTPRINTS,
			TOWN_SQUARE_BUILDING_INDEX, KITCHEN_BUILDING_INDEX, _assets["role"].size(),
			_valid_slot_building_asset)


func _valid_slot_building_asset(index: int, path: String) -> bool:
	if not ResourceLoader.exists(path, "Texture2D"):
		return false
	if index < BUILDING_ASSET_PATHS.size() and path == BUILDING_ASSET_PATHS[index]:
		return true
	if index == MINE_BUILDING_INDEX:
		for production_id in ["stone_mining", "iron_mining", "coal_mining"]:
			if path == _building_asset_path(index, production_id):
				return true
	return path == _building_asset_path(index)


func _report_save_slot_result(verb: String, slot: int, result: Dictionary) -> void:
	var message := "%s存档位 %d 成功" % [verb, slot] if result["ok"] else "%s失败：%s" % [verb, result["reason"]]
	_show_ui_feedback(message)
	hud.append_log(message)


func handle_ui_action(action: String, payload: Dictionary = {}) -> void:
	var key := action.strip_edges().to_lower()
	match key:
		"toggle_auto_gather":
			var enabled = payload.get("enabled")
			if not enabled is bool or not _automation_ready or _is_restarting or _auto_gather.enabled == enabled:
				return
			_auto_gather.set_enabled(enabled)
			if enabled:
				_apply_auto_gather(_economy.get_snapshot())
			if not _save_world_if_dirty():
				_show_ui_feedback("自动采集设置保存失败")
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
			var slot := int(value) if SaveSlotValidator.integer_in_range(value, 1, SaveCatalog.MANUAL_COUNT) else 0
			_report_save_slot_result("保存", slot, save_game_slot(slot))
		"load_slot":
			var value = payload.get("slot")
			var slot := int(value) if SaveSlotValidator.integer_in_range(value, 1, SaveCatalog.MANUAL_COUNT) else 0
			var result := load_game_slot(slot)
			if not result["ok"]:
				_report_save_slot_result("载入", slot, result)
		"load_auto_slot":
			var path = payload.get("path")
			var result := load_auto_slot(path if path is String else "")
			if not result.ok:
				_show_ui_feedback("载入失败：%s" % result.reason)
		"save_game", "保存游戏":
			if is_instance_valid(_resource_stock_save_timer):
				_resource_stock_save_timer.stop()
			var target_save := save_path if not save_path.is_empty() else DEFAULT_SAVE_PATH
			var res := _persist_game_meta() if _registry != null else {"ok": false, "reason": "注册表未初始化"}
			if res.ok:
				res = _registry.save(target_save)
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
		"preview_sound", "detail_preview_sound", "试听":
			if _selected_placed_id > 0:
				_preview_selected_building_sound(_selected_placed_id)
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
		"toggle_auto_build", "build_suggestion":
			_show_ui_feedback("请从基础、生产、存储或贸易页选择建筑")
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
	var first := _first_building_index_for_category(tab_name)
	if first < 0:
		return
	if _preview_enabled or _moving_placement_id > 0:
		_exit_build_mode()
	_active_build_category = tab_name
	_rebuild_build_palette(tab_name)
	hud.select_build_tab(tab_name)
	var requested_index := int(payload.get("building_index", payload.get("index", first)))
	if requested_index not in EconomyClass.FOUNDATION_BUILDING_INDICES or _building_definitions[requested_index]["category"] != tab_name:
		requested_index = first
	_select_building(requested_index)


func _first_building_index_for_category(category: String) -> int:
	for index: int in EconomyClass.FOUNDATION_BUILDING_INDICES:
		if EconomyClass.BUILDING_CATALOG[index]["category"] == category:
			return index
	return -1


func _select_placement_from_payload(payload: Dictionary) -> void:
	var placement_id := int(payload.get("placement_id", payload.get("id", -1)))
	if grid.get_placement(placement_id).is_empty() or not _placed_buildings.has(placement_id):
		_show_ui_feedback("该建筑已不存在或不可选择")
		return
	_select_building_for_inspection(placement_id)
	hint_label.text = "建筑详情 · 可升级、移动或删除"


func _upgrade_selected_building() -> void:
	var placement := grid.get_placement(_selected_placed_id)
	if placement.is_empty() or _selected_placed_id == _town_square_placement_id:
		return
	var order := _economy.upgrade_building(_selected_placed_id)
	if not order["ok"]:
		_reject_placement(order["reason"])
		return
	var level: int = order.building.level
	_show_ui_feedback("%s %d → %d 级 · 待送达 %s" % [placement.metadata.name, level, level + 1, _format_cost_delta(order.cost, "")])
	_worker_manager.mark_dispatch_pending()
	_sync_building_detail()
	_save_world_async_if_dirty()


## The inspection panel emits only a recipe id; Economy validates and owns the state change.
func _refresh_placed_view(id: int) -> void:
	var placement := grid.get_placement(id)
	var meta: Dictionary = placement.metadata
	var sprite: Sprite2D = _placed_buildings[id]
	var production := str(_economy.get_building_snapshot(id).get("selected_production_id", ""))
	var view := _oriented_texture(_building_asset_path(meta.definition_index, production), meta.quarter_turns)
	if sprite is AnimatedBuildingSprite:
		if sprite.fixed_base or sprite.total_frames == 1:
			sprite.scale = _anim_building_scale(view, placement.size, 1, 1)
			if sprite.fixed_base:
				sprite.offset = _building_offset(view, placement.size, sprite.scale)
			sprite.change_view(ConstructionView.sheet(view) if ConstructionStages.is_staged(meta.definition_index) else view)
	else:
		sprite.texture = view
		sprite.scale = _anim_building_scale(view, placement.size, 1, 1)
		sprite.offset = _building_offset(view, placement.size, sprite.scale)
	_apply_building_mirror(sprite, meta)


func _select_building_production(production_id: String) -> void:
	if _selected_placed_id <= 0:
		_show_ui_feedback("请先选择一个生产建筑")
		return
	var result := _economy.select_production_option(_selected_placed_id, production_id)
	if not result["ok"]:
		_show_ui_feedback(str(result["reason"]))
		return
	var placement := grid.get_placement(_selected_placed_id)
	var index: int = placement["metadata"]["definition_index"]
	if index == MINE_BUILDING_INDEX:
		var path := _building_asset_path(index, production_id)
		placement["metadata"]["real_texture_path"] = path
		_refresh_placed_view(_selected_placed_id)
		if _selected_placed_id == _moving_placement_id:
			_refresh_facing_preview()
		_registry.update(_building_save_id(_selected_placed_id), {"asset_id": path})
	# 配方切换后通知工人重新检查本地原料、工位与运输需求。
	_worker_manager.refresh_assignments()
	for option: Dictionary in result["building"]["production_options"]:
		if option["id"] == production_id:
			_show_ui_feedback("已切换配方：%s" % option["name"])
			break
	_refresh_worksite_status_plates()
	_sync_building_detail()
	_save_world_async_if_dirty()


## 点击、放置与移动都会进入详情，完整的工作声只由「试听」按钮触发。
func _select_building_for_inspection(placement_id: int) -> void:
	_building_sounds.stop_preview()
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
	select_waterwork("")
	camera.cancel_empty_pan()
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
	# 拖动沿用选中实体与已打开的详情，落位后只更新坐标。
	var definition_index := clampi(int(_moving_metadata.get("definition_index", _selected_index)), 0, _building_choices.size() - 1)
	_selected_index = definition_index
	_preview_turns = int(_moving_metadata.get("quarter_turns", 0))
	_preview_mirrored = bool(_moving_metadata.get("mirrored", false))
	_refresh_facing_preview()
	preview.modulate.a = 0.5
	preview.visible = true
	_preview_enabled = true
	# 移动已有建筑不消耗建材，进入移动态时清空可能残留的新建消耗高亮。
	_sync_build_cost_highlight({})
	grid.set_placement_cursor(grid.world_to_cell(camera.screen_to_world(get_viewport().get_mouse_position())))
	_position_building_preview(_moving_origin)
	_show_ui_feedback("移动模式 · R 顺时针转 90° · H 左右镜像 · 左键确认 · 右键或 Q 取消")


func _complete_building_move(origin: Vector2i) -> void:
	if _moving_placement_id <= 0:
		return
	var size := _preview_footprint()
	if not grid.can_place(origin, size, true, _moving_placement_id):
		_show_ui_feedback("该位置不可移动，请避开除道路外的占用格")
		return

	# 工人可能在拖动期间送货或完工。暂存新朝向时保留最新原记录，写盘失败可完整恢复。
	var original: Dictionary = grid.get_placement(_moving_placement_id).metadata
	if origin == _moving_origin and _preview_turns == int(original.get("quarter_turns", 0)) and _preview_mirrored == bool(original.get("mirrored", false)):
		_cancel_moving_building()
		return

	_moving_metadata = original.duplicate(true)
	_moving_metadata.quarter_turns = _preview_turns
	_moving_metadata.mirrored = _preview_mirrored
	# 1) 强拆被建筑新占地覆盖的道路
	var removed_road_cells := _remove_roads_in_footprint(origin, size)

	# 2) 原子网格迁移：腾出旧网格，以相同 placement_id 占入新网格
	grid.remove_at(_moving_origin)
	var placed_ok := grid.place_with_id(_moving_placement_id, origin, size, _moving_metadata)
	if placed_ok < 0:
		grid.place_with_id(_moving_placement_id, _moving_origin, _moving_size, original)
		_restore_roads(removed_road_cells)
		_show_ui_feedback("移动失败，原建筑已恢复原位")
		return

	# 提交边界包含新坐标、物流入口、道路与清场。工人路径只在成功后重建。
	var moved_save_id := _building_save_id(_moving_placement_id)
	var b_name := str(_moving_metadata.get("name", "建筑"))
	var original_element: Dictionary = _registry.get_element(moved_save_id)
	var old_entry := _economy.get_logistics_cell(_moving_placement_id)
	var entry_cell := _worker_manager.get_construction_entry_cell(origin, size)
	_economy.set_logistics_cell(_moving_placement_id, entry_cell)
	_register_building_element(_moving_placement_id, origin, size, b_name, moved_save_id)
	_unregister_roads(removed_road_cells)
	var neighbors := _stage_neighbor_entries(Rect2i(origin, size), _moving_placement_id, Rect2i(_moving_origin, _moving_size))
	var cleared := _clear_decorations_in_footprint(origin, size, true)
	if not cleared["ok"]:
		for id in neighbors:
			_economy.set_logistics_cell(id, neighbors[id])
		grid.remove_at(origin)
		grid.place_with_id(_moving_placement_id, _moving_origin, _moving_size, original)
		_restore_roads(removed_road_cells)
		_registry.update(moved_save_id, original_element)
		_economy.set_logistics_cell(_moving_placement_id, old_entry)
		_mark_game_meta_dirty()
		_show_ui_feedback("移动保存失败，建筑保持原位")
		return

	# 4) 迁移建筑精灵坐标并恢复完全不透明
	_refresh_placed_view(_moving_placement_id)
	_moving_sprite.position = grid.footprint_anchor(origin, size)
	_apply_static_render_depth(_moving_sprite, origin, size)
	_moving_sprite.modulate.a = 1.0
	_moving_sprite.visible = true

	# 5) 迁移工位入口或刷新在建施工任务
	if _moving_metadata.get("is_constructing", false):
		_worker_manager.add_construction_task(_moving_placement_id, origin, size, self)
	_redirect_entry(_moving_placement_id)
	for id in neighbors:
		_redirect_entry(id)
	_refresh_worksite_status_plates()

	# 7) 界面反馈与日志
	ui_sound_effects.play_entity_drag_accepted()
	hint_label.text = "建筑已移动 · 新占地已锁定 · 右键或 Delete 删除"
	hud.append_log("%s 已移动至 (%d, %d)" % [b_name, origin.x, origin.y])
	_show_ui_feedback("%s 已移动至 (%d, %d)" % [b_name, origin.x, origin.y])

	# 8) 清理移动状态并退出建造模式
	_moving_placement_id = -1
	_moving_sprite = null
	_moving_metadata.clear()
	_moving_origin = Vector2i.ZERO
	_moving_size = Vector2i.ZERO
	_exit_build_mode(true)
	_sync_building_detail()
	_queue_town_automation_refresh()


func _cancel_moving_building() -> void:
	if _moving_placement_id <= 0:
		return
	if is_instance_valid(_moving_sprite):
		_moving_sprite.modulate.a = 1.0
	_moving_placement_id = -1
	_moving_sprite = null
	_moving_metadata.clear()
	_moving_origin = Vector2i.ZERO
	_moving_size = Vector2i.ZERO
	_exit_build_mode(true)
	_show_ui_feedback("已取消移动，建筑保持原位")


## 回城按实际占地两个对角格的中点居中，避免偶数占地偏半格或定位到工人入口。
func _focus_town_square() -> void:
	var square := get_town_square_placement()
	if square.is_empty():
		return
	var first: Vector2i = square.origin
	var last: Vector2i = first + square.size - Vector2i.ONE
	camera.focus_world_position(grid.cell_to_world_center(first).lerp(grid.cell_to_world_center(last), 0.5))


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
		hint_label.text = "建造模式 · 左键放置 · R 顺时针转 90° · H 左右镜像 · Q/Esc 取消"
	else:
		hint_label.text = _foundation_next_step()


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


## 挂载建筑工作音效管理器（独立音频总线 + 空间环境音池 + 选中试听播放器）。
func _setup_building_sounds() -> void:
	_building_sounds = BuildingSoundsClass.new()
	_building_sounds.name = "BuildingSounds"
	add_child(_building_sounds)
	_ambient_rng.randomize()
	_ambient_sound_timer = _ambient_rng.randf_range(BUILDING_AMBIENT_MIN_INTERVAL, BUILDING_AMBIENT_MAX_INTERVAL)


## 轮询可见的运行建筑，每次只取一座，避免多个完整工作片段同时起播。
func _update_building_ambient_sounds(delta: float) -> void:
	if not is_instance_valid(_building_sounds) or not is_instance_valid(camera) or _placed_buildings.is_empty():
		return
	_ambient_sound_timer -= delta
	if _ambient_sound_timer > 0.0:
		return
	_ambient_sound_timer = _ambient_rng.randf_range(BUILDING_AMBIENT_MIN_INTERVAL, BUILDING_AMBIENT_MAX_INTERVAL)
	var viewport_rect := get_viewport_rect().grow(120.0)
	var placement_ids: Array = _placed_buildings.keys()
	placement_ids.sort()
	var candidates: Array[Dictionary] = []
	for pid in placement_ids:
		var placement := grid.get_placement(pid)
		if placement.is_empty():
			continue
		var metadata: Dictionary = placement.get("metadata", {})
		if bool(metadata.get("is_constructing", false)):
			continue
		var building := _economy.get_building_snapshot(pid)
		if building.is_empty() or bool(building.get("is_paused", false)):
			continue
		var output: Dictionary = building.get("output_per_second", {})
		if not output.is_empty() and not bool(building.get("is_operational", false)):
			continue
		var world_pos := grid.footprint_anchor(placement["origin"], placement["size"])
		if not viewport_rect.has_point(camera.world_to_screen(world_pos)):
			continue
		candidates.append({
			"definition_index": int(metadata.get("definition_index", -1)),
			"world_pos": world_pos,
		})
	if candidates.is_empty():
		return
	var item: Dictionary = candidates[_ambient_sound_cursor % candidates.size()]
	_ambient_sound_cursor = (_ambient_sound_cursor + 1) % candidates.size()
	_building_sounds.play_building_ambient(item["definition_index"], item["world_pos"])


## 详情主动试听。
func _preview_selected_building_sound(placement_id: int) -> void:
	if not is_instance_valid(_building_sounds) or placement_id <= 0:
		return
	var placement := grid.get_placement(placement_id)
	if placement.is_empty():
		return
	var definition_index := int(placement.get("metadata", {}).get("definition_index", -1))
	if definition_index >= 0:
		_building_sounds.preview_building_sound(definition_index)


## 组装详情面板「工作音效」展示标签，覆盖全部在建、运行、停产、暂停与非生产建筑。
func _building_work_sound_label(definition_index: int, building: Dictionary, is_constructing: bool) -> String:
	var base_label := _building_sounds.get_sound_label(definition_index) if is_instance_valid(_building_sounds) else BuildingSoundsClass.get_label_for_index(definition_index)
	if base_label.is_empty():
		return ""
	if is_constructing:
		return "%s（施工中）" % base_label
	if bool(building.get("is_paused", false)):
		return "%s（已暂停）" % base_label
	if bool(building.get("storage_blocked", false)):
		return "%s（停产）" % base_label
	var output: Dictionary = building.get("output_per_second", {})
	if not output.is_empty():
		return "%s（运行中）" % base_label if bool(building.get("is_operational", false)) else "%s（待机）" % base_label
	return "%s（运行中）" % base_label


## 初始化右键删路确认弹窗，复用统一确认弹窗样式并默认聚焦取消按钮。
func _setup_road_removal_dialog() -> void:
	_road_removal_dialog = ConfirmationDialog.new()
	_road_removal_dialog.name = "RoadRemovalDialog"
	_road_removal_dialog.title = "删除道路"
	_road_removal_dialog.ok_button_text = "确认删除"
	TownUiTheme.configure_confirmation(_road_removal_dialog)
	_road_removal_dialog.confirmed.connect(_confirm_road_removal)
	_road_removal_dialog.canceled.connect(_cancel_road_removal)
	hud.add_child(_road_removal_dialog)


func _is_road_removal_dialog_open() -> bool:
	return is_instance_valid(_road_removal_dialog) and _road_removal_dialog.visible


## 左键按下已有道路格：先记录起点，若松开前位移未超阈值则保持短按点击，超阈值后进入拖路预览。
func _begin_road_build_press(start_cell: Vector2i, screen_pos: Vector2) -> void:
	camera.set_input_blocked(true)
	_road_drag_mode = "build"
	_road_drag_active = false
	_road_drag_start_cell = start_cell
	_road_drag_press_screen_pos = screen_pos
	_road_drag_hover_cell = Vector2i(-99999, -99999)
	_road_drag_route.clear()


## 右键按下已有道路格：锁定相机并进入删路预览追踪，支持单格短按与跨格拖拽批量删除。
func _begin_road_delete_drag(start_cell: Vector2i, screen_pos: Vector2) -> void:
	_road_drag_mode = "delete"
	_road_drag_active = true
	_road_drag_start_cell = start_cell
	_road_drag_press_screen_pos = screen_pos
	_road_drag_hover_cell = Vector2i(-99999, -99999)
	_road_drag_route = [start_cell]
	camera.set_input_blocked(true)
	_hover_dirty = true
	_update_road_delete_preview(screen_pos)


func _update_road_drag() -> void:
	if _road_drag_mode.is_empty():
		return
	_handle_road_drag_motion(get_viewport().get_mouse_position())


func _handle_road_drag_motion(screen_pos: Vector2) -> void:
	if _road_drag_mode == "build":
		if not _road_drag_active:
			if screen_pos.distance_to(_road_drag_press_screen_pos) <= DRAG_MOVE_THRESHOLD_PIXELS:
				return
			_road_drag_active = true
			MousePointerManagerClass.set_drag_active(true)
			_hover_dirty = true
		_update_road_build_preview(screen_pos)
	elif _road_drag_mode == "delete":
		_update_road_delete_preview(screen_pos)


func _road_pointer_blocked(screen_pos: Vector2) -> bool:
	return not get_viewport().get_visible_rect().has_point(screen_pos) or _is_pointer_over_ui(screen_pos)


## 预览与松键共用扩路独立等成本路线。格子占用变更或起点消散时，原预览立即失效。
func _update_road_build_preview(screen_pos: Vector2) -> void:
	if _road_pointer_blocked(screen_pos) or not _road_network.can_start_extension(_road_drag_start_cell):
		if _road_drag_revision != -1:
			_road_drag_revision = -1
			_road_drag_route.clear()
			_road_network.clear_route_preview()
			_reset_default_hint()
		return
	var hover_cell := grid.world_to_cell(camera.screen_to_world(screen_pos))
	var revision := grid.get_navigation_revision()
	if hover_cell == _road_drag_hover_cell and revision == _road_drag_revision:
		return
	_road_drag_revision = revision
	_road_drag_hover_cell = hover_cell
	var route := _road_network.find_build_route(_road_drag_start_cell, hover_cell)
	_road_drag_route = route
	if route.is_empty():
		var invalid_cells: Array[Vector2i] = [hover_cell]
		_road_network.show_route_preview(invalid_cells, "build", false)
		hint_label.text = "修路预览 · 目标位置不可达 · 右键/Esc 取消"
		hint_label.add_theme_color_override("font_color", TownUiTheme.TEXT_DANGER)
		return
	_road_network.show_route_preview(route, "build", true)
	var new_count := 0
	for cell in route:
		if not _road_network.has_road(cell):
			new_count += 1
	hint_label.remove_theme_color_override("font_color")
	if new_count > 0:
		hint_label.text = "修路预览 · 待修建 %d 格道路 · 松开左键铺设 · 右键/Esc 取消" % new_count
	else:
		hint_label.text = "修路预览 · 所选路径均已有道路 · 松开结束 · 右键/Esc 取消"


## 右键拖路删除预览：仅沿已有道路图做最短路搜索，保持起点保底高亮防远端空闪。
func _update_road_delete_preview(screen_pos: Vector2) -> void:
	var hover_cell := grid.world_to_cell(camera.screen_to_world(screen_pos))
	if hover_cell == _road_drag_hover_cell:
		return
	_road_drag_hover_cell = hover_cell
	var delete_route := _road_network.find_delete_route(_road_drag_start_cell, hover_cell)
	if delete_route.is_empty() and _road_network.has_road(_road_drag_start_cell):
		delete_route = [_road_drag_start_cell]
	_road_drag_route = delete_route
	_road_network.show_route_preview(delete_route, "delete", true)
	hint_label.text = "删路预览 · 待删除 %d 格道路 · 松开右键确认 · Esc 取消" % delete_route.size()
	hint_label.add_theme_color_override("font_color", TownUiTheme.TEXT_DANGER)


## 左键松开结算：未越过拖动阈值则走原短按道路点击，否则立即免费铺设路线并同步注册表与工人避让。
func _finish_road_build_press(screen_pos: Vector2) -> void:
	# 快速拖动可能只有按下和松开两帧，终点仍以松开位置为准。
	_handle_road_drag_motion(screen_pos)
	var was_active := _road_drag_active
	var route := _road_drag_route.duplicate()
	var start_cell := _road_drag_start_cell
	_reset_road_drag_state()
	_road_network.clear_route_preview()
	camera.set_input_blocked(false)
	MousePointerManagerClass.set_drag_active(false)
	_hover_dirty = true
	if not was_active:
		var road_sprite: Sprite2D = _road_network.get_road_sprite(start_cell)
		if is_instance_valid(road_sprite):
			MapItemClickFeedbackClass.play(road_sprite)
		_inspect_at_screen_position(screen_pos)
		return
	_reset_default_hint()
	if route.is_empty():
		return
	var built := _road_network.build_route(route)
	if built.is_empty():
		return
	for cell in built:
		_road_traffic_tracker.clear_cell_traffic(cell)
		_register_world_element("main.road.%d_%d" % [cell.x, cell.y], "road", cell, grid.cell_to_world_center(cell))
	_save_world_async_if_dirty()
	ui_sound_effects.play_building_placed()
	var message := "已修建 %d 格道路" % built.size()
	hud.append_log(message)
	_show_ui_feedback(message)
	_worker_manager.refresh_assignments()


## 右键松开结算：保持红色待删预览并弹出 RoadRemovalDialog 确认弹窗。
func _finish_road_delete_drag(screen_pos: Vector2) -> void:
	_update_road_delete_preview(screen_pos)
	var pending := _road_drag_route.duplicate()
	_reset_road_drag_state()
	camera.set_input_blocked(false)
	_hover_dirty = true
	_request_road_removal(pending)


## 取消进行中的左右键拖路并清理预览与相机锁。
func _cancel_road_drag() -> void:
	if _road_drag_mode.is_empty():
		return
	_reset_road_drag_state()
	_road_network.clear_route_preview()
	camera.set_input_blocked(false)
	MousePointerManagerClass.set_drag_active(false)
	_hover_dirty = true
	_reset_default_hint()


func _reset_road_drag_state() -> void:
	_road_drag_mode = ""
	_road_drag_revision = -1
	_road_drag_active = false
	_road_drag_hover_cell = Vector2i(-99999, -99999)
	_road_drag_route.clear()


func _request_road_removal(cells: Array[Vector2i]) -> void:
	if _is_road_removal_dialog_open():
		return
	var unique_cells: Array[Vector2i] = []
	var seen := {}
	for cell in cells:
		if _road_network.has_road(cell) and not seen.has(cell):
			seen[cell] = true
			unique_cells.append(cell)
	if unique_cells.is_empty():
		_road_network.clear_route_preview()
		_reset_default_hint()
		return
	_pending_road_removal_cells = unique_cells
	_road_network.show_route_preview(_pending_road_removal_cells, "delete", true)
	_road_removal_dialog.dialog_text = "确定删除选中的 %d 格道路？" % _pending_road_removal_cells.size()
	_road_removal_dialog.popup_centered(Vector2i(360, 130))
	_road_removal_dialog.get_cancel_button().grab_focus()


## 确认删除选中的道路段：批量移除道路、注销注册表、清理残留交通流量并刷新工人寻路。
func _confirm_road_removal() -> void:
	var pending := _pending_road_removal_cells.duplicate()
	_pending_road_removal_cells.clear()
	_road_network.clear_route_preview()
	var removed := _road_network.remove_route(pending)
	_unregister_roads(removed)
	for cell in removed:
		_road_traffic_tracker.clear_cell_traffic(cell)
		_road_network.remove_road_overlay(cell)
	if removed.is_empty():
		_reset_default_hint()
		return
	_save_world_async_if_dirty()
	var message := "已删除 %d 格道路" % removed.size()
	hud.append_log(message)
	_show_ui_feedback(message)
	_worker_manager.refresh_assignments()


func _cancel_road_removal() -> void:
	_pending_road_removal_cells.clear()
	_road_network.clear_route_preview()
	_reset_default_hint()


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
	if placement_id == _moving_placement_id:
		_cancel_moving_building()
		_clear_building_press()
	_building_transaction_active = true
	var removal_result := _economy.remove_building(placement_id, placement["origin"])
	if not removal_result["ok"]:
		_building_transaction_active = false
		_show_ui_feedback(removal_result["reason"])
		return
	var is_constructing: bool = placement.get("metadata", {}).get("is_constructing", false)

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
	for id in _stage_neighbor_entries(Rect2i(origin, placement.size), placement_id):
		_redirect_entry(id)
	_building_transaction_active = false
	if _selected_placed_id == placement_id:
		_selected_placed_id = -1
	_save_world_async_if_dirty()
	_queue_town_automation_refresh()
	
	var b_name: String = str(removed.get("metadata", {}).get("name", "建筑"))
	if is_constructing:
		hud.append_log("%s(未完工)已取消，原址待搬 %s" % [b_name, _format_cost_delta(removal_result["refund"], "+")])
		hint_label.text = "已取消 %s 建造 · 已投入材料留在原址待搬" % b_name
	else:
		hud.append_log("%s 已拆除，原址待搬 %s" % [b_name, _format_cost_delta(removal_result["refund"], "+")])
		hint_label.text = "已拆除 %s · 回收建材和原有库存留在原址待搬" % b_name


## O(1) 占格查询：直接走 Grid 的 cell -> placement_id 索引，不再线性扫描全部建筑。
func _get_placed_building_at(cell: Vector2i) -> Dictionary:
	# 网格同时登记实体道路。只让建筑进入建筑按压和拆除分支。
	var placement := grid.get_placement_at(cell)
	return {} if placement.get("metadata", {}).get("kind") == "road" else placement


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
		ui_sound_effects.play_entity_selection()
		return
	if sprite:
		_selected_placed_id = -1
		var worker_id := _worker_id_from_sprite(sprite)
		if not worker_id.is_empty():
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
		var footprint := _decoration_footprint(element)
		return {
			"name": _resource_node_name(element_id, metadata),
			"category": "资源点",
			"texture": texture,
			"rows": _compact_rows([
				["资源", resource_name],
				["占地", "%d×%dm" % [footprint.x, footprint.y]],
				["存储", str(remaining)],
				["状态", mark_status],
				["位置", "%d, %d" % [cell.x, cell.y]],
			]),
			"actions": [{"label": "取消标记" if marked else "标记此处", "action": "取消采集" if marked else "采集", "enabled": marked or remaining > 0, "tooltip": "取消此处标记，工人继续自行选点" if marked else "可选：标记此资源点，工人也会自行选点采集"}],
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
			"fixed": int(worker.fixed_worksite_id) >= 0,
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
		"loading_at_plaza":
			var shipment: Dictionary = worker["logistics"]
			return "广场装料 · %s ×%d" % [EconomyClass.RESOURCE_NAMES[shipment.resource], shipment.amount]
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


func _worker_inspection_snapshot(worker_id: String, sprite: Sprite2D, detail: Dictionary) -> Dictionary:
	var read_cell: Callable = detail["read_worker_cell"]
	var cell: Vector2i = read_cell.call()
	return {
		"name": "工人 %s" % worker_id.trim_prefix("worker-"),
		"category": "角色",
		"texture": sprite.texture,
		"portrait_source": sprite,
		# 与头像在同一绘制帧读取调度器已抵达的逻辑格；不按精灵脚点反推坐标。
		"read_worker_cell": read_cell,
		"rows": [
			["位置", "%d, %d" % [cell.x, cell.y]],
		],
		"storage": _storage_grid_payload(_worker_manager.get_cargo_capacity(), detail["cargo"]),
	}


func _select_worker_detail(worker_id: String, sprite: Sprite2D) -> void:
	ui_sound_effects.play_worker_selection()
	_selected_resource_element_id = ""
	_selected_worker_id = worker_id
	_selected_worker_sprite = sprite
	_sync_worker_detail(true)


func _clear_selected_worker_detail() -> void:
	_selected_worker_id = ""
	_selected_worker_sprite = null
	_selected_worker_cargo.clear()


## Worker cargo changes during autonomous hauling, so refresh the open detail only when cargo changes.
func _sync_worker_detail(reveal: bool = false) -> void:
	if _selected_worker_id.is_empty() or not is_instance_valid(_selected_worker_sprite):
		return
	if not _worker_manager.has_worker(_selected_worker_id):
		_clear_selected_worker_detail()
		return
	var detail := _worker_manager.get_worker_detail(_selected_worker_id, _selected_worker_cargo, reveal)
	if detail.is_empty():
		return
	_selected_worker_cargo = detail["cargo"]
	hud.show_inspection(_worker_inspection_snapshot(_selected_worker_id, _selected_worker_sprite, detail), reveal)


## 建筑详情快照：面板只消费 LOOP-008 经济快照和主场景的几何投影。
func _building_inspection_snapshot(placement: Dictionary) -> Dictionary:
	var placement_id: int = placement["id"]
	var metadata: Dictionary = placement.get("metadata", {})
	var sprite: Sprite2D = _placed_buildings.get(placement_id)
	var building := _economy.get_building_snapshot(placement_id)

	var definition_index: int = int(metadata.get("definition_index", 0))
	var real_texture_path: String = _building_asset_path(definition_index, str(building.get("selected_production_id", "")))
	var icon_flip := _view_flip(definition_index, int(metadata.get("quarter_turns", 0)), bool(metadata.get("mirrored", false)))
	var icon_texture: Texture2D = null
	if not real_texture_path.is_empty() and ResourceLoader.exists(real_texture_path):
		icon_texture = _oriented_texture(real_texture_path, int(metadata.get("quarter_turns", 0)))
	elif is_instance_valid(sprite):
		icon_texture = sprite.texture

	var level: int = building.get("level", 1)
	var building_type := str(building.get("id", ""))
	var is_town_square := placement_id == _town_square_placement_id
	var is_constructing: bool = metadata.get("is_constructing", false)
	var can_upgrade: bool = not is_town_square and not is_constructing and not building.get("upgrade_pending", false) and building.can_upgrade_by_town
	var upgrade_cost: Dictionary = building.get("upgrade_cost", {})
	var upgrade_remaining := {}
	var upgrade_text := "已达最高等级 %d" % EconomyClass.MAX_BUILDING_LEVEL
	if is_town_square:
		upgrade_text = "主广场不可升级"
	elif building.get("upgrade_pending", false):
		# 只报告工地尚缺的数量。在途货物未送达，不据此推断全镇库存不足。
		for key in upgrade_cost:
			var remaining := int(upgrade_cost[key]) - int(building.materials.get(key, 0))
			if remaining > 0:
				upgrade_remaining[key] = remaining
		upgrade_text = "%d → %d 级 · 待送达 %s" % [level, level + 1, _format_cost_delta(upgrade_remaining, "")]
	elif is_constructing:
		upgrade_text = "建造中..."
	elif can_upgrade:
		upgrade_text = _format_cost(upgrade_cost)
	elif level < EconomyClass.MAX_BUILDING_LEVEL:
		upgrade_text = "小镇达到 %d 级后可升至 %d 级" % [building.upgrade_unlock_level, level + 1]
	var upgrade_tooltip := "升至 %d 级 · 需 %s" % [level + 1, _format_cost_delta(upgrade_cost, "")] if can_upgrade else upgrade_text
	var upkeep: Dictionary = building.get("upkeep_per_second", {})
	var output: Dictionary = building.get("output_per_second", {})
	var status := str(building["operation_reason"])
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
			status = "建造中 (%d%%)" % ConstructionStages.display_percent(prog)

		return {
			"id": placement_id,
			"name": metadata.get("name", "建筑") + " (在建)",
			"category": "建造中",
			"texture": icon_texture,
			"flip_h": icon_flip,
			"build_cost": cost,
			"building_type": building_type, "level": level, "max_level": building.max_level,
			"upkeep_per_second": upkeep, "output_per_second": output, "upgrade_cost": upgrade_cost,
			"work_sound_label": _building_work_sound_label(definition_index, building, true),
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
	
	var is_factory := not output.is_empty()
	if building.upgrade_pending:
		status = upgrade_text
	elif metadata.get("is_paused", false):
		status += " · 已停招兼职"
	var worker_capacity: int = building.worker_capacity
	var worker_slots: Array[Dictionary] = []
	if worker_capacity > 0:
		worker_slots = _worker_manager.get_worksite_staff(placement_id)
	var worker_text := "不需要" if worker_capacity == 0 else "%d / %d" % [worker_slots.size(), worker_capacity]

	var sale: Dictionary = building.last_sale
	var deal := "尚未成交" if sale.is_empty() else "%s → 金币 ×%d" % [_format_cost_delta(sale.goods, ""), sale.gold]
	var build_cost_dict: Dictionary = building.get("build_cost", metadata.get("cost", {}))
	var global_stock := _economy.get_total_stock() if is_town_square else {}
	var factory_stock := {}
	if is_factory:
		factory_stock["厂内原料"] = _factory_inventory_amounts(building["input_inventory"], upkeep)
		factory_stock["待运成品"] = _factory_inventory_amounts(building["output_inventory"], output)
	return {
		"id": placement_id,
		"building_type": building_type,
		"worker_capacity": worker_capacity, "worker_slots": worker_slots,
		"last_sale": sale,
		"production_options": building.get("production_options", []),
		"selected_production_id": building.get("selected_production_id", ""),
		"name": metadata.get("name", "建筑"),
		"category": "建筑",
		"texture": icon_texture,
		"flip_h": icon_flip,
		"build_cost": build_cost_dict,
		"upgrade_pending": building.upgrade_pending, "materials": building.materials,
		"upgrade_remaining": upgrade_remaining, "upgrade_unlock_level": building.upgrade_unlock_level,
		"level": level, "max_level": building.max_level,
		"upkeep_per_second": upkeep, "output_per_second": output, "upgrade_cost": upgrade_cost,
		"factory_stock": factory_stock,
		"work_sound_label": _building_work_sound_label(definition_index, building, false),
		# "无"值与禁用态不占贴纸：面板只渲染玩家需要决策的行。
		"rows": _compact_rows([
			["等级", str(building.get("level", 1))],
			["全镇木材", str(int(global_stock.get("wood", 0))) if is_town_square else ""],
			["全镇石材", str(int(global_stock.get("stone", 0))) if is_town_square else ""],
			["全镇木板", str(int(global_stock.get("plank", 0))) if is_town_square else ""],
			["建造消耗", _format_per_second(building.get("build_cost", metadata.get("cost", {})))],
			["交易规则", _market_rule(level) if building_type == "market" else ""],
			["最近成交", deal if building_type == "market" else ""],
			["工人", worker_text],
			["每秒消耗", _format_per_second(upkeep)],
			["每秒产出", _format_per_second(output)],
			["厂内原料", _format_factory_inventory(factory_stock["厂内原料"]) if is_factory else ""],
			["待运成品", _format_factory_inventory(factory_stock["待运成品"]) if is_factory else ""],
			["运行状态", status],
			["升级", upgrade_text if not is_town_square and level < building.max_level else ""],
			["占地", "%d×%dm" % [placement["size"].x, placement["size"].y]],
		]),
		"storage": _storage_grid_payload(building.get("storage_capacity", 0), building.get("storage_inventory", {})),
		"actions": [
			{"label": "招聘" if is_town_square else "升级", "action": "recruit_worker" if is_town_square else "升级", "enabled": true if is_town_square else can_upgrade, "tooltip": "花费50金币招聘新工人" if is_town_square else upgrade_tooltip},
			{"label": "移动", "action": "移动", "enabled": not is_town_square and not is_constructing, "tooltip": "主广场不可移动" if is_town_square else "移动建筑"},
			{"label": "删除", "action": "删除", "enabled": not is_town_square, "tooltip": "主广场不可删除" if is_town_square else "删除建筑"},
		],
	}


func _market_rule(level: int) -> String:
	var prices: Array[String] = []
	for key in EconomyClass.MARKET_PRICES:
		prices.append("%s %d" % [EconomyClass.RESOURCE_NAMES[key], EconomyClass.MARKET_PRICES[key]])
	return "每秒最多出售 %d 件，金币运回广场。先留足工程、仓储订单和 %d 轮生产用料。\n广场另留 %s，其余每种 %d 件。\n每件售价（金币）为%s，其余 1。金币不出售。" % [
		level, EconomyClass.INPUT_BUFFER_CYCLES, _format_cost_delta(EconomyClass.MARKET_RESERVE, ""),
		EconomyClass.MARKET_DEFAULT_RESERVE, "、".join(prices)]


## 固定目录顺序保留当前配方的零库存和旧配方余货，供图标及摘要共用。
func _factory_inventory_amounts(inventory: Dictionary, recipe: Dictionary) -> Dictionary:
	var amounts := {}
	for resource: String in EconomyClass.RESOURCE_NAMES:
		var amount := int(inventory.get(resource, 0))
		if amount > 0 or recipe.has(resource):
			amounts[resource] = amount
	return amounts


func _format_factory_inventory(amounts: Dictionary) -> String:
	var parts: Array[String] = []
	for resource: String in amounts:
		parts.append("%s %d" % [EconomyClass.RESOURCE_NAMES[resource], amounts[resource]])
	return "无需原料" if parts.is_empty() else "、".join(parts)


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
		# 索引包含冠幅与摆动余量，透明处只允许回退到真实占地。
		if is_instance_valid(sprite) and sprite.visible and Rect2i(sprite.get_meta("grid_cell"), sprite.get_meta("footprint")).has_point(cell):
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
	sprite = MapItemClickFeedbackClass.visible_frame(sprite)
	var frame_rect := sprite.get_rect()
	var local := sprite.to_local(world_position)
	if sprite.material != null and sprite.has_meta("tree_root"):
		local.x -= _tree_motion.displacement(sprite, local.y - frame_rect.position.y)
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
		var base_cell: Vector2i = sprite.get_meta("grid_cell")
		var footprint: Vector2i = sprite.get_meta("footprint", Vector2i.ONE)
		var cells: Array[Vector2i] = []
		for row in footprint.y:
			for column in footprint.x:
				cells.append(base_cell + Vector2i(column, row))
		return cells
	var road_cell: Variant = _road_network.get_road_cell(sprite)
	if road_cell is Vector2i:
		return [road_cell]
	if not _worker_id_from_sprite(sprite).is_empty():
		var snap: Dictionary = _worker_manager.get_worker_snapshot(_worker_id_from_sprite(sprite))
		if snap.has("cell") and snap["cell"] is Vector2i:
			return [snap["cell"]]
	return []


func _update_item_hover() -> void:
	if _preview_enabled or not _dragging_worker_id.is_empty() or _dragging_building or _road_drag_active or _is_pointer_over_ui(get_viewport().get_mouse_position()):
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


## 获取装饰物占格尺寸，兼容未设置顶层 footprint 的旧存档（默认 1x1）
func _decoration_footprint(element: Dictionary) -> Vector2i:
	var raw = element.get("footprint", null)
	if raw is Vector2i:
		return raw if raw.x > 0 and raw.y > 0 else Vector2i.ONE
	if raw is Array and raw.size() == 2:
		var fw := int(raw[0])
		var fh := int(raw[1])
		if fw > 0 and fh > 0:
			return Vector2i(fw, fh)
	return Vector2i.ONE


## 判定装饰物占地矩形是否完全处于世界边界内，且不侵入基地 25x25 清空区
func is_valid_decoration_footprint(cell: Vector2i, footprint: Vector2i) -> bool:
	if footprint.x <= 0 or footprint.y <= 0:
		return false
	var deco_rect := Rect2i(cell, footprint)
	if not WORLD_CELL_BOUNDS.encloses(deco_rect):
		return false
	var base_clear_rect := Rect2i(-BASE_CLEAR_HALF_EXTENT, -BASE_CLEAR_HALF_EXTENT, BASE_CLEAR_HALF_EXTENT * 2 + 1, BASE_CLEAR_HALF_EXTENT * 2 + 1)
	return not base_clear_rect.intersects(deco_rect)


func is_valid_decoration_cell(cell: Vector2i) -> bool:
	return is_valid_decoration_footprint(cell, Vector2i.ONE)


func get_effective_land_area_sqm() -> int:
	var base_clear_side := BASE_CLEAR_HALF_EXTENT * 2 + 1
	return BuildGridClass.WORLD_COLUMNS * BuildGridClass.WORLD_ROWS - base_clear_side * base_clear_side - grid.water_cells.size()


func get_decoration_target_count() -> int:
	return DECORATION_TARGET_COUNT


func get_decoration_snapshot() -> Array:
	return _registry.elements_by_kind("decoration", SCENARIO_ID)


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
	var footprint := _preview_footprint()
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
