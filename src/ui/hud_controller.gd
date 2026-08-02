extends CanvasLayer

## HUD geometry uses a 1980 × 1080 reference canvas and uniform root scaling.

const UI_ASSET_ROOT := "res://assets/ui/processed"
const ResourceValueBarScript = preload("res://src/ui/resource_value_bar.gd")
const MinimapControlScript = preload("res://src/ui/minimap_control.gd")
const InspectionPanelScript = preload("res://src/ui/inspection_panel.gd")
const UiLayoutEditorScript = preload("res://src/ui/ui_layout_editor.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const EconomyClass = preload("res://src/economy/economy.gd")

# 第一行核心资源（决定存亡/扩张），第二行次级生产资源；顺序即网格填充顺序。
const CORE_RESOURCE_ORDER := ["residents", "food", "water", "gold"]
const SECONDARY_RESOURCE_ORDER := ["wood", "stone", "coal", "crop", "iron_ore", "copper_ore", "iron_ingot", "copper_ingot"]
const RESOURCE_BAR_ORDER := CORE_RESOURCE_ORDER + SECONDARY_RESOURCE_ORDER
const RESOURCE_ICON_FRAME := "resource-icon-frame.png"
const HUD_BASELINE := Vector2(1980.0, 1080.0)
const HUD_BASE_SAFE_MARGIN := 24.0
const BUILD_TRAY_SIZE := Vector2(1075.0, 182.0)
const BUILD_TRAY_HEIGHT := 182.0
# 托盘素材内框（深色皮革区）实测：x 24..1050、y 23..157（原 127，高度缩放 x1.2 至 182）；内容必须整体落进该区域。
const BUILD_TRAY_INNER := Vector4i(24, 23, 25, 25)
const BUILD_TRAY_INNER_HEIGHT := 134.0
# 标签列高 128，放宽至 114×20 缓解紧凑感，点击区更宽松。
const BUILD_RAIL_SIZE := Vector2(114.0, 128.0)
const BUILD_TAB_SIZE := Vector2(114.0, 20.0)
const BUILD_TAB_GAP := 7
const BUILD_CARD_SIZE := Vector2(120.0, 108.0)
const BUILD_RAIL_INSET := 16.0
const BUILD_RAIL_CARD_GAP := 16.0
const BUILD_CARD_GAP := 12.0
# smoke_ui_compact_hud 要求分类标签字号 >= 16；卡片名沿用主题资源字号（13）。
const BUILD_TAB_FONT_SIZE := 16
const BUILD_CARD_FONT_SIZE := TownUiTheme.FONT_RESOURCE
const CONSTRUCTION_HINT_GAP := 12.0
# ItemBar 在 _ready 时被包进 ScrollContainer，所有引用统一走该路径。
const ITEM_BAR_PATH := "BottomPanel/Margin/Content/ItemBarScroller/ItemBar"
const TITLE_DEFAULT_SCALE := 1.27
# === [自定义调整: 整体缩放] ===
# 修改此值可以等比例放大/缩小整个资源栏（包含背景和里面的所有文字图标）
const TOP_RESOURCE_DEFAULT_SCALE := 1.0
const MINIMAP_DEFAULT_SCALE := 0.87
const SHORTCUT_DEFAULT_SCALE := 0.93
const INSPECTION_DEFAULT_SCALE := 1.08
const BOTTOM_DEFAULT_SCALE := 1.55
const RESOURCE_CORE_FONT_SIZE := 22
const RESOURCE_SECONDARY_FONT_SIZE := 20
const RESOURCE_CORE_ICON_SIZE := Vector2(51.0, 51.0)
const RESOURCE_SECONDARY_ICON_SIZE := Vector2(51.0, 51.0)
const RESOURCE_BAR_CONFIG := {
	"gold": {"name": "金币", "icon": "resource-icon-gold.png"},
	"wood": {"name": "木材", "icon": "resource-icon-wood.png"},
	"coal": {"name": "煤炭", "icon": "resource-icon-coal.png"},
	"crop": {"name": "农作物", "icon": "resource-icon-crop.png"},
	"food": {"name": "食物", "icon": "resource-icon-food.png"},
	"iron_ore": {"name": "铁矿", "icon": "resource-icon-iron-ore.png"},
	"copper_ore": {"name": "铜矿", "icon": "resource-icon-copper-ore.png"},
	"iron_ingot": {"name": "铁锭", "icon": "resource-icon-iron-ingot.png"},
	"copper_ingot": {"name": "铜锭", "icon": "resource-icon-copper-ingot.png"},
	"water": {"name": "水", "icon": "resource-icon-water.png"},
	"stone": {"name": "石材", "icon": "resource-icon-stone.png"},
	"residents": {"name": "居民", "icon": "resource-icon-residents.png"},
}

var _minimap: MinimapControl
var _inspection_panel: InspectionPanel
var _resource_bars: Dictionary = {}
var _delta_history: Array[Dictionary] = []
var _delta_sum: Dictionary = {}
var _delta_head: int = 0
var _menu_surface: Control
var _minimap_surface: Control
var _shortcut_button: Button
var _auto_gather_button: Button
var _auto_gather_enabled := true
var _auto_gather_track: PanelContainer
var _auto_gather_knob: Panel
var _auto_gather_label: Label
var _auto_gather_status_label: Label
var _auto_gather_tween: Tween
var _title_plaque: PanelContainer
var _top_resource_board: Control
var _layout_editor
var _construction_info: PanelContainer
var _construction_info_content: VBoxContainer
var _build_card_tooltip: PanelContainer
var _build_card_tooltip_content: VBoxContainer
var _build_tabs: Control
var _selected_build_tab: Button
var _construction_geometry_ready := false
var _economy
var _worker_manager
var _registry
var _warehouse_surface: Control
var _warehouse_content: VBoxContainer


func _ready() -> void:
	# Mount first so F10 is handled before normal HUD controls receive editor input.
	_layout_editor = UiLayoutEditorScript.new()
	_layout_editor.name = "UiLayoutEditor"
	add_child(_layout_editor)
	_compose_fixed_shell()
	_add_resource_strip()
	_add_minimap()
	_add_shortcut_menu()
	_add_auto_gather_button()
	_add_warehouse_board()
	_add_build_tabs()
	_add_inspection_panel()
	_add_construction_info()
	_add_build_card_tooltip()
	call_deferred("_finish_layout_root_setup")
	get_viewport().size_changed.connect(_refresh_compact_visibility)


func _process(_delta: float) -> void:
	if _minimap:
		var camera := get_parent().get_node_or_null("Camera2D") as Camera2D
		if camera:
			_minimap.set_camera_world_position(camera.global_position)
			_minimap.set_camera_zoom(camera.zoom)


## Every HUD region is an independent root. Artwork retains its source ratio and only
## roots are uniformly scaled for the reference work surface.
func _compose_fixed_shell() -> void:
	var top_bar := $TopBar as Panel
	top_bar.offset_bottom = TownUiTheme.SHORTCUT_SIZE.y
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_stylebox_override("panel", TownUiTheme.transparent_panel())
	var title := $TopBar/TitlePlaque as PanelContainer
	_title_plaque = title
	title.custom_minimum_size = TownUiTheme.STATUS_PANEL_SIZE
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	title.add_theme_stylebox_override("panel", _native_texture_style("panel_status.png", TownUiTheme.wood_panel()))
	var title_label := $TopBar/TitlePlaque/Margin/Title as Label
	TownUiTheme.apply_label(title_label, TownUiTheme.FONT_TITLE, TownUiTheme.TEXT_TITLE, HORIZONTAL_ALIGNMENT_CENTER)
	title_label.clip_text = true

	# === [自定义调整: 内边距 (Padding)] ===
	# 最后一个 Vector4i(16, 20, 16, 20) 决定了内容区域距离九宫格背景板的 左、上、右、下 边距。
	# 若背景板变大而内容不需要变大，可以增加这里的数值。
	var resource_surface := _ninepatch_surface("TopResourceBoard", "panel_detail.png", TownUiTheme.TOP_RESOURCE_SIZE, Vector4i(36, 40, 36, 40), Vector4i(24, 28, 24, 20))
	_top_resource_board = resource_surface
	add_child(resource_surface)
	resource_surface.set_meta("content", resource_surface.get_node("Content"))
	$TopBar/GridStatus.visible = false

	var hint_panel := $HintPanel as PanelContainer
	hint_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hint_panel.offset_left = TownUiTheme.SAFE_MARGIN
	hint_panel.offset_top = 470.0
	hint_panel.offset_right = TownUiTheme.SAFE_MARGIN + TownUiTheme.STATUS_PANEL_SIZE.x * INSPECTION_DEFAULT_SCALE
	hint_panel.offset_bottom = 514.0
	hint_panel.custom_minimum_size = TownUiTheme.STATUS_PANEL_SIZE
	hint_panel.clip_contents = true
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_panel.add_theme_stylebox_override("panel", _native_texture_style("panel_status.png", TownUiTheme.wood_panel()))
	var hint_label := $HintPanel/Hint as Label
	TownUiTheme.apply_label(hint_label, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_CENTER)
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hint_label.clip_text = true
	hint_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var bottom_panel := $BottomPanel as PanelContainer
	bottom_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom_panel.offset_left = -BUILD_TRAY_SIZE.x * 0.5
	bottom_panel.offset_top = -BUILD_TRAY_SIZE.y - TownUiTheme.SAFE_MARGIN
	bottom_panel.offset_right = BUILD_TRAY_SIZE.x * 0.5
	bottom_panel.offset_bottom = -TownUiTheme.SAFE_MARGIN
	bottom_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	bottom_panel.add_theme_stylebox_override("panel", _native_build_tray_style())
	var tray_artwork := $BottomPanel/Backdrop as TextureRect
	# The nine-slice panel is the sole full-width tray background; Backdrop only owns tabs.
	tray_artwork.texture = null
	tray_artwork.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
	# Backdrop 在任何容器父节点下，其内 112px 的 BuildTabs 都会参与父容器高度计算，
	# 切换分类后把 BottomPanel 从 152 撑到 160，导致标签列上下位移。
	# 挂到 CanvasLayer 直接子节点脱离容器布局，位置在 _layout_bottom_panel 中手动同步。
	tray_artwork.reparent(self)
	# Pure tray art must not become a draggable child or a reparent drop target.
	tray_artwork.set_meta("ui_layout_editor_locked", true)
	# The card layout occupies the full tray rect. Its containers must not intercept
	# clicks in the tab strip that belongs to the Backdrop sibling below it.
	($BottomPanel/Margin as MarginContainer).mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Margin/Content 缺省 SIZE_FILL 会响应内容瞬时高度变化，导致 BottomPanel 被撑大。
	# 固定为 SHRINK_BEGIN 使其保持皮革区高度，切换分类时面板尺寸稳定。
	($BottomPanel/Margin as MarginContainer).size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var tray_content := $BottomPanel/Margin/Content as MarginContainer
	tray_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray_content.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	# 内容边距以皮革区为基准：左侧越过标签列（16 + 100 + 16），上下 4px 让卡片垂直居中。
	tray_content.add_theme_constant_override("margin_left", int(BUILD_RAIL_INSET + BUILD_RAIL_SIZE.x + BUILD_RAIL_CARD_GAP))
	tray_content.add_theme_constant_override("margin_top", int((BUILD_TRAY_INNER_HEIGHT - BUILD_CARD_SIZE.y) * 0.5))
	tray_content.add_theme_constant_override("margin_right", 12)
	tray_content.add_theme_constant_override("margin_bottom", int((BUILD_TRAY_INNER_HEIGHT - BUILD_CARD_SIZE.y) * 0.5))
	# 卡片行包一层隐藏滚动条的 ScrollContainer：超出托盘宽度的卡片横向滚动而非溢出。
	var item_bar := $BottomPanel/Margin/Content/ItemBar as HBoxContainer
	var scroller := ScrollContainer.new()
	scroller.name = "ItemBarScroller"
	# 使用 SHOW_NEVER 防止出现滚动条时增加容器最小高度，从而彻底解决面板来回切换时的上下位移问题，同时保留鼠标拖拽/滚轮的滑动功能。
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroller.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroller.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroller.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroller.mouse_filter = Control.MOUSE_FILTER_PASS
	tray_content.add_child(scroller)
	tray_content.move_child(scroller, item_bar.get_index())
	tray_content.remove_child(item_bar)
	scroller.add_child(item_bar)
	item_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# HBox 在滚动容器内按内容宽度撑开，由 ScrollContainer 负责裁切与滚动。
	item_bar.child_entered_tree.connect(_queue_construction_card_fit)


func _add_resource_strip() -> void:
	var surface := _top_resource_board
	var content := surface.get_node("Content") as MarginContainer
	var strip := GridContainer.new()
	strip.name = "ResourceStrip"
	strip.columns = TownUiTheme.TOP_RESOURCE_COLUMNS
	# === [自定义调整: 内部间距] ===
	# 控制各个资源项之间的水平(h_separation)和垂直(v_separation)间距
	strip.add_theme_constant_override("h_separation", 4)
	strip.add_theme_constant_override("v_separation", -2)
	content.add_child(strip)
	for resource in RESOURCE_BAR_ORDER:
		var value_bar := ResourceValueBarScript.new()
		value_bar.name = "%sValue" % resource.capitalize()
		value_bar.clip_contents = true
		value_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var is_core := CORE_RESOURCE_ORDER.has(resource)
		# === [自定义调整: 单个资源项大小] ===
		# 95.0 是每个资源项(图标+文字)的宽度。52.0是统一高度，确保所有网格大小绝对一致。
		value_bar.custom_minimum_size = Vector2(95.0, 52.0)
		value_bar.icon_size = RESOURCE_CORE_ICON_SIZE if is_core else RESOURCE_SECONDARY_ICON_SIZE
		value_bar.add_theme_constant_override("separation", 6)
		value_bar.set_resource(RESOURCE_BAR_CONFIG[resource]["name"], "0", _resource_icon(resource), "", null)
		value_bar.set_card_style(_resource_card_style())
		if is_core:
			value_bar.set_font_size(RESOURCE_CORE_FONT_SIZE)
		else:
			value_bar.set_font_size(RESOURCE_SECONDARY_FONT_SIZE)
		# 初始快照到达前仅数值按零值灰显，图标保持全彩。
		value_bar.modulate = Color.WHITE
		value_bar.set_amount_color(TownUiTheme.TEXT_PRIMARY)
		_resource_bars[resource] = value_bar
		strip.add_child(value_bar)


## 卡片底板：半透明深色圆角让各资源卡"嵌"进木框背板，形成材质对比。
func _resource_card_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.03, 0.01, 0.35)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.15, 0.1, 0.05, 0.9)
	style.corner_radius_top_left = 2
	style.corner_radius_top_right = 2
	style.corner_radius_bottom_right = 2
	style.corner_radius_bottom_left = 2
	style.anti_aliasing = false
	style.content_margin_left = 4
	style.content_margin_right = 4
	return style


