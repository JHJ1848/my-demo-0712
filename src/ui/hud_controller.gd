extends CanvasLayer

signal town_map_visibility_changed(open: bool)

## HUD geometry uses a 1980 × 1080 reference canvas and uniform root scaling.

const UI_ASSET_ROOT := "res://assets/ui/processed"
const ResourceValueBarScript = preload("res://src/ui/resource_value_bar.gd")
const MinimapControlScript = preload("res://src/ui/minimap_control.gd")
const WaterworksMenu = preload("res://src/ui/waterworks_menu.gd")
const InspectionPanelScript = preload("res://src/ui/inspection_panel.gd")
const UiLayoutEditorScript = preload("res://src/ui/ui_layout_editor.gd")
const SpeedBar = preload("res://src/ui/simulation_speed_bar.gd")
const MusicPlayerPanelScript = preload("res://src/ui/music_player_panel.gd")
const WorkerMonitorPanelScript = preload("res://src/ui/worker_monitor_panel.gd")
const GameOptionsPanelScript = preload("res://src/ui/game_options_panel.gd")
const SettingsOverlayScript = preload("res://src/ui/settings_overlay.gd")
const SaveSlotsPanelScript = preload("res://src/ui/save_slots_panel.gd")
const PanelAssets = preload("res://src/ui/panel_assets.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const TooltipPlacement = preload("res://src/ui/tooltip_placement.gd")
const MousePointerManagerClass = preload("res://src/ui/mouse_pointer_manager.gd")

# 核心资源在前，其余按原库存顺序后接新增货物。
const CORE_RESOURCE_ORDER := ["residents", "food", "water", "gold"]
const SECONDARY_RESOURCE_ORDER := ["wood", "stone", "plank", "coal", "crop", "iron_ore", "copper_ore", "iron_ingot", "copper_ingot",
	"meat", "wool", "leather", "crafts"]
const RESOURCE_BAR_ORDER := CORE_RESOURCE_ORDER + SECONDARY_RESOURCE_ORDER
const RESOURCE_ICON_FRAME := "resource-icon-frame.png"
const HUD_BASELINE := Vector2(1980.0, 1080.0)
const HUD_BASE_SAFE_MARGIN := 24.0
const RESOURCE_PANEL_ID := "ui.panel-kit-v2.resources"
const MINIMAP_PANEL_ID := "ui.panel-kit-v2.minimap"
const MESSAGES_PANEL_ID := "ui.panel-kit-v2.messages"
const TRAY_PANEL_ID := "ui.panel-kit-v2.build-tray"
const MUSIC_PANEL_ID := "ui.panel-kit-v2.music"
const DIALOG_PANEL_ID := "ui.panel-kit-v2.dialog"
# 四个建筑分类保留原热键和节点路径。纵轨最下方的 26px 留给独立的水利入口。
const BUILD_TABS := {"基础": "base", "生产": "production", "存储": "storage", "贸易": "trade"}
const BUILD_TAB_SIZE := Vector2(114.0, 24.0)
const BUILD_TAB_ICON_SIZE := Vector2(24.0, 24.0)
const BUILD_TAB_GAP := 2
const BUILD_RAIL_SIZE := Vector2(114.0, 128.0)
const BUILD_CARD_SIZE := Vector2(120.0, 108.0)
const BUILD_RAIL_INSET := 16.0
const BUILD_RAIL_CARD_GAP := 16.0
const BUILD_CARD_GAP := 12.0
# 分类标签保持与托盘图标同一视觉层级。
const BUILD_TAB_FONT_SIZE := 16
const CONSTRUCTION_HINT_GAP := 12.0
const TITLE_DEFAULT_SCALE := 1.27
# === [自定义调整: 整体缩放] ===
# 修改此值可以等比例放大/缩小整个资源栏（包含背景和里面的所有文字图标）
const TOP_RESOURCE_DEFAULT_SCALE := 1.0
const MINIMAP_DEFAULT_SCALE := 0.87
const SHORTCUT_DEFAULT_SCALE := 0.93
const MONITOR_DEFAULT_SCALE := 0.9
const RESOURCE_CORE_FONT_SIZE := 18
const RESOURCE_SECONDARY_FONT_SIZE := 17
const RESOURCE_CORE_ICON_SIZE := Vector2(40.0, 40.0)
const RESOURCE_SECONDARY_ICON_SIZE := Vector2(36.0, 36.0)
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
	"plank": {"name": "木板", "icon": "resource-icon-plank.png"},
	"meat": {"name": "肉类", "icon": "resource-icon-meat.png"},
	"wool": {"name": "羊毛", "icon": "resource-icon-wool.png"},
	"leather": {"name": "皮革", "icon": "resource-icon-leather.png"},
	"crafts": {"name": "手工品", "icon": "resource-icon-crafts.png"},
	"residents": {"name": "居民", "icon": "resource-icon-residents.png"},
}

var _minimap: MinimapControl
var _townMapLayer: CanvasLayer
var _townMapBoard: PanelContainer
var _inspection_panel: InspectionPanel
var _resource_bars: Dictionary = {}
var _build_cost_highlight: Dictionary = {}
var _upgrade_cost_highlight: Dictionary = {}
var _menu_surface: SettingsOverlayScript
var _minimap_surface: Control
var _shortcut_button: Button
var _music_player: MusicPlayerPanelScript
var _music_player_fits := false
var _monitor_surface: Control
var _worker_monitor: WorkerMonitorPanelScript
var _save_slots_panel: SaveSlotsPanelScript
var _game_options_panel: GameOptionsPanelScript
var _settings_are_compact := false
var _title_plaque: PanelContainer
var _town_title: Label
var _town_progress: PanelContainer
var _town_level: Label
var _town_exp_text: Label
var _town_exp: ProgressBar
var _top_resource_board: Control
var _layout_editor
var _construction_info: PanelContainer
var _construction_info_content: VBoxContainer
var _construction_info_requested := false
var _build_card_tooltip: PanelContainer
var _tooltip_title: Label
var _tooltip_cost_row: HBoxContainer
var _build_tooltip_anchor: Control
var _build_tabs: Control
var _selected_build_tab: Button
var _waterTab: Button
var _waterMenu: WaterworksMenu
var _build_tray_size: Vector2
var _build_tray_insets: Vector4i
var _build_tray_inner_size: Vector2
var _compact_build_art := false
var _construction_fit_frames_remaining := 0
var _economy
var _worker_manager
var _registry
var _log_scroll: ScrollContainer
var _log_list: VBoxContainer
var _hint_status: Label
var _last_hint_text: String = ""
var _last_construction_info_signature: String = ""


func _ready() -> void:
	# Mount first so F10 is handled before normal HUD controls receive editor input.
	_layout_editor = UiLayoutEditorScript.new()
	_layout_editor.name = "UiLayoutEditor"
	add_child(_layout_editor)
	_compose_fixed_shell()
	_add_resource_strip()
	_add_minimap()
	_add_music_player()
	_game_options_panel = GameOptionsPanelScript.new()
	_game_options_panel.name = "GameOptionsPanel"
	_game_options_panel.hide()
	add_child(_game_options_panel)
	_add_worker_monitor()
	_add_save_slots_panel()
	_add_shortcut_menu()
	_add_build_tabs()
	_add_inspection_panel()
	_add_construction_info()
	_add_build_card_tooltip()
	call_deferred("_finish_layout_root_setup")
	call_deferred("_setup_item_bar_scroller_wrapper")
	get_viewport().size_changed.connect(_refresh_thumbnail_tiers, CONNECT_DEFERRED)
	($BottomPanel as Control).item_rect_changed.connect(_on_tray_rect_changed, CONNECT_DEFERRED)


