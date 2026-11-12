class_name TownUiTheme
extends RefCounted

## One visual token source for the fixed HUD shell.
const SAFE_MARGIN := 16
const GAP_SMALL := 4
const GAP_MEDIUM := 6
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
const HINT_PANEL_SIZE := Vector2(412.0, 162.0)
const TOP_RESOURCE_SIZE := Vector2(242, 350)
const TOP_RESOURCE_COLUMNS := 2
const MINIMAP_SIZE := Vector2(452, 223)
const DETAIL_SIZE := Vector2(382, 442)
const SHORTCUT_SIZE := Vector2(64, 64)
const ACTION_SIZE := Vector2(111, 107)
const HINT_SIZE := Vector2(247, 42)
const TEXT_PRIMARY := Color("f5d990")
const TEXT_TITLE := Color("fff0bc")
const TEXT_CARD := Color("f2dfac")
const TEXT_ACCENT := Color("ffe7a0")
const TEXT_SUCCESS := Color("5eff94")
const TEXT_DANGER := Color("ff7a6e")
const PAPER_INK := Color("392716")
const PAPER_MUTED := Color("665139")
const PAPER_GAIN := Color("295732")
const PAPER_LOSS := Color("812f25")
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


static func apply_paper_label(label: Label, font_size: int, color: Color = PAPER_INK, alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	apply_label(label, font_size, color, alignment)
	label.add_theme_constant_override("outline_size", 0)


static func apply_button_theme(button: Button) -> void:
	apply_text_style(button, FONT_BODY, TEXT_PRIMARY)
	button.add_theme_stylebox_override("normal", button_normal())
	button.add_theme_stylebox_override("hover", button_hover())
	button.add_theme_stylebox_override("pressed", button_pressed())
	button.add_theme_stylebox_override("focus", button_hover())
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func configure_confirmation(dialog: ConfirmationDialog) -> void:
	dialog.cancel_button_text = "取消"
	dialog.transient = true
	dialog.exclusive = true
	apply_button_theme(dialog.get_ok_button())
	apply_button_theme(dialog.get_cancel_button())


## At 60% or below the compact source is closer to the actual screen footprint.
static func uses_compact_art(control: Control) -> bool:
	var physical := control.get_viewport().get_final_transform() * control.get_global_transform()
	var screen_scale := physical.get_scale().abs()
	return maxf(screen_scale.x, screen_scale.y) <= 0.6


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


static func apply_scroll_theme(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size = Vector2(12, 0)
	
	if ResourceLoader.exists("res://assets/ui/processed/scrollbar_bg_v.png"):
		var bg := StyleBoxTexture.new()
		bg.texture = load("res://assets/ui/processed/scrollbar_bg_v.png") as Texture2D
		bg.texture_margin_top = 10
		bg.texture_margin_bottom = 10
		for style_name in ["scroll", "scroll_focus"]:
			bar.add_theme_stylebox_override(style_name, bg)
	else:
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color("1a120b80")
		bg.set_corner_radius_all(4)
		for style_name in ["scroll", "scroll_focus"]:
			bar.add_theme_stylebox_override(style_name, bg)

	if ResourceLoader.exists("res://assets/processed/ui/components/slider_vertical.png"):
		var grabber := StyleBoxTexture.new()
		grabber.texture = load("res://assets/processed/ui/components/slider_vertical.png") as Texture2D
		grabber.texture_margin_top = 4
		grabber.texture_margin_bottom = 4
		for style_name in ["grabber", "grabber_highlight", "grabber_pressed"]:
			bar.add_theme_stylebox_override(style_name, grabber)
		
	var h_bar := scroll.get_h_scroll_bar()
	h_bar.custom_minimum_size = Vector2(0, 12)
	
	if ResourceLoader.exists("res://assets/processed/ui/components/slider_horizontal.png"):
		var h_grabber := StyleBoxTexture.new()
		h_grabber.texture = load("res://assets/processed/ui/components/slider_horizontal.png") as Texture2D
		h_grabber.texture_margin_left = 4
		h_grabber.texture_margin_right = 4
		for style_name in ["grabber", "grabber_highlight", "grabber_pressed"]:
			h_bar.add_theme_stylebox_override(style_name, h_grabber)
