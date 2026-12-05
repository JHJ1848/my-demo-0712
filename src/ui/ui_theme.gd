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
# 资源面板尺寸：2x7 网格容纳 13 项资源（含木板），高 400px
const TOP_RESOURCE_SIZE := Vector2(242, 400)
const TOP_RESOURCE_COLUMNS := 2
const MINIMAP_SIZE := Vector2(452, 223)
const DETAIL_SIZE := Vector2(382, 442)
const SHORTCUT_SIZE := Vector2(64, 64)
const ACTION_SIZE := Vector2(111, 107)
const HINT_SIZE := Vector2(247, 42)

# === 深岩蓝铁 + 矿灯暖金 纯统一工业风色板 ===
const PANEL_BG := Color("1E242CEB") # 深矿岩蓝灰主面板底
const PANEL_HEADER_BG := Color("161B22F2") # 深炭蓝铁顶条
const INSET_BG := Color("13171DF2") # 深炭铁内凹槽
const SUBCARD_BG := Color("262E38EB") # 次级金属信息条
const BORDER_IRON := Color("4A5A6D") # 2px 冷铸铁主边框
const BORDER_BRASS := Color("9A7B48") # 1px 内嵌暗黄铜高光细线
const ACCENT_AMBER := Color("E5B55A") # 矿灯琥珀金：标题/激活/经验条
const ACCENT_COBALT := Color("2E5A82") # 工坊钴蓝：主按钮/选中呼应蓝瓦

# 文本色系
const TEXT_TITLE := Color("F5D88E")
const TEXT_PRIMARY := Color("EAE4D7")
const TEXT_CARD := Color("DCE2E8")
const TEXT_ACCENT := Color("E5B55A")
const TEXT_MUTED := Color("9AA5B1")
const TEXT_SUCCESS := Color("63C27A")
const TEXT_DANGER := Color("E06C60")

# 兼容历史纸张色重映射（深底高对比）
const PAPER_INK := Color("EAE4D7")
const PAPER_MUTED := Color("9AA5B1")
const PAPER_GAIN := Color("63C27A")
const PAPER_LOSS := Color("E06C60")

# 电量条与分隔线
const STOCK_METER_EMPTY := Color("2C3540")
const STOCK_METER_LOW := Color("D1544B")
const STOCK_METER_MEDIUM := Color("DC8B35")
const STOCK_METER_HIGH := Color("56A864")
const SCARCITY_COLORS := [Color("596674"), STOCK_METER_HIGH, Color("A8B963"), ACCENT_AMBER, STOCK_METER_MEDIUM, STOCK_METER_LOW]
const RESOURCE_DIVIDER := Color(0.58, 0.68, 0.78, 0.28)
const OUTLINE_COLOR := Color("11161D")
const OUTLINE_SIZE := 1
const BORDER_WIDTH := 1

# 兼容旧木纹别名，指向工业深岩蓝铁与黄铜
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


static func apply_button_theme(button: Button) -> void:
	apply_text_style(button, FONT_BODY, TEXT_PRIMARY)
	button.add_theme_stylebox_override("normal", button_normal())
	button.add_theme_stylebox_override("hover", button_hover())
	button.add_theme_stylebox_override("pressed", button_pressed())
	button.add_theme_stylebox_override("focus", button_hover())
	button.add_theme_stylebox_override("disabled", button_disabled())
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


static func industrial_panel(fill: Color = PANEL_BG, border: Color = BORDER_IRON, radius: int = 4, border_w: int = 2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_w)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 8
	style.content_margin_top = 6
	style.content_margin_right = 8
	style.content_margin_bottom = 6
	return style


static func inset_panel(radius: int = 3) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = INSET_BG
	style.border_color = BORDER_IRON
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 6
	style.content_margin_top = 4
	style.content_margin_right = 6
	style.content_margin_bottom = 4
	return style


static func subcard_panel(radius: int = 3) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = SUBCARD_BG
	style.border_color = Color("374454")
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 6
	style.content_margin_top = 4
	style.content_margin_right = 6
	style.content_margin_bottom = 4
	return style


