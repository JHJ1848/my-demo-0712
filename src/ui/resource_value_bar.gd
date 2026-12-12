extends HBoxContainer
class_name ResourceValueBar

const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const TooltipPlacement = preload("res://src/ui/tooltip_placement.gd")

const STOCK_METER_SEGMENTS := 5
const STOCK_METER_SEGMENT_SIZE := Vector2(7.0, 4.0)
const STOCK_METER_SEGMENT_GAP := 2.0
const STOCK_ARROW_LANE := 9.0
const STOCK_FEEDBACK_SECONDS := 1.25
const RATE_UNITS := ["", "K", "M", "B", "T", "P", "E"]
# 建造选址与升级悬浮时的消耗高亮枚举与羊皮纸高对比配色。
const COST_HIGHLIGHT_NONE := 0
const COST_HIGHLIGHT_SUFFICIENT := 1
const COST_HIGHLIGHT_INSUFFICIENT := 2
const COST_SUFFICIENT_FILL := Color(0.92, 0.72, 0.22, 0.24)
const COST_SUFFICIENT_BORDER := Color("c67d10")
const COST_INSUFFICIENT_FILL := Color(0.76, 0.19, 0.13, 0.22)
const COST_INSUFFICIENT_BORDER := TownUiTheme.STOCK_METER_LOW


class StockMeter extends Control:
	const SCARCITY_LABELS := ["充足", "宽裕", "适中", "紧缺", "严重紧缺"]
	var _lit_segments := 0
	var _lit_color: Color = TownUiTheme.SCARCITY_COLORS[0]
	var change_direction := 0
	var _change_timer: Timer

	func _ready() -> void:
		custom_minimum_size = Vector2(
			STOCK_ARROW_LANE + STOCK_METER_SEGMENT_SIZE.x,
			STOCK_METER_SEGMENTS * STOCK_METER_SEGMENT_SIZE.y + (STOCK_METER_SEGMENTS - 1) * STOCK_METER_SEGMENT_GAP,
		)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_PASS
		_change_timer = Timer.new()
		_change_timer.one_shot = true
		_change_timer.timeout.connect(_clear_change)
		add_child(_change_timer)

	func show_change(direction: int) -> void:
		# 读档时旧 HUD 可能收到最后一笔库存更新，此时只保留余额。
		if not _change_timer.is_inside_tree():
			return
		change_direction = direction
		_change_timer.start(STOCK_FEEDBACK_SECONDS)
		queue_redraw()

	func _clear_change() -> void:
		change_direction = 0
		queue_redraw()

	## 调度稀缺等级越高，显示的充足格越少；旧零档与开局均显示充足。
	func set_scarcity_level(level: float) -> void:
		var scarcity := floori(clampf(level, 1.0, STOCK_METER_SEGMENTS))
		var next_segments := STOCK_METER_SEGMENTS + 1 - scarcity
		var next_color: Color = TownUiTheme.SCARCITY_COLORS[scarcity]
		set_meta(TooltipPlacement.TEXT_META, "稀缺度 · " + SCARCITY_LABELS[scarcity - 1])
		if _lit_segments == next_segments and _lit_color == next_color:
			return
		_lit_segments = next_segments
		_lit_color = next_color
		queue_redraw()

	## 居民容量电量条：按 current / capacity 比率填充，满员亮满 5 格铁锈红
	func set_capacity_ratio(current: int, capacity: int) -> void:
		set_meta(TooltipPlacement.TEXT_META, "住房 · %d/%d" % [current, capacity])
		var cap := maxi(1, capacity)
		var ratio := float(current) / float(cap)
		var next_segments := 0
		var next_color := TownUiTheme.STOCK_METER_EMPTY
		if current <= 0:
			next_segments = 0
			next_color = TownUiTheme.STOCK_METER_EMPTY
		elif ratio >= 1.0:
			# 满员或超员：亮满 5 格铁锈红预警！
			next_segments = STOCK_METER_SEGMENTS
			next_color = TownUiTheme.STOCK_METER_LOW
		elif ratio >= 0.70:
			# 70% ~ 99%：亮 4 格熔炉橙
			next_segments = 4
			next_color = TownUiTheme.STOCK_METER_MEDIUM
		else:
			# < 70%：亮 1~3 格苔绿色
			next_segments = clampi(ceili(ratio * float(STOCK_METER_SEGMENTS)), 1, 3)
			next_color = TownUiTheme.STOCK_METER_HIGH
		if _lit_segments == next_segments and _lit_color == next_color:
			return
		_lit_segments = next_segments
		_lit_color = next_color
		queue_redraw()

	func get_lit_segments() -> int:
		return _lit_segments

	func get_lit_color() -> Color:
		return _lit_color

	func _draw() -> void:
		for index in STOCK_METER_SEGMENTS:
			var is_lit := index >= STOCK_METER_SEGMENTS - _lit_segments
			var position := Vector2(STOCK_ARROW_LANE, index * (STOCK_METER_SEGMENT_SIZE.y + STOCK_METER_SEGMENT_GAP))
			draw_rect(Rect2(position, STOCK_METER_SEGMENT_SIZE), _lit_color if is_lit or _lit_segments == 0 else TownUiTheme.STOCK_METER_EMPTY)
		if change_direction == 0:
			return
		var center := Vector2(3.5, size.y * 0.5)
		var tip := center + Vector2(0.0, -5.0 * change_direction)
		var shoulder := center + Vector2(0.0, -1.0 * change_direction)
		var color := TownUiTheme.PAPER_GAIN if change_direction > 0 else TownUiTheme.PAPER_LOSS
		draw_polyline(PackedVector2Array([shoulder - Vector2(3.0, 0.0), tip, shoulder + Vector2(3.0, 0.0)]), color, 1.5, true)
		draw_line(tip, center + Vector2(0.0, 5.0 * change_direction), color, 1.5, true)

