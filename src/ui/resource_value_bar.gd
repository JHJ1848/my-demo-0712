extends HBoxContainer
class_name ResourceValueBar

const TownUiTheme = preload("res://src/ui/ui_theme.gd")

## Reusable resource readout. Values and textures are supplied by the caller.
@export var resource_text: String = ""
@export var amount_text: String = ""
@export var icon_texture: Texture2D
@export var frame_texture: Texture2D
@export_file("*.png") var icon_path: String = ""
@export var icon_size := Vector2(28.0, 28.0)

var _icon_box: Control
var _frame: TextureRect
var _icon: TextureRect
var _label: Label
var _delta_label: Label
var _default_font_size: int = 22
var _delta_val: float = 0.0


func _ready() -> void:
	_build_controls()
	_refresh()


func set_resource(text: String, amount: String, texture: Texture2D = null, texture_path: String = "", background: Texture2D = null) -> void:
	resource_text = text
	amount_text = amount
	icon_texture = texture
	icon_path = texture_path
	frame_texture = background
	tooltip_text = text
	_refresh()


func set_amount(amount: String) -> void:
	amount_text = amount
	_refresh()


func set_icon(texture: Texture2D = null, texture_path: String = "") -> void:
	icon_texture = texture
	icon_path = texture_path
	_refresh()


func set_delta(delta_val: float) -> void:
	_delta_val = delta_val
	_refresh()


## 卡片底板样式由 HUD 注入（半透明深色圆角），保持本组件可复用。
func set_card_style(style: StyleBox) -> void:
	add_theme_stylebox_override("panel", style)


func set_font_size(size: int) -> void:
	_default_font_size = size
	_build_controls()
	_refresh()


## 仅给数值部分着色，资源名保持主题色，用于住房满员等预警。
func set_amount_color(color: Color) -> void:
	_build_controls()
	_label.add_theme_color_override("font_color", color)


func _build_controls() -> void:
	if _icon:
		return
	# HBoxContainer 默认无 panel stylebox；加上底板后子节点才有统一内边距。
	add_theme_constant_override("separation", 4)
	_icon_box = Control.new()
	_icon_box.name = "IconBox"
	_icon_box.custom_minimum_size = icon_size
	_icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_box.clip_contents = true
	_icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_icon_box)
	_frame = _make_icon_layer("Frame")
	_icon_box.add_child(_frame)
	_icon = _make_icon_layer("Foreground")
	_icon.z_index = 1
	_icon_box.add_child(_icon)
	var text_box = VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.alignment = BoxContainer.ALIGNMENT_CENTER
	text_box.add_theme_constant_override("separation", -4)
	add_child(text_box)
	
	_delta_label = Label.new()
	TownUiTheme.apply_label(_delta_label, _default_font_size - 6, Color.GREEN)
	_delta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_delta_label.add_theme_constant_override("outline_size", 3)
	_delta_label.add_theme_color_override("font_outline_color", Color(0.15, 0.1, 0.05, 1.0))
	text_box.add_child(_delta_label)
	
	_label = Label.new()
	TownUiTheme.apply_label(_label, _default_font_size, TownUiTheme.TEXT_PRIMARY)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.add_theme_constant_override("outline_size", 4)
	_label.add_theme_color_override("font_outline_color", Color(0.15, 0.1, 0.05, 1.0))
	text_box.add_child(_label)


func _refresh() -> void:
	if not is_inside_tree():
		return
	_build_controls()
	_fit_text(_label, amount_text, _default_font_size)
	
	var delta_str := ""
	if _delta_val > 0.001:
		delta_str = "+%.2f/s" % _delta_val
		_delta_label.add_theme_color_override("font_color", Color(0.4, 0.9, 0.4)) # Bright Green
	elif _delta_val < -0.001:
		delta_str = "%.2f/s" % _delta_val
		_delta_label.add_theme_color_override("font_color", Color(0.9, 0.4, 0.3)) # Bright Red
	else:
		delta_str = "0/s"
		_delta_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6)) # Neutral Gray
	
	if delta_str != "":
		_delta_label.show()
		_fit_text(_delta_label, delta_str, _default_font_size - 6)
	else:
		_delta_label.hide()
		
	_frame.texture = frame_texture
	_icon.texture = icon_texture if icon_texture else _load_icon()


func _fit_text(label: Label, text: String, default_size: int) -> void:
	var font := label.get_theme_font("font")
	var max_width := 45.0 # default assumed available width
	if custom_minimum_size.x > 0:
		max_width = custom_minimum_size.x - icon_size.x - 8.0
	elif size.x > 0:
		max_width = size.x - icon_size.x - 8.0
		
	var current_size := default_size
	while current_size > 10:
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, current_size)
		if text_size.x <= max_width:
			break
		current_size -= 1
	label.add_theme_font_size_override("font_size", current_size)
	label.text = text


func _make_icon_layer(layer_name: String) -> TextureRect:
	var layer := TextureRect.new()
	layer.name = layer_name
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return layer


func _load_icon() -> Texture2D:
	if icon_path.is_empty():
		return null
	return load(icon_path) as Texture2D
