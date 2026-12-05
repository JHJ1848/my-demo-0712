extends Control
class_name MinimapControl

const TownUiTheme = preload("res://src/ui/ui_theme.gd")

signal zoom_requested
signal world_position_requested(world_position: Vector2)

## 矿镇小地图组件：采用等距菱形投影渲染、事件驱动增量缓存与零帧耗防抖设计。

@export var visible_world_size: Vector2 = Vector2(1600.0, 1000.0)

var _world_rect: Rect2 = Rect2(0.0, 0.0, 9600.0, 9600.0)
var _camera_world_position: Vector2 = _world_rect.get_center()
var _camera_zoom := Vector2.ONE
var _viewport_base_size: Vector2 = Vector2(1280.0, 720.0)

var _registry = null
var _scenario_id := ""
var _cell_size := 16.0

# 增量元素缓存字典，避免每帧深拷贝遍历 registry
var _cached_elements: Dictionary = {}

# 交互状态
var _is_dragging := false
var _zoom_level: float = 1.0 # 1.0x 或 2.0x 局部缩放倍率

# 顶部工具栏控件
var _top_bar: HBoxContainer
var _title_label: Label
var _zoom_toggle_button: Button
var _recenter_button: Button


func _ready() -> void:
	custom_minimum_size = Vector2(210.0, 158.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_setup_top_bar()
	queue_redraw()


func configure(world_rect: Rect2) -> void:
	if world_rect.size.x <= 0.0 or world_rect.size.y <= 0.0:
		return
	_world_rect = world_rect
	_camera_world_position = _clamp_to_world(_camera_world_position)
	_rebuild_cache()
	queue_redraw()


func set_viewport_world_base_size(viewport_size: Vector2) -> void:
	if not viewport_size.is_equal_approx(_viewport_base_size):
		_viewport_base_size = viewport_size
		queue_redraw()


func set_camera_world_position(world_position: Vector2) -> void:
	var clamped := _clamp_to_world(world_position)
	if clamped.distance_squared_to(_camera_world_position) > 4.0:
		_camera_world_position = clamped
		queue_redraw()


func set_camera_zoom(z: Vector2) -> void:
	if not z.is_equal_approx(_camera_zoom):
		_camera_zoom = z
		queue_redraw()


func set_cell_size(size_val: float) -> void:
	if not is_equal_approx(_cell_size, size_val):
		_cell_size = size_val
		queue_redraw()


## 绑定世界元素注册表：断开旧监听，建立新增量事件驱动，消灭每帧全表深拷贝
func set_registry(registry, scenario_id: String) -> void:
	if _registry and is_instance_valid(_registry):
		if _registry.has_signal("element_registered") and _registry.element_registered.is_connected(_on_registry_element_changed):
			_registry.element_registered.disconnect(_on_registry_element_changed)
		if _registry.has_signal("element_updated") and _registry.element_updated.is_connected(_on_registry_element_changed):
			_registry.element_updated.disconnect(_on_registry_element_changed)
		if _registry.has_signal("element_removed") and _registry.element_removed.is_connected(_on_registry_element_removed):
			_registry.element_removed.disconnect(_on_registry_element_removed)
		if _registry.has_signal("registry_reloaded") and _registry.registry_reloaded.is_connected(_rebuild_cache):
			_registry.registry_reloaded.disconnect(_rebuild_cache)
			
	_registry = registry
	_scenario_id = scenario_id
	
	if _registry:
		if _registry.has_signal("element_registered"):
			_registry.element_registered.connect(_on_registry_element_changed)
		if _registry.has_signal("element_updated"):
			_registry.element_updated.connect(_on_registry_element_changed)
		if _registry.has_signal("element_removed"):
			_registry.element_removed.connect(_on_registry_element_removed)
		if _registry.has_signal("registry_reloaded"):
			_registry.registry_reloaded.connect(_rebuild_cache)
			
	_rebuild_cache()
	queue_redraw()


func _rebuild_cache() -> void:
	_cached_elements.clear()
	if _registry == null:
		return
		
	# 按种类拉取并存入轻量字典，优先使用只读接口消灭深拷贝
	for kind in ["road", "decoration", "building", "role"]:
		var elements: Array = []
		if _registry.has_method("elements_by_kind_readonly"):
			elements = _registry.elements_by_kind_readonly(kind, _scenario_id)
		elif _registry.has_method("elements_by_kind"):
			elements = _registry.elements_by_kind(kind, _scenario_id)
		for elem in elements:
			_cache_element(elem)


func _on_registry_element_changed(element: Dictionary) -> void:
	if str(element.get("scenario", "")) == _scenario_id:
		_cache_element(element)
		queue_redraw()


func _on_registry_element_removed(element: Dictionary) -> void:
	var id := str(element.get("id", ""))
	if id != "" and _cached_elements.has(id):
		_cached_elements.erase(id)
		queue_redraw()


func _cache_element(element: Dictionary) -> void:
	var id := str(element.get("id", ""))
	if id == "":
		return
	if not element.has("world_position"):
		_cached_elements.erase(id)
		return
	var raw_pos: Array = element["world_position"]
	var kind := str(element.get("kind", ""))
	var footprint: Array = element.get("footprint", [1, 1])
	var metadata: Dictionary = element.get("metadata", {})
	var display_kind := str(metadata.get("display_kind", element.get("display_kind", "")))
	var marked: bool = bool(metadata.get("gather_marked", false))
	var def_idx: int = int(metadata.get("definition_index", element.get("definition_index", -1)))
	var is_town_square: bool = bool(metadata.get("is_town_square", false)) or id.contains("town_square") or def_idx == 0
	var is_constructing: bool = bool(metadata.get("is_constructing", metadata.get("under_construction", false)))
	
	_cached_elements[id] = {
		"kind": kind,
		"pos": Vector2(float(raw_pos[0]), float(raw_pos[1])),
		"footprint": Vector2(float(footprint[0]), float(footprint[1])),
		"display_kind": display_kind,
		"marked": marked,
		"is_town_square": is_town_square,
		"is_constructing": is_constructing
	}


func _setup_top_bar() -> void:
	_top_bar = HBoxContainer.new()
	_top_bar.name = "MinimapTopBar"
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_left = 6.0
	_top_bar.offset_top = 4.0
	_top_bar.offset_right = -6.0
	_top_bar.offset_bottom = 28.0
	_top_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	_top_bar.add_theme_constant_override("separation", 6)
	add_child(_top_bar)
	
	_title_label = Label.new()
	_title_label.text = "矿镇全图"
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TownUiTheme.apply_label(_title_label, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_TITLE)
	_top_bar.add_child(_title_label)
	
	_zoom_toggle_button = Button.new()
	_zoom_toggle_button.name = "ZoomToggle"
	_zoom_toggle_button.text = "1x"
	_zoom_toggle_button.custom_minimum_size = Vector2(28.0, 22.0)
	TownUiTheme.apply_text_style(_zoom_toggle_button, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_ACCENT)
	_zoom_toggle_button.add_theme_stylebox_override("normal", _button_style(Color("283647F0"), Color("4E6985")))
	_zoom_toggle_button.add_theme_stylebox_override("hover", _button_style(Color("334A63F5"), TownUiTheme.ACCENT_AMBER))
	_zoom_toggle_button.add_theme_stylebox_override("pressed", _button_style(Color("18212BF5"), TownUiTheme.BORDER_BRASS))
	_zoom_toggle_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_zoom_toggle_button.pressed.connect(_on_zoom_toggle_pressed)
	_top_bar.add_child(_zoom_toggle_button)
	
	_recenter_button = Button.new()
	_recenter_button.name = "RecenterButton"
	_recenter_button.text = "回城"
	_recenter_button.custom_minimum_size = Vector2(36.0, 22.0)
	TownUiTheme.apply_text_style(_recenter_button, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_PRIMARY)
	_recenter_button.add_theme_stylebox_override("normal", _button_style(Color("283647F0"), Color("4E6985")))
	_recenter_button.add_theme_stylebox_override("hover", _button_style(Color("334A63F5"), TownUiTheme.ACCENT_AMBER))
	_recenter_button.add_theme_stylebox_override("pressed", _button_style(Color("18212BF5"), TownUiTheme.BORDER_BRASS))
	_recenter_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_recenter_button.pressed.connect(_on_recenter_pressed)
	_top_bar.add_child(_recenter_button)


func _on_zoom_toggle_pressed() -> void:
	if is_equal_approx(_zoom_level, 1.0):
		_zoom_level = 2.0
		_zoom_toggle_button.text = "2x"
	else:
		_zoom_level = 1.0
		_zoom_toggle_button.text = "1x"
	queue_redraw()


func _on_recenter_pressed() -> void:
	# 查找主广场坐标或使用世界中心
	var target_pos := _world_rect.get_center()
	for item in _cached_elements.values():
		if bool(item.get("is_town_square", false)):
			target_pos = item.get("pos", target_pos)
			break
	world_position_requested.emit(target_pos)
	zoom_requested.emit()


func _gui_input(event: InputEvent) -> void:
	var map_rect := _map_rect()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and map_rect.has_point(event.position):
				_is_dragging = true
				_dispatch_mouse_world_position(event.position)
				accept_event()
			elif not event.pressed and _is_dragging:
				_is_dragging = false
				accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			if map_rect.has_point(event.position):
				_zoom_level = 2.0
				_zoom_toggle_button.text = "2x"
				queue_redraw()
				accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			if map_rect.has_point(event.position):
				_zoom_level = 1.0
				_zoom_toggle_button.text = "1x"
				queue_redraw()
				accept_event()
				
	elif event is InputEventMouseMotion and _is_dragging:
		_dispatch_mouse_world_position(event.position)
		accept_event()


func _dispatch_mouse_world_position(screen_pos: Vector2) -> void:
	var map_rect := _map_rect()
	var center := map_rect.get_center()
	var rx: float = (map_rect.size.x - 10.0) * 0.5
	var ry: float = rx * 0.577350269 # tan(30°)
	if ry * 2.0 > map_rect.size.y - 6.0:
		ry = (map_rect.size.y - 6.0) * 0.5
		rx = ry / 0.577350269
		
	var local_pos := screen_pos - center
	var world_center := _world_rect.get_center()
	var half_world_w := maxf(_world_rect.size.x * 0.5, 1.0)
	var half_world_h := maxf(_world_rect.size.y * 0.5, 1.0)

	var cam_iso := Vector2.ZERO
	if _zoom_level > 1.0:
		var cam_rel_x := (_camera_world_position.x - world_center.x) / half_world_w
		var cam_rel_y := (_camera_world_position.y - world_center.y) / half_world_h
		cam_iso = Vector2(cam_rel_x * rx, cam_rel_y * ry)

	var iso_pos := local_pos
	if _zoom_level > 1.0:
		iso_pos = local_pos / _zoom_level + cam_iso

	var rel_x := iso_pos.x / maxf(rx, 1.0)
	var rel_y := iso_pos.y / maxf(ry, 1.0)

	# 曼哈顿范数约束在菱形草地内部
	var l1 := absf(rel_x) + absf(rel_y)
	if l1 > 1.0:
		rel_x /= l1
		rel_y /= l1

	var world_pos := Vector2(
		world_center.x + rel_x * half_world_w,
		world_center.y + rel_y * half_world_h
	)
	world_position_requested.emit(world_pos)


func _draw() -> void:
	var map_rect := _map_rect()
	if map_rect.size.x <= 0.0 or map_rect.size.y <= 0.0:
		return
		
	# 1. 暗色地衬底板
	draw_rect(map_rect, Color("#13171D"), true)
	
	# 2. 计算等距菱形参数
	var center := map_rect.get_center()
	var rx: float = (map_rect.size.x - 10.0) * 0.5
	var ry: float = rx * 0.577350269
	if ry * 2.0 > map_rect.size.y - 6.0:
		ry = (map_rect.size.y - 6.0) * 0.5
		rx = ry / 0.577350269
		
	var cam_iso := Vector2.ZERO
	if _zoom_level > 1.0:
		var world_center := _world_rect.get_center()
		var half_world_w := maxf(_world_rect.size.x * 0.5, 1.0)
		var half_world_h := maxf(_world_rect.size.y * 0.5, 1.0)
		var cam_rel_x := (_camera_world_position.x - world_center.x) / half_world_w
		var cam_rel_y := (_camera_world_position.y - world_center.y) / half_world_h
		cam_iso = Vector2(cam_rel_x * rx, cam_rel_y * ry)
		
	# 3. 绘制等距菱形草地多边形
	var p_top := _iso_to_screen(Vector2(0, -ry), center, cam_iso)
	var p_right := _iso_to_screen(Vector2(rx, 0), center, cam_iso)
	var p_bottom := _iso_to_screen(Vector2(0, ry), center, cam_iso)
	var p_left := _iso_to_screen(Vector2(-rx, 0), center, cam_iso)
	var diamond_poly := PackedVector2Array([p_top, p_right, p_bottom, p_left])
	
	draw_colored_polygon(diamond_poly, Color("#263b19"))
	draw_polyline(PackedVector2Array([p_top, p_right, p_bottom, p_left, p_top]), Color("#6e4d25"), 1.2)
	
	# 中心弱十字参考线
	var c_screen := _iso_to_screen(Vector2.ZERO, center, cam_iso)
	draw_line(c_screen - Vector2(10.0, 0.0), c_screen + Vector2(10.0, 0.0), Color("#47321b66"), 1.0)
	draw_line(c_screen - Vector2(0.0, 6.0), c_screen + Vector2(0.0, 6.0), Color("#47321b66"), 1.0)
	
	# 4. 语义图元分层绘制（零注册表深拷贝）
	_draw_cached_elements(map_rect, center, rx, ry, cam_iso)
	
	# 5. 真实视口相机线框绘制
	_draw_camera_frame(map_rect, center, rx, ry, cam_iso)
	
	# 视窗冷铸铁与暗黄铜双层内边框
	draw_rect(map_rect, TownUiTheme.BORDER_IRON, false, 1.5)
	if map_rect.size.x > 6.0 and map_rect.size.y > 6.0:
		draw_rect(map_rect.grow(-2.0), TownUiTheme.BORDER_BRASS, false, 1.0)


func _draw_cached_elements(map_rect: Rect2, center: Vector2, rx: float, ry: float, cam_iso: Vector2) -> void:
	# 分层优先级：道路 -> 自然装饰 -> 建筑(含在建与主广场) -> 标记红点 -> 工人角色
	var roads: Array[Dictionary] = []
	var decorations: Array[Dictionary] = []
	var buildings: Array[Dictionary] = []
	var marked_points: Array[Dictionary] = []
	var roles: Array[Dictionary] = []
	
	for elem in _cached_elements.values():
		var kind: String = elem["kind"]
		if elem.get("marked", false):
			marked_points.append(elem)
		if kind == "road":
			roads.append(elem)
		elif kind == "decoration":
			decorations.append(elem)
		elif kind == "building":
			buildings.append(elem)
		elif kind == "role":
			roles.append(elem)
			
	# 1) 道路网：暖黄土色小方块
	for item in roads:
		var pt := _world_to_minimap_point(item["pos"], center, rx, ry, cam_iso)
		if map_rect.has_point(pt):
			draw_rect(Rect2(pt - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), Color("#dfb968"), true)
			
	# 2) 自然装饰物与资源点：按语义细分
	for item in decorations:
		var pt := _world_to_minimap_point(item["pos"], center, rx, ry, cam_iso)
		if not map_rect.has_point(pt):
			continue
		var dkind: String = item["display_kind"].to_lower()
		if dkind.contains("tree") or dkind.contains("wood") or dkind.contains("forest"):
			draw_circle(pt, 2.0, Color("#4ca64c")) # 翠绿树木
		elif dkind.contains("stone") or dkind.contains("rock") or dkind.contains("coal") or dkind.contains("iron"):
			draw_rect(Rect2(pt - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), Color("#9db0be"), true) # 青灰矿石
		else:
			draw_circle(pt, 1.5, Color("#8bc34a")) # 浅绿草丛
			
	# 3) 建筑：普通建筑暖砖红带亮边，在建工地琥珀橙半透，主广场醒目金菱形
	for item in buildings:
		var pt := _world_to_minimap_point(item["pos"], center, rx, ry, cam_iso)
		if not map_rect.has_point(pt):
			continue
		if item.get("is_town_square", false):
			var sq_size := 7.0
			var pts := PackedVector2Array([
				pt + Vector2(0, -sq_size * 0.6),
				pt + Vector2(sq_size, 0),
				pt + Vector2(0, sq_size * 0.6),
				pt + Vector2(-sq_size, 0),
			])
			draw_colored_polygon(pts, Color("#ffd700"))
			draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color("#fff0a8"), 1.2)
		elif item.get("is_constructing", false):
			var fp: Vector2 = item["footprint"]
			var b_size := Vector2(maxf(fp.x * 2.0, 4.0), maxf(fp.y * 1.5, 3.0)) * _zoom_level
			var b_rect := Rect2(pt - b_size * 0.5, b_size)
			draw_rect(b_rect, Color("#d28b3a80"), true)
			draw_rect(b_rect, Color("#ffbf66"), false, 1.0)
		else:
			var fp: Vector2 = item["footprint"]
			var b_size := Vector2(maxf(fp.x * 2.2, 4.5), maxf(fp.y * 1.6, 3.5)) * _zoom_level
			var b_rect := Rect2(pt - b_size * 0.5, b_size)
			draw_rect(b_rect.grow(1.0), Color("#100d08cc"), true)
			draw_rect(b_rect, Color("#e25b32"), true)
			draw_rect(b_rect, Color("#fff0a8"), false, 1.0)
			
	# 4) 采集标记点高亮：醒目亮红带金边圆点，呼应世界红色采集箭头
	for item in marked_points:
		var pt := _world_to_minimap_point(item["pos"], center, rx, ry, cam_iso)
		if map_rect.has_point(pt):
			draw_circle(pt, 3.5, Color("#ffd700"))
			draw_circle(pt, 2.5, Color("#ff3333"))
			
	# 5) 角色工人：象牙白金黄小圆点带深色外圈，最上层
	for item in roles:
		var pt := _world_to_minimap_point(item["pos"], center, rx, ry, cam_iso)
		if map_rect.has_point(pt):
			draw_circle(pt, 3.0, Color("#17130e"))
			draw_circle(pt, 2.0, Color("#ffe06a"))