## Reusable resource readout. Values and textures are supplied by the caller.
@export var resource_text: String = ""
@export var amount_text: String = ""
@export var icon_texture: Texture2D
@export var frame_texture: Texture2D
@export_file("*.png") var icon_path: String = ""
@export var icon_size := Vector2(28.0, 28.0)

var _icon_box: Control
var _stock_meter: StockMeter
var _frame: TextureRect
var _icon: TextureRect
var _label: Label
var _delta_label: Label
var _default_font_size: int = 22
var _delta_val: float = 0.0
var _stock_amount := 0
var _show_stock_changes := false
var _cost_highlight_state := COST_HIGHLIGHT_NONE
var _cost_preview_amount := 0
var _cost_highlight := StyleBoxFlat.new()
var _base_amount_color: Color = TownUiTheme.PAPER_INK


func _ready() -> void:
	_cost_highlight.set_corner_radius_all(TownUiTheme.GAP_MEDIUM)
	_cost_highlight.set_border_width_all(TownUiTheme.BORDER_WIDTH * 2)
	_build_controls()
	_refresh()
	# Opening or restoring the scene sets the initial readout without a change cue.
	set_deferred("_show_stock_changes", true)


func set_resource(text: String, amount: String, texture: Texture2D = null, texture_path: String = "", background: Texture2D = null) -> void:
	resource_text = text
	amount_text = amount
	icon_texture = texture
	icon_path = texture_path
	frame_texture = background
	if _icon_box:
		_icon_box.set_meta(TooltipPlacement.TEXT_META, resource_text)
	_refresh()


func set_amount(amount: String) -> void:
	amount_text = amount
	_refresh()


## Use raw stock to catch changes even when the compact amount text stays the same.
func set_stock_amount(amount: int) -> void:
	var previous_amount := _stock_amount
	_stock_amount = maxi(0, amount)
	if _show_stock_changes:
		if _stock_amount != previous_amount:
			_stock_meter.show_change(1 if _stock_amount > previous_amount else -1)
		elif _stock_meter.change_direction != 0:
			_stock_meter._clear_change()


