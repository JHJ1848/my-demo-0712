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


func _ready() -> void:
	_build_controls()
	_refresh()


func set_resource(text: String, amount: String, texture: Texture2D = null, texture_path: String = "", background: Texture2D = null) -> void:
	resource_text = text
	amount_text = amount
	icon_texture = texture
	icon_path = texture_path
	frame_texture = background
	_refresh()


func set_amount(amount: String) -> void:
	amount_text = amount
	_refresh()


func set_icon(texture: Texture2D = null, texture_path: String = "") -> void:
	icon_texture = texture
	icon_path = texture_path
	_refresh()


## 卡片底板样式由 HUD 注入（半透明深色圆角），保持本组件可复用。
func set_card_style(style: StyleBox) -> void:
	add_theme_stylebox_override("panel", style)


func set_font_size(size: int) -> void:
	_build_controls()
	_label.add_theme_font_size_override("font_size", size)


## 仅给数值部分着色，资源名保持主题色，用于住房满员等预警。
func set_amount_color(color: Color) -> void:
	_build_controls()
	_label.remove_theme_color_override("font_color")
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
	add_child(_icon_box)
	_frame = _make_icon_layer("Frame")
	_icon_box.add_child(_frame)
	_icon = _make_icon_layer("Foreground")
	_icon.z_index = 1
	_icon_box.add_child(_icon)
	_label = Label.new()
	TownUiTheme.apply_label(_label, TownUiTheme.FONT_RESOURCE, TownUiTheme.TEXT_PRIMARY)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# 数值长短不一时右对齐，避免网格列宽随数字抖动。
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)


func _refresh() -> void:
	if not is_inside_tree():
		return
	_build_controls()
	_label.text = "%s  %s" % [resource_text, amount_text] if not resource_text.is_empty() else amount_text
	_frame.texture = frame_texture
	_icon.texture = icon_texture if icon_texture else _load_icon()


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
