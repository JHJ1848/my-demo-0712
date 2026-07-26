class_name TownUiTheme
extends RefCounted

## One visual token source for the fixed HUD shell.
const SAFE_MARGIN := 16
const GAP_SMALL := 6
const GAP_MEDIUM := 10
const GAP_LARGE := 18
const FONT_TITLE := 21
const FONT_BODY := 14
const FONT_SMALL := 12
const FONT_RESOURCE := 13
const FONT_ICON := 18
const FONT_CARD := 9
const FONT_TAB := 10
const PALETTE_HEIGHT := 156.0
const STATUS_PANEL_SIZE := Vector2(326, 65)
const TOP_RESOURCE_SIZE := Vector2(751, 109)
const TOP_RESOURCE_COLUMNS := 6
const MINIMAP_SIZE := Vector2(452, 223)
const DETAIL_SIZE := Vector2(382, 442)
const SHORTCUT_SIZE := Vector2(115, 115)
const ACTION_SIZE := Vector2(111, 107)
const HINT_SIZE := Vector2(247, 42)
const TEXT_PRIMARY := Color("f5d990")
const TEXT_TITLE := Color("fff0bc")
const TEXT_CARD := Color("f2dfac")
const TEXT_ACCENT := Color("ffe7a0")
const TEXT_DANGER := Color("ff7a6e")
const OUTLINE_COLOR := Color("17212b")
const OUTLINE_SIZE := 1
const BORDER_WIDTH := 1
const WOOD_FILL := Color("251a10e8")
const WOOD_BORDER := Color("c49142")


## The project deliberately uses Godot's engine fallback font until a licensed UI font is shipped.
static func apply_text_style(control: Control, font_size: int, color: Color) -> void:
	control.add_theme_font_size_override("font_size", font_size)
	control.add_theme_color_override("font_color", color)
	control.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	control.add_theme_constant_override("outline_size", OUTLINE_SIZE)


static func apply_label(label: Label, font_size: int, color: Color, alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	apply_text_style(label, font_size, color)
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


static func apply_button_theme(button: Button) -> void:
	apply_text_style(button, FONT_BODY, TEXT_PRIMARY)
	button.add_theme_stylebox_override("normal", button_normal())
	button.add_theme_stylebox_override("hover", button_hover())
	button.add_theme_stylebox_override("pressed", button_pressed())
	button.add_theme_stylebox_override("focus", button_hover())


static func transparent_panel() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	return style


static func wood_panel() -> StyleBoxFlat:
	return _panel(WOOD_FILL, WOOD_BORDER, 8)


static func card_panel() -> StyleBoxFlat:
	return _panel(Color("46321fe8"), Color("a87939"), 7)


static func bottom_panel() -> StyleBoxFlat:
	return _panel(Color("0d1118ed"), Color("a87939"), 0)


static func button_normal() -> StyleBoxFlat:
	return _panel(Color("54391ee8"), Color("d7a84e"), 6)


static func button_hover() -> StyleBoxFlat:
	return _panel(Color("775127f2"), Color("f1c35e"), 6)


static func button_pressed() -> StyleBoxFlat:
	return _panel(Color("291a0fe8"), Color("8d602a"), 6)


static func _panel(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(BORDER_WIDTH)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 8
	style.content_margin_top = 5
	style.content_margin_right = 8
	style.content_margin_bottom = 5
	return style
