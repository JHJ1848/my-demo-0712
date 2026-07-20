extends Control
class_name MinimapControl

signal zoom_requested
signal world_position_requested(world_position: Vector2)

## A self-contained, data-light minimap. It draws a readable overview instead of
## baking any changing values into a texture, so HUD code only supplies world data.

@export var visible_world_size: Vector2 = Vector2(1600.0, 1000.0)

var _world_rect: Rect2 = Rect2(0.0, 0.0, 9600.0, 9600.0)
var _camera_world_position: Vector2 = _world_rect.get_center()
var _zoom_button: Button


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
	_zoom_button.add_theme_font_size_override("font_size", 18)
	_zoom_button.add_theme_color_override("font_color", Color("#ffe7a0"))
	_zoom_button.add_theme_color_override("font_outline_color", Color.BLACK)
	_zoom_button.add_theme_constant_override("outline_size", 2)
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
	_draw_terrain(map_rect)
	_draw_roads(map_rect)
	_draw_buildings(map_rect)
	_draw_camera_frame(map_rect)


func _draw_terrain(map_rect: Rect2) -> void:
	# Fixed marks are visual shorthand for forests and water, not gameplay data.
	for mark: Vector2 in [Vector2(0.10, 0.18), Vector2(0.22, 0.72), Vector2(0.74, 0.12), Vector2(0.85, 0.70), Vector2(0.44, 0.89)]:
		var center: Vector2 = map_rect.position + map_rect.size * mark
		draw_circle(center, 7.0, Color("#1d3d1d"))
		draw_circle(center + Vector2(4.0, -2.0), 5.0, Color("#538a30"))
	var water: PackedVector2Array = PackedVector2Array([
		map_rect.position + map_rect.size * Vector2(0.82, 0.0),
		map_rect.position + map_rect.size * Vector2(1.0, 0.0),
		map_rect.position + map_rect.size * Vector2(1.0, 0.31),
		map_rect.position + map_rect.size * Vector2(0.92, 0.25),
	])
	draw_colored_polygon(water, Color("#168fba"))
	draw_polyline(water, Color("#8fe6ff"), 1.5, true)


func _draw_roads(map_rect: Rect2) -> void:
	var paths: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(0.08, 0.74), Vector2(0.33, 0.52), Vector2(0.52, 0.50), Vector2(0.86, 0.31)]),
		PackedVector2Array([Vector2(0.23, 0.10), Vector2(0.43, 0.38), Vector2(0.52, 0.50), Vector2(0.77, 0.76)]),
		PackedVector2Array([Vector2(0.15, 0.42), Vector2(0.52, 0.50), Vector2(0.91, 0.62)]),
	]
	for path: PackedVector2Array in paths:
		for index in range(path.size() - 1):
			var from: Vector2 = map_rect.position + map_rect.size * path[index]
			var to: Vector2 = map_rect.position + map_rect.size * path[index + 1]
			draw_line(from, to, Color("#17130e"), 7.0, true)
			draw_line(from, to, Color("#e5c477"), 3.2, true)


func _draw_buildings(map_rect: Rect2) -> void:
	var centers: Array[Vector2] = [
		Vector2(0.50, 0.43), Vector2(0.32, 0.56), Vector2(0.72, 0.40), Vector2(0.70, 0.72), Vector2(0.40, 0.24),
	]
	var sizes: Array[Vector2] = [
		Vector2(0.15, 0.16), Vector2(0.13, 0.12), Vector2(0.17, 0.13), Vector2(0.11, 0.12), Vector2(0.10, 0.11),
	]
	var colors: Array[Color] = [
		Color("#e25b32"), Color("#9bc348"), Color("#3f9dd1"), Color("#f1a83b"), Color("#e64e55"),
	]
	for index in centers.size():
		var building_size: Vector2 = map_rect.size * sizes[index]
		var center: Vector2 = map_rect.position + map_rect.size * centers[index]
		var footprint: Rect2 = Rect2(center - building_size * 0.5, building_size)
		draw_rect(footprint.grow(2.5), Color("#100d08d9"), true)
		draw_rect(footprint, colors[index], true)
		draw_rect(footprint, Color("#fff0a8"), false, 1.4)


func _draw_camera_frame(map_rect: Rect2) -> void:
	var fraction: Vector2 = Vector2(
		clampf(visible_world_size.x / _world_rect.size.x, 0.06, 1.0),
		clampf(visible_world_size.y / _world_rect.size.y, 0.06, 1.0)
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
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	return style


func _set_zoom_pressed(pressed_state: bool) -> void:
	_zoom_button.pivot_offset = _zoom_button.size * 0.5
	_zoom_button.scale = Vector2(0.94, 0.94) if pressed_state else Vector2.ONE
	_zoom_button.modulate = Color(0.72, 0.72, 0.68, 1.0) if pressed_state else Color.WHITE