func set_scarcity_level(level: float) -> void:
	_build_controls()
	_stock_meter.set_scarcity_level(level)


## Both sides of a tick remain visible even when income and spending cancel out.
func set_scarcity_snapshot(state: Dictionary) -> void:
	set_scarcity_level(float(state.get("level", 0)))
	var gain := float(state.get("gain_rate_10", 0.0))
	var spend := float(state.get("spend_rate_10", 0.0))
	set_delta(gain - spend)
	var lines := PackedStringArray([resource_text])
	if state.has("town_stock") and state.has("square_stock"):
		lines.append("全镇持有 %d 件　广场可取 %d 件" % [state["town_stock"], state["square_stock"]])
	lines.append("累计收入 %d 件　累计消耗 %d 件" % [state.get("gained_total", 0), state.get("spent_total", 0)])
	lines.append("近 10 秒收入 %.2f 件/秒" % gain)
	lines.append("近 10 秒消耗 %.2f 件/秒" % spend)
	_icon_box.set_meta(TooltipPlacement.TEXT_META, "\n".join(lines))


func set_capacity_meter(current: int, capacity: int) -> void:
	if _stock_meter:
		_stock_meter.set_capacity_ratio(current, capacity)


func get_stock_meter() -> StockMeter:
	return _stock_meter


func get_stock_amount() -> int:
	return _stock_amount


## 切换资源消耗高亮态，纯背景绘制不改变 93x46 单元格几何尺寸。
func set_cost_highlight(state: int, required_amount: int = 0) -> void:
	var next_state := state if state in [COST_HIGHLIGHT_NONE, COST_HIGHLIGHT_SUFFICIENT, COST_HIGHLIGHT_INSUFFICIENT] else COST_HIGHLIGHT_NONE
	var next_amount := maxi(0, required_amount) if next_state != COST_HIGHLIGHT_NONE else 0
	if _cost_highlight_state == next_state and _cost_preview_amount == next_amount:
		return
	_cost_highlight_state = next_state
	_cost_preview_amount = next_amount
	_apply_amount_color()
	queue_redraw()


func get_cost_highlight() -> int:
	return _cost_highlight_state


func set_icon(texture: Texture2D = null, texture_path: String = "") -> void:
	icon_texture = texture
	icon_path = texture_path
	_refresh()


func set_delta(delta_val: float) -> void:
	if is_equal_approx(_delta_val, delta_val):
		return
	_delta_val = delta_val
	_refresh()


func set_font_size(size: int) -> void:
	_default_font_size = size
	_build_controls()
	_refresh()


## 仅给数值部分着色，资源名保持主题色，用于住房满员等预警；记录基色以免清除高亮时覆盖。
func set_amount_color(color: Color) -> void:
	_base_amount_color = color
	_apply_amount_color()


func _apply_amount_color() -> void:
	_build_controls()
	var effective := TownUiTheme.PAPER_LOSS if _cost_highlight_state == COST_HIGHLIGHT_INSUFFICIENT else _base_amount_color
	_label.add_theme_color_override("font_color", effective)


func _draw() -> void:
	if _cost_highlight_state == COST_HIGHLIGHT_NONE or size.x <= 2.0 or size.y <= 2.0:
		return
	var rect := Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0))
	_cost_highlight.bg_color = COST_INSUFFICIENT_FILL if _cost_highlight_state == COST_HIGHLIGHT_INSUFFICIENT else COST_SUFFICIENT_FILL
	_cost_highlight.border_color = COST_INSUFFICIENT_BORDER if _cost_highlight_state == COST_HIGHLIGHT_INSUFFICIENT else COST_SUFFICIENT_BORDER
	draw_style_box(_cost_highlight, rect)


