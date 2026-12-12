extends Sprite2D

signal construction_completed

const Metrics = preload("res://src/world/texture_metrics_cache.gd")
const ClickFeedback = preload("res://src/world/map_item_click_feedback.gd")
const ConstructionStages = preload("res://src/world/construction_stages.gd")

## 信息层状态框（建造进度条/生产状态牌）统一锚点规则：
## 状态框底边停在建筑贴图可见顶边上方 GAP 像素处，两处共用同一基准。
const STATUS_TOP_GAP := 10.0
const PROGRESS_BAR_HEIGHT := 24.0

## 建筑贴图可见顶边在精灵本地的 Y（未缩放）。
## 施工精灵优先走实例帧缓存；普通静态 Sprite2D 复用 TextureMetricsCache 静态帧缓存扣除顶部透明留白，零帧循环 get_image() 回读。
static func visible_top_local_y(sprite: Sprite2D) -> float:
	var top := sprite.get_rect().position.y
	if sprite.has_method("get_frame_visible_top"):
		top += sprite.get_frame_visible_top()
	elif sprite.texture != null:
		var cols := maxi(sprite.hframes, 1)
		var rows := maxi(sprite.vframes, 1)
		var rects := Metrics.get_frame_used_rects(sprite.texture, cols, rows)
		if not rects.is_empty():
			var used_rect := rects[clampi(sprite.frame, 0, rects.size() - 1)]
			if used_rect.size.y > 0:
				if sprite.flip_v:
					var frame_height := float(sprite.texture.get_height()) / float(rows)
					top += frame_height - float(used_rect.end.y)
				else:
					top += float(used_rect.position.y)
	return top

var work_seconds := ConstructionStages.LEGACY_WORK_SECONDS
var frame_duration: float = 0.5
var total_frames: int = 8
var is_active: bool = false
var progress: float = 0.0 # 0.0 to 1.0
var _elapsed: float = 0.0
var _definition_index := -1
var _materials_complete := true
var _completion_emitted := false
var _frame_bounds: Array[Rect2i]
var fixed_base := false
var _y_adjustment := 0.0

var _progress_bar_root: Control
var _progress_bar_fill: ColorRect
var _progress_bar_label: Label
var _bar_percent := -1
var _bar_hauling := false

## 主场景提供对应朝向的图集和基点。旧建筑沿用单帧或通用图集。
func setup_construction(definition_index: int) -> void:
	_definition_index = definition_index
	work_seconds = ConstructionStages.work_seconds(definition_index)
	if ConstructionStages.is_staged(definition_index):
		hframes = ConstructionStages.SHEET_SIDE
		vframes = ConstructionStages.SHEET_SIDE
		_materials_complete = false


func setup_alignment(y_adjustment: float = 0.0) -> void:
	centered = true
	total_frames = hframes * vframes
	# 兼容旧调用方读取总时长。实际施工时钟只使用 work_seconds。
	frame_duration = work_seconds / total_frames
	_frame_bounds = Metrics.get_frame_used_rects(texture, hframes, vframes)
	frame_changed.connect(_align_current_frame)
	set_alignment_adjustment(y_adjustment)
	_setup_floating_progress_bar()

## 同布局图集只替换视角，保留当前收料帧或装配帧。
func change_view(view: Texture2D) -> void:
	texture = view
	_frame_bounds = Metrics.get_frame_used_rects(texture, hframes, vframes)
	ClickFeedback.sync_hover_glow(self)
	_align_current_frame()


func set_alignment_adjustment(value: float) -> void:
	_y_adjustment = value
	_align_current_frame()

func get_frame_visible_top() -> float:
	return float(_frame_bounds[frame].position.y)

func _align_current_frame() -> void:
	# In centered coordinates, move the frame's last visible edge onto the footprint anchor.
	var half_height := texture.get_height() / float(vframes) * 0.5
	if not fixed_base:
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
	_progress_bar_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_bar_root.z_index = 4000
	_progress_bar_root.z_as_relative = false
	add_child(_progress_bar_root)
	
	# 填充宽度只由进度控制，避免容器重排时将子节点拉满。
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size = Vector2(130.0, 24.0)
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
	_progress_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_bar_fill.color = Color(0.9, 0.55, 0.15, 0.95)
	_progress_bar_fill.position = Vector2(2.0, 2.0)
	_progress_bar_fill.size = Vector2(0.0, 20.0)
	panel.add_child(_progress_bar_fill)
	
	_progress_bar_label = Label.new()
	_progress_bar_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	_show_frame(mini(int(clamped * total_frames), total_frames - 1))


func _show_frame(target_frame: int) -> void:
	if frame != target_frame:
		frame = target_frame


## 进度条按整百分比刷新，构件阈值和累计工时仍用完整精度。
func _show_status(hauling: bool, ratio: float) -> void:
	var percent := ConstructionStages.display_percent(ratio)
	if percent == _bar_percent and hauling == _bar_hauling:
		return
	_bar_percent = percent
	_bar_hauling = hauling
	var label := "收集建材 %d%%" if hauling else "建造中 %d%%"
	update_status_bar(hauling, ratio, label % percent)


## 派工查询和实际交付共用此入口。重复查询不能覆盖已累计的工时。
func set_material_status(delivered: Dictionary, cost: Dictionary, ratio: float, complete: bool) -> void:
	_materials_complete = complete
	if complete:
		_show_assembly()
		return
	if ConstructionStages.is_staged(_definition_index):
		_show_frame(ConstructionStages.material_frame(_definition_index, delivered, cost))
	else:
		set_frame_by_ratio(ratio * 0.5)
	_show_status(true, ratio)


func _show_assembly() -> void:
	if ConstructionStages.is_staged(_definition_index):
		_show_frame(ConstructionStages.assembly_frame(progress))
	else:
		set_frame_by_ratio(0.5 + progress * 0.5)
	_show_status(false, progress)


## 读档只重建累计工时和画面，竣工事件只由到岗工人的实际增量触发。
func set_construction_progress(p: float) -> void:
	progress = clampf(p, 0.0, 1.0)
	_elapsed = progress * work_seconds
	_show_assembly()


func advance_construction(delta: float) -> bool:
	# 旧档允许 100% 但仍在建。首次正工时才提交，另一个工人不能重复提交。
	if not _materials_complete or delta <= 0.0 or _completion_emitted:
		return false
	_elapsed += delta
	# 与水利工地一致，吸收逐帧累加的浮点尾差。
	if _elapsed >= work_seconds - 1e-10:
		_completion_emitted = true
		set_construction_progress(1.0)
		construction_completed.emit()
		return true
	progress = _elapsed / work_seconds
	_show_assembly()
	return false

func _process(delta: float) -> void:
	if not is_active or ConstructionStages.is_staged(_definition_index):
		return
	advance_construction(delta)
