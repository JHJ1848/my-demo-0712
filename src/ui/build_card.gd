extends PanelContainer
class_name BuildCard

const TownUiTheme = preload("res://src/ui/ui_theme.gd")

signal selected(card)

## Build card is data-driven: title, footprint, cost, and texture come from the caller.
@export var item_index := -1
@export var title_text: String = ""
@export var detail_text: String = ""
@export var footprint_text: String = ""
@export var cost_text: String = ""
@export var icon_texture: Texture2D
@export_file("*.png") var icon_path: String = ""
@export var card_icon_size := Vector2(540.0, 540.0)

var _icon: TextureRect
var _title: Label
var _detail: Label
var _footprint: Label
var _cost: Label
var _button: Button


func _ready() -> void:
	_build_controls()
	_refresh()


func set_build_data(index: int, title: String, detail: String, footprint: String, cost: String, texture: Texture2D = null, texture_path: String = "") -> void:
	item_index = index
	title_text = title
	detail_text = detail
	footprint_text = footprint
	cost_text = cost
	icon_texture = texture
	icon_path = texture_path
	_refresh()


func _build_controls() -> void:
	if _button:
		return
	add_theme_stylebox_override("panel", TownUiTheme.card_panel())
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 3)
	add_child(content)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = card_icon_size
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_icon)
	_title = Label.new()
	_apply_text_outline(_title)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_title)
	_detail = Label.new()
	_apply_text_outline(_detail)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_detail)
	_footprint = Label.new()
	_apply_text_outline(_footprint)
	_footprint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_footprint)
	_cost = Label.new()
	_apply_text_outline(_cost)
	_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_cost)
	_button = Button.new()
	_apply_text_outline(_button)
	_button.flat = true
	# 透明点击层只描边，不让系统按钮底色遮住卡片。
	for state in ["hover", "pressed", "hover_pressed", "focus"]:
		_button.add_theme_stylebox_override(state, TownUiTheme.focus_border())
	_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_button.pressed.connect(_on_pressed)
	_button.button_down.connect(func() -> void: _set_pressed_visual(true))
	_button.button_up.connect(func() -> void: _set_pressed_visual(false))
	_button.mouse_exited.connect(func() -> void: _set_pressed_visual(false))
	resized.connect(func() -> void: pivot_offset = size * 0.5)
	add_child(_button)
	pivot_offset = size * 0.5


func _refresh() -> void:
	if not is_inside_tree():
		return
	_build_controls()
	_title.text = title_text
	_detail.text = detail_text
	_footprint.text = footprint_text
	_cost.text = cost_text
	_icon.texture = icon_texture if icon_texture else _load_icon()


func _load_icon() -> Texture2D:
	if icon_path.is_empty():
		return null
	return load(icon_path) as Texture2D


func _on_pressed() -> void:
	selected.emit(self)


func _set_pressed_visual(is_pressed: bool) -> void:
	pivot_offset = size * 0.5
	scale = Vector2(0.94, 0.94) if is_pressed else Vector2.ONE
	modulate = Color(0.72, 0.72, 0.68, 1.0) if is_pressed else Color.WHITE


func _apply_text_outline(control: Control) -> void:
	TownUiTheme.apply_text_style(control, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_PRIMARY)
