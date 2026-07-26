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
const CONTENT_LEFT := 30
const CONTENT_TOP := 56
const CONTENT_RIGHT := 30
const CONTENT_BOTTOM := 50
const DETAIL_SECTION_HEIGHT := 216.0
const DETAIL_ROW_WIDTH := 112.0
const DETAIL_ROW_HEIGHT := 34.0
const DETAIL_ICON_SIZE := 16.0
const DETAIL_KEY_WIDTH := 28.0
const DETAIL_ROW_GAP := 4
const DETAIL_CATEGORY_FONT_SIZE := 16
const DETAIL_NAME_FONT_SIZE := 24
const DETAIL_ROW_FONT_SIZE := 16
const DETAIL_SHORT_ROW_TEXTURE := "res://assets/ui/processed/inspection_row_sticker_short.png"
const DETAIL_MEDIUM_ROW_TEXTURE := "res://assets/ui/processed/inspection_row_sticker_medium.png"
const DETAIL_LONG_ROW_TEXTURE := "res://assets/ui/processed/inspection_row_sticker_long.png"
const GOLD_ICON_TEXTURE := "res://assets/ui/processed/icon_resource.png"
const WOOD_ICON_TEXTURE := "res://assets/ui/processed/icon_resource_02.png"
const STONE_ICON_TEXTURE := "res://assets/ui/processed/icon_resource_03.png"
const ACTION_UPGRADE_TEXTURE := "res://assets/ui/processed/button_action_07.png"
const ACTION_MOVE_TEXTURE := "res://assets/ui/processed/button_action_02.png"
const ACTION_DELETE_TEXTURE := "res://assets/ui/processed/button_action_06.png"
const ACTION_BUTTON_HEIGHT := 50.0

var _empty_label: Label
var _content: VBoxContainer
var _details: VBoxContainer
var _name_label: Label
var _category_label: Label
var _texture_rect: TextureRect
var _rows_box: HBoxContainer
var _long_rows: VBoxContainer
var _actions: HBoxContainer


func _ready() -> void:
	# panel_detail 的圆角区域为透明；清除 Panel 默认底色，避免它从透明边缘露出黑框。
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	# 以可用工作区中心作为锚点，固定原生尺寸避开顶部栏和底部建造栏。
	set_anchors_preset(Control.PRESET_CENTER_LEFT)
	offset_left = LEFT_SAFE_MARGIN
	offset_right = LEFT_SAFE_MARGIN + PANEL_SIZE.x
	offset_top = -PANEL_SIZE.y * 0.5 + (TOP_SAFE_HEIGHT - BOTTOM_SAFE_HEIGHT) * 0.5
	offset_bottom = PANEL_SIZE.y * 0.5 + (TOP_SAFE_HEIGHT - BOTTOM_SAFE_HEIGHT) * 0.5
	custom_minimum_size = PANEL_SIZE
	clip_contents = true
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
	margin.add_theme_constant_override("margin_left", CONTENT_LEFT)
	margin.add_theme_constant_override("margin_top", CONTENT_TOP)
	margin.add_theme_constant_override("margin_right", CONTENT_RIGHT)
	margin.add_theme_constant_override("margin_bottom", CONTENT_BOTTOM)
	add_child(margin)
	_content = VBoxContainer.new()
	_content.clip_contents = true
	_content.add_theme_constant_override("separation", 4)
	margin.add_child(_content)

	_empty_label = _make_label("点击地图上的建筑、角色或装饰查看详情", 13, Color("#5b381c"), HORIZONTAL_ALIGNMENT_CENTER)
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_content.add_child(_empty_label)

	_details = VBoxContainer.new()
	_details.clip_contents = true
	_details.add_theme_constant_override("separation", 4)
	_content.add_child(_details)
	_category_label = _make_label("", DETAIL_CATEGORY_FONT_SIZE, Color("#43210b"), HORIZONTAL_ALIGNMENT_CENTER)
	_category_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.add_child(_category_label)
	_name_label = _make_label("", DETAIL_NAME_FONT_SIZE, Color("#211006"), HORIZONTAL_ALIGNMENT_CENTER)
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_details.add_child(_name_label)

	var detail_section := VBoxContainer.new()
	# 六张短贴纸在缩略图旁排成两列；三张长贴纸承载升级、占地和存储状态。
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
	frame.custom_minimum_size = Vector2(82.0, 82.0)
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
	_long_rows = VBoxContainer.new()
	_long_rows.add_theme_constant_override("separation", 2)
	detail_section.add_child(_long_rows)

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_details.add_child(spacer)
	_actions = HBoxContainer.new()
	_actions.clip_contents = true
	_actions.add_theme_constant_override("separation", 4)
	_details.add_child(_actions)
	_refresh_safe_visibility()
	clear_inspection()


