extends CanvasLayer

## HUD geometry uses a 1980 × 1080 reference canvas and uniform root scaling.

const UI_ASSET_ROOT := "res://assets/ui/processed"
const ResourceValueBarScript = preload("res://src/ui/resource_value_bar.gd")
const MinimapControlScript = preload("res://src/ui/minimap_control.gd")
const InspectionPanelScript = preload("res://src/ui/inspection_panel.gd")
const UiLayoutEditorScript = preload("res://src/ui/ui_layout_editor.gd")
const MusicPlayerPanelScript = preload("res://src/ui/music_player_panel.gd")
const WorkerMonitorPanelScript = preload("res://src/ui/worker_monitor_panel.gd")
const SaveSlotsPanelScript = preload("res://src/ui/save_slots_panel.gd")
const PanelAssets = preload("res://src/ui/panel_assets.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const TooltipPlacement = preload("res://src/ui/tooltip_placement.gd")
const MousePointerManagerClass = preload("res://src/ui/mouse_pointer_manager.gd")

# 第一行核心资源（决定存亡/扩张），第二行次级生产资源；顺序即网格填充顺序。
const CORE_RESOURCE_ORDER := ["residents", "food", "water", "gold"]
const SECONDARY_RESOURCE_ORDER := ["wood", "stone", "coal", "crop", "iron_ore", "copper_ore", "iron_ingot", "copper_ingot"]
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
const ACTION_PANEL_ID := "ui.panel-kit-v2.action"
# 五行 24px 标签和四道 2px 间隙，刚好占 128px。
const BUILD_RAIL_SIZE := Vector2(114.0, 128.0)
const BUILD_TAB_SIZE := Vector2(114.0, 24.0)
const BUILD_TAB_ICON_SIZE := Vector2(24.0, 24.0)
const BUILD_TAB_GAP := 2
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
var _music_player: MusicPlayerPanelScript
var _music_player_fits := false
var _monitor_surface: Control
var _worker_monitor: WorkerMonitorPanelScript
var _save_slots_panel: SaveSlotsPanelScript
var _auto_gather_button: Button
var _auto_gather_enabled := true
var _auto_gather_track: PanelContainer
var _auto_gather_knob: Panel
var _auto_gather_label: Label
var _auto_gather_status_label: Label
var _auto_gather_tween: Tween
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
var _build_tray_size: Vector2
var _build_tray_insets: Vector4i
var _build_tray_inner_size: Vector2
var _compact_build_art := false
var _construction_geometry_ready := false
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
	_add_shortcut_menu()
	_add_music_player()
	_add_auto_gather_button()
	_add_worker_monitor()
	_add_save_slots_panel()
	_add_build_tabs()
	_add_inspection_panel()
	_add_construction_info()
	_add_build_card_tooltip()
	call_deferred("_finish_layout_root_setup")
	call_deferred("_setup_item_bar_scroller_wrapper")
	get_viewport().size_changed.connect(_refresh_compact_visibility)
	get_viewport().size_changed.connect(_refresh_thumbnail_tiers, CONNECT_DEFERRED)
	($BottomPanel as Control).item_rect_changed.connect(_on_tray_rect_changed, CONNECT_DEFERRED)


func _process(_delta: float) -> void:
	_inspection_panel.set_layout_editing(_layout_editor.is_editing_mode())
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
	title.add_theme_stylebox_override("panel", _native_texture_style("panel_status.png", TownUiTheme.wood_panel()))
	_town_title = $TopBar/TitlePlaque/Margin/Title as Label
	TownUiTheme.apply_label(_town_title, TownUiTheme.FONT_TITLE, TownUiTheme.TEXT_TITLE, HORIZONTAL_ALIGNMENT_CENTER)
	_town_title.clip_text = true
	_add_town_progress()

	var resource_surface := _panel_surface("TopResourceBoard", RESOURCE_PANEL_ID)
	_top_resource_board = resource_surface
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
	TownUiTheme.apply_label(header_title, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_TITLE)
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
	TownUiTheme.apply_label(_hint_status, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_TITLE)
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
	# 2 × 6 项连同间隙占 190 × 296，收在清单规定的 190 × 298 安全区。
	strip.add_theme_constant_override("h_separation", 4)
	strip.add_theme_constant_override("v_separation", 4)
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


func bind_economy(economy) -> void:
	_economy = economy
	economy.town_info_changed.connect(_refresh_town_progress)
	_refresh_town_progress(economy.get_town_snapshot())
	economy.resources_changed.connect(_on_economy_resources_changed)
	economy.housing_changed.connect(_on_housing_changed)
	economy.production_ticked.connect(_on_production_ticked)
	_on_economy_resources_changed(economy.get_snapshot())
	_refresh_resident_amount()


func _add_town_progress() -> void:
	_town_progress = PanelContainer.new()
	_town_progress.name = "TownProgress"
	_town_progress.custom_minimum_size = Vector2(TownUiTheme.STATUS_PANEL_SIZE.x, 48)
	_town_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_town_progress.add_theme_stylebox_override("panel", TownUiTheme.wood_panel())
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
	var track := TownUiTheme.wood_panel()
	track.set_content_margin_all(0)
	track.set_corner_radius_all(3)
	_town_exp.add_theme_stylebox_override("background", track)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = TownUiTheme.WOOD_BORDER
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


func _on_economy_resources_changed(snapshot: Dictionary) -> void:
	for resource in RESOURCE_BAR_ORDER:
		if resource == "residents":
			continue
		var bar: ResourceValueBar = _resource_bars[resource]
		var amount: int = snapshot[resource]
		bar.set_amount(_format_amount(amount))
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
	bar.set_amount_color(TownUiTheme.PAPER_LOSS if capacity > 0 and worker_count >= capacity else TownUiTheme.PAPER_INK)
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
		# 建筑 footprint 换算需要世界格尺寸；minimap 不 preload BuildGrid，由 HUD 侧传入。
		_minimap.set_cell_size(grid.cell_size)
	_minimap.zoom_requested.connect(func() -> void: _dispatch_action("map_center"))
	_minimap.world_position_requested.connect(_on_minimap_position_requested)
	content.add_child(_minimap)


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


## The settings overlay uses a fixed 3 × 2 button grid and replaces the map while open.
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

	var menu := _panel_surface("ShortcutMenuOverlay", DIALOG_PANEL_ID)
	menu.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	menu.offset_left = -TownUiTheme.SAFE_MARGIN - menu.custom_minimum_size.x
	menu.offset_top = TownUiTheme.SHORTCUT_SIZE.y + TownUiTheme.GAP_SMALL
	menu.offset_right = -TownUiTheme.SAFE_MARGIN
	menu.offset_bottom = TownUiTheme.SHORTCUT_SIZE.y + TownUiTheme.GAP_SMALL + menu.custom_minimum_size.y
	menu.visible = false
	add_child(menu)
	_menu_surface = menu
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", TownUiTheme.GAP_LARGE)
	grid.add_theme_constant_override("v_separation", TownUiTheme.GAP_MEDIUM)
	menu.get_node("Content").add_child(grid)
	for action in [["商店", "shop"], ["科技", "technology"], ["重新开始", "restart"], ["存档", "slots"], ["关闭", "settings"]]:
		var action_button := Button.new()
		action_button.name = action[1].capitalize()
		action_button.text = action[0]
		_apply_dialog_button(action_button)
		if action[1] == "settings":
			action_button.pressed.connect(_toggle_menu)
		elif action[1] == "slots":
			action_button.pressed.connect(_open_save_slots)
		else:
			action_button.pressed.connect(_dispatch_action.bind(action[1], null))
		grid.add_child(action_button)


func _add_auto_gather_button() -> void:
	var button := Button.new()
	button.name = "AutoGatherToggle"
	button.text = ""
	var button_size := Vector2(136.0, 36.0)
	button.custom_minimum_size = button_size
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_apply_native_button_art(button, "button_action.png", button_size)
	button.mouse_force_pass_scroll_events = false
	
	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 5)
	button.add_child(hbox)
	
	_auto_gather_label = Label.new()
	_auto_gather_label.text = "自动采集"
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
	_auto_gather_status_label.name = "Status"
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
	_auto_gather_button.accessibility_name = "自动采集 · " + _auto_gather_status_label.text
	var status_color := Color("#78c74a") if is_on else Color("#bcae99")
	TownUiTheme.apply_label(_auto_gather_status_label, TownUiTheme.FONT_SMALL, status_color)
	
	# Leave the same inset on both ends of the 40px track.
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
	_dispatch_action("toggle_auto_gather", {"enabled": not _auto_gather_enabled})
	refresh_town_monitor()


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


