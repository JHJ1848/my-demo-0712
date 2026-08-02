class_name InspectionPanel
extends Panel

const TownUiTheme = preload("res://src/ui/ui_theme.gd")

signal action_requested(action: String)
signal production_selected(production_id: String)

## 左侧详情面板只投影 main 的只读快照，不回读世界或经济节点。
## panel_detail 保持原始 382×442 像素；HUD 布局缩放后仍保留紧凑呈现。

const PANEL_SIZE := Vector2(382.0, 442.0)
const TOP_SAFE_HEIGHT := 72.0
const BOTTOM_SAFE_HEIGHT := 156.0
const LEFT_SAFE_MARGIN := 16.0
const CONTENT_LEFT := 38.0
const CONTENT_TOP := 64.0
const CONTENT_RIGHT := 38.0
const CONTENT_BOTTOM := 56.0
const DETAIL_SECTION_HEIGHT := 190.0
const DETAIL_ROW_WIDTH := 101.0
const DETAIL_LONG_ROW_WIDTH := 204.0
const DETAIL_ROW_HEIGHT := 36.0
const DETAIL_ICON_SIZE := 28.0
const DETAIL_KEY_WIDTH := 26.0
const DETAIL_LONG_KEY_WIDTH := 56.0
const DETAIL_ROW_GAP := 2
## 贴纸素材四周有约 8px 羊皮纸撕边（短/长贴纸实边为 x∈[8,105]/[8,217]），内容按实边内缩。
const STICKER_PAD_LEFT := 9.0
const STICKER_PAD_RIGHT := 8.0
const STICKER_PAD_VERTICAL := 5.0
## 字号体系：名称为最大标题，类别/空态为小字辅助，数据行与按钮各统一一档。
const DETAIL_NAME_FONT_SIZE := 20
const DETAIL_META_FONT_SIZE := 12
const DETAIL_ROW_FONT_SIZE := 19
const DETAIL_BUTTON_FONT_SIZE := 14
## 贴纸按 keys 白名单渲染（main 的快照承载全部数据，面板只挑有决策价值的行）。
const STICKER_SHORT_KEYS := ["等级", "建造消耗", "工人", "每秒消耗", "每秒产出", "资源", "存量"]
const STICKER_LONG_KEYS := ["升级", "占地", "运行状态", "状态"]
const DETAIL_SHORT_ROW_TEXTURE := "res://assets/ui/processed/inspection_row_sticker_short.png"
const DETAIL_LONG_ROW_TEXTURE := "res://assets/ui/processed/inspection_row_sticker_long.png"
const GOLD_ICON_TEXTURE := "res://assets/ui/processed/icon_resource.png"
const WOOD_ICON_TEXTURE := "res://assets/ui/processed/icon_resource_02.png"
const STONE_ICON_TEXTURE := "res://assets/ui/processed/icon_resource_03.png"
const ACTION_UPGRADE_TEXTURE := "res://assets/ui/processed/button_action_07.png"
const ACTION_MOVE_TEXTURE := "res://assets/ui/processed/button_action_02.png"
const ACTION_DELETE_TEXTURE := "res://assets/ui/processed/button_action_06.png"
const ACTION_BUTTON_HEIGHT := 42.0
## 统一存储网格：宽固定 5 格，容量决定总格数并向下换行；每格最多一件物品。
const STORAGE_COLUMNS := 5
const STORAGE_CELL_SIZE := 16.0
const STORAGE_CELL_GAP := 2
const STORAGE_VISIBLE_ROWS := 4
## 缩略图框与两列短贴纸（3×34+2×2）等高对齐。
const THUMBNAIL_SIZE := 96.0
## 存储空格降低存在感，与已占格形成空/满对比。
const STORAGE_EMPTY_FILL := Color("#3c251440")
const STORAGE_EMPTY_BORDER := Color("#9f6d3233")

var _empty_label: Label
var _content: VBoxContainer
var _details: VBoxContainer
var _name_label: Label
var _category_badge: Label
var _texture_rect: TextureRect
var _rows_box: HBoxContainer
var _long_rows: VBoxContainer
var _storage_box: VBoxContainer
var _actions_box: VBoxContainer
var _actions_row: HBoxContainer