func _build_controls() -> void:
	if _icon:
		return
	add_theme_constant_override("separation", 1)
	_stock_meter = StockMeter.new()
	_stock_meter.name = "StockMeter"
	add_child(_stock_meter)
	_icon_box = Control.new()
	_icon_box.name = "IconBox"
	_icon_box.custom_minimum_size = icon_size
	_icon_box.mouse_filter = Control.MOUSE_FILTER_PASS
	_icon_box.set_meta(TooltipPlacement.TEXT_META, resource_text)
	_icon_box.clip_contents = true
	_icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_icon_box)
	_frame = _make_icon_layer("Frame")
	_icon_box.add_child(_frame)
	_icon = _make_icon_layer("Foreground")
	_icon.z_index = 1
	_icon_box.add_child(_icon)
	_stock_meter.set_scarcity_level(0)

	var text_box := VBoxContainer.new()
	text_box.name = "Values"
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.alignment = BoxContainer.ALIGNMENT_CENTER
	text_box.add_theme_constant_override("separation", 1)
	add_child(text_box)

	_label = Label.new()
	_label.name = "Amount"
	_label.clip_text = true
	_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	TownUiTheme.apply_paper_label(_label, _default_font_size, _base_amount_color)
	text_box.add_child(_label)
	_apply_amount_color()

	_delta_label = Label.new()
	_delta_label.name = "Rate"
	_delta_label.clip_text = true
	_delta_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	TownUiTheme.apply_paper_label(_delta_label, TownUiTheme.FONT_SMALL, TownUiTheme.PAPER_MUTED)
	text_box.add_child(_delta_label)
	resized.connect(_refresh)


func _refresh() -> void:
	if not is_inside_tree():
		return
	_build_controls()
	_fit_text(_label, amount_text, _default_font_size)
	
	var delta_color := TownUiTheme.PAPER_MUTED
	if _delta_val > 0.001:
		delta_color = TownUiTheme.PAPER_GAIN
	elif _delta_val < -0.001:
		delta_color = TownUiTheme.PAPER_LOSS
	_delta_label.add_theme_color_override("font_color", delta_color)
	_fit_text(_delta_label, _rate_text(), TownUiTheme.FONT_SMALL, TownUiTheme.FONT_RESOURCE_RATE_MIN)

	_frame.texture = frame_texture
	_icon.texture = icon_texture if icon_texture else _load_icon()


## Ten-second counts have one fractional digit. Preserve it whenever the cell fits;
## the tooltip always carries the full rates for very large inflows and outflows.
func _rate_text() -> String:
	if absf(_delta_val) < 0.001:
		return "0/s"
	var amount := absf(_delta_val)
	var unit := 0
	while amount >= 1000.0 and unit < RATE_UNITS.size() - 1:
		amount /= 1000.0
		unit += 1
	var prefix := "+" if _delta_val > 0 else "-"
	var suffix := str(RATE_UNITS[unit]) + "/s"
	var text := prefix + String.num(amount, 1).trim_suffix(".0") + suffix
	var font := _delta_label.get_theme_font("font")
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TownUiTheme.FONT_RESOURCE_RATE_MIN).x > _value_width():
		var rounded := roundi(amount)
		if rounded == 1000 and unit + 1 < RATE_UNITS.size():
			return prefix + "1" + str(RATE_UNITS[unit + 1]) + "/s"
		text = prefix + str(rounded) + suffix
	return text


func _value_width() -> float:
	# Use the same gaps the HBox allocates when measuring either line in the cell.
	var width := maxf(size.x, custom_minimum_size.x)
	return width - icon_size.x - _stock_meter.custom_minimum_size.x - get_theme_constant("separation") * 2.0


func _fit_text(label: Label, text: String, default_size: int, minimum_size := TownUiTheme.FONT_SMALL) -> void:
	var font := label.get_theme_font("font")
	var max_width := _value_width()
	var current_size := default_size
	while current_size > minimum_size:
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
