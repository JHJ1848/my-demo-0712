extends Button
class_name IconButton

const TownUiTheme = preload("res://src/ui/ui_theme.gd")

## Button with caller-provided icon and label, suitable for palettes and toolbars.
@export var label_text: String = ""
@export var icon_texture: Texture2D
@export_file("*.png") var icon_path: String = ""
@export var icon_max_size := 40


func _ready() -> void:
	TownUiTheme.apply_text_style(self, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
	_refresh()
	_mouse_feedback()


func set_item(value_text: String, texture: Texture2D = null, texture_path: String = "") -> void:
	self.label_text = value_text
	icon_texture = texture
	icon_path = texture_path
	_refresh()


func set_icon(texture: Texture2D = null, texture_path: String = "") -> void:
	icon_texture = texture
	icon_path = texture_path
	_refresh()


func _refresh() -> void:
	if not is_inside_tree():
		return
	text = label_text
	icon = icon_texture if icon_texture else _load_icon()
	expand_icon = true
	add_theme_constant_override("icon_max_width", icon_max_size)


func _load_icon() -> Texture2D:
	if icon_path.is_empty():
		return null
	return load(icon_path) as Texture2D


func _mouse_feedback() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button_down.connect(func() -> void: _set_pressed_visual(true))
	button_up.connect(func() -> void: _set_pressed_visual(false))
	mouse_exited.connect(func() -> void: _set_pressed_visual(false))
	resized.connect(func() -> void: pivot_offset = size * 0.5)
	pivot_offset = size * 0.5


func _set_pressed_visual(pressed_state: bool) -> void:
	pivot_offset = size * 0.5
	scale = Vector2(0.94, 0.94) if pressed_state else Vector2.ONE
	modulate = Color(0.72, 0.72, 0.68, 1.0) if pressed_state else Color.WHITE