func bind_economy(economy) -> void:
	_economy = economy
	economy.resources_changed.connect(_on_economy_resources_changed)
	economy.housing_changed.connect(_on_housing_changed)
	economy.production_ticked.connect(_on_production_ticked)
	_on_economy_resources_changed(economy.get_snapshot())
	_refresh_resident_amount()


func bind_worker_manager(worker_manager) -> void:
	_worker_manager = worker_manager
	_refresh_resident_amount()


## 世界元素注册表直通小地图：_add_minimap 在 _ready 已建好 _minimap，绑定时直接转发。
func bind_registry(registry, scenario_id: String) -> void:
	_registry = registry
	_minimap.set_registry(registry, scenario_id)


func _on_economy_resources_changed(snapshot: Dictionary) -> void:
	for resource in RESOURCE_BAR_ORDER:
		if resource == "residents":
			continue
		var bar: ResourceValueBar = _resource_bars[resource]
		var amount: int = snapshot[resource]
		bar.set_amount(_format_amount(amount))
		bar.modulate = Color.WHITE
		bar.set_amount_color(TownUiTheme.TEXT_PRIMARY)
	_refresh_resident_amount()


func _on_production_ticked(delta: Dictionary, _snapshot: Dictionary) -> void:
	if _delta_history.size() < 5:
		_delta_history.append(delta)
		for key in delta:
			_delta_sum[key] = int(_delta_sum.get(key, 0)) + int(delta[key])
	else:
		var old_delta: Dictionary = _delta_history[_delta_head]
		for key in old_delta:
			_delta_sum[key] = int(_delta_sum.get(key, 0)) - int(old_delta[key])
		_delta_history[_delta_head] = delta
		for key in delta:
			_delta_sum[key] = int(_delta_sum.get(key, 0)) + int(delta[key])
		_delta_head = (_delta_head + 1) % 5
	
	var divisor := float(_delta_history.size())
	for resource in RESOURCE_BAR_ORDER:
		if _resource_bars.has(resource):
			var bar: ResourceValueBar = _resource_bars[resource]
			var avg_delta: float = float(_delta_sum.get(resource, 0)) / divisor
			bar.set_delta(avg_delta)


