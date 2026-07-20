extends CanvasLayer

## HUD geometry uses a 1980 × 1080 reference canvas and uniform root scaling.

const UI_ASSET_ROOT := "res://assets/ui/processed"
const ResourceValueBarScript = preload("res://src/ui/resource_value_bar.gd")
const MinimapControlScript = preload("res://src/ui/minimap_control.gd")
const InspectionPanelScript = preload("res://src/ui/inspection_panel.gd")
const UiLayoutEditorScript = preload("res://src/ui/ui_layout_editor.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")

const RESOURCE_BAR_ORDER := ["gold", "wood", "coal", "crop", "food", "iron_ore", "copper_ore", "iron_ingot", "copper_ingot", "water", "residents"]
const RESOURCE_ICON_FRAME := "resource-icon-frame.png"
const HUD_BASELINE := Vector2(1980.0, 1080.0)
const HUD_BASE_SAFE_MARGIN := 24.0
const BUILD_TRAY_SIZE := Vector2(1075.0, 152.0)
const BUILD_TRAY_HEIGHT := 194.0
const BUILD_TAB_SIZE := Vector2(92.0, 30.0)
const TITLE_DEFAULT_SCALE := 1.27
const TOP_RESOURCE_DEFAULT_SCALE := 1.18
const MINIMAP_DEFAULT_SCALE := 0.87
const SHORTCUT_DEFAULT_SCALE := 0.93
const INSPECTION_DEFAULT_SCALE := 1.08
const BOTTOM_DEFAULT_SCALE := 1.55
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
	"residents": {"name": "居民", "icon": "resource-icon-residents.png"},
}

var _minimap: MinimapControl
var _inspection_panel: InspectionPanel
var _resource_bars: Dictionary = {}
var _menu_surface: Control
var _minimap_surface: Control
var _shortcut_button: Button
var _title_plaque: PanelContainer
var _top_resource_board: Control
var _layout_editor
var _construction_info: PanelContainer
var _construction_info_label: Label
var _build_tabs: Control
var _selected_build_tab: Button
var _construction_geometry_ready := false
var _economy
var _worker_manager


func _ready() -> void:
	# Mount first so F10 is handled before normal HUD controls receive editor input.
	_layout_editor = UiLayoutEditorScript.new()
	_layout_editor.name = "UiLayoutEditor"
	add_child(_layout_editor)
	_compose_fixed_shell()
	_add_resource_strip()
	_add_minimap()
	_add_shortcut_menu()
	_add_build_tabs()
	_add_inspection_panel()
	_add_construction_info()
	call_deferred("_finish_layout_root_setup")
	get_viewport().size_changed.connect(_refresh_compact_visibility)


func _process(_delta: float) -> void:
	if _minimap:
		var camera := get_parent().get_node_or_null("Camera2D") as Camera2D
		if camera:
			_minimap.set_camera_world_position(camera.global_position)
	if _construction_info and _construction_info.visible:
		var viewport_size := get_viewport().get_visible_rect().size
		var info_size := _construction_info.get_combined_minimum_size()
		_construction_info.position = (get_viewport().get_mouse_position() + Vector2(18.0, 18.0)).min(viewport_size - info_size)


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

	var resource_surface := _native_surface("TopResourceBoard", "panel_top_resource_bar.png", TownUiTheme.TOP_RESOURCE_SIZE, Vector4i(18, 12, 18, 12))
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
	# Pure tray art must not become a draggable child or a reparent drop target.
	tray_artwork.set_meta("ui_layout_editor_locked", true)
	# The card layout occupies the full tray rect. Its containers must not intercept
	# clicks in the tab strip that belongs to the Backdrop sibling below it.
	($BottomPanel/Margin as MarginContainer).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tray_content := $BottomPanel/Margin/Content as MarginContainer
	tray_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray_content.add_theme_constant_override("margin_left", 54)
	tray_content.add_theme_constant_override("margin_top", 72)
	tray_content.add_theme_constant_override("margin_right", 54)
	tray_content.add_theme_constant_override("margin_bottom", 16)
	($BottomPanel/Margin/Content/ItemBar as HBoxContainer).child_entered_tree.connect(_queue_construction_card_fit)