func _process(_delta: float) -> void:
	_inspection_panel.set_layout_editing(_layout_editor.is_editing_mode())
	if _waterMenu.visible:
		if _layout_editor.is_editing_mode() or not $BottomPanel.visible:
			_closeWaterworks()
		else:
			var status: Dictionary = get_parent().waterwork_status()
			if status.kind.is_empty():
				_closeWaterworks(false)
			else:
				_waterMenu.display(status)
	_update_hover_tooltip()
	if _minimap:
		var camera := get_parent().get_node_or_null("Camera2D") as Camera2D
		if camera:
			_minimap.set_camera_world_position(camera.global_position)
			_minimap.set_camera_zoom(camera.zoom)
			_minimap.set_viewport_world_base_size(get_viewport().get_visible_rect().size)
	
	# 监听外部直接向 hint_label.text 赋值并智能转存入滚动历史（过滤高频瞬态模式提示）
	if has_node("HintPanel/Hint"):
		var cur_hint: String = $HintPanel/Hint.text
		if cur_hint != _last_hint_text:
			_last_hint_text = cur_hint
			_hint_status.text = cur_hint
			if not cur_hint.is_empty() and not cur_hint.begins_with("浏览模式") and not cur_hint.begins_with("建造模式") and not cur_hint.begins_with("拖动工人") and not cur_hint.begins_with("正在载入"):
				_append_log_item(cur_hint)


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
	title.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	title.add_theme_stylebox_override("panel", TownUiTheme.surface("title", 34, 6))
	_town_title = $TopBar/TitlePlaque/Margin/Title as Label
	TownUiTheme.apply_label(_town_title, TownUiTheme.FONT_TITLE, TownUiTheme.TEXT_TITLE, HORIZONTAL_ALIGNMENT_CENTER)
	_town_title.clip_text = true
	_add_town_progress()

	var resource_surface := _panel_surface("TopResourceBoard", RESOURCE_PANEL_ID)
	_top_resource_board = resource_surface
	resource_surface.custom_minimum_size = TownUiTheme.TOP_RESOURCE_SIZE
	resource_surface.size = TownUiTheme.TOP_RESOURCE_SIZE
	add_child(resource_surface)
	resource_surface.set_meta("content", resource_surface.get_node("Content"))
	$TopBar/GridStatus.visible = false

	var hint_panel := $HintPanel as PanelContainer
	hint_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hint_panel.custom_minimum_size = TownUiTheme.HINT_PANEL_SIZE
	hint_panel.size = TownUiTheme.HINT_PANEL_SIZE
	hint_panel.clip_contents = true
	hint_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	hint_panel.mouse_force_pass_scroll_events = false
	_apply_fixed_panel(hint_panel, MESSAGES_PANEL_ID)

	# 主场景仍写入原 Hint 节点。可见状态行只参与下方 VBox 的分配。
	$HintPanel/Hint.hide()
	var hint_vbox := VBoxContainer.new()
	hint_vbox.name = "HintContent"
	hint_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_vbox.add_theme_constant_override("separation", TownUiTheme.GAP_SMALL)
	hint_panel.add_child(hint_vbox)

	var header_title := Label.new()
	header_title.name = "HistoryHeader"
	header_title.text = "消息记录"
	header_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TownUiTheme.apply_paper_label(header_title, TownUiTheme.FONT_BODY, TownUiTheme.PAPER_INK)
	hint_vbox.add_child(header_title)

	_log_scroll = ScrollContainer.new()
	_log_scroll.name = "LogScroll"
	_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_log_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_log_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_log_scroll.mouse_force_pass_scroll_events = false
	TownUiTheme.apply_scroll_theme(_log_scroll)
	hint_vbox.add_child(_log_scroll)
	
	_log_list = VBoxContainer.new()
	_log_list.name = "LogList"
	_log_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log_list.add_theme_constant_override("separation", 2)
	_log_scroll.add_child(_log_list)
	
	_hint_status = Label.new()
	_hint_status.name = "StatusLabel"
	_hint_status.clip_text = true
	_hint_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hint_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TownUiTheme.apply_paper_label(_hint_status, TownUiTheme.FONT_SMALL, TownUiTheme.PAPER_MUTED)
	hint_vbox.add_child(_hint_status)

	append_log("欢迎来到开拓者小镇，消息记录已就绪")

	var bottom_panel := $BottomPanel as PanelContainer
	_build_tray_size = PanelAssets.size(TRAY_PANEL_ID)
	_build_tray_insets = PanelAssets.insets(TRAY_PANEL_ID)
	_build_tray_inner_size = _build_tray_size - Vector2(
		_build_tray_insets.x + _build_tray_insets.z, _build_tray_insets.y + _build_tray_insets.w)
	bottom_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom_panel.offset_left = -_build_tray_size.x * 0.5
	bottom_panel.offset_top = -_build_tray_size.y - TownUiTheme.SAFE_MARGIN
	bottom_panel.offset_right = _build_tray_size.x * 0.5
	bottom_panel.offset_bottom = -TownUiTheme.SAFE_MARGIN
	bottom_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_fixed_panel(bottom_panel, TRAY_PANEL_ID)
	var tray_artwork := $BottomPanel/Backdrop as TextureRect
	# BottomPanel draws the frame. Backdrop only owns the independently positioned tabs.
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
	# 卡片在安全区垂直居中，左边为分类列预留点击空间。
	var card_inset_y := int((_build_tray_inner_size.y - BUILD_CARD_SIZE.y) * 0.5)
	tray_content.add_theme_constant_override("margin_left", int(BUILD_RAIL_INSET + BUILD_RAIL_SIZE.x + BUILD_RAIL_CARD_GAP))
	tray_content.add_theme_constant_override("margin_top", card_inset_y)
	tray_content.add_theme_constant_override("margin_right", 12)
	tray_content.add_theme_constant_override("margin_bottom", card_inset_y)
	# 卡片行包一层隐藏滚动条的 ScrollContainer：超出托盘宽度的卡片横向滚动而非溢出。
	var item_bar := $BottomPanel/Margin/Content/ItemBar as HBoxContainer
	var scroller := ScrollContainer.new()
	scroller.name = "ItemBarScroller"
	# 使用 SHOW_NEVER 防止出现滚动条时增加容器最小高度，从而彻底解决面板来回切换时的上下位移问题，同时保留鼠标拖拽/滚轮的滑动功能。
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroller.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# 空分类只显示占位文字，滚动窗口仍保留完整的卡片行高。
	scroller.custom_minimum_size.y = BUILD_CARD_SIZE.y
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


func _get_item_bar() -> HBoxContainer:
	var bar := get_node_or_null("BottomPanel/Margin/Content/ItemBarScroller/ItemBar") as HBoxContainer
	if bar == null:
		bar = get_node_or_null("BottomPanel/Margin/Content/ItemBarScrollerWrapper/ItemBarScroller/ItemBar") as HBoxContainer
	if bar == null:
		bar = find_child("ItemBar", true, false) as HBoxContainer
	return bar


## 主场景绑定 ItemBar 后保留现有 Wrapper 路径，由容器传递最小尺寸并分配滚动窗口。
func _setup_item_bar_scroller_wrapper() -> void:
	var scroller := get_node_or_null("BottomPanel/Margin/Content/ItemBarScroller") as ScrollContainer
	if scroller == null or scroller.get_parent() == null:
		return
	var tray_content := $BottomPanel/Margin/Content as MarginContainer
	if tray_content.has_node("ItemBarScrollerWrapper"):
		return
	var wrapper := MarginContainer.new()
	wrapper.name = "ItemBarScrollerWrapper"
	wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrapper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var old_idx := scroller.get_index()
	tray_content.add_child(wrapper)
	tray_content.move_child(wrapper, old_idx)
	# 使用容器分配的局部位置，避免重挂时沿用旧的全局坐标。
	scroller.reparent(wrapper, false)


func _add_resource_strip() -> void:
	var surface := _top_resource_board
	var content := surface.get_node("Content") as MarginContainer
	var strip := GridContainer.new()
	strip.name = "ResourceStrip"
	strip.columns = TownUiTheme.TOP_RESOURCE_COLUMNS
	strip.add_theme_constant_override("h_separation", 4)
	strip.add_theme_constant_override("v_separation", 4)
	strip.draw.connect(_draw_resource_dividers.bind(strip))
	strip.sort_children.connect(strip.queue_redraw)
	content.add_child(strip)
	for resource in RESOURCE_BAR_ORDER:
		var value_bar := ResourceValueBarScript.new()
		value_bar.name = "%sValue" % resource.capitalize()
		value_bar.clip_contents = true
		value_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var is_core := CORE_RESOURCE_ORDER.has(resource)
		value_bar.custom_minimum_size = Vector2(93.0, 46.0)
		value_bar.icon_size = RESOURCE_CORE_ICON_SIZE if is_core else RESOURCE_SECONDARY_ICON_SIZE
		value_bar.set_resource(RESOURCE_BAR_CONFIG[resource]["name"], "0", _resource_icon(resource), "", null)
		value_bar.set_font_size(RESOURCE_CORE_FONT_SIZE if is_core else RESOURCE_SECONDARY_FONT_SIZE)
		_resource_bars[resource] = value_bar
		strip.add_child(value_bar)