## 渲染快照；每项数据都是贴在外层木板上的原生尺寸羊皮纸贴纸。
func show_inspection(snapshot: Dictionary) -> void:
	_empty_label.visible = false
	_details.visible = true
	_name_label.text = str(snapshot.get("name", "—"))
	_category_label.text = "类别：%s" % snapshot.get("category", "—")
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
	for row_index in range(mini(6, rows.size())):
		var row: Array = rows[row_index]
		var row_column: VBoxContainer = row_columns[row_index % row_columns.size()]
		if str(row[0]) == "每秒产出" and production_options.size() > 1:
			row_column.add_child(_make_production_selector(production_options, str(snapshot.get("selected_production_id", ""))))
		else:
			row_column.add_child(_make_detail_sticker(str(row[0]), str(row[1]), DETAIL_ROW_WIDTH, DETAIL_SHORT_ROW_TEXTURE, true))
	# 升级、占地和存储状态使用长贴纸，避免资源明细或容量被截断。
	if rows.size() > 6:
		_long_rows.add_child(_make_wide_sticker(str(rows[6][0]), str(rows[6][1]), 224.0, DETAIL_LONG_ROW_TEXTURE))
	if rows.size() > 7:
		_long_rows.add_child(_make_wide_sticker(str(rows[7][0]), str(rows[7][1]), 168.0, DETAIL_MEDIUM_ROW_TEXTURE))
	if rows.size() > 8:
		_long_rows.add_child(_make_wide_sticker(str(rows[8][0]), str(rows[8][1]), 224.0, DETAIL_LONG_ROW_TEXTURE))
	for child in _actions.get_children():
		child.queue_free()
	for action_info: Dictionary in snapshot.get("actions", []):
		_actions.add_child(_make_action_button(action_info))
	_actions.visible = not _actions.get_children().is_empty()


func clear_inspection() -> void:
	_empty_label.visible = true
	_details.visible = false
	_texture_rect.texture = null


func _refresh_safe_visibility() -> void:
	# 当纵向安全区无法容纳原生素材时隐藏，而不是缩放或让它越过底栏。
	visible = get_viewport_rect().size.y >= TOP_SAFE_HEIGHT + BOTTOM_SAFE_HEIGHT + PANEL_SIZE.y