var _custom_tooltip: PanelContainer
var _custom_tooltip_label: Label
var _tooltip_controls: Array[Dictionary] = []

var _toggle_button: Button
var _is_expanded: bool = false
var _drawer_tween: Tween


func _ready() -> void:
	# panel_detail 的圆角区域为透明；清除 Panel 默认底色，避免它从透明边缘露出黑框。
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	# 以可用工作区中心作为锚点，固定原生尺寸避开顶部栏和底部建造栏。
	set_anchors_preset(Control.PRESET_CENTER_LEFT)
	offset_left = -PANEL_SIZE.x + 14.0
	offset_right = 14.0
	offset_top = -PANEL_SIZE.y * 0.5 + (TOP_SAFE_HEIGHT - BOTTOM_SAFE_HEIGHT) * 0.5
	offset_bottom = PANEL_SIZE.y * 0.5 + (TOP_SAFE_HEIGHT - BOTTOM_SAFE_HEIGHT) * 0.5
	custom_minimum_size = PANEL_SIZE
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	get_viewport().size_changed.connect(_refresh_safe_visibility)

	var backdrop := TextureRect.new()
	backdrop.texture = load("res://assets/ui/processed/panel_detail.png") as Texture2D
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.clip_contents = true
	margin.add_theme_constant_override("margin_left", int(CONTENT_LEFT))
	margin.add_theme_constant_override("margin_top", int(CONTENT_TOP))
	margin.add_theme_constant_override("margin_right", int(CONTENT_RIGHT))
	margin.add_theme_constant_override("margin_bottom", int(CONTENT_BOTTOM))
	add_child(margin)
	_content = VBoxContainer.new()
	_content.clip_contents = true
	_content.add_theme_constant_override("separation", 4)
	margin.add_child(_content)

	_empty_label = _make_label("点击地图上的建筑、角色或装饰查看详情", DETAIL_META_FONT_SIZE, Color("#5b381c"), HORIZONTAL_ALIGNMENT_CENTER)
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_content.add_child(_empty_label)

	_details = VBoxContainer.new()
	_details.clip_contents = true
	_details.add_theme_constant_override("separation", 4)
	_content.add_child(_details)
	# 标题行：名称独占左侧，类别做成右上角小徽章，建立"大字=名称、小标签=类别"层级。
	var title_row := HBoxContainer.new()
	title_row.clip_contents = true
	title_row.add_theme_constant_override("separation", 6)
	_details.add_child(title_row)
	_name_label = _make_label("", DETAIL_NAME_FONT_SIZE, Color("#211006"))
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_row.add_child(_name_label)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", _badge_style())
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(badge)
	var badge_margin := MarginContainer.new()
	badge_margin.add_theme_constant_override("margin_left", 6)
	badge_margin.add_theme_constant_override("margin_top", 2)
	badge_margin.add_theme_constant_override("margin_right", 6)
	badge_margin.add_theme_constant_override("margin_bottom", 2)
	badge_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(badge_margin)
	_category_badge = _make_label("", DETAIL_META_FONT_SIZE, Color("#f2dfac"), HORIZONTAL_ALIGNMENT_CENTER)
	badge_margin.add_child(_category_badge)

	var detail_section := VBoxContainer.new()
	# 六张短贴纸在缩略图旁排成两列；两张长贴纸承载升级与占地，右侧留给统一存储网格。
	detail_section.custom_minimum_size = Vector2(0.0, DETAIL_SECTION_HEIGHT)
	detail_section.clip_contents = true
	detail_section.add_theme_constant_override("separation", 4)
	_details.add_child(detail_section)
	var compact_row := HBoxContainer.new()
	compact_row.custom_minimum_size = Vector2(0.0, DETAIL_ROW_HEIGHT * 3.0 + 4.0)
	compact_row.clip_contents = true
	compact_row.add_theme_constant_override("separation", 6)
	detail_section.add_child(compact_row)
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(THUMBNAIL_SIZE, THUMBNAIL_SIZE)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.clip_contents = true
	frame.add_theme_stylebox_override("panel", _frame_style())
	compact_row.add_child(frame)
	var image_margin := MarginContainer.new()
	image_margin.add_theme_constant_override("margin_left", 4)
	image_margin.add_theme_constant_override("margin_top", 4)
	image_margin.add_theme_constant_override("margin_right", 4)
	image_margin.add_theme_constant_override("margin_bottom", 4)
	frame.add_child(image_margin)
	_texture_rect = TextureRect.new()
	_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image_margin.add_child(_texture_rect)

	_rows_box = HBoxContainer.new()
	_rows_box.clip_contents = true
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", DETAIL_ROW_GAP)
	compact_row.add_child(_rows_box)
	# 下半区左列是长贴纸，右列是存储网格；角色没有长贴纸时网格自然靠左。
	# 两侧顶部对齐，长贴纸与"存储 n/n"标签从同一基线开始。
	var lower_row := HBoxContainer.new()
	lower_row.clip_contents = true
	lower_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	lower_row.add_theme_constant_override("separation", 6)
	detail_section.add_child(lower_row)
	_long_rows = VBoxContainer.new()
	_long_rows.add_theme_constant_override("separation", 2)
	lower_row.add_child(_long_rows)
	_storage_box = VBoxContainer.new()
	_storage_box.add_theme_constant_override("separation", 2)
	lower_row.add_child(_storage_box)

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_details.add_child(spacer)
	_actions_box = VBoxContainer.new()
	_actions_box.clip_contents = true
	_actions_box.add_theme_constant_override("separation", TownUiTheme.GAP_SMALL)
	_details.add_child(_actions_box)

	var actions_title := _make_label("操作", TownUiTheme.FONT_ICON, TownUiTheme.TEXT_TITLE)
	_actions_box.add_child(actions_title)

	_actions_row = HBoxContainer.new()
	_actions_row.clip_contents = true
	_actions_row.add_theme_constant_override("separation", TownUiTheme.GAP_SMALL)
	_actions_box.add_child(_actions_row)

	# 右侧抽屉收放拉手按钮
	_toggle_button = Button.new()
	_toggle_button.name = "DrawerToggle"
	_toggle_button.text = "▶"
	_toggle_button.tooltip_text = "收起/展开 详情面板"
	_toggle_button.custom_minimum_size = Vector2(24.0, 50.0)
	_toggle_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_toggle_button.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_toggle_button.offset_left = -2.0
	_toggle_button.offset_top = -30.0
	_toggle_button.offset_right = 22.0
	_toggle_button.offset_bottom = 30.0
	_apply_toggle_style(_toggle_button)
	_toggle_button.pressed.connect(_toggle_drawer)
	add_child(_toggle_button)

	_custom_tooltip = PanelContainer.new()
	_custom_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_custom_tooltip.top_level = true
	_custom_tooltip.visible = false
	var tooltip_style = StyleBoxFlat.new()
	tooltip_style.bg_color = Color("#211006e6")
	tooltip_style.border_color = Color("#5d351f")
	tooltip_style.set_border_width_all(1)
	tooltip_style.set_content_margin_all(8)
	tooltip_style.set_corner_radius_all(4)
	_custom_tooltip.add_theme_stylebox_override("panel", tooltip_style)
	_custom_tooltip_label = _make_label("", 13, Color("#f5d990"))
	_custom_tooltip.add_child(_custom_tooltip_label)
	add_child(_custom_tooltip)

	_refresh_safe_visibility()
	clear_inspection()