## 统一绘制工业风双线铆钉框体：深岩底 + 2px 冷铸铁边 + 内嵌 1px 暗黄铜线 + 四角铆钉
static func draw_industrial_frame(canvas: CanvasItem, rect: Rect2, accent_top: bool = true) -> void:
	if rect.size.x <= 4.0 or rect.size.y <= 4.0:
		return
	# 1. 主体深岩蓝灰底色填充
	canvas.draw_rect(rect, PANEL_BG, true)
	# 2. 2px 冷铸铁主外框
	canvas.draw_rect(rect, BORDER_IRON, false, 2.0)
	# 3. 内缩 3px 的 1px 暗黄铜高光细线
	if rect.size.x > 8.0 and rect.size.y > 8.0:
		var inner_rect := rect.grow(-3.0)
		canvas.draw_rect(inner_rect, BORDER_BRASS, false, 1.0)
		# 4. 顶部暗蓝铁高光边
		if accent_top and inner_rect.size.x > 10.0:
			canvas.draw_line(
				Vector2(inner_rect.position.x + 2.0, inner_rect.position.y),
				Vector2(inner_rect.end.x - 2.0, inner_rect.position.y),
				Color("3A587A"),
				2.0
			)
		# 5. 四角哑光黄铜小铆钉（3x3，带右下阴影）
		if inner_rect.size.x > 24.0 and inner_rect.size.y > 24.0:
			var rivet_color := Color("C4A05A")
			var rivet_shadow := Color("0E1217")
			var offsets := [
				inner_rect.position + Vector2(2.0, 2.0),
				Vector2(inner_rect.end.x - 5.0, inner_rect.position.y + 2.0),
				Vector2(inner_rect.position.x + 2.0, inner_rect.end.y - 5.0),
				inner_rect.end - Vector2(5.0, 5.0)
			]
			for offset in offsets:
				canvas.draw_rect(Rect2(offset + Vector2(1.0, 1.0), Vector2(3.0, 3.0)), rivet_shadow, true)
				canvas.draw_rect(Rect2(offset, Vector2(3.0, 3.0)), rivet_color, true)


static func wood_panel() -> StyleBoxFlat:
	return industrial_panel(PANEL_BG, BORDER_IRON, 4, 2)


static func card_panel() -> StyleBoxFlat:
	return subcard_panel(4)


static func bottom_panel() -> StyleBoxFlat:
	return industrial_panel(PANEL_BG, BORDER_IRON, 0, 2)


static func button_normal() -> StyleBoxFlat:
	var style := _panel(Color("283647F0"), Color("4E6985"), 4)
	style.set_border_width_all(1)
	return style


static func button_hover() -> StyleBoxFlat:
	var style := _panel(Color("334A63F5"), ACCENT_AMBER, 4)
	style.set_border_width_all(2)
	return style


static func button_pressed() -> StyleBoxFlat:
	var style := _panel(Color("18212BF5"), Color("8C7248"), 4)
	style.set_border_width_all(1)
	return style


static func button_accent() -> StyleBoxFlat:
	var style := _panel(Color("2D5A82F5"), Color("6FA3D2"), 4)
	style.set_border_width_all(2)
	return style


static func button_disabled() -> StyleBoxFlat:
	var style := _panel(Color("1B2027CC"), Color("323C48"), 4)
	style.set_border_width_all(1)
	return style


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
	bar.custom_minimum_size = Vector2(10, 0)
	
	# 纯矢量深炭轨道
	var v_bg := StyleBoxFlat.new()
	v_bg.bg_color = INSET_BG
	v_bg.border_color = Color("2A333E")
	v_bg.set_border_width_all(1)
	v_bg.set_corner_radius_all(3)
	for style_name in ["scroll", "scroll_focus"]:
		bar.add_theme_stylebox_override(style_name, v_bg)

	# 纯矢量冷铸铁滑块（hover 时矿灯金）
	var v_grabber := StyleBoxFlat.new()
	v_grabber.bg_color = BORDER_IRON
	v_grabber.border_color = Color("6E859E")
	v_grabber.set_border_width_all(1)
	v_grabber.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("grabber", v_grabber)

	var v_grabber_hover := StyleBoxFlat.new()
	v_grabber_hover.bg_color = Color("3A4C5F")
	v_grabber_hover.border_color = ACCENT_AMBER
	v_grabber_hover.set_border_width_all(1)
	v_grabber_hover.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("grabber_highlight", v_grabber_hover)
	bar.add_theme_stylebox_override("grabber_pressed", v_grabber_hover)
		
	var h_bar := scroll.get_h_scroll_bar()
	h_bar.custom_minimum_size = Vector2(0, 10)
	
	var h_bg := StyleBoxFlat.new()
	h_bg.bg_color = INSET_BG
	h_bg.border_color = Color("2A333E")
	h_bg.set_border_width_all(1)
	h_bg.set_corner_radius_all(3)
	for style_name in ["scroll", "scroll_focus"]:
		h_bar.add_theme_stylebox_override(style_name, h_bg)

	var h_grabber := StyleBoxFlat.new()
	h_grabber.bg_color = BORDER_IRON
	h_grabber.border_color = Color("6E859E")
	h_grabber.set_border_width_all(1)
	h_grabber.set_corner_radius_all(3)
	h_bar.add_theme_stylebox_override("grabber", h_grabber)
	h_bar.add_theme_stylebox_override("grabber_highlight", v_grabber_hover)
	h_bar.add_theme_stylebox_override("grabber_pressed", v_grabber_hover)