## Draw only shared edges so the resource cells do not read as boxed cards.
func _draw_resource_dividers(strip: GridContainer) -> void:
	var half_gap := Vector2(strip.get_theme_constant("h_separation"), strip.get_theme_constant("v_separation")) * 0.5
	var color := TownUiTheme.RESOURCE_DIVIDER
	for i in strip.get_child_count():
		var cell := strip.get_child(i) as Control
		var rect := cell.get_rect()
		if i + strip.columns < strip.get_child_count():
			var y := rect.end.y + half_gap.y
			strip.draw_line(Vector2(rect.position.x + 4.0, y), Vector2(rect.end.x - 4.0, y), color)
		if i % strip.columns < strip.columns - 1 and i + 1 < strip.get_child_count():
			var x := rect.end.x + half_gap.x
			strip.draw_line(Vector2(x, rect.position.y + 5.0), Vector2(x, rect.end.y - 5.0), color)


func bind_economy(economy) -> void:
	_economy = economy
	economy.town_info_changed.connect(_refresh_town_progress)
	_refresh_town_progress(economy.get_town_snapshot())
	economy.resource_display_changed.connect(set_resource_scarcity)
	if economy.has_signal("resources_changed"):
		economy.resources_changed.connect(_on_economy_resources_changed)
	set_resource_scarcity(economy.get_resource_display_snapshot())