func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		if _custom_tooltip:
			_custom_tooltip.visible = false
		return

	var mpos := get_viewport().get_mouse_position()
	var hovered_text := ""

	var i := 0
	while i < _tooltip_controls.size():
		var item: Dictionary = _tooltip_controls[i]
		var wr: WeakRef = item["ref"]
		var ctrl = wr.get_ref() as Control
		if ctrl == null or not ctrl.is_inside_tree():
			_tooltip_controls.remove_at(i)
		else:
			if ctrl.is_visible_in_tree() and ctrl.get_global_rect().has_point(mpos):
				hovered_text = str(item["text"])
			i += 1

	if hovered_text != "":
		if not _custom_tooltip.visible or _custom_tooltip_label.text != hovered_text:
			_custom_tooltip_label.text = hovered_text
			_custom_tooltip.size = Vector2.ZERO
		_custom_tooltip.visible = true
		
		var screen_size := get_viewport_rect().size
		var final_pos := mpos + Vector2(15.0, -_custom_tooltip.size.y - 15.0)
		if final_pos.x + _custom_tooltip.size.x > screen_size.x:
			final_pos.x = mpos.x - _custom_tooltip.size.x - 15.0
		if final_pos.y < 0:
			final_pos.y = mpos.y + 25.0
		_custom_tooltip.global_position = final_pos
	else:
		if _custom_tooltip:
			_custom_tooltip.visible = false

