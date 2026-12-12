extends ProgressBar
class_name DynamicProgressBar

const TownUiTheme = preload("res://src/ui/ui_theme.gd")

## Progress is calculated at runtime; no value is embedded in artwork.
@export var show_value_text := true
@export var value_suffix := ""

var _value_label: Label


func _ready() -> void:
	show_percentage = false
	add_theme_stylebox_override("background", TownUiTheme.surface("slot"))
	add_theme_stylebox_override("fill", TownUiTheme.surface("blue"))
	_build_label()
	_refresh_label()


func set_progress(current: float, maximum: float, caption: String = "") -> void:
	max_value = maxf(maximum, 0.0)
	value = clampf(current, 0.0, max_value)
	if not caption.is_empty():
		value_suffix = caption
	_refresh_label()


func set_caption(caption: String) -> void:
	value_suffix = caption
	_refresh_label()


func _build_label() -> void:
	if _value_label:
		return
	_value_label = Label.new()
	TownUiTheme.apply_label(_value_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_CENTER)
	_value_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_value_label)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_refresh_label()


func _refresh_label() -> void:
	if not is_inside_tree() or not _value_label:
		return
	_value_label.visible = show_value_text
	if show_value_text:
		_value_label.text = "%s / %s%s" % [_format_value(value), _format_value(max_value), value_suffix]


func _format_value(number: float) -> String:
	# Counters stay compact while retaining decimal precision when gameplay needs it.
	return str(roundi(number)) if is_equal_approx(number, round(number)) else "%.1f" % number
