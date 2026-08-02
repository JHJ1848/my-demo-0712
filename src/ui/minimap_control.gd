extends Control
class_name MinimapControl

const TownUiTheme = preload("res://src/ui/ui_theme.gd")

signal zoom_requested
signal world_position_requested(world_position: Vector2)

## A self-contained, data-light minimap. It draws a readable overview instead of
## baking any changing values into a texture, so HUD code only supplies world data.

@export var visible_world_size: Vector2 = Vector2(1600.0, 1000.0)

var _world_rect: Rect2 = Rect2(0.0, 0.0, 9600.0, 9600.0)
var _camera_world_position: Vector2 = _world_rect.get_center()
var _camera_zoom := Vector2.ONE
var _zoom_button: Button
var _registry # WorldElementRegistry：小地图只读消费，信号驱动重绘
var _scenario_id := ""
var _cell_size := 16.0


func _ready() -> void:
	custom_minimum_size = Vector2(210.0, 158.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_create_zoom_button()
	queue_redraw()


## Public HUD API: pass the complete logical 300 × 300 world rectangle.
func configure(world_rect: Rect2) -> void:
	if world_rect.size.x <= 0.0 or world_rect.size.y <= 0.0:
		return
	_world_rect = world_rect
	_camera_world_position = _clamp_to_world(_camera_world_position)
	queue_redraw()


## Public HUD API: update this whenever the main camera pans or is recentered.
func set_camera_world_position(world_position: Vector2) -> void:
	_camera_world_position = _clamp_to_world(world_position)
	queue_redraw()


## Public HUD API: update this whenever the main camera zooms.
func set_camera_zoom(z: Vector2) -> void:
	if not z.is_equal_approx(_camera_zoom):
		_camera_zoom = z
		queue_redraw()



## Public HUD API: 绑定实时注册表；四个信号统一收敛为 queue_redraw（引擎按帧合并）。
func set_registry(registry, scenario_id: String) -> void:
	_registry = registry
	_scenario_id = scenario_id
	registry.element_registered.connect(_on_registry_element_changed)
	registry.element_updated.connect(_on_registry_element_changed)
	registry.element_removed.connect(_on_registry_element_changed)
	registry.registry_reloaded.connect(queue_redraw)
	queue_redraw()


## Public HUD API: 世界格尺寸（BuildGrid cell_size），用于 footprint 占世界比例换算。
func set_cell_size(size: float) -> void:
	_cell_size = size
	queue_redraw()


func _on_registry_element_changed(element: Dictionary) -> void:
	if element.get("scenario", "") == _scenario_id:
		queue_redraw()


func _create_zoom_button() -> void:
	_zoom_button = Button.new()
	_zoom_button.name = "ZoomButton"
	_zoom_button.text = "⌕"
	_zoom_button.tooltip_text = "打开地图"
	_zoom_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_zoom_button.offset_left = -34.0
	_zoom_button.offset_top = 10.0
	_zoom_button.offset_right = -9.0
	_zoom_button.offset_bottom = 35.0
	_zoom_button.custom_minimum_size = Vector2(25.0, 25.0)
	TownUiTheme.apply_text_style(_zoom_button, TownUiTheme.FONT_ICON, TownUiTheme.TEXT_ACCENT)
	_zoom_button.add_theme_stylebox_override("normal", _button_style(Color("#4b3118"), Color("#d7a84e")))
	_zoom_button.add_theme_stylebox_override("hover", _button_style(Color("#725021"), Color("#f6d276")))
	_zoom_button.add_theme_stylebox_override("pressed", _button_style(Color("#24170d"), Color("#95642c")))
	_zoom_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_zoom_button.button_down.connect(func() -> void: _set_zoom_pressed(true))
	_zoom_button.button_up.connect(func() -> void: _set_zoom_pressed(false))
	_zoom_button.pressed.connect(func() -> void: zoom_requested.emit())
	_zoom_button.mouse_exited.connect(func() -> void: _set_zoom_pressed(false))
	_zoom_button.resized.connect(func() -> void: _zoom_button.pivot_offset = _zoom_button.size * 0.5)
	add_child(_zoom_button)
	_zoom_button.pivot_offset = _zoom_button.size * 0.5


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var map_rect: Rect2 = _map_rect()
		if map_rect.has_point(event.position):
			var normalized: Vector2 = (event.position - map_rect.position) / map_rect.size
			world_position_requested.emit(_world_rect.position + _world_rect.size * normalized)
			accept_event()


func _draw() -> void:
	var frame: Rect2 = Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0))
	if frame.size.x <= 0.0 or frame.size.y <= 0.0:
		return
	# Layered wood frame makes the overview readable at a glance.
	draw_rect(frame, Color("#1c120b"), true)
	draw_rect(frame.grow(-3.0), Color("#8c5d2a"), true)
	draw_rect(frame.grow(-6.0), Color("#2e1d10"), true)
	var map_rect: Rect2 = _map_rect()
	draw_rect(map_rect, Color("#385d25"), true)
	draw_rect(map_rect, Color("#a88442"), false, 1.5)
	# 无 registry 时只画纯底色，不再画任何假数据。
	if _registry:
		_draw_elements(map_rect)
	_draw_camera_frame(map_rect)