func _add_resource_strip() -> void:
	var surface := _top_resource_board
	var content := surface.get_node("Content") as MarginContainer
	var strip := GridContainer.new()
	strip.name = "ResourceStrip"
	strip.columns = TownUiTheme.TOP_RESOURCE_COLUMNS
	strip.add_theme_constant_override("h_separation", 6)
	strip.add_theme_constant_override("v_separation", 6)
	content.add_child(strip)
	for resource in RESOURCE_BAR_ORDER:
		var value_bar := ResourceValueBarScript.new()
		value_bar.name = "%sValue" % resource.capitalize()
		value_bar.clip_contents = true
		value_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value_bar.custom_minimum_size = Vector2(112.0, 37.0)
		value_bar.icon_size = Vector2(30.0, 30.0)
		value_bar.add_theme_constant_override("separation", 4)
		value_bar.add_theme_font_size_override("font_size", 13)
		value_bar.add_theme_color_override("font_color", TownUiTheme.TEXT_PRIMARY)
		value_bar.set_resource(RESOURCE_BAR_CONFIG[resource]["name"], "0", _resource_icon(resource), "", _resource_icon_frame())
		_resource_bars[resource] = value_bar
		strip.add_child(value_bar)


func bind_economy(economy) -> void:
	_economy = economy
	economy.resources_changed.connect(_on_economy_resources_changed)
	economy.housing_changed.connect(_on_housing_changed)
	_on_economy_resources_changed(economy.get_snapshot())
	_refresh_resident_amount()


func bind_worker_manager(worker_manager) -> void:
	_worker_manager = worker_manager
	_refresh_resident_amount()


func _on_economy_resources_changed(snapshot: Dictionary) -> void:
	for resource in RESOURCE_BAR_ORDER:
		if resource == "residents":
			continue
		var bar: ResourceValueBar = _resource_bars[resource]
		bar.set_amount(_format_amount(snapshot[resource]))
	_refresh_resident_amount()


func _on_housing_changed(_capacity: int) -> void:
	_refresh_resident_amount()


func _refresh_resident_amount() -> void:
	if not _economy:
		return
	var worker_count: int = _worker_manager.get_worker_count() if _worker_manager else 0
	var amount := "%d/%d" % [worker_count, _economy.get_housing_capacity()]
	var bar: ResourceValueBar = _resource_bars.get("residents")
	if bar and bar.amount_text != amount:
		bar.set_amount(amount)


func _format_amount(value: int) -> String:
	return "%.1fK" % (value / 1000.0) if value >= 1000 else str(value)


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
	grid.columns = 3
	grid.custom_minimum_size = Vector2(345, 220)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", TownUiTheme.GAP_SMALL)
	grid.add_theme_constant_override("v_separation", TownUiTheme.GAP_SMALL)
	menu.get_node("Content").add_child(grid)
	for action in [["背包", "inventory"], ["商店", "shop"], ["科技", "technology"], ["地图", "map_center"], ["邮件", "mail"], ["设置", "settings"]]:
		var action_button := Button.new()
		action_button.text = action[0]
		action_button.custom_minimum_size = TownUiTheme.ACTION_SIZE
		_apply_native_button_art(action_button, "button_action.png", TownUiTheme.ACTION_SIZE)
		action_button.pressed.connect(_dispatch_action.bind(action[1], null))
		grid.add_child(action_button)


func _toggle_menu() -> void:
	var is_open := not _menu_surface.visible
	_menu_surface.visible = is_open
	_minimap_surface.visible = not is_open
	$BottomPanel.visible = not is_open


func _add_build_tabs() -> void:
	# Tabs belong to the construction module instead of floating over the world.
	var tabs := Control.new()
	tabs.name = "BuildTabs"
	tabs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tabs.offset_left = 54.0
	tabs.offset_top = 10.0
	tabs.offset_right = 54.0 + BUILD_TAB_SIZE.x * 5.0 + TownUiTheme.GAP_SMALL * 4.0
	tabs.offset_bottom = 10.0 + BUILD_TAB_SIZE.y
	tabs.z_index = 2
	tabs.mouse_filter = Control.MOUSE_FILTER_STOP
	# PanelContainer expands every direct Control child to its content rect. Backdrop is
	# the existing full-size non-Container overlay, so it preserves the 92 × 30 tab rect.
	$BottomPanel/Backdrop.add_child(tabs)
	_build_tabs = tabs
	var tab_index := 0
	for tab in [["基础", "base", "button_action_04.png", "button_action_07.png"], ["生产", "production", "button_action_03.png", "button_action_05.png"], ["存储", "storage", "button_action.png", "button_action_08.png"], ["贸易", "trade", "button_action_02.png", "button_action_06.png"], ["装饰", "decoration", "button_action_04.png", "button_action_07.png"]]:
		var button := Button.new()
		# Dynamic nodes need stable paths so saved editor layouts cannot bind an old
		# @Button@ instance ID to a different tab after a restart.
		button.name = "BuildTab_%s" % tab[1]
		button.custom_minimum_size = BUILD_TAB_SIZE
		button.position = Vector2(tab_index * (BUILD_TAB_SIZE.x + TownUiTheme.GAP_SMALL), 0.0)
		button.size = BUILD_TAB_SIZE
		button.flat = true
		button.set_meta("build_tab_art", tab[2])
		button.set_meta("build_category", tab[0])
		_add_build_tab_content(button, tab[0], tab[3])
		_apply_build_tab_appearance(button, false)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(_on_build_tab_pressed.bind(tab[1], button))
		tabs.add_child(button)
		if _selected_build_tab == null:
			_select_build_tab(button)
		tab_index += 1


