extends Window

const GameOptions = preload("res://src/world/town_game_options.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const PanelAssets = preload("res://src/ui/panel_assets.gd")
const PREFERRED_SIZE := Vector2i(620, 620)
const UNITS := {
	"master_volume": "%",
	"camera_smoothing_speed": "%", "camera_mouse_sensitivity": "%", "camera_wasd_sensitivity": "%",
	"scarcity_refresh_s": "秒", "demand_horizon_s": "秒", "wait_half_s": "秒", "coverage_band_ratio": "倍",
	"distance_half_cells": "格", "run_entry_cells": "格", "grid_radius": "格",
	"gather_rate": "件/秒", "grid_major_width": "像素",
}

var _fields := {}
var _readouts := {}
var _save_timer: Timer
var _scroll: ScrollContainer
var _panel: PanelContainer


func _ready() -> void:
	GameOptions.apply_master_volume()
	process_mode = Node.PROCESS_MODE_ALWAYS
	title = "游戏选项"
	borderless = true
	transparent_bg = true
	transparent = true
	unresizable = true
	visibility_changed.connect(func() -> void:
		if not visible:
			GameOptions.flush_changes()
	)
	transient = true
	exclusive = true
	content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	close_requested.connect(_close)
	window_input.connect(_on_window_input)
	get_parent().get_viewport().size_changed.connect(_fit_to_parent)


func _build_contents() -> void:
	_panel = PanelContainer.new()
	_panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_panel.add_theme_stylebox_override("panel", TownUiTheme.wood_panel())
	add_child(_panel)
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.35
	_save_timer.ignore_time_scale = true
	_save_timer.timeout.connect(GameOptions.flush_changes)
	add_child(_save_timer)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	_panel.add_child(layout)
	layout.add_child(TownUiTheme.dialog_heading(title))
	_scroll = ScrollContainer.new()
	_scroll.name = "OptionsScroll"
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	TownUiTheme.apply_scroll_theme(_scroll)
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
			var group_title := _label(group, TownUiTheme.FONT_ICON, TownUiTheme.ACCENT_COBALT)
			group_title.custom_minimum_size.y = 30
			section.add_child(group_title)
			var divider := TownUiTheme.ornament("guild-divider", Vector2(138, 16))
			divider.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
			divider.offset_left = -138
			divider.offset_right = 0
			divider.offset_top = -8
			divider.offset_bottom = 8
			group_title.add_child(divider)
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
		TownUiTheme.apply_button_theme(button, "blue" if caption == "关闭" else "wood")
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
	var caption := _label(title_text, TownUiTheme.FONT_BODY, TownUiTheme.PAPER_INK)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(caption)
	if key == "camera_smoothing":
		var toggle := Button.new()
		toggle.name = "Value"
		toggle.toggle_mode = true
		toggle.accessibility_name = title_text
		toggle.custom_minimum_size = Vector2(82, 34)
		TownUiTheme.apply_button_theme(toggle, "blue")
		toggle.toggled.connect(func(enabled: bool) -> void: _set_option(key, float(enabled)))
		row.add_child(toggle)
		_fields[key] = toggle
		return
	var unit: String = UNITS.get(key, "")
	var limits := "1 或 5 秒" if key == "scarcity_refresh_s" else ("%s – %s %s" % [String.num(spec["min"]), String.num(spec["max"]), unit]).strip_edges()
	var field := HSlider.new()
	field.name = "Value"
	field.min_value = spec["min"]
	field.max_value = spec["max"]
	field.step = spec["step"]
	field.scrollable = false
	field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	field.accessibility_name = "%s（%s）" % [title_text, limits]
	field.tooltip_text = field.accessibility_name
	if key == "scarcity_refresh_s":
		field.tooltip_text += "\n仅影响派工，资源栏每秒更新"
	caption.mouse_filter = Control.MOUSE_FILTER_PASS
	caption.tooltip_text = field.tooltip_text
	TownUiTheme.apply_slider_theme(field)
	field.value_changed.connect(func(value: float) -> void: _set_option(key, value))
	field.drag_ended.connect(func(_changed: bool) -> void: GameOptions.flush_changes())
	row.add_child(field)
	var readout := _label("", TownUiTheme.FONT_BODY, TownUiTheme.PAPER_INK)
	readout.name = "CurrentValue"
	readout.custom_minimum_size.x = 82
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.set_meta("unit", unit)
	row.add_child(readout)
	_readouts[key] = readout
	_fields[key] = field


func _label(caption: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	TownUiTheme.apply_paper_label(label, font_size, color)
	return label


func open() -> void:
	if _fields.is_empty():
		_build_contents()
	_refresh_values()
	_scroll.scroll_vertical = 0
	show()
	_fit_to_parent()
	var first: Control = _fields.values()[0]
	first.grab_focus()


func _fit_to_parent() -> void:
	if visible and _panel:
		var parent_view := get_parent().get_viewport()
		# Size text in display pixels when the main game's logical canvas is scaled down.
		var canvas_scale := parent_view.get_final_transform().get_scale().abs().min(Vector2.ONE) if is_embedded() else Vector2.ONE
		var available := Vector2i(parent_view.get_visible_rect().size * canvas_scale)
		# 让窗口统一映射显示尺寸，滚动与点击都使用完整的逻辑坐标。
		var logical := PREFERRED_SIZE.min(available - Vector2i(20, 48)).max(Vector2i.ONE)
		size = Vector2i((Vector2(logical) / canvas_scale).round())
		content_scale_size = logical
		# 窄窗优先给图标、标题、读数及滚动条留足空间，整列滑轨一起缩短。
		var track_width := clampf(logical.x - 276, 64, 232)
		for field: Control in _fields.values():
			if field is HSlider:
				field.custom_minimum_size = Vector2(track_width, 34)
		_panel.size = logical
		oversampling_override = maxf(1.0, 1.0 / canvas_scale.x)
		move_to_center()


func _reset_defaults() -> void:
	GameOptions.reset_defaults()
	_refresh_values()


func _set_option(key: String, value: float) -> void:
	# 拖动时即时试听和刷新实际值，松开、暂停输入或关闭时合并落盘。
	GameOptions.set_value(key, value, false)
	_refresh_field(key)
	_save_timer.start()


func _refresh_values() -> void:
	for key: String in _fields:
		_refresh_field(key)


func _refresh_field(key: String) -> void:
	if key == "camera_smoothing":
		var toggle: Button = _fields[key]
		var enabled := GameOptions.get_value(key) == 1.0
		toggle.set_pressed_no_signal(enabled)
		toggle.text = "已开启" if enabled else "已关闭"
		var speed: HSlider = _fields["camera_smoothing_speed"]
		speed.editable = enabled
		speed.get_parent().modulate.a = 1.0 if enabled else 0.6
		return
	var field: HSlider = _fields[key]
	var readout: Label = _readouts[key]
	var value := GameOptions.get_value(key)
	field.set_value_no_signal(value)
	var unit: String = readout.get_meta("unit")
	# 0.25 等步长必须按真实数值显示，不能按数量级截成一位小数。
	readout.text = String.num(value).trim_suffix(".0") + ("" if unit in ["", "%"] else " ") + unit


func _exit_tree() -> void:
	GameOptions.flush_changes()


func _close() -> void:
	hide()


func _on_window_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		set_input_as_handled()
		_close()