func _on_housing_changed(_capacity: int) -> void:
	_refresh_resident_amount()


func _refresh_resident_amount() -> void:
	if not _economy:
		return
	var worker_count: int = _worker_manager.get_worker_count() if _worker_manager else 0
	var capacity: int = _economy.get_housing_capacity()
	var amount := "%d/%d" % [worker_count, capacity]
	var bar: ResourceValueBar = _resource_bars.get("residents")
	if not bar:
		return
	# 住房满员时数字标红预警，有空位恢复正常色。
	bar.set_amount_color(TownUiTheme.TEXT_DANGER if capacity > 0 and worker_count >= capacity else TownUiTheme.TEXT_PRIMARY)
	if bar.amount_text != amount:
		bar.set_amount(amount)


func _format_amount(value: int) -> String:
	if value >= 1000000:
		return "%.1fM" % (value / 1000000.0)
	if value >= 1000:
		return "%.1fK" % (value / 1000.0)
	return str(value)


## The 452 × 223 minimap board is a native surface anchored to the right safe edge.
func _add_minimap() -> void:
	var surface := _native_surface("Minimap", "button_shortcut_04.png", TownUiTheme.MINIMAP_SIZE, Vector4i(18, 18, 18, 18))
	surface.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	surface.offset_left = -TownUiTheme.SAFE_MARGIN - TownUiTheme.MINIMAP_SIZE.x
	surface.offset_top = TownUiTheme.SHORTCUT_SIZE.y + TownUiTheme.GAP_LARGE
	surface.offset_right = -TownUiTheme.SAFE_MARGIN
	surface.offset_bottom = TownUiTheme.SHORTCUT_SIZE.y + TownUiTheme.GAP_LARGE + TownUiTheme.MINIMAP_SIZE.y
	add_child(surface)
	_minimap_surface = surface
	var content := surface.get_node("Content") as MarginContainer
	_minimap = MinimapControlScript.new()
	_minimap.name = "WorldThumbnail"
	_minimap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var grid := get_parent().get_node_or_null("World/BuildGrid")
	if grid and grid.has_method("get_world_bounds"):
		_minimap.configure(grid.get_world_bounds())
		# 建筑 footprint 换算需要世界格尺寸；minimap 不 preload BuildGrid，由 HUD 侧传入。
		_minimap.set_cell_size(grid.cell_size)
	_minimap.zoom_requested.connect(func() -> void: _dispatch_action("map_center"))
	_minimap.world_position_requested.connect(_on_minimap_position_requested)
	content.add_child(_minimap)


func _on_minimap_position_requested(world_position: Vector2) -> void:
	var grid := get_parent().get_node_or_null("World/BuildGrid")
	_dispatch_action("map_focus", {"cell": grid.world_to_cell(world_position)})


## A single native shortcut opens the only large overlay. Its 3 × 2 content never overlaps the minimap.
func _add_shortcut_menu() -> void:
	var button := Button.new()
	button.name = "SettingsEntry"
	button.text = "设置"
	button.custom_minimum_size = TownUiTheme.SHORTCUT_SIZE
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# The old shortcut texture is a backpack. Use a labelled wood action button so the
	# entry is unambiguously settings even when no dedicated gear sprite is available.
	_apply_native_button_art(button, "button_action.png", TownUiTheme.SHORTCUT_SIZE)
	button.pressed.connect(_toggle_menu)
	add_child(button)
	_shortcut_button = button

	var menu := _native_surface("ShortcutMenuOverlay", "panel_detail.png", TownUiTheme.DETAIL_SIZE, Vector4i(18, 28, 18, 22))
	menu.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	menu.offset_left = -TownUiTheme.SAFE_MARGIN - TownUiTheme.DETAIL_SIZE.x
	menu.offset_top = TownUiTheme.SHORTCUT_SIZE.y + TownUiTheme.GAP_SMALL
	menu.offset_right = -TownUiTheme.SAFE_MARGIN
	menu.offset_bottom = TownUiTheme.SHORTCUT_SIZE.y + TownUiTheme.GAP_SMALL + TownUiTheme.DETAIL_SIZE.y
	menu.visible = false
	add_child(menu)
	_menu_surface = menu
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", TownUiTheme.GAP_SMALL)
	grid.add_theme_constant_override("v_separation", TownUiTheme.GAP_SMALL)
	menu.get_node("Content").add_child(grid)
	for action in [["仓库", "inventory"], ["商店", "shop"], ["科技", "technology"], ["重新开始", "restart"], ["保存游戏", "save_game"], ["设置", "settings"]]:
		var action_button := Button.new()
		action_button.text = action[0]
		action_button.custom_minimum_size = TownUiTheme.ACTION_SIZE
		_apply_native_button_art(action_button, "button_action.png", TownUiTheme.ACTION_SIZE)
		if action[1] == "settings":
			action_button.pressed.connect(_toggle_menu)
		else:
			action_button.pressed.connect(_dispatch_action.bind(action[1], null))
		grid.add_child(action_button)


func _add_auto_gather_button() -> void:
	var button := Button.new()
	button.name = "AutoGatherToggle"
	button.text = ""
	var button_size := Vector2(110.0, 36.0)
	button.custom_minimum_size = button_size
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_apply_native_button_art(button, "button_action.png", button_size)
	
	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 5)
	button.add_child(hbox)
	
	_auto_gather_label = Label.new()
	_auto_gather_label.text = "自采"
	_auto_gather_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TownUiTheme.apply_label(_auto_gather_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_TITLE)
	hbox.add_child(_auto_gather_label)
	
	# 标准胶囊形滑块轨道 (40×20)
	_auto_gather_track = PanelContainer.new()
	_auto_gather_track.custom_minimum_size = Vector2(40.0, 20.0)
	_auto_gather_track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_auto_gather_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(_auto_gather_track)
	
	var knob_wrap := Control.new()
	knob_wrap.custom_minimum_size = Vector2(40.0, 20.0)
	knob_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_auto_gather_track.add_child(knob_wrap)
	
	# 标准圆形滑块 (16×16，居中 y=2.0)
	_auto_gather_knob = Panel.new()
	_auto_gather_knob.custom_minimum_size = Vector2(16.0, 16.0)
	_auto_gather_knob.size = Vector2(16.0, 16.0)
	_auto_gather_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	knob_wrap.add_child(_auto_gather_knob)
	
	_auto_gather_status_label = Label.new()
	_auto_gather_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(_auto_gather_status_label)
	
	button.pressed.connect(_on_auto_gather_toggled)
	add_child(button)
	_auto_gather_button = button
	
	_update_auto_gather_switch_visual(false)