func _on_build_tab_pressed(action: String, button: Button) -> void:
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
	for child in _build_tabs.get_children():
		if child is Button and str(child.get_meta("build_category", "")) == category:
			_select_build_tab(child)
			return


func _apply_build_tab_appearance(button: Button, is_selected: bool) -> void:
	# Reuse the historical coloured action-button family at a compact tab footprint.
	var art_file := str(button.get_meta("build_tab_art"))
	button.add_theme_color_override("font_color", TownUiTheme.TEXT_TITLE if is_selected else TownUiTheme.TEXT_PRIMARY)
	button.add_theme_color_override("font_hover_color", TownUiTheme.TEXT_TITLE)
	button.add_theme_color_override("font_pressed_color", TownUiTheme.TEXT_TITLE)
	button.add_theme_stylebox_override("normal", _native_texture_style(art_file, TownUiTheme.button_normal()))
	button.add_theme_stylebox_override("hover", _native_texture_style(art_file, TownUiTheme.button_hover()))
	button.add_theme_stylebox_override("pressed", _native_texture_style(art_file, TownUiTheme.button_pressed()))
	button.add_theme_stylebox_override("focus", _native_texture_style(art_file, TownUiTheme.button_hover()))
	button.modulate = Color.WHITE if is_selected else Color(0.82, 0.82, 0.82, 1.0)