## Read one world snapshot per refresh. Toggle art follows the committed backend value.
func refresh_town_monitor() -> void:
	var main := get_parent()
	if not main.has_method("get_town_automation_state"):
		return
	var automation: Dictionary = main.get_town_automation_state()
	var gathering: bool = automation["auto_gather_enabled"]
	if _auto_gather_enabled != gathering:
		_auto_gather_enabled = gathering
		_update_auto_gather_switch_visual(true)
	_worker_monitor.refresh(automation, main.get_worker_monitor_rows())


func _add_save_slots_panel() -> void:
	var surface := _panel_surface("SaveSlotsContent", DIALOG_PANEL_ID)
	_save_slots_panel = SaveSlotsPanelScript.new(get_parent(), surface)
	_save_slots_panel.name = "SaveSlotsPanel"
	_save_slots_panel.hide()
	add_child(_save_slots_panel)


func _open_save_slots() -> void:
	_save_slots_panel.open()
	_toggle_menu()


func _toggle_menu() -> void:
	var is_open := not _menu_surface.visible
	_menu_surface.visible = is_open
	_refresh_compact_visibility()
	set_construction_tray_visible(not is_open)


## Backdrop is reparented beside BottomPanel, so both nodes share tray visibility explicitly.
func set_construction_tray_visible(is_visible: bool) -> void:
	($BottomPanel as Control).visible = is_visible
	($Backdrop as Control).visible = is_visible