func _update_auto_gather_switch_visual(animate: bool = true) -> void:
	if _auto_gather_track == null or _auto_gather_knob == null or _auto_gather_status_label == null:
		return
		
	var is_on := _auto_gather_enabled
	
	# 标准胶囊型轨道 Style
	var track_style := StyleBoxFlat.new()
	track_style.set_corner_radius_all(10)
	track_style.set_border_width_all(1)
	if is_on:
		track_style.bg_color = Color("#386c22") # 激活经典暖绿色
		track_style.border_color = Color("#6eb543")
	else:
		track_style.bg_color = Color("#261a12") # 暗暖木棕色
		track_style.border_color = Color("#583c27")
	_auto_gather_track.add_theme_stylebox_override("panel", track_style)
	
	# 标准圆形滑块 Style
	var knob_style := StyleBoxFlat.new()
	knob_style.set_corner_radius_all(8)
	knob_style.set_border_width_all(1)
	knob_style.shadow_size = 2
	knob_style.shadow_offset = Vector2(0, 1)
	if is_on:
		knob_style.bg_color = Color("#ffffff")
		knob_style.border_color = Color("#d8f5c8")
		knob_style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	else:
		knob_style.bg_color = Color("#bcae99")
		knob_style.border_color = Color("#ded5c9")
		knob_style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	_auto_gather_knob.add_theme_stylebox_override("panel", knob_style)
	
	# 状态文本
	_auto_gather_status_label.text = "开" if is_on else "关"
	var status_color := Color("#78c74a") if is_on else Color("#bcae99")
	TownUiTheme.apply_label(_auto_gather_status_label, TownUiTheme.FONT_SMALL, status_color)
	
	# 滑块水平位移 2.0 -> 22.0，垂直固定 2.0 (居中)
	var target_x: float = 22.0 if is_on else 2.0
	var target_pos := Vector2(target_x, 2.0)
	
	if _auto_gather_tween and _auto_gather_tween.is_running():
		_auto_gather_tween.kill()
		
	if animate:
		_auto_gather_tween = create_tween()
		_auto_gather_tween.tween_property(_auto_gather_knob, "position", target_pos, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_auto_gather_knob.position = target_pos


func _on_auto_gather_toggled() -> void:
	_auto_gather_enabled = not _auto_gather_enabled
	_update_auto_gather_switch_visual(true)
	_dispatch_action("toggle_auto_gather", {"enabled": _auto_gather_enabled})


func _toggle_menu() -> void:
	var is_open := not _menu_surface.visible
	_menu_surface.visible = is_open
	_minimap_surface.visible = not is_open
	set_construction_tray_visible(not is_open)


## Backdrop is reparented beside BottomPanel, so both nodes share tray visibility explicitly.
func set_construction_tray_visible(is_visible: bool) -> void:
	($BottomPanel as Control).visible = is_visible
	($Backdrop as Control).visible = is_visible


func _add_build_tabs() -> void:
	# Backdrop 被 PanelContainer 排进九宫格内容区（即皮革区），标签列以皮革区为坐标基准，
	# 上下各留 4px 呼吸边距，整列完整收在托盘内框里。
	var tabs := Panel.new()
	tabs.name = "BuildTabs"
	tabs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tabs.offset_left = BUILD_RAIL_INSET
	tabs.offset_top = (BUILD_TRAY_INNER_HEIGHT - BUILD_RAIL_SIZE.y) * 0.5
	tabs.offset_right = BUILD_RAIL_INSET + BUILD_RAIL_SIZE.x
	tabs.offset_bottom = (BUILD_TRAY_INNER_HEIGHT - BUILD_RAIL_SIZE.y) * 0.5 + BUILD_RAIL_SIZE.y
	tabs.custom_minimum_size = BUILD_RAIL_SIZE
	tabs.z_index = 2
	tabs.mouse_filter = Control.MOUSE_FILTER_STOP
	# 标签自带整幅木框背板，列容器透明即可，避免侧栏纹章艺术压过托盘边框。
	tabs.add_theme_stylebox_override("panel", TownUiTheme.transparent_panel())
	$Backdrop.add_child(tabs)
	_build_tabs = tabs
	var rail := VBoxContainer.new()
	rail.name = "BuildTabRail"
	rail.set_anchors_preset(Control.PRESET_TOP_WIDE)
	# 5 × 19 高标签 + 4 × 4 间距 = 111，列高 112 比皮革区（104）上下各多 4px，
	# 仍远在木框边（约 20px）以内；换取更大的标签点击区和更宽松的纵向呼吸。
	rail.offset_top = 0.5
	rail.offset_bottom = -0.5
	rail.add_theme_constant_override("separation", BUILD_TAB_GAP)
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs.add_child(rail)
	for tab in [["基础", "base"], ["生产", "production"], ["存储", "storage"], ["贸易", "trade"], ["装饰", "decoration"]]:
		var button := Button.new()
		# Dynamic nodes need stable paths so saved editor layouts cannot bind an old
		# @Button@ instance ID to a different tab after a restart.
		button.name = "BuildTab_%s" % tab[1]
		button.custom_minimum_size = BUILD_TAB_SIZE
		button.size = BUILD_TAB_SIZE
		# meta 存英文 action，与 main 派发/回放所用标识一致，避免中英文双套契约。
		button.set_meta("build_category", tab[1])
		_add_build_tab_content(button, tab[0])
		_apply_build_tab_appearance(button, false)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(_on_build_tab_pressed.bind(tab[1], button))
		rail.add_child(button)
		if _selected_build_tab == null:
			_select_build_tab(button)


func _on_build_tab_pressed(action: String, button: Button) -> void:
	_select_build_tab(button)
	_dispatch_action(action)


func _select_build_tab(button: Button) -> void:
	if _selected_build_tab and is_instance_valid(_selected_build_tab):
		_apply_build_tab_appearance(_selected_build_tab, false)
	_selected_build_tab = button
	_apply_build_tab_appearance(button, true)


## Main owns category selection; this keeps visual state correct for every action source.
## meta 统一为英文 action；中文类目名做一层兼容映射，外部传入哪种都能命中。
const BUILD_CATEGORY_ALIASES := {
	"基础": "base", "生产": "production", "存储": "storage", "贸易": "trade", "装饰": "decoration",
}


func select_build_tab(category: String) -> void:
	if _build_tabs == null:
		return
	var action: String = BUILD_CATEGORY_ALIASES.get(category, category)
	var rail := _build_tabs.get_node("BuildTabRail") as VBoxContainer
	for child in rail.get_children():
		if child is Button and str(child.get_meta("build_category", "")) == action:
			_select_build_tab(child)
			return


func _apply_build_tab_appearance(button: Button, is_selected: bool) -> void:
	# 选中与未选中共用同一张木框背板，保证五个标签背板宽高完全一致；差异只体现在亮度与字色。
	var selected_style := _build_tab_style()
	button.add_theme_stylebox_override("normal", selected_style if is_selected else _build_tab_style())
	button.add_theme_stylebox_override("hover", selected_style)
	button.add_theme_stylebox_override("pressed", selected_style)
	button.add_theme_stylebox_override("focus", selected_style)
	button.modulate = Color.WHITE if is_selected else Color(0.68, 0.68, 0.68, 0.95)
	var label := button.get_node_or_null("Label") as Label
	if label:
		label.add_theme_color_override("font_color", TownUiTheme.TEXT_TITLE if is_selected else TownUiTheme.TEXT_PRIMARY)


## 分类标签背板：裁掉素材上下透明留白（区域 y 6..74），再按 19px 高度收敛九宫格边距，
## 背板呈现为细金框 + 羊皮纸填充的整条横幅，五条宽高一致。
func _build_tab_style() -> StyleBox:
	var texture := _load_ui_texture("panel_task_card_02.png")
	if not texture:
		return TownUiTheme.button_hover()
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.region_rect = Rect2(0.0, 6.0, 441.0, 69.0)
	# 左右 26px 贴角饰件实测宽度，避免角饰被划入拉伸区变形。
	style.texture_margin_left = 26
	style.texture_margin_top = 4
	style.texture_margin_right = 26
	style.texture_margin_bottom = 4
	style.content_margin_left = 6
	style.content_margin_top = 0
	style.content_margin_right = 6
	style.content_margin_bottom = 0
	return style


func _add_build_tab_content(button: Button, label_text: String) -> void:
	var label := Label.new()
	label.name = "Label"
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.text = label_text
	TownUiTheme.apply_label(label, BUILD_TAB_FONT_SIZE, TownUiTheme.TEXT_TITLE, HORIZONTAL_ALIGNMENT_CENTER)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(label)


func _add_inspection_panel() -> void:
	_inspection_panel = InspectionPanelScript.new()
	_inspection_panel.name = "InspectionPanel"
	_inspection_panel.action_requested.connect(func(action: String) -> void: _dispatch_action(action))
	_inspection_panel.production_selected.connect(func(production_id: String) -> void: _dispatch_action("detail_select_production", {"production_id": production_id}))
	add_child(_inspection_panel)


func _add_construction_info() -> void:
	_construction_info = PanelContainer.new()
	_construction_info.name = "ConstructionInfo"
	_construction_info.custom_minimum_size = Vector2(160.0, 0.0)
	_construction_info.mouse_filter = Control.MOUSE_FILTER_PASS
	_construction_info.z_index = 20
	_construction_info.visible = false
	_construction_info.add_theme_stylebox_override("panel", TownUiTheme.card_panel())
	add_child(_construction_info)
	
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 4)
	_construction_info.add_child(margin)
	
	_construction_info_content = VBoxContainer.new()
	_construction_info_content.mouse_filter = Control.MOUSE_FILTER_PASS
	_construction_info_content.add_theme_constant_override("separation", 1)
	margin.add_child(_construction_info_content)