func _add_town_progress() -> void:
	_town_progress = PanelContainer.new()
	_town_progress.name = "TownProgress"
	_town_progress.custom_minimum_size = Vector2(TownUiTheme.STATUS_PANEL_SIZE.x, 48)
	_town_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_town_progress.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_town_progress.add_theme_stylebox_override("panel", TownUiTheme.surface("dark-wood", 12, 6))
	add_child(_town_progress)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_town_progress.add_child(stack)
	var summary := HBoxContainer.new()
	summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(summary)
	_town_level = Label.new()
	_town_level.name = "Level"
	_town_level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TownUiTheme.apply_label(_town_level, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_TITLE)
	summary.add_child(_town_level)
	_town_exp_text = Label.new()
	_town_exp_text.name = "Experience"
	TownUiTheme.apply_label(_town_exp_text, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_PRIMARY)
	summary.add_child(_town_exp_text)
	_town_exp = ProgressBar.new()
	_town_exp.name = "ExperienceBar"
	_town_exp.show_percentage = false
	_town_exp.custom_minimum_size.y = 8.0
	_town_exp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track := TownUiTheme.inset_panel(3)
	track.set_content_margin_all(0)
	_town_exp.add_theme_stylebox_override("background", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = TownUiTheme.ACCENT_AMBER
	fill.border_color = TownUiTheme.BORDER_BRASS
	fill.set_border_width_all(1)
	fill.set_corner_radius_all(3)
	_town_exp.add_theme_stylebox_override("fill", fill)
	stack.add_child(_town_exp)
	_title_plaque.item_rect_changed.connect(_layout_town_progress)
	_title_plaque.visibility_changed.connect(_layout_town_progress)


func _refresh_town_progress(snapshot: Dictionary) -> void:
	_town_title.text = snapshot["town_name"]
	_town_level.text = "等级 %d · %s" % [snapshot["town_level"], snapshot["phase_name"]]
	var next_exp: int = snapshot["exp_to_next"]
	_town_exp_text.text = "%d / %d 经验" % [snapshot["town_exp"], next_exp] if next_exp > 0 else "已满级"
	_town_exp.max_value = maxi(1, next_exp)
	_town_exp.set_value_no_signal(snapshot["town_exp"] if next_exp > 0 else 1)


func _layout_town_progress() -> void:
	var title_rect := _title_plaque.get_global_rect()
	_town_progress.visible = _title_plaque.visible
	_town_progress.scale = _title_plaque.scale
	_set_root_rect_position(_town_progress, Vector2(title_rect.position.x,
		title_rect.end.y + TownUiTheme.GAP_SMALL * _title_plaque.scale.y))


func bind_worker_manager(worker_manager) -> void:
	_worker_manager = worker_manager
	_refresh_resident_amount()


## 世界元素注册表直通小地图：_add_minimap 在 _ready 已建好 _minimap，绑定时直接转发。
func bind_registry(registry, scenario_id: String) -> void:
	_registry = registry
	_minimap.set_registry(registry, scenario_id)
	_minimap.bind_world(get_parent().get_node("World"))


## The simulation timer publishes both turnover counters and scarcity in one snapshot.
func set_resource_scarcity(snapshot: Dictionary) -> void:
	for resource in RESOURCE_BAR_ORDER:
		if resource != "residents":
			var bar: ResourceValueBar = _resource_bars[resource]
			var row: Dictionary = snapshot.get(resource, {})
			if row.has("square_stock"):
				var amount := int(row["square_stock"])
				var formatted := _format_amount(amount)
				if bar.amount_text != formatted:
					bar.set_amount(formatted)
				bar.set_stock_amount(amount)
			bar.set_scarcity_snapshot(row)
	_refresh_resident_amount()
	_refresh_cost_highlights()


## 设置建造选址阶段待消耗资源高亮；传入空字典则清除建造高亮。
func set_build_cost_highlight(cost: Dictionary) -> void:
	var normalized := _normalize_cost_highlight(cost)
	if normalized == _build_cost_highlight:
		return
	_build_cost_highlight = normalized
	_refresh_cost_highlights()


## 同时清除建造选址与升级悬浮两类资源消耗高亮。
func clear_cost_highlights() -> void:
	if _build_cost_highlight.is_empty() and _upgrade_cost_highlight.is_empty():
		return
	_build_cost_highlight.clear()
	_upgrade_cost_highlight.clear()
	_refresh_cost_highlights()


## 返回当前生效的消耗高亮表：升级悬浮优先于建造选址。
func get_active_cost_highlight() -> Dictionary:
	return _upgrade_cost_highlight.duplicate() if not _upgrade_cost_highlight.is_empty() else _build_cost_highlight.duplicate()


func _on_upgrade_hover_changed(cost: Dictionary) -> void:
	var normalized := _normalize_cost_highlight(cost)
	if normalized == _upgrade_cost_highlight:
		return
	_upgrade_cost_highlight = normalized
	_refresh_cost_highlights()


func _on_economy_resources_changed(_snapshot: Dictionary) -> void:
	if not _build_cost_highlight.is_empty() or not _upgrade_cost_highlight.is_empty():
		_refresh_cost_highlights()


func _normalize_cost_highlight(cost: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in cost:
		var amount := int(cost[key])
		if amount > 0:
			result[str(key)] = amount
	return result


## 按当前实时库存重算每个资源卡的高亮态：充足琥珀金框、不足铁锈红框。
func _refresh_cost_highlights() -> void:
	var active: Dictionary = _upgrade_cost_highlight if not _upgrade_cost_highlight.is_empty() else _build_cost_highlight
	var stock_snapshot: Dictionary = _economy.get_snapshot() if _economy != null else {}
	for resource: String in _resource_bars:
		var bar: ResourceValueBar = _resource_bars[resource]
		var required := int(active.get(resource, 0))
		if required <= 0:
			bar.set_cost_highlight(ResourceValueBar.COST_HIGHLIGHT_NONE, 0)
			continue
		var available := int(stock_snapshot.get(resource, 0)) if _economy != null else bar.get_stock_amount()
		var state := ResourceValueBar.COST_HIGHLIGHT_SUFFICIENT if available >= required else ResourceValueBar.COST_HIGHLIGHT_INSUFFICIENT
		bar.set_cost_highlight(state, required)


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
	bar.set_amount_color(TownUiTheme.PAPER_LOSS if capacity > 0 and worker_count >= capacity else TownUiTheme.PAPER_INK)
	bar.set_capacity_meter(worker_count, capacity)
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
	var surface := _panel_surface("Minimap", MINIMAP_PANEL_ID)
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
	_minimap.expand_requested.connect(open_town_map)
	_minimap.close_requested.connect(close_town_map)
	_minimap.world_position_requested.connect(_on_minimap_position_requested)
	content.add_child(_minimap)
	for button in _minimap.map_buttons:
		_attach_press_feedback(button)

	# 独立画布不继承 HUD 的显隐，原各面板（含速度条）的显隐位无需逐一回放。
	_townMapLayer = CanvasLayer.new()
	_townMapLayer.name = "TownMap"
	_townMapLayer.layer = layer + 2
	_townMapLayer.process_mode = Node.PROCESS_MODE_ALWAYS
	_townMapLayer.hide()
	add_child(_townMapLayer)
	var shade := ColorRect.new()
	shade.color = Color("112527")
	shade.mouse_force_pass_scroll_events = false
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_townMapLayer.add_child(shade)
	_townMapBoard = PanelContainer.new()
	_townMapBoard.name = "MapBoard"
	_townMapBoard.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_townMapBoard.add_theme_stylebox_override("panel", TownUiTheme.surface("slate", 24, 22))
	_townMapBoard.mouse_force_pass_scroll_events = false
	_townMapLayer.add_child(_townMapBoard)
	get_viewport().size_changed.connect(_fitTownMap)


func is_town_map_open() -> bool:
	return _townMapLayer.visible


func _fitTownMap() -> void:
	var view := get_viewport().get_visible_rect().size
	var ratio := minf(view.x / 1120.0, view.y / 650.0)
	_townMapBoard.scale = Vector2.ONE * ratio
	_townMapBoard.size = view / ratio


func open_town_map() -> void:
	if not visible or _layout_editor.is_editing_mode() or _menu_surface.backdrop.visible:
		return
	_closeWaterworks()
	hide_build_card_tooltip()
	_build_card_tooltip.hide()
	_fitTownMap()
	_minimap.reparent(_townMapBoard, false)
	_minimap.set_expanded(true)
	hide()
	_townMapLayer.show()
	town_map_visibility_changed.emit(true)


func close_town_map() -> void:
	if not is_town_map_open():
		return
	_townMapLayer.hide()
	_minimap.set_expanded(false)
	_minimap.reparent(_minimap_surface.get_node("Content"), false)
	show()
	town_map_visibility_changed.emit(false)


func _on_minimap_position_requested(world_position: Vector2) -> void:
	var grid := get_parent().get_node_or_null("World/BuildGrid")
	_dispatch_action("map_focus", {"cell": grid.world_to_cell(world_position)})


func _add_music_player() -> void:
	_music_player = MusicPlayerPanelScript.new()
	_music_player.name = "MusicPlayer"
	_music_player.custom_minimum_size = PanelAssets.size(MUSIC_PANEL_ID)
	_music_player.size = _music_player.custom_minimum_size
	_apply_fixed_panel(_music_player, MUSIC_PANEL_ID)
	_music_player.hide()
	add_child(_music_player)
	_music_player.bind_background_music.call_deferred(get_parent().get_node_or_null("BackgroundMusic"))


## 设置入口仍随右栏停靠。弹窗独立于 HUD 的布局和暂停状态。
func _add_shortcut_menu() -> void:
	var button := Button.new()
	button.name = "SettingsEntry"
	button.text = "设置"
	button.icon = TownUiTheme.TownSkin.layer("guild-gear")
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	button.add_theme_constant_override("icon_max_width", 28)
	button.add_theme_constant_override("h_separation", 2)
	button.process_mode = Node.PROCESS_MODE_ALWAYS
	button.custom_minimum_size = TownUiTheme.SHORTCUT_SIZE
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TownUiTheme.apply_button_theme(button, "blue")
	_attach_press_feedback(button)
	button.pressed.connect(_toggle_menu)
	add_child(button)
	_shortcut_button = button

	_menu_surface = SettingsOverlayScript.new()
	add_child(_menu_surface.backdrop)
	add_child(_menu_surface)
	for action_button: Button in _menu_surface.actions.get_children():
		_attach_press_feedback(action_button)
		match action_button.name:
			&"Settings":
				action_button.pressed.connect(_toggle_menu)
			&"GameOptions":
				action_button.pressed.connect(_game_options_panel.open)
			&"Slots":
				action_button.pressed.connect(_save_slots_panel.open)
			_:
				action_button.pressed.connect(_dispatch_action.bind(action_button.name.to_snake_case()))
	_game_options_panel.visibility_changed.connect(_menu_surface.on_child_visibility.bind(_game_options_panel, ^"GameOptions"))
	_save_slots_panel.visibility_changed.connect(_menu_surface.on_child_visibility.bind(_save_slots_panel, ^"Slots"))


func _add_worker_monitor() -> void:
	_monitor_surface = _panel_surface("WorkerMonitor", DIALOG_PANEL_ID)
	add_child(_monitor_surface)
	_worker_monitor = WorkerMonitorPanelScript.new(get_parent())
	_worker_monitor.name = "Monitor"
	_monitor_surface.get_node("Content").add_child(_worker_monitor)
	var timer := Timer.new()
	timer.wait_time = 0.45
	timer.autostart = true
	timer.timeout.connect(refresh_town_monitor)
	_monitor_surface.add_child(timer)


## Read one world snapshot per monitor refresh.
func refresh_town_monitor() -> void:
	var main := get_parent()
	if not main.has_method("get_town_automation_state"):
		return
	var automation: Dictionary = main.get_town_automation_state()
	var speed_bar := get_node_or_null("SimulationSpeedBar") as SpeedBar
	if speed_bar:
		speed_bar.sync_gather(automation.auto_gather_enabled)
	_worker_monitor.refresh(automation, main.get_worker_monitor_rows())


func _add_save_slots_panel() -> void:
	var surface := _panel_surface("SaveSlotsContent", DIALOG_PANEL_ID)
	_save_slots_panel = SaveSlotsPanelScript.new(get_parent(), surface)
	_save_slots_panel.name = "SaveSlotsPanel"
	_save_slots_panel.hide()
	add_child(_save_slots_panel)


func _toggle_menu() -> void:
	if _menu_surface.visible:
		_menu_surface.close()
	elif not _game_options_panel.visible and not _save_slots_panel.visible:
		_closeWaterworks()
		hide_build_card_tooltip()
		_build_card_tooltip.hide()
		_menu_surface.open()


## Backdrop is reparented beside BottomPanel, so both nodes share tray visibility explicitly.
func set_construction_tray_visible(is_visible: bool) -> void:
	if not is_visible:
		_closeWaterworks()
	($BottomPanel as Control).visible = is_visible
	($Backdrop as Control).visible = is_visible


func _add_build_tabs() -> void:
	# Backdrop 以托盘安全区为坐标基准，开放的标签垂直居中。
	var tabs := Panel.new()
	tabs.name = "BuildTabs"
	tabs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var rail_top := (_build_tray_inner_size.y - BUILD_RAIL_SIZE.y) * 0.5
	tabs.offset_left = BUILD_RAIL_INSET
	tabs.offset_top = rail_top
	tabs.offset_right = BUILD_RAIL_INSET + BUILD_RAIL_SIZE.x
	tabs.offset_bottom = rail_top + BUILD_RAIL_SIZE.y
	tabs.custom_minimum_size = BUILD_RAIL_SIZE
	tabs.z_index = 2
	tabs.mouse_filter = Control.MOUSE_FILTER_STOP
	tabs.add_theme_stylebox_override("panel", TownUiTheme.transparent_panel())
	$Backdrop.add_child(tabs)
	_build_tabs = tabs
	var rail := VBoxContainer.new()
	rail.name = "BuildTabRail"
	rail.set_anchors_preset(Control.PRESET_FULL_RECT)
	rail.offset_bottom = -BUILD_TAB_SIZE.y - BUILD_TAB_GAP
	rail.alignment = BoxContainer.ALIGNMENT_CENTER
	rail.add_theme_constant_override("separation", BUILD_TAB_GAP)
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs.add_child(rail)
	for category: String in BUILD_TABS:
		var action: String = BUILD_TABS[category]
		var button := Button.new()
		# Dynamic nodes need stable paths so saved editor layouts cannot bind an old
		# @Button@ instance ID to a different tab after a restart.
		button.name = "BuildTab_%s" % action
		button.custom_minimum_size = BUILD_TAB_SIZE
		button.size = BUILD_TAB_SIZE
		# meta 存英文 action，与 main 派发/回放所用标识一致，避免中英文双套契约。
		button.set_meta("build_category", action)
		_add_build_tab_content(button, category, action)
		_apply_build_tab_appearance(button, false)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(_on_build_tab_pressed.bind(action, button))
		rail.add_child(button)
		if _selected_build_tab == null:
			_select_build_tab(button)

	_waterTab = Button.new()
	_waterTab.name = "BuildTab_waterworks"
	_waterTab.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_waterTab.offset_top = -BUILD_TAB_SIZE.y
	_add_build_tab_content(_waterTab, "水利", "waterworks")
	_apply_build_tab_appearance(_waterTab, false)
	_attach_press_feedback(_waterTab)
	_waterTab.pressed.connect(_toggleWaterworks)
	tabs.add_child(_waterTab)
	_waterMenu = WaterworksMenu.new()
	_waterMenu.hide()
	_waterMenu.selected.connect(_selectWaterwork)
	$BottomPanel/Margin/Content.add_child(_waterMenu)
	for card in _waterMenu.cards.values():
		_attach_press_feedback(card)


## 水利与建筑共用卡片区，保留原分类、滚动位置和 F10 保存的节点路径。
func _toggleWaterworks() -> void:
	if _waterMenu.visible:
		_closeWaterworks()
		return
	hide_build_card_tooltip()
	$BottomPanel/Margin/Content/ItemBarScrollerWrapper.hide()
	_apply_build_tab_appearance(_selected_build_tab, false)
	_apply_build_tab_appearance(_waterTab, true)
	_waterMenu.show()
	_selectWaterwork("wheel")


func _selectWaterwork(kind: String) -> void:
	get_parent().select_waterwork(kind)
	_waterMenu.display(get_parent().waterwork_status())


func _closeWaterworks(cancel := true) -> void:
	if not _waterMenu.visible:
		return
	_waterMenu.hide()
	$BottomPanel/Margin/Content/ItemBarScrollerWrapper.show()
	_apply_build_tab_appearance(_waterTab, false)
	_apply_build_tab_appearance(_selected_build_tab, true)
	if cancel:
		get_parent().select_waterwork("")


func _on_build_tab_pressed(action: String, button: Button) -> void:
	_closeWaterworks()
	_select_build_tab(button)
	_dispatch_action(action)


func _select_build_tab(button: Button) -> void:
	if _selected_build_tab and is_instance_valid(_selected_build_tab):
		_apply_build_tab_appearance(_selected_build_tab, false)
	_selected_build_tab = button
	_apply_build_tab_appearance(button, true)


## Main owns category selection; this keeps visual state correct for every action source.
func select_build_tab(category: String) -> void:
	if _build_tabs == null:
		return
	_closeWaterworks()
	var action: String = BUILD_TABS.get(category, category)
	var rail := _build_tabs.get_node("BuildTabRail") as VBoxContainer
	for child in rail.get_children():
		if child is Button and str(child.get_meta("build_category", "")) == action:
			_select_build_tab(child)
			return


func _apply_build_tab_appearance(button: Button, is_selected: bool) -> void:
	TownUiTheme.apply_button_theme(button, "blue" if is_selected else "wood")
	var label := button.get_node("Label") as Label
	label.add_theme_color_override("font_color", TownUiTheme.TEXT_TITLE if is_selected else TownUiTheme.TEXT_PRIMARY)


func _add_build_tab_content(button: Button, label_text: String, category: String) -> void:
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.texture = PanelAssets.resourceIcon("water") if category == "waterworks" else PanelAssets.categoryIcon(category, _compact_build_art)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(8.0, 0.0)
	icon.size = BUILD_TAB_ICON_SIZE
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(icon)

	var label := Label.new()
	label.name = "Label"
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 38.0
	label.text = label_text
	TownUiTheme.apply_label(label, BUILD_TAB_FONT_SIZE, TownUiTheme.TEXT_TITLE)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.accessibility_name = label_text
	button.add_child(label)


func _add_inspection_panel() -> void:
	_inspection_panel = InspectionPanelScript.new()
	_inspection_panel.name = "InspectionPanel"
	_inspection_panel.managed_visibility = true
	_inspection_panel.action_requested.connect(func(action: String) -> void: _dispatch_action(action))
	_inspection_panel.production_selected.connect(func(production_id: String) -> void: _dispatch_action("detail_select_production", {"production_id": production_id}))
	_inspection_panel.upgrade_hover_changed.connect(_on_upgrade_hover_changed)
	_inspection_panel.release_worker_requested.connect(func(worker_id: String) -> void:
		if get_parent().release_fixed_worker(worker_id):
			refresh_town_monitor()
	)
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
	_menu_surface.visibility_changed.connect(_update_construction_info_visibility)
	_save_slots_panel.visibility_changed.connect(_update_construction_info_visibility)
	_game_options_panel.visibility_changed.connect(_update_construction_info_visibility)
	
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
	# 注册会立即恢复该面板的存档。音乐的初始停靠点取决于恢复后的地图和设置入口。
	_layout_editor.register_root("TitlePlaque", _title_plaque)
	_layout_editor.register_root("TopResourceBoard", _top_resource_board)
	_layout_editor.register_root("Minimap", _minimap_surface)
	_layout_editor.register_root("SettingsEntry", _shortcut_button)
	_layout_music_player()
	_layout_editor.register_root("MusicPlayer", _music_player)
	_layout_editor.register_root("ShortcutMenuOverlay", _menu_surface)
	_menu_surface.fit_to_viewport()
	_layout_editor.register_root("InspectionPanel", _inspection_panel)
	_layout_editor.register_root("HintPanel", $HintPanel)
	_layout_editor.register_root("BottomPanel", $BottomPanel)
	get_viewport().size_changed.connect(_reflow_hud)
	# F10 记录展开矩形后才收起抽屉。窄屏还需覆盖存档恢复的可见性。
	_inspection_panel.set_expanded(false, false)
	if get_viewport().get_visible_rect().size.x <= 900.0:
		_inspection_panel.set_compact_hidden(true)
	_decorate_build_palette()
	call_deferred("_finalize_bottom_panel_visuals")


## 先用展开的抽屉和默认停靠点更新 F10 重置基准，再按恢复后的实际位置收放抽屉和停靠右栏。
func _reflow_hud() -> void:
	var expanded := _inspection_panel.is_expanded()
	_apply_compact_root_defaults()
	_layout_editor.adopt_resized_defaults()
	_menu_surface.fit_to_viewport()
	_inspection_panel.set_drawer_dock_x(_inspection_panel.get_global_rect().position.x)
	_inspection_panel.set_expanded(expanded, false)
	_dock_right_rail()


func _finalize_bottom_panel_visuals() -> void:
	# Main's legacy scene state can restore the serialized TextureRect after HUD _ready.
	# Clear it last so only the new native tray frame is drawn.
	var tray_artwork := $Backdrop as TextureRect
	tray_artwork.texture = null
	tray_artwork.self_modulate = Color(1.0, 1.0, 1.0, 0.0)


func _center_layout_root_pivots() -> void:
	for root: Control in [_title_plaque, _top_resource_board, _minimap_surface, _shortcut_button, _menu_surface, _inspection_panel, $HintPanel, $BottomPanel]:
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
	# 低分辨率下保留至少原字号的字形采样，避免先把汉字栅格化到六七像素。
	var pixel_scale := get_viewport().get_final_transform().get_scale().x
	get_viewport().oversampling_override = 1.0 if pixel_scale < 1.0 else 0.0
	var readability := clampf(0.8 / pixel_scale, 1.0, 1.25)
	_title_plaque.scale = Vector2.ONE * TITLE_DEFAULT_SCALE * layout_scale
	_set_root_rect_position(_title_plaque, Vector2(safe_margin, safe_margin))
	var stock_scale := TOP_RESOURCE_DEFAULT_SCALE * layout_scale * readability
	_top_resource_board.scale = Vector2.ONE * stock_scale
	# === [自定义调整: 屏幕位置] ===
	# 决定了整个资源栏在屏幕右上角的停靠坐标。safe_margin 是屏幕安全边距。
	# 想往下移，可以把 y 轴的 safe_margin 改为 safe_margin + 20 诸如此类。
	_set_root_rect_position(_top_resource_board, Vector2(
		viewport_size.x - safe_margin - TownUiTheme.TOP_RESOURCE_SIZE.x * stock_scale,
		safe_margin,
	))
	
	_minimap_surface.scale = Vector2.ONE * MINIMAP_DEFAULT_SCALE * layout_scale
	_set_root_rect_position(_minimap_surface, Vector2(
		viewport_size.x - safe_margin - TownUiTheme.MINIMAP_SIZE.x * MINIMAP_DEFAULT_SCALE * layout_scale,
		safe_margin + TownUiTheme.TOP_RESOURCE_SIZE.y * stock_scale + TownUiTheme.GAP_MEDIUM * layout_scale,
	))
	_layout_settings(viewport_size, layout_scale, safe_margin)
	_layout_bottom_panel()
	# 详情、消息和倍速共用左栏。先给倍速行及其下缘留位，再按剩余高度放大正文。
	var tray_top := ($BottomPanel as Control).get_global_rect().position.y
	var available := tray_top - (216 + 2 * TownUiTheme.GAP_MEDIUM) * layout_scale
	var column_height := TownUiTheme.DETAIL_SIZE.y + TownUiTheme.HINT_PANEL_SIZE.y * TownUiTheme.DETAIL_SIZE.x / TownUiTheme.HINT_PANEL_SIZE.x
	var speed_height := SpeedBar.ROW_HEIGHT + TownUiTheme.GAP_MEDIUM
	var fit := minf(available / (column_height + speed_height), (available - speed_height * SpeedBar.MIN_SCALE) / column_height)
	_inspection_panel.scale = Vector2.ONE * clampf(fit, layout_scale, layout_scale * readability)
	_set_root_rect_position(_inspection_panel, Vector2(safe_margin, 216.0 * layout_scale))
	var inspection_rect := _inspection_panel.get_global_rect()
	_inspection_panel.set_drawer_dock_x(inspection_rect.position.x)
	var hint_panel := $HintPanel as PanelContainer
	hint_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hint_panel.custom_minimum_size = TownUiTheme.HINT_PANEL_SIZE
	hint_panel.size = TownUiTheme.HINT_PANEL_SIZE
	# Match the detail's visible width by scaling the entire message frame and contents.
	var hint_scale := inspection_rect.size.x / TownUiTheme.HINT_PANEL_SIZE.x
	hint_panel.scale = Vector2.ONE * hint_scale
	var hint_height := TownUiTheme.HINT_PANEL_SIZE.y * hint_scale
	var speed_top := tray_top - speed_height * maxf(SpeedBar.MIN_SCALE, _inspection_panel.scale.x)
	_set_root_rect_position(hint_panel, Vector2(
		inspection_rect.position.x,
		speed_top - TownUiTheme.GAP_MEDIUM * layout_scale - hint_height,
	))
	assert(is_equal_approx(hint_panel.get_global_rect().position.x, inspection_rect.position.x))
	assert(is_equal_approx(hint_panel.get_global_rect().end.x, inspection_rect.end.x))
	assert(hint_panel.get_global_rect().end.y <= ($BottomPanel as Control).get_global_rect().position.y)
	_refresh_compact_visibility()
	_layout_music_player()
	_layout_worker_monitor()
	_layout_town_progress()


## Narrow windows keep a touch-sized settings entry.
func _layout_settings(viewport_size: Vector2, layout_scale: float, safe_margin: float) -> void:
	_settings_are_compact = _uses_compact_settings()
	var scale_factor := SHORTCUT_DEFAULT_SCALE * layout_scale
	var button_top := _minimap_surface.get_global_rect().end.y + TownUiTheme.GAP_MEDIUM * layout_scale
	var button_right := viewport_size.x - safe_margin
	if _settings_are_compact:
		var canvas_scale := get_viewport().get_final_transform().get_scale().abs()
		# 入口沿用旧对话框宽度的缩放上限，避免 F10 在极窄画布上被超大按钮挡住。
		scale_factor = minf(1.0 / canvas_scale.x, (viewport_size.x - 2.0 * safe_margin) / PanelAssets.size(DIALOG_PANEL_ID).x)
		button_top = safe_margin
		if viewport_size.x > 900.0:
			button_right = _top_resource_board.get_global_rect().position.x - TownUiTheme.GAP_MEDIUM / canvas_scale.x
	_shortcut_button.scale = Vector2.ONE * scale_factor
	_set_root_rect_position(_shortcut_button, Vector2(button_right - _shortcut_button.size.x * scale_factor, button_top))


## The production game stretches a 1980-wide canvas even in a small desktop window.
func _uses_compact_settings() -> bool:
	var viewport := get_viewport()
	return viewport.get_visible_rect().size.x * minf(1.0, viewport.get_final_transform().get_scale().x) <= 900.0


func _set_root_rect_position(root: Control, desired_top_left: Vector2) -> void:
	root.global_position = desired_top_left
	root.global_position += desired_top_left - root.get_global_rect().position


func _layout_scale() -> float:
	var viewport_size := get_viewport().get_visible_rect().size
	return minf(viewport_size.x / HUD_BASELINE.x, viewport_size.y / HUD_BASELINE.y)


## Dock below the displayed map and reserve the settings hit area on the same row.
func _layout_music_player() -> void:
	var layout_scale := _layout_scale()
	var gap := TownUiTheme.GAP_MEDIUM * layout_scale
	var viewport_rect := get_viewport().get_visible_rect().grow(-HUD_BASE_SAFE_MARGIN * layout_scale)
	var map_rect := _minimap_surface.get_global_rect()
	var settings_rect := _shortcut_button.get_global_rect()
	var top := map_rect.end.y + gap
	var left := maxf(map_rect.position.x, viewport_rect.position.x)
	var right := minf(map_rect.end.x, viewport_rect.end.x)
	var panel_size := _music_player.size
	var row := Rect2(left, top, right - left, panel_size.y * layout_scale)
	if _shortcut_button.visible and row.intersects(settings_rect):
		right = settings_rect.position.x - gap
	var fit := minf(layout_scale, minf((right - left) / panel_size.x, (viewport_rect.end.y - top) / panel_size.y))
	_music_player_fits = fit > 0.0
	_music_player.visible = _minimap_surface.visible and _music_player_fits
	if _music_player_fits:
		_music_player.scale = Vector2.ONE * fit
		_set_root_rect_position(_music_player, Vector2(left, top))


func _layout_worker_monitor() -> void:
	var layout_scale := _layout_scale()
	var gap := TownUiTheme.GAP_MEDIUM * layout_scale
	var viewport_rect := get_viewport().get_visible_rect().grow(-HUD_BASE_SAFE_MARGIN * layout_scale)
	var tray := ($BottomPanel as Control).get_global_rect()
	var panel_size := _monitor_surface.custom_minimum_size
	var preferred_scale := MONITOR_DEFAULT_SCALE * layout_scale
	var bottom := viewport_rect.end.y
	if viewport_rect.end.x - panel_size.x * preferred_scale < tray.end.x:
		bottom = tray.position.y - gap
	var top := _music_player.get_global_rect().end.y + gap if _minimap_surface.visible else viewport_rect.position.y
	if _settings_are_compact:
		top = _shortcut_button.get_global_rect().end.y + gap
	var fit := minf(preferred_scale, maxf(0.0, (bottom - top) / panel_size.y))
	_monitor_surface.visible = fit > 0.0
	if fit > 0.0:
		_monitor_surface.scale = Vector2.ONE * fit
		_set_root_rect_position(_monitor_surface, Vector2(viewport_rect.end.x, bottom) - panel_size * fit)


func _layout_bottom_panel() -> void:
	var bottom_panel := $BottomPanel as PanelContainer
	var viewport_size := get_viewport().get_visible_rect().size
	var layout_scale := _layout_scale()
	var safe_margin := HUD_BASE_SAFE_MARGIN * layout_scale
	# Keep the authored wood frame compact. Stretching it to the reference viewport
	# made the child card row push the left category rail outside narrow windows.
	var tray_size := _build_tray_size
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
	var inner_offset := Vector2(_build_tray_insets.x, _build_tray_insets.y) * tray_scale
	# 分类栏与卡片行使用相同缩放，窄窗下仍保留两者的间隔。
	backdrop.scale = Vector2.ONE * tray_scale
	backdrop.global_position = panel_rect.position + inner_offset
	backdrop.size = _build_tray_inner_size


func _refresh_compact_visibility() -> void:
	var narrow := get_viewport().get_visible_rect().size.x <= 900.0
	_top_resource_board.visible = not narrow
	_minimap_surface.visible = not narrow
	_inspection_panel.set_compact_hidden(narrow)
	($HintPanel as Control).visible = not narrow


## 手动摆放的音乐栏只更新显隐，监察栏读取其实际下缘。
func _dock_right_rail() -> void:
	if _layout_editor.has_custom_transform("MusicPlayer"):
		_music_player.visible = _minimap_surface.visible and _music_player_fits
	else:
		_layout_music_player()
	_layout_worker_monitor()


func show_inspection(snapshot: Dictionary, reveal: bool = true) -> void:
	_inspection_panel.show_inspection(snapshot, reveal)


func open_inspection() -> void:
	_inspection_panel.set_expanded(true)


func clear_inspection() -> void:
	_inspection_panel.clear_inspection()


func _make_resource_icon(res_key: String) -> TextureRect:
	var icon := TextureRect.new()
	var config: Dictionary = RESOURCE_BAR_CONFIG.get(res_key, {})
	var res_name: String = str(config.get("name", res_key))
	icon.texture = PanelAssets.resourceIcon(res_key)
	icon.custom_minimum_size = Vector2(18.0, 18.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.set_meta(TooltipPlacement.TEXT_META, res_name)
	icon.mouse_filter = Control.MOUSE_FILTER_PASS
	return icon


func _add_build_card_tooltip() -> void:
	var overlay := CanvasLayer.new()
	overlay.name = "TooltipOverlay"
	overlay.layer = layer + 1
	add_child(overlay)
	_build_card_tooltip = PanelContainer.new()
	_build_card_tooltip.name = "BuildCardTooltip"
	_build_card_tooltip.visible = false
	# 整块面板不响应鼠标，避免遮住卡片导致 hover 抖动。
	_build_card_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_card_tooltip.add_theme_stylebox_override("panel", TownUiTheme.card_panel())
	overlay.add_child(_build_card_tooltip)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 6)
	_build_card_tooltip.add_child(margin)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(content)
	_tooltip_title = Label.new()
	_tooltip_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TownUiTheme.apply_label(_tooltip_title, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_TITLE, HORIZONTAL_ALIGNMENT_LEFT)
	content.add_child(_tooltip_title)
	_tooltip_cost_row = HBoxContainer.new()
	_tooltip_cost_row.add_theme_constant_override("separation", 4)
	_tooltip_cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_tooltip_cost_row)


## 前置条件只在悬停时显示，材料费用在锁定和可放置时都保留。
func show_build_card_tooltip(definition: Dictionary, anchor: Control) -> void:
	if _layout_editor.is_editing_mode():
		return
	_build_tooltip_anchor = anchor
	_tooltip_title.text = str(definition.get("name", "建筑"))
	var reason := str(definition.get("lock_reason", ""))
	if not reason.is_empty():
		_tooltip_title.text += "\n" + reason
	for child in _tooltip_cost_row.get_children():
		child.free()
	var cost_dict: Dictionary = definition.get("cost", {})
	if cost_dict.is_empty():
		var free_label := Label.new()
		free_label.text = "免费"
		free_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		TownUiTheme.apply_label(free_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
		_tooltip_cost_row.add_child(free_label)
	else:
		for res_key in cost_dict:
			var icon := _make_resource_icon(str(res_key))
			icon.custom_minimum_size = Vector2(22.0, 22.0)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_tooltip_cost_row.add_child(icon)
			var amount_label := Label.new()
			amount_label.text = str(int(cost_dict[res_key]))
			if res_key == "plank" and icon.texture == null:
				icon.hide()
				amount_label.text = "木板 %s" % amount_label.text
			amount_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			TownUiTheme.apply_label(amount_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
			_tooltip_cost_row.add_child(amount_label)
	_tooltip_cost_row.show()
	_build_card_tooltip.reset_size()
	_place_hover_tooltip()


func hide_build_card_tooltip() -> void:
	if _build_tooltip_anchor != null:
		_build_tooltip_anchor = null
		_build_card_tooltip.hide()


func _update_hover_tooltip() -> void:
	if not visible or _layout_editor.is_editing_mode():
		hide_build_card_tooltip()
		_build_card_tooltip.hide()
		return
	if is_instance_valid(_build_tooltip_anchor):
		if _build_tooltip_anchor.is_visible_in_tree():
			_place_hover_tooltip()
			return
		hide_build_card_tooltip()

	# Start from the GUI hit, so clipped or covered controls cannot show a hint.
	var hovered: Control = get_viewport().gui_get_hovered_control()
	while hovered != null and not hovered.has_meta(TooltipPlacement.TEXT_META):
		hovered = hovered.get_parent() as Control
	if hovered == null:
		_build_card_tooltip.hide()
		return
	var description := str(hovered.get_meta(TooltipPlacement.TEXT_META))
	if description.is_empty():
		_build_card_tooltip.hide()
		return
	if _tooltip_cost_row.visible or _tooltip_title.text != description:
		_tooltip_cost_row.hide()
		_tooltip_title.text = description
		_build_card_tooltip.reset_size()
	_place_hover_tooltip(_inspection_panel.is_ancestor_of(hovered))


func _place_hover_tooltip(from_inspection := false) -> void:
	var viewport := get_viewport()
	var cursor := MousePointerManagerClass.get_cursor_rect(viewport)
	var tip_size := _build_card_tooltip.size
	var preferred := cursor.position - Vector2(0.0, tip_size.y + TooltipPlacement.GAP)
	if _build_tooltip_anchor != null:
		var anchor_rect := _build_tooltip_anchor.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _build_tooltip_anchor.size)
		preferred = Vector2(anchor_rect.get_center().x - tip_size.x * 0.5, anchor_rect.position.y - tip_size.y - TooltipPlacement.GAP)
	elif from_inspection:
		# 详情提示贴在抽屉外侧，不盖住正在查看的成交、岗位和升级进度。
		var panel := _inspection_panel.get_global_rect()
		var right := panel.end.x + InspectionPanelScript.DRAWER_HANDLE_WIDTH * _inspection_panel.scale.x + TooltipPlacement.GAP
		if right + tip_size.x <= viewport.get_visible_rect().end.x:
			preferred.x = right
		elif panel.position.x >= tip_size.x + TooltipPlacement.GAP:
			preferred.x = panel.position.x - tip_size.x - TooltipPlacement.GAP
	var placed := TooltipPlacement.place(preferred, tip_size, viewport.get_visible_rect(), cursor)
	if placed.has_area() and _build_card_tooltip.position != placed.position:
		_build_card_tooltip.position = placed.position
	_build_card_tooltip.visible = placed.has_area()


## Construction state is projected by main; this board never participates in input hit testing.
func show_construction_info(definition: Dictionary, footprint: Vector2i, _is_valid: bool, preview_top_screen: Vector2) -> void:
	var building_name: String = str(definition.get("name", "建筑"))
	var cost_dict: Dictionary = definition.get("cost", {})
	if cost_dict.is_empty():
		cost_dict = definition.get("build_cost", {})
	var sig := "%s_%d_%d_%d" % [building_name, footprint.x, footprint.y, cost_dict.hash()]
	
	# 签名脏比对守卫：定义与占地尺寸未变时，禁止每帧销毁重建子节点，消除建造拖拽卡顿
	if sig != _last_construction_info_signature:
		_last_construction_info_signature = sig
		for child in _construction_info_content.get_children():
			child.free()
			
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
		
		if cost_dict.is_empty():
			var free_label := Label.new()
			free_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			free_label.text = "免费 "
			TownUiTheme.apply_label(free_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
			cost_row.add_child(free_label)
		else:
			for res_key in cost_dict:
				var amount: int = int(cost_dict[res_key])
				var cost_icon := _make_resource_icon(str(res_key))
				cost_row.add_child(cost_icon)
				var val_label := Label.new()
				val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
				val_label.text = " %d  " % amount
				if res_key == "plank" and cost_icon.texture == null:
					cost_icon.hide()
					val_label.text = " 木板 %d  " % amount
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
		var is_market: bool = definition.get("id", "") == "market"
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
			none_label.text = "广场富余的非金币物资" if is_market else "无"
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
				val_label.text = " 金币按商品售价结算" if is_market else " %d/s  " % rate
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
		else:
			func_row.free()
		
		# 动态高度公式：ax + b (a=23.0px 每行, b=10.0px 上下边距)
		var dyn_height := float(line_count) * 23.0 + 10.0
		_construction_info.custom_minimum_size = Vector2(160.0, dyn_height)
		_construction_info.size = Vector2(160.0, dyn_height)
		_construction_info.reset_size()
	
	var info_size := _construction_info.size
	var viewport_size := get_viewport().get_visible_rect().size
	_construction_info.position = Vector2(
		clampf(preview_top_screen.x - info_size.x * 0.5, 0.0, viewport_size.x - info_size.x),
		maxf(0.0, preview_top_screen.y - CONSTRUCTION_HINT_GAP - info_size.y),
	)
	_construction_info_requested = true
	_update_construction_info_visibility()


func hide_construction_info() -> void:
	# 保留已生成的内容，同建筑再次提起只恢复显示。
	_construction_info_requested = false
	_update_construction_info_visibility()


## Keep tracking the preview while a dialog is open so closing it shows the current state.
func _update_construction_info_visibility() -> void:
	_construction_info.visible = _construction_info_requested and not _menu_surface.visible and not _save_slots_panel.visible and not _game_options_panel.visible


## 将带时间戳的消息追加进左下角滚动历史列表，并同步更新底部单行状态提示
func append_log(text: String) -> void:
	if text.strip_edges().is_empty():
		return
	_append_log_item(text)
	if has_node("HintPanel/Hint"):
		$HintPanel/Hint.text = text
		_last_hint_text = text
		_hint_status.text = text


func _append_log_item(text: String) -> void:
	var total_secs := int(Time.get_ticks_msec() / 1000.0)
	var mins := total_secs / 60
	var secs := total_secs % 60
	var time_stamp := "[%02d:%02d] " % [mins, secs]
	
	if _log_list != null and is_instance_valid(_log_list):
		var label := Label.new()
		label.text = time_stamp + text
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		TownUiTheme.apply_paper_label(label, TownUiTheme.FONT_SMALL, TownUiTheme.PAPER_INK)
		TownUiTheme.fit_body_text(label, TownUiTheme.FONT_SMALL, 18)
		_log_list.add_child(label)
		
		# 环形缓冲区：保留最多 80 条记录
		if _log_list.get_child_count() > 80:
			var oldest := _log_list.get_child(0)
			_log_list.remove_child(oldest)
			oldest.free()
			
		# 智能滚动：仅在玩家未向上翻查旧历史时自动滚到底部
		if _log_scroll != null and is_instance_valid(_log_scroll):
			var v_bar := _log_scroll.get_v_scroll_bar()
			var is_near_bottom: bool = v_bar.value >= (v_bar.max_value - v_bar.page - 15.0)
			if is_near_bottom:
				call_deferred("_scroll_log_to_bottom")


func _scroll_log_to_bottom() -> void:
	if _log_scroll != null and is_instance_valid(_log_scroll):
		var v_bar := _log_scroll.get_v_scroll_bar()
		_log_scroll.scroll_vertical = int(v_bar.max_value)


func is_pointer_over_ui(screen_position: Vector2) -> bool:
	if is_town_map_open():
		return true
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
	var item_bar := _get_item_bar()
	if item_bar == null:
		return
	item_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	# The Backdrop also owns the raised category rail, so palette cards need their own
	# explicit canvas layer above the tray artwork at the compact viewport size.
	item_bar.z_index = 1
	item_bar.add_theme_constant_override("separation", int(BUILD_CARD_GAP))
	call_deferred("_fit_construction_cards_now")


func _fit_construction_cards_now() -> void:
	if not _layout_editor.has_custom_transform("BottomPanel"):
		_layout_bottom_panel()
	# 合并重复的卡片重排，保留最后一次重排后的三帧稳定期。HUD 释放时信号自动断开。
	_construction_fit_frames_remaining = 3
	var frame_signal := get_tree().process_frame
	if not frame_signal.is_connected(_settle_construction_card_frame):
		frame_signal.connect(_settle_construction_card_frame, CONNECT_ONE_SHOT)


func _settle_construction_card_frame() -> void:
	if not is_inside_tree():
		return
	var bottom_panel := $BottomPanel as PanelContainer
	var viewport_size := get_viewport().get_visible_rect().size
	var safe_margin := HUD_BASE_SAFE_MARGIN * _layout_scale()
	bottom_panel.size = _build_tray_size
	if not _layout_editor.has_custom_transform("BottomPanel"):
		_set_root_rect_position(bottom_panel, Vector2(
			safe_margin,
			viewport_size.y - safe_margin - _build_tray_size.y * bottom_panel.scale.y,
		))
	_construction_fit_frames_remaining -= 1
	if _construction_fit_frames_remaining > 0:
		get_tree().process_frame.connect(_settle_construction_card_frame, CONNECT_ONE_SHOT)
		return


func _on_tray_rect_changed() -> void:
	var tray := $BottomPanel as Control
	_sync_backdrop_position(tray, tray.scale.x)
	_refresh_thumbnail_tiers()


## 两档缩略图共用点击区域，底部给名称独留一行。
func configure_build_card(button: Button) -> void:
	var art := TextureRect.new()
	art.name = "Artwork"
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.offset_bottom = -24.0
	button.custom_minimum_size = BUILD_CARD_SIZE
	button.z_index = 1
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	for state in ["hover", "pressed", "hover_pressed", "focus"]:
		var border := TownUiTheme.focus_border()
		button.add_theme_stylebox_override(state, border)
	_set_build_card_art(button)


func _set_build_card_art(button: Button) -> void:
	var art := button.get_node("Artwork") as TextureRect
	art.texture = PanelAssets.buildingThumbnail(button.get_meta("definition_index"), _compact_build_art)
	refresh_build_card_art(button)


func refresh_build_card_art(button: Button) -> void:
	# 仅乘缩略图的 RGB，保留原始透明度，名称和按钮热区不参与染色。
	var art := button.get_node("Artwork") as TextureRect
	art.self_modulate = Color.BLACK if button.disabled else Color.WHITE
	if _build_tooltip_anchor == button and not button.disabled and _tooltip_title.text != button.accessibility_name:
		_tooltip_title.text = button.accessibility_name
		_build_card_tooltip.reset_size()


## Window stretch and the scaled tray both contribute to the physical thumbnail size.
func _refresh_thumbnail_tiers() -> void:
	var tray := $BottomPanel as Control
	var compact := TownUiTheme.uses_compact_art(tray)
	if compact == _compact_build_art:
		return
	_compact_build_art = compact
	var item_bar := _get_item_bar()
	for button in item_bar.get_children():
		if button is Button:
			_set_build_card_art(button)
	for tab in _build_tabs.get_node("BuildTabRail").get_children():
		var icon := tab.get_node("Icon") as TextureRect
		icon.texture = PanelAssets.categoryIcon(tab.get_meta("build_category"), compact)


func _panel_surface(surface_name: String, panel_id: String) -> Control:
	var source_size := PanelAssets.size(panel_id)
	var insets := PanelAssets.insets(panel_id)
	var surface := Control.new()
	surface.name = surface_name
	surface.custom_minimum_size = source_size
	surface.size = source_size
	surface.clip_contents = true
	surface.mouse_filter = Control.MOUSE_FILTER_STOP
	surface.mouse_force_pass_scroll_events = false
	var artwork := TextureRect.new()
	artwork.name = "Artwork"
	artwork.texture = null
	artwork.set_anchors_preset(Control.PRESET_FULL_RECT)
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	artwork.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var frame := TownUiTheme.surface("slate") if panel_id == MINIMAP_PANEL_ID else TownUiTheme.wood_panel()
	artwork.draw.connect(func() -> void:
		artwork.draw_style_box(frame, Rect2(Vector2.ZERO, artwork.size))
	)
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


## 延用内容安全区，木框和内衬独立随面板绘制。
func _apply_fixed_panel(panel: PanelContainer, panel_id: String) -> void:
	var insets := PanelAssets.insets(panel_id)
	var spacing := TownUiTheme.wood_panel() if panel_id == MESSAGES_PANEL_ID else TownUiTheme.bottom_panel()
	spacing.content_margin_left = insets.x
	spacing.content_margin_top = insets.y
	spacing.content_margin_right = insets.z
	spacing.content_margin_bottom = insets.w
	panel.add_theme_stylebox_override("panel", spacing)
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _apply_native_button_art(button: Button, _file_name: String, source_size: Vector2) -> void:
	button.custom_minimum_size = source_size
	button.clip_contents = true
	TownUiTheme.apply_button_theme(button)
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
	# 只改变亮度，保持 HUD 命中框和 F10 缩放不动。移出按钮时不重复触发回弹。
	if not is_pressed and not button.get_meta("press_active", false):
		return
	button.set_meta("press_active", is_pressed)
	if button.has_meta("press_tween"):
		button.get_meta("press_tween").kill()
	var feedback := button.create_tween().set_ignore_time_scale()
	button.set_meta("press_tween", feedback)
	if is_pressed:
		feedback.tween_property(button, "modulate", Color(0.78, 0.76, 0.72), 0.04)
	else:
		feedback.tween_property(button, "modulate", Color(1.12, 1.08, 1.02), 0.08)
		feedback.tween_property(button, "modulate", Color.WHITE, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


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
