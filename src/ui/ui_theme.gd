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
const FONT_RESOURCE_RATE_MIN := 9
const FONT_ICON := 18
const FONT_CARD := 9
const FONT_TAB := 10
const PALETTE_HEIGHT := 156.0
const STATUS_PANEL_SIZE := Vector2(326, 65)
const HINT_PANEL_SIZE := Vector2(412.0, 162.0)
# 17 项分六行，保留每格 93×46 和面板四边的 26px 安全区。
const TOP_RESOURCE_SIZE := Vector2(339, 350)
const TOP_RESOURCE_COLUMNS := 3
const MINIMAP_SIZE := Vector2(452, 223)
const DETAIL_SIZE := Vector2(382, 442)
const SHORTCUT_SIZE := Vector2(64, 64)
const ACTION_SIZE := Vector2(111, 107)
const HINT_SIZE := Vector2(247, 42)

const TownSkin = preload("res://src/ui/town_skin.gd")
const PANEL_BG := Color("472710")
const PANEL_HEADER_BG := Color("392010")
const INSET_BG := Color("28190f")
const SUBCARD_BG := Color("f4dbab")
const BORDER_IRON := Color("6b4422")
const BORDER_BRASS := Color("b08545")
const ACCENT_AMBER := Color("eab950")
const ACCENT_COBALT := Color("164f65")
const TEXT_TITLE := Color("ffe3a2")
const TEXT_PRIMARY := Color("fff4db")
const TEXT_CARD := Color("fff4db")
const TEXT_ACCENT := Color("ffda81")
const TEXT_MUTED := Color("d7c29f")
const TEXT_SUCCESS := Color("93dc8b")
const TEXT_DANGER := Color("ff9880")

# 纸上使用深墨，木材和皮革上的文字沿用浅色。
const PAPER_INK := Color("34200f")
const PAPER_MUTED := Color("644728")
const PAPER_GAIN := Color("24612a")
const PAPER_LOSS := Color("a12a1d")
const STOCK_METER_EMPTY := Color("60462e")
const STOCK_METER_LOW := Color("b82d1d")
const STOCK_METER_MEDIUM := Color("c86412")
const STOCK_METER_HIGH := Color("347334")
const SCARCITY_COLORS := [Color("897f71"), STOCK_METER_HIGH, Color("78821c"), Color("ae7916"), STOCK_METER_MEDIUM, STOCK_METER_LOW]
const RESOURCE_DIVIDER := Color(0.38, 0.23, 0.1, 0.25)
const OUTLINE_COLOR := Color("291609")
const OUTLINE_SIZE := 1
const BORDER_WIDTH := 1
const WOOD_FILL := PANEL_BG
const WOOD_BORDER := BORDER_BRASS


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


## 小窗口按实际像素补偿字号。上限由各栏可用行高决定，回到高分屏时恢复设计字号。
static func fit_body_text(label: Label, base: int, limit: int) -> void:
	label.tree_entered.connect(func() -> void:
		var update := func() -> void:
			var ratio := label.get_viewport().get_final_transform().get_scale().x
			label.add_theme_font_size_override("font_size", clampi(ceili(11.0 / ratio), base, limit))
		var resized := label.get_viewport().size_changed
		resized.connect(update)
		label.tree_exiting.connect(resized.disconnect.bind(update), CONNECT_ONE_SHOT)
		update.call()
	)