func _finish_layout_root_setup() -> void:
	# Title starts inside TopBar for scene authoring; release it for independent F10 editing.
	_title_plaque.reparent(self, true)
	call_deferred("_capture_compact_layout_defaults")


func _capture_compact_layout_defaults() -> void:
	_center_layout_root_pivots()
	_apply_compact_root_defaults()
	_register_layout_roots()
	_decorate_build_palette()
	call_deferred("_finalize_bottom_panel_visuals")


func _finalize_bottom_panel_visuals() -> void:
	# Main's legacy scene state can restore the serialized TextureRect after HUD _ready.
	# Clear it last: the PanelContainer nine-slice remains the one full-width tray art.
	var tray_artwork := $Backdrop as TextureRect
	tray_artwork.texture = null
	tray_artwork.self_modulate = Color(1.0, 1.0, 1.0, 0.0)


func _center_layout_root_pivots() -> void:
	for root: Control in [_title_plaque, _top_resource_board, _minimap_surface, _auto_gather_button, _shortcut_button, _menu_surface, _inspection_panel, $HintPanel, $BottomPanel]:
		if root == null: continue
		# Preserve the authored rect while changing the scale origin used by the layout editor.
		var authored_position := root.global_position
		root.pivot_offset = root.size * 0.5
		root.pivot_offset_ratio = Vector2.ZERO
		root.global_position = authored_position


func _apply_compact_root_defaults() -> void:
	# Uniform root scales preserve native texture aspect and become the editor reset defaults.
	var viewport_size := get_viewport().get_visible_rect().size
	var layout_scale := _layout_scale()
	var safe_margin := HUD_BASE_SAFE_MARGIN * layout_scale
	_title_plaque.scale = Vector2.ONE * TITLE_DEFAULT_SCALE * layout_scale
	_set_root_rect_position(_title_plaque, Vector2(safe_margin, safe_margin))
	_top_resource_board.scale = Vector2.ONE * TOP_RESOURCE_DEFAULT_SCALE * layout_scale
	# === [自定义调整: 屏幕位置] ===
	# 决定了整个资源栏在屏幕右上角的停靠坐标。safe_margin 是屏幕安全边距。
	# 想往下移，可以把 y 轴的 safe_margin 改为 safe_margin + 20 诸如此类。
	_set_root_rect_position(_top_resource_board, Vector2(
		viewport_size.x - safe_margin - TownUiTheme.TOP_RESOURCE_SIZE.x * TOP_RESOURCE_DEFAULT_SCALE * layout_scale,
		safe_margin,
	))
	
	if _auto_gather_button:
		var auto_gather_width := TownUiTheme.SHORTCUT_SIZE.x * 1.5
		_auto_gather_button.scale = Vector2.ONE * layout_scale
		_set_root_rect_position(_auto_gather_button, Vector2(
			viewport_size.x - safe_margin - TownUiTheme.TOP_RESOURCE_SIZE.x * TOP_RESOURCE_DEFAULT_SCALE * layout_scale - auto_gather_width * layout_scale - TownUiTheme.GAP_MEDIUM * layout_scale,
			safe_margin + TownUiTheme.TOP_RESOURCE_SIZE.y * TOP_RESOURCE_DEFAULT_SCALE * layout_scale - TownUiTheme.SHORTCUT_SIZE.y * layout_scale,
		))

	_minimap_surface.scale = Vector2.ONE * MINIMAP_DEFAULT_SCALE * layout_scale
	_set_root_rect_position(_minimap_surface, Vector2(
		viewport_size.x - safe_margin - TownUiTheme.MINIMAP_SIZE.x * MINIMAP_DEFAULT_SCALE * layout_scale,
		safe_margin + TownUiTheme.TOP_RESOURCE_SIZE.y * TOP_RESOURCE_DEFAULT_SCALE * layout_scale + TownUiTheme.GAP_MEDIUM * layout_scale,
	))
	_shortcut_button.scale = Vector2.ONE * SHORTCUT_DEFAULT_SCALE * layout_scale
	_set_root_rect_position(_shortcut_button, Vector2(
		viewport_size.x - safe_margin - TownUiTheme.SHORTCUT_SIZE.x * SHORTCUT_DEFAULT_SCALE * layout_scale,
		_minimap_surface.get_global_rect().end.y + TownUiTheme.GAP_MEDIUM * layout_scale,
	))
	_menu_surface.scale = Vector2.ONE * SHORTCUT_DEFAULT_SCALE * layout_scale
	_set_root_rect_position(_menu_surface, Vector2(
		viewport_size.x - safe_margin - TownUiTheme.DETAIL_SIZE.x * SHORTCUT_DEFAULT_SCALE * layout_scale,
		_minimap_surface.get_global_rect().position.y,
	))
	_inspection_panel.scale = Vector2.ONE * INSPECTION_DEFAULT_SCALE * layout_scale
	_set_root_rect_position(_inspection_panel, Vector2(safe_margin, 216.0 * layout_scale))
	var inspection_rect := _inspection_panel.get_global_rect()
	_layout_bottom_panel()
	var hint_panel := $HintPanel as PanelContainer
	hint_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hint_panel.size = TownUiTheme.STATUS_PANEL_SIZE
	var hint_scale := inspection_rect.size.x / TownUiTheme.STATUS_PANEL_SIZE.x
	hint_panel.scale = Vector2.ONE * hint_scale
	var hint_height := TownUiTheme.STATUS_PANEL_SIZE.y * hint_scale
	_set_root_rect_position(hint_panel, Vector2(
		inspection_rect.position.x,
		($BottomPanel as Control).get_global_rect().position.y - TownUiTheme.GAP_MEDIUM * layout_scale - hint_height,
	))
	assert(is_equal_approx(hint_panel.get_global_rect().position.x, inspection_rect.position.x))
	assert(is_equal_approx(hint_panel.get_global_rect().end.x, inspection_rect.end.x))
	assert(hint_panel.get_global_rect().end.y <= ($BottomPanel as Control).get_global_rect().position.y)
	_refresh_compact_visibility()


func _set_root_rect_position(root: Control, desired_top_left: Vector2) -> void:
	root.global_position = desired_top_left
	root.global_position += desired_top_left - root.get_global_rect().position


func _layout_scale() -> float:
	var viewport_size := get_viewport().get_visible_rect().size
	return minf(viewport_size.x / HUD_BASELINE.x, viewport_size.y / HUD_BASELINE.y)


func _layout_bottom_panel() -> void:
	var bottom_panel := $BottomPanel as PanelContainer
	var viewport_size := get_viewport().get_visible_rect().size
	var layout_scale := _layout_scale()
	var safe_margin := HUD_BASE_SAFE_MARGIN * layout_scale
	# Keep the authored wood frame compact. Stretching it to the reference viewport
	# made the child card row push the left category rail outside narrow windows.
	var tray_size := BUILD_TRAY_SIZE
	var available_width := viewport_size.x - safe_margin * 2.0
	var tray_scale := minf(1.0, available_width / tray_size.x)
	bottom_panel.custom_minimum_size = tray_size
	bottom_panel.size = tray_size
	# 切换分类时 configure_build_card 触发容器重排，PanelContainer 会用瞬时内容高度覆盖 size，
	# 导致面板从 152 撑到 160、标签列上下位移。排序完成后强制恢复为托盘固定高度。
	call_deferred("_restore_bottom_panel_size", bottom_panel, tray_size)
	var visual_tray_size := bottom_panel.size * tray_scale
	bottom_panel.scale = Vector2.ONE * tray_scale
	_set_root_rect_position(bottom_panel, Vector2(
		safe_margin,
		viewport_size.y - safe_margin - visual_tray_size.y,
	))
	# Backdrop 是 CanvasLayer 子节点（脱离容器布局避免撑大面板），需手动对齐皮革区。
	_sync_backdrop_position(bottom_panel, tray_scale)