func _add_build_tabs() -> void:
	# Backdrop 以托盘安全区为坐标基准，五个标签垂直居中。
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
		_add_build_tab_content(button, tab[0], tab[1])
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
	TownUiTheme.apply_button_theme(button)
	button.add_theme_stylebox_override("normal", TownUiTheme.button_hover() if is_selected else TownUiTheme.button_normal())
	var focus := TownUiTheme.button_hover()
	focus.draw_center = false
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	var label := button.get_node("Label") as Label
	label.add_theme_color_override("font_color", TownUiTheme.TEXT_TITLE if is_selected else TownUiTheme.TEXT_PRIMARY)


func _add_build_tab_content(button: Button, label_text: String, category: String) -> void:
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.texture = PanelAssets.categoryIcon(category, _compact_build_art)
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
	# F10 records the full drawer rect; gameplay starts with the drawer folded.
	_inspection_panel.set_expanded(false, false)
	if get_viewport().get_visible_rect().size.x <= 900.0:
		_inspection_panel.set_compact_hidden(true)
	_decorate_build_palette()
	call_deferred("_finalize_bottom_panel_visuals")


func _finalize_bottom_panel_visuals() -> void:
	# Main's legacy scene state can restore the serialized TextureRect after HUD _ready.
	# Clear it last so only the new native tray frame is drawn.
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
	
	_minimap_surface.scale = Vector2.ONE * MINIMAP_DEFAULT_SCALE * layout_scale
	_set_root_rect_position(_minimap_surface, Vector2(
		viewport_size.x - safe_margin - TownUiTheme.MINIMAP_SIZE.x * MINIMAP_DEFAULT_SCALE * layout_scale,
		safe_margin + TownUiTheme.TOP_RESOURCE_SIZE.y * TOP_RESOURCE_DEFAULT_SCALE * layout_scale + TownUiTheme.GAP_MEDIUM * layout_scale,
	))
	_auto_gather_button.scale = Vector2.ONE * layout_scale
	_set_root_rect_position(_auto_gather_button, Vector2(
		_minimap_surface.get_global_rect().position.x,
		_top_resource_board.get_global_rect().end.y - _auto_gather_button.size.y * layout_scale,
	))
	_shortcut_button.scale = Vector2.ONE * SHORTCUT_DEFAULT_SCALE * layout_scale
	_set_root_rect_position(_shortcut_button, Vector2(
		viewport_size.x - safe_margin - TownUiTheme.SHORTCUT_SIZE.x * SHORTCUT_DEFAULT_SCALE * layout_scale,
		_minimap_surface.get_global_rect().end.y + TownUiTheme.GAP_MEDIUM * layout_scale,
	))
	_menu_surface.scale = Vector2.ONE * SHORTCUT_DEFAULT_SCALE * layout_scale
	_set_root_rect_position(_menu_surface, Vector2(
		viewport_size.x - safe_margin - _menu_surface.size.x * SHORTCUT_DEFAULT_SCALE * layout_scale,
		_minimap_surface.get_global_rect().position.y,
	))
	_inspection_panel.scale = Vector2.ONE * layout_scale
	_set_root_rect_position(_inspection_panel, Vector2(safe_margin, 216.0 * layout_scale))
	var inspection_rect := _inspection_panel.get_global_rect()
	_inspection_panel.set_drawer_dock_x(inspection_rect.position.x)
	_layout_bottom_panel()
	var hint_panel := $HintPanel as PanelContainer
	hint_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hint_panel.custom_minimum_size = TownUiTheme.HINT_PANEL_SIZE
	hint_panel.size = TownUiTheme.HINT_PANEL_SIZE
	# Match the detail's visible width by scaling the entire message frame and contents.
	var hint_scale := inspection_rect.size.x / TownUiTheme.HINT_PANEL_SIZE.x
	hint_panel.scale = Vector2.ONE * hint_scale
	var hint_height := TownUiTheme.HINT_PANEL_SIZE.y * hint_scale
	_set_root_rect_position(hint_panel, Vector2(
		inspection_rect.position.x,
		($BottomPanel as Control).get_global_rect().position.y - TownUiTheme.GAP_MEDIUM * layout_scale - hint_height,
	))
	assert(is_equal_approx(hint_panel.get_global_rect().position.x, inspection_rect.position.x))
	assert(is_equal_approx(hint_panel.get_global_rect().end.x, inspection_rect.end.x))
	assert(hint_panel.get_global_rect().end.y <= ($BottomPanel as Control).get_global_rect().position.y)
	_refresh_compact_visibility()
	_layout_town_progress()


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
	var top := _music_player.get_global_rect().end.y + gap if _minimap_surface.visible or _menu_surface.visible else viewport_rect.position.y
	var fit := minf(preferred_scale, maxf(0.0, (bottom - top) / panel_size.y))
	_monitor_surface.visible = fit > 0.0
	if fit > 0.0:
		_monitor_surface.scale = Vector2.ONE * fit
		_set_root_rect_position(_monitor_surface, Vector2(viewport_rect.end.x, bottom) - panel_size * fit)
		_worker_monitor.set_compact_portraits(TownUiTheme.uses_compact_art(_monitor_surface))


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