static func apply_button_theme(button: Button, material := "wood") -> void:
	var ink := PAPER_INK if material in ["gold", "guild-gold"] else TEXT_PRIMARY
	apply_text_style(button, FONT_BODY, ink)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	button.add_theme_constant_override("outline_size", 0 if ink == PAPER_INK else 1)
	for state in ["font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, ink)
	button.add_theme_color_override("font_disabled_color", Color("d2c3a9"))
	button.add_theme_stylebox_override("normal", surface(material, 8, 5))
	button.add_theme_stylebox_override("hover", surface(material, 8, 5, Color(1.25, 1.2, 1.12)))
	button.add_theme_stylebox_override("pressed", surface(material, 8, 5, Color(0.84, 0.84, 0.84)))
	button.add_theme_stylebox_override("focus", focus_border())
	button.add_theme_stylebox_override("disabled", button_disabled())
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if button.text == "关闭" and not button.icon:
		button.icon = TownSkin.layer("guild-close")
		button.add_theme_constant_override("icon_max_width", 18)
	if button is OptionButton:
		var popup := (button as OptionButton).get_popup()
		popup.add_theme_stylebox_override("panel", card_panel())
		popup.add_theme_stylebox_override("hover", button_accent())
		popup.add_theme_color_override("font_color", TEXT_PRIMARY)
		popup.add_theme_color_override("font_hover_color", TEXT_TITLE)


static func configure_confirmation(dialog: ConfirmationDialog) -> void:
	dialog.cancel_button_text = "取消"
	dialog.transient = true
	dialog.exclusive = true
	dialog.add_theme_stylebox_override("panel", surface("dark-wood", 12, 10))
	dialog.get_label().add_theme_color_override("font_color", TEXT_PRIMARY)
	apply_button_theme(dialog.get_ok_button(), "blue")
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


## 保持纹理与布局边距独立，窄按钮与宽面板可复用同一套材质。
static func surface(key: String, x := 0, y := 0, tint := Color.WHITE) -> StyleBox:
	var style := TownSkin.new()
	style.material = key
	style.tint = tint
	style.content_margin_left = x
	style.content_margin_right = x
	style.content_margin_top = y
	style.content_margin_bottom = y
	return style


static func focus_border() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = ACCENT_AMBER
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	return style


static func inset_panel(_radius: int = 3) -> StyleBox:
	return surface("slot", 6, 4)


static func subcard_panel(_radius: int = 3) -> StyleBox:
	return surface("warm-paper", 8, 7)


static func wood_panel() -> StyleBox:
	return surface("parchment", 20, 20)


static func card_panel() -> StyleBox:
	return surface("dark-wood", 8, 6)


static func bottom_panel() -> StyleBox:
	return surface("timber", 8, 6)


static func button_normal() -> StyleBox:
	return surface("wood", 8, 5)


static func button_hover() -> StyleBox:
	return surface("wood", 8, 5, Color(1.25, 1.2, 1.12))


static func button_pressed() -> StyleBox:
	return surface("wood", 8, 5, Color(0.84, 0.84, 0.84))


static func button_accent() -> StyleBox:
	return surface("blue", 8, 5)


static func button_disabled() -> StyleBox:
	return surface("iron", 8, 5, Color("ada79d"))


static func apply_scroll_theme(scroll: ScrollContainer) -> void:
	for bar in [scroll.get_v_scroll_bar(), scroll.get_h_scroll_bar()]:
		bar.custom_minimum_size = Vector2(10, 0) if bar is VScrollBar else Vector2(0, 10)
		for state in ["scroll", "scroll_focus"]:
			bar.add_theme_stylebox_override(state, surface("slot", 2, 2))
		for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
			bar.add_theme_stylebox_override(state, surface("gold", 3, 3))


static func apply_slider_theme(slider: Slider) -> void:
	slider.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var knob := TownSkin.layer("guild-knob")
	if knob:
		for state in ["grabber", "grabber_highlight", "grabber_disabled"]:
			slider.add_theme_icon_override(state, knob)
	slider.add_theme_stylebox_override("slider", inset_panel())
	var fill := StyleBoxFlat.new()
	fill.bg_color = ACCENT_AMBER
	fill.border_color = BORDER_IRON
	fill.set_border_width_all(1)
	fill.set_corner_radius_all(3)
	slider.add_theme_stylebox_override("grabber_area", fill)
	var highlight := fill.duplicate() as StyleBoxFlat
	highlight.bg_color = TEXT_TITLE
	slider.add_theme_stylebox_override("grabber_area_highlight", highlight)
	slider.add_theme_stylebox_override("focus", focus_border())


static func ornament(key: String, extent: Vector2) -> TextureRect:
	var art := TextureRect.new()
	art.texture = TownSkin.layer(key)
	art.visible = art.texture != null
	art.custom_minimum_size = extent
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return art


static func dialog_heading(caption: String) -> Label:
	var heading := Label.new()
	heading.text = caption
	apply_label(heading, FONT_TITLE, TEXT_TITLE, HORIZONTAL_ALIGNMENT_CENTER)
	heading.add_theme_stylebox_override("normal", surface("title", 12, 8))
	return heading