## 排序完成后恢复 BottomPanel 为托盘固定高度，避免内容瞬时撑大导致标签列位移。
func _restore_bottom_panel_size(bottom_panel: PanelContainer, tray_size: Vector2) -> void:
	if not is_instance_valid(bottom_panel):
		return
	bottom_panel.size = tray_size


## Backdrop 对齐 BottomPanel 的皮革区（内容区），保持标签列在托盘内的视觉位置。
func _sync_backdrop_position(bottom_panel: PanelContainer, tray_scale: float) -> void:
	var backdrop := $Backdrop as TextureRect
	if not backdrop:
		return
	var panel_rect := bottom_panel.get_global_rect()
	var inner_offset := Vector2(BUILD_TRAY_INNER.x, BUILD_TRAY_INNER.y) * tray_scale
	var inner_size := Vector2(
		BUILD_TRAY_SIZE.x - BUILD_TRAY_INNER.x - BUILD_TRAY_INNER.z,
		BUILD_TRAY_SIZE.y - BUILD_TRAY_INNER.y - BUILD_TRAY_INNER.w
	) * tray_scale
	backdrop.global_position = panel_rect.position + inner_offset
	backdrop.size = inner_size


func _register_layout_roots() -> void:
	_layout_editor.register_root("TitlePlaque", _title_plaque)
	_layout_editor.register_root("TopResourceBoard", _top_resource_board)
	_layout_editor.register_root("Minimap", _minimap_surface)
	_layout_editor.register_root("SettingsEntry", _shortcut_button)
	if _auto_gather_button:
		_layout_editor.register_root("AutoGatherToggle", _auto_gather_button)
	_layout_editor.register_root("ShortcutMenuOverlay", _menu_surface)
	_layout_editor.register_root("InspectionPanel", _inspection_panel)
	_layout_editor.register_root("HintPanel", $HintPanel)
	_layout_editor.register_root("BottomPanel", $BottomPanel)


func _refresh_compact_visibility() -> void:
	if not _top_resource_board or not _minimap_surface or not _shortcut_button:
		return
	var narrow := get_viewport().get_visible_rect().size.x <= 900.0
	_top_resource_board.visible = not narrow
	_minimap_surface.visible = not narrow and not _menu_surface.visible
	_shortcut_button.visible = not narrow
	_inspection_panel.visible = not narrow
	($HintPanel as Control).visible = not narrow


func show_inspection(snapshot: Dictionary) -> void:
	_inspection_panel.show_inspection(snapshot)


func clear_inspection() -> void:
	_inspection_panel.clear_inspection()


func _make_resource_icon(res_key: String) -> TextureRect:
	var icon := TextureRect.new()
	var config: Dictionary = RESOURCE_BAR_CONFIG.get(res_key, {})
	var icon_filename: String = str(config.get("icon", "resource-icon-%s.png" % res_key.replace("_", "-")))
	var res_name: String = str(config.get("name", res_key))
	
	var texture := _load_ui_texture(icon_filename)
	if texture == null:
		texture = load("res://assets/ui/processed/resource-icon-%s.png" % res_key.replace("_", "-")) as Texture2D
	
	icon.texture = texture
	icon.custom_minimum_size = Vector2(18.0, 18.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.tooltip_text = res_name
	icon.mouse_filter = Control.MOUSE_FILTER_PASS
	return icon


## 建造卡悬浮提示：自制面板替代系统 tooltip —— 系统版有默认延迟且只支持纯文本，
## 自制版 hover 即显、可排布资源 ICON，并锚定在卡片上方以避开自定义光标遮挡。
const BUILD_TOOLTIP_GAP := 8.0

func _add_build_card_tooltip() -> void:
	_build_card_tooltip = PanelContainer.new()
	_build_card_tooltip.name = "BuildCardTooltip"
	_build_card_tooltip.visible = false
	_build_card_tooltip.z_index = 30
	# 整块面板不响应鼠标，避免遮住卡片导致 hover 抖动。
	_build_card_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_card_tooltip.add_theme_stylebox_override("panel", TownUiTheme.card_panel())
	add_child(_build_card_tooltip)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 6)
	_build_card_tooltip.add_child(margin)
	_build_card_tooltip_content = VBoxContainer.new()
	_build_card_tooltip_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_build_card_tooltip_content)