func _add_build_tab_content(button: Button, label_text: String, icon_file: String) -> void:
	var content := HBoxContainer.new()
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 8.0
	content.offset_top = 4.0
	content.offset_right = -8.0
	content.offset_bottom = -4.0
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 3)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(content)
	var icon := TextureRect.new()
	icon.texture = _load_ui_texture(icon_file)
	icon.custom_minimum_size = Vector2(18.0, 18.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(icon)
	var label := Label.new()
	label.text = label_text
	TownUiTheme.apply_label(label, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_TITLE)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(label)


func _add_inspection_panel() -> void:
	_inspection_panel = InspectionPanelScript.new()
	_inspection_panel.name = "InspectionPanel"
	_inspection_panel.action_requested.connect(func(action: String) -> void: _dispatch_action(action))
	add_child(_inspection_panel)


func _add_construction_info() -> void:
	_construction_info = PanelContainer.new()
	_construction_info.name = "ConstructionInfo"
	_construction_info.custom_minimum_size = Vector2(220.0, 66.0)
	_construction_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_construction_info.z_index = 20
	_construction_info.visible = false
	_construction_info.add_theme_stylebox_override("panel", TownUiTheme.card_panel())
	add_child(_construction_info)
	_construction_info_label = Label.new()
	_construction_info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_construction_info_label.add_theme_font_size_override("font_size", TownUiTheme.FONT_SMALL)
	_construction_info_label.add_theme_color_override("font_color", TownUiTheme.TEXT_PRIMARY)
	_construction_info_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_construction_info_label.add_theme_constant_override("outline_size", 2)
	_construction_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_construction_info_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_construction_info.add_child(_construction_info_label)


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
	var tray_artwork := $BottomPanel/Backdrop as TextureRect
	tray_artwork.texture = null
	tray_artwork.self_modulate = Color(1.0, 1.0, 1.0, 0.0)


func _center_layout_root_pivots() -> void:
	for root: Control in [_title_plaque, _top_resource_board, _minimap_surface, _shortcut_button, _menu_surface, _inspection_panel, $HintPanel, $BottomPanel]:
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
	_set_root_rect_position(_top_resource_board, Vector2(
		viewport_size.x - safe_margin - TownUiTheme.TOP_RESOURCE_SIZE.x * TOP_RESOURCE_DEFAULT_SCALE * layout_scale,
		safe_margin,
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
	var tray_size := Vector2((viewport_size.x - safe_margin * 2.0) / layout_scale, BUILD_TRAY_HEIGHT)
	bottom_panel.custom_minimum_size = tray_size
	bottom_panel.size = tray_size
	bottom_panel.scale = Vector2.ONE * layout_scale
	_set_root_rect_position(bottom_panel, Vector2(
		safe_margin,
		viewport_size.y - safe_margin - BUILD_TRAY_HEIGHT * layout_scale,
	))


func _register_layout_roots() -> void:
	_layout_editor.register_root("TitlePlaque", _title_plaque)
	_layout_editor.register_root("TopResourceBoard", _top_resource_board)
	_layout_editor.register_root("Minimap", _minimap_surface)
	_layout_editor.register_root("SettingsEntry", _shortcut_button)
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


## Construction state is projected by main; this board never participates in input hit testing.
func show_construction_info(building_name: String, cost_text: String, footprint: Vector2i, is_valid: bool) -> void:
	_construction_info_label.text = "%s\n成本 %s · 占地 %d×%dm\n%s" % [building_name, cost_text, footprint.x, footprint.y, "可放置" if is_valid else "不可放置"]
	_construction_info.visible = true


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
	var item_bar := $BottomPanel/Margin/Content/ItemBar as HBoxContainer
	item_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	item_bar.add_theme_constant_override("separation", 12)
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
	var item_bar := $BottomPanel/Margin/Content/ItemBar as HBoxContainer
	for button in item_bar.get_children():
		if button is Button:
			button.custom_minimum_size = Vector2(96.0, 82.0)
			button.size_flags_vertical = Control.SIZE_EXPAND_FILL
			for child in button.get_children():
				if child is MarginContainer:
					child.add_theme_constant_override("margin_left", 4)
					child.add_theme_constant_override("margin_top", 2)
					child.add_theme_constant_override("margin_right", 4)
					child.add_theme_constant_override("margin_bottom", 2)
					for stack in child.get_children():
						if stack is VBoxContainer:
							stack.add_theme_constant_override("separation", 0)
							for stack_child in stack.get_children():
								if stack_child is Label:
									stack_child.custom_minimum_size = Vector2(0.0, 18.0)
									stack_child.add_theme_font_size_override("font_size", 10)
								elif stack_child is CenterContainer:
									for image in stack_child.get_children():
										if image is TextureRect:
											image.custom_minimum_size = Vector2(82.0, 62.0)
	var bottom_panel := $BottomPanel as PanelContainer
	_layout_bottom_panel()
	if not _construction_geometry_ready:
		_construction_geometry_ready = true
		# The editor took its first default snapshot before main populated cards. Re-register
		# once so Reset returns to the completed construction module rather than its expanded
		# pre-layout rectangle; a saved user transform is then reapplied by the editor.
		_layout_editor.unregister_root("BottomPanel")
		_layout_editor.register_root("BottomPanel", bottom_panel)


## Atlas cards keep their native source size inside the compact 1075 × 152 build tray.
func configure_build_card(button: Button) -> void:
	button.custom_minimum_size = Vector2(96.0, 82.0)
	button.clip_contents = true
	_apply_native_button_art(button, "button_action.png", TownUiTheme.ACTION_SIZE)
	for child in button.get_children():
		if child is TextureRect:
			child.offset_left = 12.0
			child.offset_top = 30.0
			child.offset_right = -12.0
			child.offset_bottom = -10.0
		elif child is Label:
			child.offset_left = 10.0
			child.offset_top = 8.0
			child.offset_right = -10.0
			child.offset_bottom = 28.0
			child.clip_text = true
	var summary := button.find_child("Label", true, false) as Label
	if summary:
		# Costs and footprint stay in the existing tooltip; the tray only names the build choice.
		summary.text = button.tooltip_text.split(" · ")[0]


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
	var texture := _load_ui_texture("panel_top_resource_bar.png")
	if not texture:
		return TownUiTheme.bottom_panel()
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.texture_margin_left = 44
	style.texture_margin_top = 18
	style.texture_margin_right = 44
	style.texture_margin_bottom = 18
	return style


func _apply_native_button_art(button: Button, file_name: String, source_size: Vector2) -> void:
	button.custom_minimum_size = source_size
	button.clip_contents = true
	button.add_theme_color_override("font_color", TownUiTheme.TEXT_PRIMARY)
	button.add_theme_color_override("font_outline_color", Color.BLACK)
	button.add_theme_constant_override("outline_size", 2)
	button.add_theme_font_size_override("font_size", TownUiTheme.FONT_BODY)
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
