extends HBoxContainer

const PanelAssets = preload("res://src/ui/panel_assets.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const TooltipPlacement = preload("res://src/ui/tooltip_placement.gd")

signal release_requested(worker_id: String)

var _pressed_id := ""
var _empty_style := TownUiTheme.surface("slot", 2, 2)
var _part_time_style := TownUiTheme.surface("blue", 2, 2)


func _init() -> void:
	name = "WorksiteSlots"
	add_theme_constant_override("separation", TownUiTheme.GAP_SMALL)
	for index in 4:
		var slot := Button.new()
		slot.name = "Slot%d" % (index + 1)
		slot.custom_minimum_size = Vector2(52, 38)
		slot.expand_icon = true
		TownUiTheme.apply_button_theme(slot, "gold")
		slot.add_theme_constant_override("icon_max_width", 32)
		slot.add_theme_constant_override("h_separation", 2)
		slot.add_theme_color_override("icon_disabled_color", Color.WHITE)
		slot.add_theme_color_override("font_disabled_color", TownUiTheme.TEXT_PRIMARY)
		for state in ["normal", "hover", "pressed"]:
			var style := slot.get_theme_stylebox(state)
			style.set_content_margin_all(2)
		# 按下到松开之间可能发生调岗，不能解除后来补位的工人。
		slot.button_down.connect(func() -> void: _pressed_id = slot.get_meta("worker_id"))
		slot.pressed.connect(func() -> void:
			if not _pressed_id.is_empty() and _pressed_id == slot.get_meta("worker_id"):
				release_requested.emit(_pressed_id)
		)
		add_child(slot)


func refresh(capacity: int, workers: Array) -> void:
	visible = capacity > 0
	for index in get_child_count():
		var slot := get_child(index) as Button
		slot.visible = index < capacity
		if not slot.visible:
			continue
		var worker: Dictionary = workers[index] if index < workers.size() else {}
		var fixed := bool(worker.get("fixed", false))
		slot.disabled = not fixed
		slot.focus_mode = Control.FOCUS_ALL if fixed else Control.FOCUS_NONE
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if fixed else Control.CURSOR_ARROW
		slot.set_meta("worker_id", worker.get("id", ""))
		var tip := "空位 · 拖入工人驻厂，或双击建筑呼叫空闲兼职"
		if worker.is_empty():
			slot.icon = null
			slot.text = "空位"
		else:
			slot.icon = PanelAssets.workerPortrait(worker.avatar_index)
			slot.text = "驻" if fixed else "兼"
			tip = worker.display_name + (" · 固定驻厂，点击解除" if fixed else " · 兼职")
		slot.accessibility_name = tip
		slot.set_meta(TooltipPlacement.TEXT_META, tip)
		if not fixed:
			slot.add_theme_stylebox_override("disabled", _empty_style if worker.is_empty() else _part_time_style)