## 展示建造卡提示：建筑名 + 建造材料（资源 ICON + 数量），定位于卡片正上方居中。
func show_build_card_tooltip(definition: Dictionary, anchor: Control) -> void:
	for child in _build_card_tooltip_content.get_children():
		child.free()
	var title := Label.new()
	title.text = str(definition.get("name", "建筑"))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TownUiTheme.apply_label(title, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_TITLE, HORIZONTAL_ALIGNMENT_LEFT)
	_build_card_tooltip_content.add_child(title)
	var cost_row := HBoxContainer.new()
	cost_row.add_theme_constant_override("separation", 4)
	cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_card_tooltip_content.add_child(cost_row)
	var cost_dict: Dictionary = definition.get("cost", {})
	if cost_dict.is_empty():
		var free_label := Label.new()
		free_label.text = "免费"
		free_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		TownUiTheme.apply_label(free_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
		cost_row.add_child(free_label)
	else:
		for res_key in cost_dict:
			var icon := _make_resource_icon(str(res_key))
			icon.custom_minimum_size = Vector2(22.0, 22.0)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cost_row.add_child(icon)
			var amount_label := Label.new()
			amount_label.text = str(int(cost_dict[res_key]))
			amount_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			TownUiTheme.apply_label(amount_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
			cost_row.add_child(amount_label)
	# 卡片与提示同属 HUD 画布层，get_global_rect 即画布坐标，可直接定位。
	_build_card_tooltip.reset_size()
	var tip_size := _build_card_tooltip.get_combined_minimum_size()
	var anchor_rect := anchor.get_global_rect()
	var viewport_size := get_viewport().get_visible_rect().size
	var pos := Vector2(
		anchor_rect.get_center().x - tip_size.x * 0.5,
		anchor_rect.position.y - tip_size.y - BUILD_TOOLTIP_GAP,
	)
	pos.x = clampf(pos.x, 4.0, viewport_size.x - tip_size.x - 4.0)
	pos.y = maxf(pos.y, 4.0)
	_build_card_tooltip.position = pos
	_build_card_tooltip.visible = true


func hide_build_card_tooltip() -> void:
	_build_card_tooltip.visible = false


## Construction state is projected by main; this board never participates in input hit testing.
func show_construction_info(definition: Dictionary, footprint: Vector2i, _is_valid: bool, preview_top_screen: Vector2) -> void:
	for child in _construction_info_content.get_children():
		child.free()
		
	var building_name: String = str(definition.get("name", "建筑"))
	var line_count := 0
	
	# 1. 标题 (名称) - 居左定格
	var title := Label.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.text = building_name
	TownUiTheme.apply_label(title, TownUiTheme.FONT_TITLE, TownUiTheme.TEXT_TITLE, HORIZONTAL_ALIGNMENT_LEFT)
	_construction_info_content.add_child(title)
	line_count += 1
	
	# 2. 建造材料与占地 - 居左，字号加大 (FONT_BODY)，去掉占地单位 m
	var cost_row := HBoxContainer.new()
	cost_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	cost_row.mouse_filter = Control.MOUSE_FILTER_PASS
	var cost_label := Label.new()
	cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_label.text = "建造材料 "
	TownUiTheme.apply_label(cost_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
	cost_row.add_child(cost_label)
	
	var cost_dict: Dictionary = definition.get("cost", {})
	if cost_dict.is_empty():
		cost_dict = definition.get("build_cost", {})
	if cost_dict.is_empty():
		var free_label := Label.new()
		free_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		free_label.text = "免费 "
		TownUiTheme.apply_label(free_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
		cost_row.add_child(free_label)
	else:
		for res_key in cost_dict:
			var amount: int = int(cost_dict[res_key])
			cost_row.add_child(_make_resource_icon(str(res_key)))
			var val_label := Label.new()
			val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			val_label.text = " %d  " % amount
			TownUiTheme.apply_label(val_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
			cost_row.add_child(val_label)
			
	var fp_label := Label.new()
	fp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fp_label.text = "· 占地 %d×%d" % [footprint.x, footprint.y]
	TownUiTheme.apply_label(fp_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
	cost_row.add_child(fp_label)
	_construction_info_content.add_child(cost_row)
	line_count += 1
	
	# 3. 消耗 (Upkeep) - 居左
	var upkeep_dict: Dictionary = definition.get("upkeep_per_second", {})
	var in_row := HBoxContainer.new()
	in_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	in_row.mouse_filter = Control.MOUSE_FILTER_PASS
	var in_label := Label.new()
	in_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	in_label.text = "消耗 "
	TownUiTheme.apply_label(in_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
	in_row.add_child(in_label)
	if upkeep_dict.is_empty():
		var none_label := Label.new()
		none_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		none_label.text = "无"
		TownUiTheme.apply_label(none_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
		in_row.add_child(none_label)
	else:
		for res_key in upkeep_dict:
			var rate: int = int(upkeep_dict[res_key])
			in_row.add_child(_make_resource_icon(str(res_key)))
			var val_label := Label.new()
			val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			val_label.text = " %d/s  " % rate
			TownUiTheme.apply_label(val_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
			in_row.add_child(val_label)
	_construction_info_content.add_child(in_row)
	line_count += 1
	
	# 4. 产出 (Output) - 居左
	var output_dict: Dictionary = definition.get("output_per_second", {})
	var out_row := HBoxContainer.new()
	out_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	out_row.mouse_filter = Control.MOUSE_FILTER_PASS
	var out_label := Label.new()
	out_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out_label.text = "产出 "
	TownUiTheme.apply_label(out_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
	out_row.add_child(out_label)
	if output_dict.is_empty():
		var none_label := Label.new()
		none_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		none_label.text = "无"
		TownUiTheme.apply_label(none_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
		out_row.add_child(none_label)
	else:
		for res_key in output_dict:
			var rate: int = int(output_dict[res_key])
			out_row.add_child(_make_resource_icon(str(res_key)))
			var val_label := Label.new()
			val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			val_label.text = " %d/s  " % rate
			TownUiTheme.apply_label(val_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
			out_row.add_child(val_label)
	_construction_info_content.add_child(out_row)
	line_count += 1

	# 5. 存储 / 功能 (Storage & Housing) - 居左
	var func_row := HBoxContainer.new()
	func_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	func_row.mouse_filter = Control.MOUSE_FILTER_PASS
	
	var housing: int = int(definition.get("housing_per_level", definition.get("housing_capacity", 0)))
	var storage: int = int(definition.get("storage_capacity", 0))
	var has_func := false
	
	if housing > 0:
		has_func = true
		var h_label := Label.new()
		h_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h_label.text = "功能 工人上限 "
		TownUiTheme.apply_label(h_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
		func_row.add_child(h_label)
		func_row.add_child(_make_resource_icon("residents"))
		var val_label := Label.new()
		val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		val_label.text = " +%d  " % housing
		TownUiTheme.apply_label(val_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
		func_row.add_child(val_label)
		
	if storage > 0:
		has_func = true
		var s_label := Label.new()
		s_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s_label.text = "存储 %d单位" % storage
		TownUiTheme.apply_label(s_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
		func_row.add_child(s_label)

	if has_func:
		_construction_info_content.add_child(func_row)
		line_count += 1
	
	# 动态高度公式：ax + b (a=23.0px 每行, b=10.0px 上下边距)
	var dyn_height := float(line_count) * 23.0 + 10.0
	_construction_info.custom_minimum_size = Vector2(160.0, dyn_height)
	_construction_info.size = Vector2(160.0, dyn_height)
	_construction_info.reset_size()
	
	_construction_info.visible = true
	var info_size := _construction_info.size
	var viewport_size := get_viewport().get_visible_rect().size
	_construction_info.position = Vector2(
		clampf(preview_top_screen.x - info_size.x * 0.5, 0.0, viewport_size.x - info_size.x),
		maxf(0.0, preview_top_screen.y - CONSTRUCTION_HINT_GAP - info_size.y),
	)


func hide_construction_info() -> void:
	_construction_info.visible = false


## Preserve the gameplay callback while using the fixed hint surface as the concise activity readout.
func append_log(text: String) -> void:
	$HintPanel/Hint.text = text


func is_pointer_over_ui(screen_position: Vector2) -> bool:
	for child in get_children():
		if child is Control and _control_contains_pointer(child, screen_position):
			return true
	return false


func _control_contains_pointer(control: Control, screen_position: Vector2) -> bool:
	if not control.visible:
		return false
	if control.mouse_filter != Control.MOUSE_FILTER_IGNORE and control.get_global_rect().has_point(screen_position):
		return true
	for child in control.get_children():
		if child is Control and _control_contains_pointer(child, screen_position):
			return true
	return false


func _decorate_build_palette() -> void:
	var item_bar := get_node(ITEM_BAR_PATH) as HBoxContainer
	item_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	# The Backdrop also owns the raised category rail, so palette cards need their own
	# explicit canvas layer above the tray artwork at the compact viewport size.
	item_bar.z_index = 1
	item_bar.add_theme_constant_override("separation", int(BUILD_CARD_GAP))
	for button in item_bar.get_children():
		if button is Button:
			configure_build_card(button)
	# main.gd finishes creating its catalog after HUD _ready; run once more after its
	# fixed-card pass so card geometry stays inside the construction frame.
	call_deferred("_fit_construction_cards")


func _fit_construction_cards() -> void:
	_fit_construction_cards_now()
	# main.gd also has one deferred palette lock; this final pass intentionally follows it.
	call_deferred("_fit_construction_cards_now")


func _queue_construction_card_fit(_child: Node) -> void:
	call_deferred("_fit_construction_cards_now")


func _fit_construction_cards_now() -> void:
	var item_bar := get_node(ITEM_BAR_PATH) as HBoxContainer
	for button in item_bar.get_children():
		if button is Button:
			configure_build_card(button)
			button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bottom_panel := $BottomPanel as PanelContainer
	_layout_bottom_panel()
	# configure_build_card 触发的 PanelContainer 排序会在后续帧覆盖 size 和位置，
	# 需持续恢复托盘固定高度与位置直到排序稳定。
	var viewport_size := get_viewport().get_visible_rect().size
	var safe_margin := HUD_BASE_SAFE_MARGIN * _layout_scale()
	for _i in 3:
		await get_tree().process_frame
		if is_instance_valid(bottom_panel):
			bottom_panel.size = BUILD_TRAY_SIZE
			_set_root_rect_position(bottom_panel, Vector2(
				safe_margin,
				viewport_size.y - safe_margin - BUILD_TRAY_SIZE.y,
			))
	if not _construction_geometry_ready:
		_construction_geometry_ready = true
		# The editor took its first default snapshot before main populated cards. Re-register
		# once so Reset returns to the completed construction module rather than its expanded
		# pre-layout rectangle; a saved user transform is then reapplied by the editor.
		_layout_editor.unregister_root("BottomPanel")
		_layout_editor.register_root("BottomPanel", bottom_panel)


## Cards share the existing selection and placement signals; only their visual order changes here.
func configure_build_card(button: Button) -> void:
	button.custom_minimum_size = BUILD_CARD_SIZE
	button.clip_contents = false
	button.z_index = 1
	var empty_style := StyleBoxEmpty.new()
	button.add_theme_stylebox_override("normal", empty_style)
	button.add_theme_stylebox_override("hover", empty_style)
	button.add_theme_stylebox_override("pressed", empty_style)
	button.add_theme_stylebox_override("focus", empty_style)
	button.add_theme_stylebox_override("disabled", empty_style)
	var frame := button.get_node_or_null("Frame") as PanelContainer
	if frame == null:
		frame = PanelContainer.new()
		frame.name = "Frame"
		frame.set_anchors_preset(Control.PRESET_FULL_RECT)
		frame.z_index = 1
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(frame)
		button.move_child(frame, 0)
		for child in button.get_children():
			if child is MarginContainer:
				child.reparent(frame)
				break
	frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if frame.get_child_count() > 0:
		var content := frame.get_child(0) as MarginContainer
		if content != null:
			content.add_theme_constant_override("margin_left", 0)
			content.add_theme_constant_override("margin_top", 0)
			content.add_theme_constant_override("margin_right", 0)
			content.add_theme_constant_override("margin_bottom", 0)
			if content.get_child_count() > 0:
				var first_child := content.get_child(0)
				if first_child is CenterContainer:
					for image in first_child.get_children():
						if image is TextureRect:
							image.custom_minimum_size = Vector2(120.0, 108.0)
							image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				elif first_child is VBoxContainer:
					first_child.add_theme_constant_override("separation", 0)
					for stack_child in first_child.get_children():
						if stack_child is Label:
							stack_child.visible = false
						elif stack_child is CenterContainer:
							for image in stack_child.get_children():
								if image is TextureRect:
									image.custom_minimum_size = Vector2(120.0, 108.0)
									image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED


func _native_surface(surface_name: String, file_name: String, source_size: Vector2, insets: Vector4i) -> Control:
	var surface := Control.new()
	surface.name = surface_name
	surface.custom_minimum_size = source_size
	surface.clip_contents = true
	surface.mouse_filter = Control.MOUSE_FILTER_STOP
	var artwork := TextureRect.new()
	artwork.name = "Artwork"
	artwork.texture = _load_ui_texture(file_name)
	artwork.set_anchors_preset(Control.PRESET_FULL_RECT)
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.add_child(artwork)
	var content := MarginContainer.new()
	content.name = "Content"
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.clip_contents = true
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("margin_left", insets.x)
	content.add_theme_constant_override("margin_top", insets.y)
	content.add_theme_constant_override("margin_right", insets.z)
	content.add_theme_constant_override("margin_bottom", insets.w)
	surface.add_child(content)
	return surface


func _ninepatch_surface(surface_name: String, file_name: String, source_size: Vector2, margins: Vector4i, insets: Vector4i) -> Control:
	var surface := Control.new()
	surface.name = surface_name
	surface.custom_minimum_size = source_size
	surface.clip_contents = true
	surface.mouse_filter = Control.MOUSE_FILTER_STOP
	var artwork := NinePatchRect.new()
	artwork.name = "Artwork"
	artwork.texture = _load_ui_texture(file_name)
	artwork.patch_margin_left = margins.x
	artwork.patch_margin_top = margins.y
	artwork.patch_margin_right = margins.z
	artwork.patch_margin_bottom = margins.w
	artwork.set_anchors_preset(Control.PRESET_FULL_RECT)
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.add_child(artwork)
	var content := MarginContainer.new()
	content.name = "Content"
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.clip_contents = true
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("margin_left", insets.x)
	content.add_theme_constant_override("margin_top", insets.y)
	content.add_theme_constant_override("margin_right", insets.z)
	content.add_theme_constant_override("margin_bottom", insets.w)
	surface.add_child(content)
	return surface


func _native_texture_style(file_name: String, fallback: StyleBoxFlat) -> StyleBox:
	var texture := _load_ui_texture(file_name)
	if not texture:
		return fallback
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.texture_margin_left = 12
	style.texture_margin_top = 12
	style.texture_margin_right = 12
	style.texture_margin_bottom = 12
	style.content_margin_left = 10
	style.content_margin_top = 6
	style.content_margin_right = 10
	style.content_margin_bottom = 6
	return style


func _native_build_tray_style() -> StyleBox:
	var texture := _load_ui_texture("panel_build_tray_hd.png")
	if not texture:
		return TownUiTheme.bottom_panel()
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.texture_margin_left = 38
	style.texture_margin_top = 20
	style.texture_margin_right = 38
	style.texture_margin_bottom = 20
	# 内容区对齐素材内框（深色皮革区），子级布局天然落在木框以内。
	style.content_margin_left = BUILD_TRAY_INNER.x
	style.content_margin_top = BUILD_TRAY_INNER.y
	style.content_margin_right = BUILD_TRAY_INNER.z
	style.content_margin_bottom = BUILD_TRAY_INNER.w
	return style


## 卡片木框：素材 441×87 横幅（5:1）渲染到 104×96 近方形，左右各 26px 是角饰件。
## 九切片边距对齐角饰宽度，角饰保持原生比例不参与拉伸，只拉伸中部羊皮纸区。
func _build_card_frame_style() -> StyleBox:
	return StyleBoxEmpty.new()


func _apply_native_button_art(button: Button, file_name: String, source_size: Vector2) -> void:
	button.custom_minimum_size = source_size
	button.clip_contents = true
	TownUiTheme.apply_text_style(button, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
	button.add_theme_stylebox_override("normal", _native_texture_style(file_name, TownUiTheme.button_normal()))
	button.add_theme_stylebox_override("hover", _native_texture_style(file_name, TownUiTheme.button_hover()))
	button.add_theme_stylebox_override("pressed", TownUiTheme.button_pressed())
	button.add_theme_stylebox_override("focus", TownUiTheme.button_hover())
	_attach_press_feedback(button)


func _attach_press_feedback(button: Button) -> void:
	if button.has_meta("press_feedback_ready"):
		return
	button.set_meta("press_feedback_ready", true)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.button_down.connect(func() -> void: _set_button_pressed(button, true))
	button.button_up.connect(func() -> void: _set_button_pressed(button, false))
	button.mouse_exited.connect(func() -> void: _set_button_pressed(button, false))


func _set_button_pressed(button: Button, is_pressed: bool) -> void:
	# Fixed atlas geometry must not move or resize during feedback.
	button.modulate = Color(0.72, 0.72, 0.68, 1.0) if is_pressed else Color.WHITE


func _resource_icon(resource: String) -> Texture2D:
	return _load_ui_texture(RESOURCE_BAR_CONFIG[resource]["icon"])


func _resource_icon_frame() -> Texture2D:
	return _load_ui_texture(RESOURCE_ICON_FRAME)


func _load_ui_texture(file_name: String) -> Texture2D:
	var path := "%s/%s" % [UI_ASSET_ROOT, file_name]
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _dispatch_action(action: String, payload = null) -> void:
	var root := get_parent()
	if root and root.has_method("handle_ui_action"):
		root.call("handle_ui_action", action, payload if payload is Dictionary else {})
	else:
		$HintPanel/Hint.text = "已执行：%s" % action

func _add_warehouse_board() -> void:
	_warehouse_surface = _native_surface("WarehouseOverlay", "panel_detail.png", Vector2(600, 500), Vector4i(18, 28, 18, 22))
	_warehouse_surface.set_anchors_preset(Control.PRESET_CENTER)
	_warehouse_surface.visible = false
	
	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	var margin := 20
	vbox.offset_left = margin
	vbox.offset_top = margin
	vbox.offset_right = -margin
	vbox.offset_bottom = -margin
	_warehouse_surface.get_node("Content").add_child(vbox)
	
	var title := Label.new()
	title.text = "仓 库"
	TownUiTheme.apply_label(title, TownUiTheme.FONT_TITLE, TownUiTheme.TEXT_TITLE, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(title)
	
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	
	_warehouse_content = VBoxContainer.new()
	_warehouse_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_warehouse_content)
	
	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(100, 40)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	TownUiTheme.apply_button_theme(close_btn)
	close_btn.pressed.connect(hide_warehouse)
	vbox.add_child(close_btn)
	add_child(_warehouse_surface)

func show_warehouse(data: Dictionary) -> void:
	for child in _warehouse_content.get_children():
		child.queue_free()
	
	_add_warehouse_group("全局资源", data.get("global", {}))
	_add_warehouse_group("角色背包", data.get("character", {}))
	
	var buildings: Dictionary = data.get("buildings", {})
	var b_names = buildings.keys()
	b_names.sort()
	for b_name in b_names:
		_add_warehouse_group("%s存储" % b_name, buildings[b_name])
		
	_warehouse_surface.visible = true
	if _menu_surface and _menu_surface.visible:
		_toggle_menu()

func _add_warehouse_group(group_name: String, items: Dictionary) -> void:
	var total := 0
	for amt in items.values():
		total += int(amt)
	if total <= 0:
		return
		
	var header := Label.new()
	header.text = "【%s】" % group_name
	TownUiTheme.apply_label(header, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_ACCENT)
	_warehouse_content.add_child(header)
	
	var text := ""
	for res_key in items:
		var amount: int = items[res_key]
		if amount > 0:
			text += "%s: %d  " % [EconomyClass.RESOURCE_NAMES.get(res_key, res_key), amount]
	
	var content_label := Label.new()
	content_label.text = text
	content_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	TownUiTheme.apply_label(content_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
	_warehouse_content.add_child(content_label)
	
	var sep := HSeparator.new()
	_warehouse_content.add_child(sep)

func hide_warehouse() -> void:
	if _warehouse_surface:
		_warehouse_surface.visible = false