func _register_layout_roots() -> void:
	_layout_editor.register_root("TitlePlaque", _title_plaque)
	_layout_editor.register_root("TopResourceBoard", _top_resource_board)
	_layout_editor.register_root("Minimap", _minimap_surface)
	_layout_editor.register_root("SettingsEntry", _shortcut_button)
	_layout_music_player()
	_layout_editor.register_root("MusicPlayer", _music_player)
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
	_auto_gather_button.visible = not narrow
	_inspection_panel.set_compact_hidden(narrow)
	($HintPanel as Control).visible = not narrow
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
	var icon_filename: String = str(config.get("icon", "resource-icon-%s.png" % res_key.replace("_", "-")))
	var res_name: String = str(config.get("name", res_key))
	
	var texture := _load_ui_texture(icon_filename)
	if texture == null:
		texture = load("res://assets/ui/processed/resource-icon-%s.png" % res_key.replace("_", "-")) as Texture2D
	
	icon.texture = texture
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


## 展示建造卡提示：建筑名 + 建造材料（资源 ICON + 数量），定位于卡片正上方居中。
func show_build_card_tooltip(definition: Dictionary, anchor: Control) -> void:
	if _layout_editor.is_editing_mode():
		return
	_build_tooltip_anchor = anchor
	_tooltip_title.text = str(definition.get("name", "建筑"))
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
	_place_hover_tooltip()


