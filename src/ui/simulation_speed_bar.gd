extends HBoxContainer

const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const SimulationSpeed = preload("res://src/world/simulation_speed.gd")

const ROW_HEIGHT := 48.0
const MIN_SCALE := 0.85

var _clock: SimulationSpeed
var _rates: Array[Button] = []
var _gather := CheckBox.new()
var _messages: Control
var _tray: Control


func _init(clock: SimulationSpeed, _progress: Control) -> void:
	name = "SimulationSpeedBar"
	_clock = clock
	set_meta("ui_layout_editor_locked", true)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_constant_override("separation", TownUiTheme.GAP_SMALL)
	for rate in 4:
		var button := Button.new()
		button.name = "Pause" if rate == 0 else "Speed%d" % rate
		button.text = "暂停" if rate == 0 else "%d×" % rate
		button.custom_minimum_size = Vector2(60, ROW_HEIGHT)
		button.pressed.connect(_choose.bind(rate, button))
		_rates.append(button)
		add_child(button)
	_gather.name = "AutoGather"
	_gather.text = "自动采集"
	_gather.custom_minimum_size = Vector2(126, ROW_HEIGHT)
	_gather.alignment = HORIZONTAL_ALIGNMENT_CENTER
	TownUiTheme.apply_button_theme(_gather)
	_gather.add_theme_font_size_override("font_size", TownUiTheme.FONT_ICON)
	_gather.add_theme_stylebox_override("pressed", TownUiTheme.surface("blue", 8, 5))
	_gather.add_theme_stylebox_override("hover_pressed", TownUiTheme.surface("blue", 8, 5, Color(1.2, 1.2, 1.2)))
	_gather.toggled.connect(_toggle_gather)
	add_child(_gather)
	_clock.changed.connect(_show_rate)
	_show_rate(_clock.rate)


func _ready() -> void:
	_messages = get_node("../HintPanel")
	_tray = get_node("../BottomPanel")
	_messages.item_rect_changed.connect(_dock, CONNECT_DEFERRED)
	_tray.item_rect_changed.connect(_dock, CONNECT_DEFERRED)
	get_viewport().size_changed.connect(_dock, CONNECT_DEFERRED)
	_dock()


func _toggle_gather(enabled: bool) -> void:
	if not _gather.has_focus(true):
		_gather.release_focus()
	var town := _clock.get_parent()
	town.handle_ui_action("toggle_auto_gather", {"enabled": enabled})
	sync_gather(town.get_town_automation_state().auto_gather_enabled)


func sync_gather(enabled: bool) -> void:
	_gather.set_pressed_no_signal(enabled)


func _choose(rate: int, button: Button) -> void:
	# 鼠标点选不留下隐藏焦点，避免下一次空格拖屏触发按钮。键盘导航保留焦点。
	if not button.has_focus(true):
		button.release_focus()
	_clock.select(rate)


func _show_rate(rate: int) -> void:
	# 自动采集是独立勾选状态，不参与倍速高亮与暂停恢复。
	for button: Button in _rates:
		var selected := button.get_index() == rate
		TownUiTheme.apply_button_theme(button, "gold" if selected else "wood")
		button.add_theme_font_size_override("font_size", TownUiTheme.FONT_ICON)
		if button.get_index() == 0:
			button.text = "继续" if selected else "暂停"
			button.tooltip_text = "恢复暂停前的速度" if selected else "暂停小镇模拟"
		else:
			button.tooltip_text = "以 %d 倍速度运行小镇" % button.get_index()


## 左下沿建造栏上缘停靠，默认宽度与消息框一致。窄窗隐藏消息框时仍可调整速度。
func _dock() -> void:
	var tray := _tray.get_global_rect()
	var view := get_viewport().get_visible_rect().size
	var width := _messages.get_global_rect().size.x if _messages.visible else size.x
	reset_size()
	scale = Vector2.ONE * minf(maxf(MIN_SCALE, width / size.x), view.x / size.x)
	var gap := TownUiTheme.GAP_MEDIUM * scale.y
	position = Vector2(tray.position.x, tray.position.y - gap - size.y * scale.y).clamp(Vector2.ZERO, view - size * scale)