func _draw_camera_frame(map_rect: Rect2, center: Vector2, rx: float, ry: float, cam_iso: Vector2) -> void:
	# 计算真实视口在世界空间中的有效跨度（世界空间正向矩形）
	var visible_world := _viewport_base_size / _camera_zoom
	var half_w := visible_world.x * 0.5
	var half_h := visible_world.y * 0.5
	
	var tl := _camera_world_position - Vector2(half_w, half_h)
	var br := _camera_world_position + Vector2(half_w, half_h)
	var pt_tl := _world_to_minimap_point(tl, center, rx, ry, cam_iso)
	var pt_br := _world_to_minimap_point(br, center, rx, ry, cam_iso)
	
	var frame_rect := Rect2(pt_tl, pt_br - pt_tl)
	draw_rect(frame_rect, Color("#ffe17a30"), true)
	draw_rect(frame_rect, Color("#ffe06a"), false, 1.5)


func _world_to_minimap_point(world_pos: Vector2, center: Vector2, rx: float, ry: float, cam_iso: Vector2) -> Vector2:
	var world_center := _world_rect.get_center()
	var half_world_w := maxf(_world_rect.size.x * 0.5, 1.0)
	var half_world_h := maxf(_world_rect.size.y * 0.5, 1.0)
	var rel_x := (world_pos.x - world_center.x) / half_world_w
	var rel_y := (world_pos.y - world_center.y) / half_world_h
	var iso := Vector2(rel_x * rx, rel_y * ry)
	return _iso_to_screen(iso, center, cam_iso)


func _iso_to_screen(iso: Vector2, center: Vector2, cam_iso: Vector2) -> Vector2:
	if _zoom_level > 1.0:
		return center + (iso - cam_iso) * _zoom_level
	return center + iso


func _clamp_to_world(world_position: Vector2) -> Vector2:
	return Vector2(
		clampf(world_position.x, _world_rect.position.x, _world_rect.end.x),
		clampf(world_position.y, _world_rect.position.y, _world_rect.end.y)
	)


func _map_rect() -> Rect2:
	# 顶部避让 32px 留给顶部标题栏与控制按钮，四周留 6px 间隙
	return Rect2(Vector2(6.0, 32.0), size - Vector2(12.0, 38.0))


func _button_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 3
	style.content_margin_right = 3
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	return style