func _bind_custom_tooltip(control: Control, text: String) -> void:
	control.tooltip_text = ""
	_tooltip_controls.append({"ref": weakref(control), "text": text})

func _apply_toggle_style(btn: Button) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#5d351fe6")
	style.border_color = Color("#b07931")
	style.set_border_width_all(2)
	style.corner_radius_top_left = 0
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_right = 6
	style.corner_radius_bottom_left = 0
	btn.add_theme_stylebox_override("normal", style)
	var hover_style := style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color("#8d5f2c")
	hover_style.border_color = Color("#f0c664")
	btn.add_theme_stylebox_override("hover", hover_style)
	btn.add_theme_color_override("font_color", Color("#f2dfac"))
	btn.add_theme_font_size_override("font_size", 12)


func _toggle_drawer() -> void:
	set_expanded(not _is_expanded, true)


func set_expanded(expand: bool, animate: bool = true) -> void:
	_is_expanded = expand
	_toggle_button.text = "◀" if expand else "▶"
	var target_left := LEFT_SAFE_MARGIN if expand else (-PANEL_SIZE.x + 28.0)
	var target_right := (LEFT_SAFE_MARGIN + PANEL_SIZE.x) if expand else 28.0

	if _drawer_tween and _drawer_tween.is_running():
		_drawer_tween.kill()

	if animate and is_inside_tree():
		_drawer_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_drawer_tween.tween_property(self, "offset_left", target_left, 0.22)
		_drawer_tween.tween_property(self, "offset_right", target_right, 0.22)
	else:
		offset_left = target_left
		offset_right = target_right


## 渲染快照；每项数据都是贴在外层木板上的原生尺寸羊皮纸贴纸。
func show_inspection(snapshot: Dictionary) -> void:
	_empty_label.visible = false
	_details.visible = true
	_name_label.text = str(snapshot.get("name", "—"))
	_category_badge.text = str(snapshot.get("category", "—"))
	_texture_rect.texture = snapshot.get("texture", null)
	for child in _rows_box.get_children():
		child.free()
	for child in _long_rows.get_children():
		child.free()
	var row_columns := [_make_row_column(), _make_row_column()]
	for column: VBoxContainer in row_columns:
		_rows_box.add_child(column)
	var rows: Array = snapshot["rows"]
	var production_options: Array = snapshot.get("production_options", [])
	
	var short_index := 0
	for row: Array in rows:
		if short_index >= 6:
			break
		var key := str(row[0])
		if not STICKER_SHORT_KEYS.has(key) or key == "建造消耗":
			continue
		var row_column: VBoxContainer = row_columns[short_index % row_columns.size()]
		if key == "每秒产出" and production_options.size() > 1:
			row_column.add_child(_make_production_selector(production_options, str(snapshot.get("selected_production_id", ""))))
		else:
			row_column.add_child(_make_detail_sticker(key, str(row[1]), DETAIL_ROW_WIDTH, DETAIL_SHORT_ROW_TEXTURE, true))
		short_index += 1
	# 升级与占地统一使用 224 宽长贴纸：中贴纸素材两侧有 20px 透明边，混用会导致左缘参差。
	for row: Array in rows:
		if STICKER_LONG_KEYS.has(str(row[0])) and str(row[0]) != "升级":
			_long_rows.add_child(_make_wide_sticker(str(row[0]), str(row[1])))
	_update_storage(snapshot.get("storage", {}))
	for child in _actions_row.get_children():
		child.queue_free()
	var actions: Array = snapshot.get("actions", [])
	for action_info: Dictionary in actions:
		_actions_row.add_child(_make_action_button(action_info))
	_actions_box.visible = not actions.is_empty()
	set_expanded(true, true)