func _place_hover_tooltip() -> void:
	var viewport := get_viewport()
	var cursor := MousePointerManagerClass.get_cursor_rect(viewport)
	var tip_size := _build_card_tooltip.size
	var preferred := cursor.position - Vector2(0.0, tip_size.y + TooltipPlacement.GAP)
	if _build_tooltip_anchor != null:
		var anchor_rect := _build_tooltip_anchor.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _build_tooltip_anchor.size)
		preferred = Vector2(anchor_rect.get_center().x - tip_size.x * 0.5, anchor_rect.position.y - tip_size.y - TooltipPlacement.GAP)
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
	_last_construction_info_signature = ""
	_construction_info_requested = false
	_update_construction_info_visibility()


## Keep tracking the preview while a dialog is open so closing it shows the current state.
func _update_construction_info_visibility() -> void:
	_construction_info.visible = _construction_info_requested and not _menu_surface.visible and not _save_slots_panel.visible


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
		TownUiTheme.apply_label(label, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_PRIMARY)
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
	_set_root_rect_position(bottom_panel, Vector2(
		safe_margin,
		viewport_size.y - safe_margin - _build_tray_size.y * bottom_panel.scale.y,
	))
	_construction_fit_frames_remaining -= 1
	if _construction_fit_frames_remaining > 0:
		get_tree().process_frame.connect(_settle_construction_card_frame, CONNECT_ONE_SHOT)
		return
	if not _construction_geometry_ready:
		_construction_geometry_ready = true
		# The editor took its first default snapshot before main populated cards. Re-register
		# once so Reset returns to the completed construction module rather than its expanded
		# pre-layout rectangle; a saved user transform is then reapplied by the editor.
		_layout_editor.unregister_root("BottomPanel")
		_layout_editor.register_root("BottomPanel", bottom_panel)


func _on_tray_rect_changed() -> void:
	var tray := $BottomPanel as Control
	_sync_backdrop_position(tray, tray.scale.x)
	_refresh_thumbnail_tiers()


## Both bitmap tiers occupy the same card and keep the original full-color art.
func configure_build_card(button: Button) -> void:
	var art := TextureRect.new()
	art.name = "Artwork"
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.custom_minimum_size = BUILD_CARD_SIZE
	button.z_index = 1
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	for state in ["hover", "pressed", "hover_pressed", "focus"]:
		var border := TownUiTheme.button_hover()
		border.draw_center = false
		border.set_border_width_all(2)
		button.add_theme_stylebox_override(state, border)
	_set_build_card_art(button)


func _set_build_card_art(button: Button) -> void:
	var art := button.get_node("Artwork") as TextureRect
	art.texture = PanelAssets.buildingThumbnail(button.get_meta("definition_index"), _compact_build_art)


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
	artwork.texture = PanelAssets.texture(panel_id)
	artwork.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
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


## Separate the fixed bitmap from container sizing. The messages root can align
## with the detail panel while its 412px artwork remains centered at native size.
func _apply_fixed_panel(panel: PanelContainer, panel_id: String) -> void:
	var insets := PanelAssets.insets(panel_id)
	var spacing := StyleBoxEmpty.new()
	spacing.content_margin_left = insets.x
	spacing.content_margin_top = insets.y
	spacing.content_margin_right = insets.z
	spacing.content_margin_bottom = insets.w
	panel.add_theme_stylebox_override("panel", spacing)
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var artwork := PanelAssets.texture(panel_id)
	panel.draw.connect(func() -> void:
		panel.draw_texture(artwork, (panel.size - artwork.get_size()) * 0.5)
	)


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


func _apply_dialog_button(button: Button) -> void:
	TownUiTheme.apply_button_theme(button)
	var insets := PanelAssets.insets(ACTION_PANEL_ID)
	var style := StyleBoxTexture.new()
	style.texture = PanelAssets.texture(ACTION_PANEL_ID)
	style.content_margin_left = insets.x
	style.content_margin_top = insets.y
	style.content_margin_right = insets.z
	style.content_margin_bottom = insets.w
	button.custom_minimum_size = PanelAssets.size(ACTION_PANEL_ID)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	button.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate() as StyleBoxTexture
	hover.modulate_color = Color(1.16, 1.12, 1.04)
	button.add_theme_stylebox_override("hover", hover)
	var pressed := style.duplicate() as StyleBoxTexture
	pressed.modulate_color = Color(0.84, 0.82, 0.78)
	button.add_theme_stylebox_override("pressed", pressed)
	var focus := TownUiTheme.button_hover()
	focus.draw_center = false
	button.add_theme_stylebox_override("focus", focus)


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