func _make_label(text_value: String, size_value: int, color: Color, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = text_value
	TownUiTheme.apply_label(label, size_value, color, alignment)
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
	selector.add_theme_font_size_override("font_size", 13)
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
	for resource in amounts:
		labels.append("%s %d/s" % [resource, int(amounts[resource])])
	return " ".join(labels)


func _make_wide_sticker(key: String, value: String, width: float, texture_path: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_child(_make_detail_sticker(key, value, width, texture_path, false))
	return row


func _make_detail_sticker(key: String, value: String, width: float, texture_path: String, compact: bool) -> Control:
	var sticker := Control.new()
	sticker.custom_minimum_size = Vector2(width, DETAIL_ROW_HEIGHT)
	sticker.clip_contents = true
	sticker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backdrop := TextureRect.new()
	backdrop.texture = load(texture_path) as Texture2D
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sticker.add_child(backdrop)
	var content := HBoxContainer.new()
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.add_theme_constant_override("separation", 2)
	content.offset_left = 5
	content.offset_top = 5
	content.offset_right = -5
	content.offset_bottom = -5
	sticker.add_child(content)
	var icon := TextureRect.new()
	icon.texture = load(_detail_icon_path(key, value)) as Texture2D
	icon.custom_minimum_size = Vector2(DETAIL_ICON_SIZE, DETAIL_ICON_SIZE)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(icon)
	var key_label := _make_label(_compact_key(key) if compact else key, DETAIL_ROW_FONT_SIZE, Color("#4a250e"))
	key_label.custom_minimum_size = Vector2(DETAIL_KEY_WIDTH if compact else 32.0, 0.0)
	key_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	key_label.clip_text = true
	content.add_child(key_label)
	var value_label := _make_label(value, DETAIL_ROW_FONT_SIZE, Color("#211006"))
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	value_label.clip_text = true
	content.add_child(value_label)
	return sticker


func _compact_key(key: String) -> String:
	match key:
		"建造消耗":
			return "建耗"
		"每秒消耗":
			return "秒耗"
		"每秒产出":
			return "秒产"
		"运行状态":
			return "状态"
	return key


func _detail_icon_path(key: String, value: String) -> String:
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
	button.tooltip_text = str(action_info.get("tooltip", ""))
	button.disabled = not action_info.get("enabled", true)
	button.custom_minimum_size = Vector2(0.0, ACTION_BUTTON_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_stylebox_override("normal", _action_style(Color("#5d351fc4"), Color("#b07931")))
	button.add_theme_stylebox_override("hover", _action_style(Color("#8d5f2cdd"), Color("#f0c664")))
	button.add_theme_stylebox_override("pressed", _action_style(Color("#321b0de6"), Color("#d09742")))
	button.add_theme_stylebox_override("disabled", _action_style(Color("#2b2b2bd9"), Color("#77736a")))
	button.add_theme_stylebox_override("focus", _action_style(Color("#755029cc"), Color("#ffe29a")))
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var art := TextureRect.new()
	art.name = "Art"
	art.texture = load(_action_texture_path(action)) as Texture2D
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	art.offset_left = 5
	art.offset_top = 5
	art.offset_right = 45
	art.offset_bottom = -5
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(art)

	var label := _make_label(str(action_info.get("label", "")), 15, Color("#fff0b0"), HORIZONTAL_ALIGNMENT_CENTER)
	label.name = "Label"
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 42
	label.offset_right = -4
	button.add_child(label)
	_set_action_visual(button, false)
	button.mouse_entered.connect(func() -> void: _set_action_visual(button, true))
	button.mouse_exited.connect(func() -> void: _set_action_visual(button, false))
	button.focus_entered.connect(func() -> void: _set_action_visual(button, true))
	button.focus_exited.connect(func() -> void: _set_action_visual(button, false))
	button.button_down.connect(func() -> void: _set_action_visual(button, true, true))
	button.button_up.connect(func() -> void: _set_action_visual(button, button.is_hovered()))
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


func _set_action_visual(button: Button, highlighted: bool, pressed := false) -> void:
	var art := button.get_node("Art") as TextureRect
	var label := button.get_node("Label") as Label
	if button.disabled:
		art.modulate = Color("#55555299")
		label.add_theme_color_override("font_color", Color("#aaa69d"))
		return
	if pressed:
		art.modulate = Color("#b88d57")
		label.add_theme_color_override("font_color", Color("#ffe09a"))
		return
	art.modulate = Color("#fff2c5") if highlighted else Color.WHITE
	label.add_theme_color_override("font_color", Color("#fff5c2") if highlighted else Color("#fff0b0"))


func _frame_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#3c2514cc")
	style.border_color = Color("#9f6d32")
	style.set_border_width_all(TownUiTheme.BORDER_WIDTH)
	style.set_corner_radius_all(3)
	return style


func _action_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(TownUiTheme.BORDER_WIDTH)
	style.set_corner_radius_all(3)
	return style
