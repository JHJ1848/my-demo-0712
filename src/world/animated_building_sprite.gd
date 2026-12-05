extends Sprite2D

signal construction_completed

const Metrics = preload("res://src/world/texture_metrics_cache.gd")
const ClickFeedback = preload("res://src/world/map_item_click_feedback.gd")

## 信息层状态框（建造进度条/生产状态牌）统一锚点规则：
## 状态框底边停在建筑贴图可见顶边上方 GAP 像素处，两处共用同一基准。
const STATUS_TOP_GAP := 10.0
const PROGRESS_BAR_HEIGHT := 24.0

## 建筑贴图可见顶边在精灵本地的 Y（未缩放）。
static func visible_top_local_y(sprite: Sprite2D) -> float:
	var top := sprite.get_rect().position.y
	if sprite.has_method("get_frame_visible_top"):
		top += sprite.get_frame_visible_top()
	return top

var frame_duration: float = 0.5 # 0.5s per frame (8 frames = 4.0s total)
var total_frames: int = 8
var is_active: bool = false
var progress: float = 0.0 # 0.0 to 1.0
var _elapsed: float = 0.0
var _frame_bounds: Array[Rect2i]
var _y_adjustment := 0.0

var _progress_bar_root: Control
var _progress_bar_fill: ColorRect
var _progress_bar_label: Label

func setup_alignment(y_adjustment: float = 0.0) -> void:
	centered = true
	total_frames = hframes * vframes
	_frame_bounds = Metrics.get_frame_used_rects(texture, hframes, vframes)
	frame_changed.connect(_align_current_frame)
	set_alignment_adjustment(y_adjustment)
	_setup_floating_progress_bar()

## 单帧工地切换视角/矿种时只替换外观，施工时钟和进度条继续沿用。
func change_view(view: Texture2D) -> void:
	texture = view
	_frame_bounds = Metrics.get_frame_used_rects(texture, hframes, vframes)
	_align_current_frame()


func set_alignment_adjustment(value: float) -> void:
	_y_adjustment = value
	_align_current_frame()

func get_frame_visible_top() -> float:
	return float(_frame_bounds[frame].position.y)

func _align_current_frame() -> void:
	# In centered coordinates, move the frame's last visible edge onto the footprint anchor.
	var half_height := texture.get_height() / float(vframes) * 0.5
	offset.y = half_height - _frame_bounds[frame].end.y + _y_adjustment
	var glow := get_node_or_null(ClickFeedback.HOVER_GLOW_NAME) as Sprite2D
	if glow:
		glow.frame = frame
		glow.offset = offset
	_update_progress_bar_transform()

func _setup_floating_progress_bar() -> void:
	if _progress_bar_root != null:
		return
	_progress_bar_root = Control.new()
	_progress_bar_root.name = "FloatingProgressBar"
	_progress_bar_root.z_index = 4000
	_progress_bar_root.z_as_relative = false
	add_child(_progress_bar_root)
	
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(130.0, 24.0)
	panel.position = Vector2(-65.0, -12.0)
	
	var style_bg := StyleBoxFlat.new()
	style_bg.bg_color = Color(0.12, 0.12, 0.14, 0.90)
	style_bg.corner_radius_top_left = 4
	style_bg.corner_radius_top_right = 4
	style_bg.corner_radius_bottom_left = 4
	style_bg.corner_radius_bottom_right = 4
	style_bg.border_width_left = 1
	style_bg.border_width_top = 1
	style_bg.border_width_right = 1
	style_bg.border_width_bottom = 1
	style_bg.border_color = Color(0.8, 0.7, 0.4, 0.95)
	panel.add_theme_stylebox_override("panel", style_bg)
	_progress_bar_root.add_child(panel)
	
	_progress_bar_fill = ColorRect.new()
	_progress_bar_fill.color = Color(0.9, 0.55, 0.15, 0.95)
	_progress_bar_fill.position = Vector2(2.0, 2.0)
	_progress_bar_fill.size = Vector2(0.0, 20.0)
	panel.add_child(_progress_bar_fill)
	
	_progress_bar_label = Label.new()
	_progress_bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_progress_bar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_progress_bar_label.position = Vector2(0.0, 0.0)
	_progress_bar_label.size = Vector2(130.0, 24.0)
	_progress_bar_label.add_theme_font_size_override("font_size", 14)
	_progress_bar_label.add_theme_color_override("font_color", Color.WHITE)
	_progress_bar_label.text = "0%"
	panel.add_child(_progress_bar_label)
	_update_progress_bar_transform()

func _update_progress_bar_transform() -> void:
	if _progress_bar_root == null or texture == null or vframes <= 0:
		return
	var s_x := scale.x if absf(scale.x) > 0.001 else 1.0
	var s_y := scale.y if absf(scale.y) > 0.001 else 1.0
	_progress_bar_root.scale = Vector2(1.0 / s_x, 1.0 / s_y)
	# 进度条挂在精灵节点下（本地坐标随精灵缩放）：统一锚点 = 建筑可见顶边上方
	# GAP 处对齐进度条底边，root 原点即进度条中心，换算回未缩放本地 Y。
	var top_local := visible_top_local_y(self)
	_progress_bar_root.position = Vector2(0.0, top_local - (STATUS_TOP_GAP + PROGRESS_BAR_HEIGHT * 0.5) / s_y)

func update_status_bar(is_hauling: bool, ratio: float, label_text: String) -> void:
	if _progress_bar_fill == null:
		return
	_update_progress_bar_transform()
	var clamped_ratio := clampf(ratio, 0.0, 1.0)
	var max_width := 126.0
	_progress_bar_fill.size.x = max_width * clamped_ratio
	if is_hauling:
		_progress_bar_fill.color = Color(0.9, 0.55, 0.15, 0.95) # Warm orange for material hauling
	else:
		_progress_bar_fill.color = Color(0.2, 0.75, 0.35, 0.95) # Green for active construction
	_progress_bar_label.text = label_text

func set_frame_by_ratio(ratio: float) -> void:
	var clamped := clampf(ratio, 0.0, 1.0)
	var max_f := total_frames - 1
	var target_frame := mini(int(clamped * total_frames), max_f)
	if frame != target_frame:
		frame = target_frame

func set_construction_progress(p: float) -> void:
	progress = clampf(p, 0.0, 1.0)
	_elapsed = progress * total_frames * frame_duration
	# The first half of the sheet represents material delivery, the second represents building.
	set_frame_by_ratio(0.5 + progress * 0.5)
	update_status_bar(false, progress, "建造中 %d%%" % int(progress * 100.0))

func advance_construction(delta: float) -> bool:
	_elapsed += delta
	var total_time := total_frames * frame_duration
	set_construction_progress(_elapsed / total_time)
	if _elapsed >= total_time:
		construction_completed.emit()
		return true
	return false

func _process(delta: float) -> void:
	if not is_active:
		return
	advance_construction(delta)