func clear_inspection() -> void:
	_empty_label.visible = true
	_details.visible = false
	_texture_rect.texture = null
	set_expanded(false, true)



func _refresh_safe_visibility() -> void:
	# 当纵向安全区无法容纳原生素材时隐藏，而不是缩放或让它越过底栏。
	visible = get_viewport_rect().size.y >= TOP_SAFE_HEIGHT + BOTTOM_SAFE_HEIGHT + PANEL_SIZE.y


func _make_label(text_value: String, size_value: int, _color: Color, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = text_value
	TownUiTheme.apply_label(label, size_value, TownUiTheme.TEXT_PRIMARY, alignment)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_row_column() -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(DETAIL_ROW_WIDTH, 0.0)
	column.add_theme_constant_override("separation", 2)
	return column


func _make_production_selector(options: Array, selected_id: String) -> OptionButton:
	var selector := OptionButton.new()
	selector.name = "ProductionSelector"
	selector.custom_minimum_size = Vector2(DETAIL_ROW_WIDTH, DETAIL_ROW_HEIGHT)
	selector.tooltip_text = "选择生产对象"
	selector.add_theme_font_size_override("font_size", DETAIL_ROW_FONT_SIZE)
	selector.add_theme_color_override("font_color", Color("#211006"))
	selector.add_theme_stylebox_override("normal", _action_style(Color("#ead196"), Color("#7a4b1e")))
	selector.add_theme_stylebox_override("hover", _action_style(Color("#f5e1aa"), Color("#ad7631")))
	for option: Dictionary in options:
		var output := _format_output(option.get("output_per_second", {}))
		selector.add_item("%s %s" % [option.get("name", "生产"), output])
		selector.set_item_metadata(selector.item_count - 1, option["id"])
		if str(option["id"]) == selected_id:
			selector.select(selector.item_count - 1)
	selector.item_selected.connect(func(index: int) -> void:
		production_selected.emit(str(selector.get_item_metadata(index)))
	)
	return selector


func _format_output(amounts: Dictionary) -> String:
	var labels: Array[String] = []
	var names := {"gold": "金币", "wood": "木材", "coal": "煤炭", "crop": "农作物", "food": "食物", "iron_ore": "铁矿", "copper_ore": "铜矿", "iron_ingot": "铁锭", "copper_ingot": "铜锭", "water": "水", "stone": "石材"}
	for resource in amounts:
		var res_name = names.get(resource, resource)
		labels.append("%s %d/s" % [res_name, int(amounts[resource])])
	return " ".join(labels)


func _make_wide_sticker(key: String, value: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_child(_make_detail_sticker(key, value, DETAIL_LONG_ROW_WIDTH, DETAIL_LONG_ROW_TEXTURE, false))
	return row


func _make_detail_sticker(key: String, value: String, width: float, texture_path: String, compact: bool) -> Control:
	var sticker := Control.new()
	sticker.custom_minimum_size = Vector2(width, DETAIL_ROW_HEIGHT)
	sticker.clip_contents = true
	sticker.mouse_filter = Control.MOUSE_FILTER_STOP
	_bind_custom_tooltip(sticker, _compact_key(key))
	
	var content := HBoxContainer.new()
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 6)
	content.offset_left = STICKER_PAD_LEFT
	content.offset_top = STICKER_PAD_VERTICAL
	content.offset_right = -STICKER_PAD_RIGHT
	content.offset_bottom = -STICKER_PAD_VERTICAL
	sticker.add_child(content)
	
	var icon := TextureRect.new()
	icon.texture = load(_detail_icon_path(key, value)) as Texture2D
	icon.custom_minimum_size = Vector2(DETAIL_ICON_SIZE, DETAIL_ICON_SIZE)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(icon)
	
	var final_value := value
	var value_color := Color("#211006")
	var has_color_override := false
	
	var font_size := DETAIL_ROW_FONT_SIZE
	
	if key == "运行状态" or key == "状态":
		if value == "运行":
			final_value = "运转中"
			value_color = Color("#59a041")
			has_color_override = true
		elif value == "前往中":
			final_value = "工人前往中"
			value_color = Color("#d28b3a")
			has_color_override = true
		elif value == "缺工" or value == "闲置":
			final_value = "闲置中"
			value_color = Color("#8a8a8a")
			has_color_override = true
	elif key == "每秒产出" or key == "每秒消耗":
		if value == "无":
			final_value = "0/s"
		else:
			var num := ""
			for i in value.length():
				if value[i].is_valid_int() or value[i] == ".":
					num += value[i]
			if num != "":
				final_value = num + "/s"
				
	var value_label := _make_label(final_value, font_size, Color.WHITE)
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	value_label.clip_text = true
	if has_color_override:
		value_label.add_theme_color_override("font_color", value_color)
	content.add_child(value_label)
	
	return sticker


## 统一存储网格：capacity 决定格子总数（宽 5 居左向右递增），items 按格序放置无背景板图标。
func _update_storage(storage: Dictionary) -> void:
	for child in _storage_box.get_children():
		child.free()
	_storage_box.visible = not storage.is_empty()
	if storage.is_empty():
		return
	var capacity := int(storage.get("capacity", 0))
	var items: Array = storage.get("items", [])
	_storage_box.add_child(_make_label("存储 %d/%d" % [items.size(), capacity], DETAIL_META_FONT_SIZE, Color("#43210b")))
	var grid := GridContainer.new()
	grid.name = "StorageGrid"
	grid.columns = STORAGE_COLUMNS
	grid.add_theme_constant_override("h_separation", STORAGE_CELL_GAP)
	grid.add_theme_constant_override("v_separation", STORAGE_CELL_GAP)
	for slot_index in range(capacity):
		grid.add_child(_make_storage_cell(str(items[slot_index]) if slot_index < items.size() else ""))
	var row_count := ceili(capacity / float(STORAGE_COLUMNS))
	if row_count <= STORAGE_VISIBLE_ROWS:
		_storage_box.add_child(grid)
		return
	# 大容量（如仓库 200）超过 4 行时在固定窗口内滚动，滚动条做窄样式避免挤压网格。
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(
		STORAGE_COLUMNS * STORAGE_CELL_SIZE + (STORAGE_COLUMNS - 1) * STORAGE_CELL_GAP + 5.0,
		STORAGE_VISIBLE_ROWS * STORAGE_CELL_SIZE + (STORAGE_VISIBLE_ROWS - 1) * STORAGE_CELL_GAP)
	var bar := scroll.get_v_scroll_bar()
	for style_name in ["scroll", "scroll_focus", "grabber", "grabber_highlight", "grabber_pressed"]:
		var thin := StyleBoxFlat.new()
		thin.bg_color = Color("#9f6d32") if style_name.begins_with("grabber") else Color("#3c251480")
		thin.set_content_margin_all(2.0)
		bar.add_theme_stylebox_override(style_name, thin)
	scroll.add_child(grid)
	_storage_box.add_child(scroll)


func _make_storage_cell(resource_id: String) -> Control:
	var cell := Panel.new()
	cell.custom_minimum_size = Vector2(STORAGE_CELL_SIZE, STORAGE_CELL_SIZE)
	cell.add_theme_stylebox_override("panel", _storage_cell_style(resource_id.is_empty()))
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if resource_id.is_empty():
		return cell
	# 物品图标使用无背景板素材，在格内四向居中。
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.texture = load("res://assets/ui/processed/resource-icon-%s.png" % resource_id.replace("_", "-")) as Texture2D
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 1
	icon.offset_top = 1
	icon.offset_right = -1
	icon.offset_bottom = -1
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(icon)
	return cell


func _storage_cell_style(empty: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	# 空格降低存在感，与已占格形成空/满对比。
	style.bg_color = STORAGE_EMPTY_FILL if empty else Color("#3c251480")
	style.border_color = STORAGE_EMPTY_BORDER if empty else Color("#9f6d3266")
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	return style


func _compact_key(key: String) -> String:
	match key:
		"建造消耗":
			return "建耗"
		"每秒消耗":
			return "消耗"
		"每秒产出":
			return "产出"
		"运行状态":
			return "状态"
	return key


func _detail_icon_path(key: String, value: String) -> String:
	if key == "工人" or key == "居民":
		return "res://assets/ui/processed/resource-icon-residents.png"
	if key == "等级":
		return "res://assets/ui/processed/button_action_05.png"
	if key == "运行状态":
		return "res://assets/ui/processed/production-status-operating-v2.png"
	if key.contains("占地"):
			return STONE_ICON_TEXTURE
	if key.contains("消耗") or key.contains("产出"):
		if value.contains("煤") or value.contains("石"):
			return STONE_ICON_TEXTURE
		return WOOD_ICON_TEXTURE
	if key.contains("位置"):
		return STONE_ICON_TEXTURE
	return GOLD_ICON_TEXTURE


func _make_action_button(action_info: Dictionary) -> Button:
	var button := Button.new()
	var action := str(action_info.get("action", ""))
	button.name = "Action_%s" % action
	if action_info.has("tooltip") and str(action_info["tooltip"]) != "":
		_bind_custom_tooltip(button, str(action_info["tooltip"]))
	button.disabled = not action_info.get("enabled", true)
	button.custom_minimum_size = Vector2(0.0, ACTION_BUTTON_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_stylebox_override("normal", _action_style(Color("#5d351fc4"), Color("#b07931")))
	button.add_theme_stylebox_override("hover", _action_style(Color("#8d5f2cdd"), Color("#f0c664")))
	button.add_theme_stylebox_override("pressed", _action_style(Color("#321b0de6"), Color("#d09742")))
	button.add_theme_stylebox_override("disabled", _action_style(Color("#2b2b2bd9"), Color("#77736a")))
	button.add_theme_stylebox_override("focus", _action_style(Color("#755029cc"), Color("#ffe29a")))

	# Set margins for the button
	for s in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box: StyleBoxFlat = button.get_theme_stylebox(s)
		box.content_margin_left = 4
		box.content_margin_top = 4
		box.content_margin_right = 4
		box.content_margin_bottom = 4

	button.text = str(action_info.get("label", ""))
	button.icon = load(_action_texture_path(action)) as Texture2D
	button.expand_icon = true
	button.add_theme_constant_override("h_separation", 6)
	
	button.add_theme_font_size_override("font_size", TownUiTheme.FONT_ICON)
	button.add_theme_color_override("font_color", TownUiTheme.TEXT_PRIMARY)
	button.add_theme_color_override("font_hover_color", TownUiTheme.TEXT_ACCENT)
	button.add_theme_color_override("font_pressed_color", TownUiTheme.TEXT_TITLE)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.5))
	button.add_theme_color_override("font_outline_color", Color.BLACK)
	button.add_theme_constant_override("outline_size", 4)
	
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(func() -> void:
		if not button.disabled:
			action_requested.emit(action)
	)
	return button


func _action_texture_path(action: String) -> String:
	match action:
		"升级":
			return ACTION_UPGRADE_TEXTURE
		"移动":
			return ACTION_MOVE_TEXTURE
		"删除":
			return ACTION_DELETE_TEXTURE
	return ACTION_MOVE_TEXTURE


func _frame_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#3c2514cc")
	style.border_color = Color("#9f6d32")
	style.set_border_width_all(TownUiTheme.BORDER_WIDTH)
	style.set_corner_radius_all(3)
	return style


func _badge_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#3c2514cc")
	style.border_color = Color("#9f6d32")
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	return style


func _action_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(TownUiTheme.BORDER_WIDTH)
	style.set_corner_radius_all(3)
	return style