## 真实数据渲染：world_position 在 _world_rect 内归一化后映射到 map_rect（与 camera frame 同款换算）。
func _draw_elements(map_rect: Rect2) -> void:
	for element in _registry.elements_by_kind("road", _scenario_id):
		var point: Vector2 = _element_map_point(element, map_rect)
		if not is_finite(point.x):
			continue
		var road_rect := Rect2(point - Vector2(1.5, 1.5), Vector2(3.0, 3.0))
		draw_rect(road_rect.grow(1.0), Color("#17130e"), true)
		draw_rect(road_rect, Color("#e5c477"), true)
	for element in _registry.elements_by_kind("decoration", _scenario_id):
		var point: Vector2 = _element_map_point(element, map_rect)
		if not is_finite(point.x):
			continue
		draw_circle(point, 2.0, Color("#538a30"))
	for element in _registry.elements_by_kind("building", _scenario_id):
		var point: Vector2 = _element_map_point(element, map_rect)
		if not is_finite(point.x):
			continue
		# footprint 格数 × 世界格尺寸(≈2×cell_size) 占世界比例换算为小地图像素，最小 4×4px。
		var footprint: Array = element.get("footprint", [1, 1])
		var building_size := Vector2(
			maxf(float(footprint[0]) * _cell_size * 2.0 / _world_rect.size.x * map_rect.size.x, 4.0),
			maxf(float(footprint[1]) * _cell_size * 2.0 / _world_rect.size.y * map_rect.size.y, 4.0)
		)
		var building_rect := Rect2(point - building_size * 0.5, building_size)
		draw_rect(building_rect.grow(1.5), Color("#100d08d9"), true)
		draw_rect(building_rect, Color("#e25b32"), true)
		draw_rect(building_rect, Color("#fff0a8"), false, 1.0)
	# 工人最后画，保持在最上层。
	for element in _registry.elements_by_kind("role", _scenario_id):
		var point: Vector2 = _element_map_point(element, map_rect)
		if not is_finite(point.x):
			continue
		draw_circle(point, 3.2, Color("#17130e"))
		draw_circle(point, 2.5, Color("#ffe06a"))


## world_position -> 小地图像素；缺失或越界返回 INF 哨兵，调用方跳过。
func _element_map_point(element: Dictionary, map_rect: Rect2) -> Vector2:
	if not element.has("world_position"):
		return Vector2.INF
	var raw: Array = element["world_position"]
	var normalized: Vector2 = (Vector2(raw[0], raw[1]) - _world_rect.position) / _world_rect.size
	if normalized.x < 0.0 or normalized.x > 1.0 or normalized.y < 0.0 or normalized.y > 1.0:
		return Vector2.INF
	return map_rect.position + map_rect.size * normalized


func _draw_camera_frame(map_rect: Rect2) -> void:
	var current_visible_size = visible_world_size / _camera_zoom
	var fraction: Vector2 = Vector2(
		clampf(current_visible_size.x / _world_rect.size.x, 0.01, 1.0),
		clampf(current_visible_size.y / _world_rect.size.y, 0.01, 1.0)
	)
	var frame_size: Vector2 = map_rect.size * fraction
	var normalized_center: Vector2 = (_camera_world_position - _world_rect.position) / _world_rect.size
	var center: Vector2 = map_rect.position + map_rect.size * normalized_center
	var camera_frame: Rect2 = Rect2(center - frame_size * 0.5, frame_size)
	var bounds: Rect2 = map_rect.grow(-1.0)
	camera_frame.position.x = clampf(camera_frame.position.x, bounds.position.x, bounds.end.x - camera_frame.size.x)
	camera_frame.position.y = clampf(camera_frame.position.y, bounds.position.y, bounds.end.y - camera_frame.size.y)
	draw_rect(camera_frame, Color("#ffe17a2e"), true)
	draw_rect(camera_frame, Color("#ffe06a"), false, 1.5)


func _clamp_to_world(world_position: Vector2) -> Vector2:
	return Vector2(
		clampf(world_position.x, _world_rect.position.x, _world_rect.end.x),
		clampf(world_position.y, _world_rect.position.y, _world_rect.end.y)
	)


func _map_rect() -> Rect2:
	return Rect2(Vector2(12.0, 12.0), size - Vector2(24.0, 24.0))


func _button_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(TownUiTheme.BORDER_WIDTH)
	style.set_corner_radius_all(5)
	return style


func _set_zoom_pressed(pressed_state: bool) -> void:
	_zoom_button.pivot_offset = _zoom_button.size * 0.5
	_zoom_button.scale = Vector2(0.94, 0.94) if pressed_state else Vector2.ONE
	_zoom_button.modulate = Color(0.72, 0.72, 0.68, 1.0) if pressed_state else Color.WHITE
