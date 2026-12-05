extends Window

const GameOptions = preload("res://src/world/town_game_options.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const PanelAssets = preload("res://src/ui/panel_assets.gd")
const PREFERRED_SIZE := Vector2i(520, 520)
const UNITS := {
	"scarcity_refresh_s": "秒", "demand_horizon_s": "秒", "wait_half_s": "秒", "coverage_band_ratio": "倍",
	"demand_weight_5s": "权重", "demand_weight_10s": "权重", "demand_weight_30s": "权重",
	"distance_half_cells": "格", "run_entry_cells": "格", "grid_radius": "格",
	"gather_rate": "件/秒", "grid_major_width": "像素", "grid_fade_power": "指数",
}

var _fields := {}
var _scroll: ScrollContainer


func _ready() -> void:
	title = "游戏选项"
	transient = true
	exclusive = true
	content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	close_requested.connect(_close)
	window_input.connect(_on_window_input)
	get_parent().get_viewport().size_changed.connect(_fit_to_parent)


func _build_contents() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", TownUiTheme.industrial_panel())
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	panel.add_child(layout)
	_scroll = ScrollContainer.new()
	_scroll.name = "OptionsScroll"
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	TownUiTheme.apply_scroll_theme(_scroll)
	# Keep the spinner arrows clear of the industrial scrollbar's custom-width track.
	_scroll.add_theme_constant_override("scrollbar_h_separation", ceili(_scroll.get_v_scroll_bar().custom_minimum_size.x) + TownUiTheme.GAP_SMALL)
	layout.add_child(_scroll)
	var groups := VBoxContainer.new()
	groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	groups.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	_scroll.add_child(groups)
	var sections := {}
	# 分组、范围、步长和当前值都读同一配置，新增参数会直接出现在所属组。
	for spec: Dictionary in GameOptions.get_definitions():
		var group: String = spec["group"]
		if not sections.has(group):
			var section := VBoxContainer.new()
			groups.add_child(section)
			section.add_child(_label(group, TownUiTheme.FONT_ICON, TownUiTheme.TEXT_TITLE))
			sections[group] = section
		_add_field(sections[group], spec)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	layout.add_child(footer)
	for caption: String in ["恢复默认", "关闭"]:
		var button := Button.new()
		button.text = caption
		button.name = "ResetDefaults" if caption == "恢复默认" else "Close"
		button.custom_minimum_size = Vector2(82, 32)
		TownUiTheme.apply_button_theme(button)
		button.pressed.connect(_reset_defaults if caption == "恢复默认" else _close)
		footer.add_child(button)


func _add_field(section: VBoxContainer, spec: Dictionary) -> void:
	var key: String = spec["key"]
	var title_text: String = spec["label"].trim_suffix("（秒）")
	var row := HBoxContainer.new()
	row.name = key
	row.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	section.add_child(row)
	if key.begins_with("resource_priority_"):
		var icon := TextureRect.new()
		icon.texture = PanelAssets.resourceIcon(key.trim_prefix("resource_priority_"), false)
		icon.custom_minimum_size = Vector2(24, 24)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.tooltip_text = title_text
		row.add_child(icon)
	var captions := VBoxContainer.new()
	captions.alignment = BoxContainer.ALIGNMENT_CENTER
	captions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	captions.add_theme_constant_override("separation", 0)
	row.add_child(captions)
	var caption := _label(title_text, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	captions.add_child(caption)
	var unit: String = UNITS.get(key, "权重" if key.begins_with("priority_") or key.begins_with("resource_priority_") else "系数")
	var digits := step_decimals(spec["step"])
	var limits := "派工 1 或 5 秒，资源栏每秒更新" if key == "scarcity_refresh_s" else "%s – %s %s" % [String.num(spec["min"], digits), String.num(spec["max"], digits), spec.get("unit", unit)]
	captions.add_child(_label(limits, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_MUTED))
	if key == "scarcity_refresh_s":
		var choices := OptionButton.new()
		choices.name = "Value"
		choices.custom_minimum_size = Vector2(92, 34)
		choices.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		choices.accessibility_name = title_text
		TownUiTheme.apply_button_theme(choices)
		for seconds: int in [1, 5]:
			choices.add_item("%d 秒" % seconds, seconds)
		choices.item_selected.connect(func(index: int) -> void: _set_option(key, choices.get_item_id(index)))
		row.add_child(choices)
		_fields[key] = choices
		return
	var field := SpinBox.new()
	field.name = "Value"
	field.min_value = spec["min"]
	field.max_value = spec["max"]
	field.step = spec["step"]
	field.set_value_no_signal(GameOptions.get_value(key))
	field.custom_minimum_size = Vector2(92, 34)
	field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var edit := field.get_line_edit()
	edit.accessibility_name = "%s（%s）" % [title_text, limits]
	edit.select_all_on_focus = true
	TownUiTheme.apply_text_style(edit, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
	edit.add_theme_stylebox_override("normal", TownUiTheme.inset_panel())
	field.value_changed.connect(func(value: float) -> void: _set_option(key, value))
	row.add_child(field)
	_fields[key] = field


func _label(caption: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	TownUiTheme.apply_label(label, font_size, color)
	return label


func open() -> void:
	if _fields.is_empty():
		_build_contents()
	_refresh_values()
	_scroll.scroll_vertical = 0
	show()
	_fit_to_parent()
	var first: Control = _fields.values()[0]
	if first is SpinBox:
		first = first.get_line_edit()
	first.grab_focus()


func _fit_to_parent() -> void:
	if visible:
		var parent_view := get_parent().get_viewport()
		# Size text in display pixels when the main game's logical canvas is scaled down.
		var canvas_scale := parent_view.get_final_transform().get_scale().abs().min(Vector2.ONE) if is_embedded() else Vector2.ONE
		var available := Vector2i(parent_view.get_visible_rect().size * canvas_scale)
		content_scale_size = PREFERRED_SIZE.min(available - Vector2i(20, 48)).max(Vector2i.ONE)
		size = Vector2i((Vector2(content_scale_size) / canvas_scale).round())
		move_to_center()


func _reset_defaults() -> void:
	GameOptions.reset_defaults()
	_refresh_values()


func _set_option(key: String, value: float) -> void:
	GameOptions.set_value(key, value)
	# The shared config may reject a change such as clearing the last demand weight.
	_refresh_values()


func _refresh_values() -> void:
	for key: String in _fields:
		var field: Control = _fields[key]
		var value := GameOptions.get_value(key)
		if field is OptionButton:
			field.select(field.get_item_index(int(value)))
		else:
			(field as SpinBox).set_value_no_signal(value)


func _close() -> void:
	var edit := gui_get_focus_owner()
	if edit is LineEdit and edit.get_parent() is SpinBox:
		(edit.get_parent() as SpinBox).apply()
	hide()


func _on_window_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		set_input_as_handled()
		_close()
