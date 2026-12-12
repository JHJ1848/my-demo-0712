extends Camera2D

const MousePointerManagerClass = preload("res://src/ui/mouse_pointer_manager.gd")
const GameOptions = preload("res://src/world/town_game_options.gd")
const EMPTY_PAN_THRESHOLD_PX := 6.0

@export_category("Pan")
@export_range(0.0, 4.0, 0.05) var drag_speed: float = 1.0
@export_range(100.0, 3000.0, 10.0) var keyboard_pan_speed := 980.0
# Hold-to-pan ramps from 1x to keyboard_pan_max_multiplier over keyboard_pan_accel_time seconds.
@export_range(1.0, 4.0, 0.05) var keyboard_pan_max_multiplier := 1.5
@export_range(0.1, 10.0, 0.1) var keyboard_pan_accel_time := 2.0
@export_range(1.0, 30.0, 0.5) var pan_damping := 12.0

@export_category("Zoom")
@export_range(0.01, 4.0, 0.01) var zoom_step: float = 0.25
@export_range(0.01, 4.0, 0.01) var min_zoom: float = 0.5
@export_range(0.01, 8.0, 0.01) var max_zoom: float = 2.0
@export_range(1.0, 30.0, 0.5) var zoom_smoothing := 14.0

@export_category("Grid Bounds")
@export var map_origin: Vector2 = Vector2(32.0, 72.0)
@export var cell_size: float = 48.0
@export var map_columns: int = 28
@export var map_rows: int = 18

var _map_rect := Rect2(Vector2(32.0, 72.0), Vector2(1344.0, 864.0))
var _input_blocked := false
var _dragging := false
var _drag_button := MOUSE_BUTTON_NONE
var _empty_pan_remaining := Vector2.ZERO
var _camera_revision := -1
var _smooth_pan := true
var _smooth_speed := 1.0
var _mouse_sensitivity := 1.0
var _wasd_sensitivity := 1.0


func is_dragging() -> bool:
	return _dragging
var _last_mouse_position := Vector2.ZERO
var _pan_velocity := Vector2.ZERO
var _pan_hold_time := 0.0
var _target_zoom := 1.0
var _zoom_focus_world := Vector2.ZERO
var _zoom_focus_screen := Vector2.ZERO
var _zoom_in_progress := false
var _zoom_anchor_centered := false


func _ready() -> void:
	# Position smoothing is handled below so coordinate conversion remains exact.
	position_smoothing_enabled = false
	_refresh_options()
	_sanitize_settings()
	_map_rect = _build_map_rect()
	zoom = Vector2.ONE * clampf(zoom.x, min_zoom, max_zoom)
	_target_zoom = zoom.x
	_clamp_camera_position()
	get_viewport().size_changed.connect(_on_viewport_size_changed)


func configure_grid(origin: Vector2, configured_cell_size: float, columns: int, rows: int) -> void:
	map_origin = origin
	cell_size = maxf(configured_cell_size, 0.001)
	map_columns = maxi(columns, 1)
	map_rows = maxi(rows, 1)
	_map_rect = _build_map_rect()
	_clamp_camera_position()


func configure_map(rect: Rect2) -> void:
	# New scene bounds come directly from the uncropped background texture size.
	_map_rect = rect
	map_origin = rect.position
	cell_size = 1.0
	map_columns = maxi(roundi(rect.size.x), 1)
	map_rows = maxi(roundi(rect.size.y), 1)
	var viewport_size := get_viewport_rect().size
	var fit_zoom := minf(viewport_size.x / rect.size.x, viewport_size.y / rect.size.y)
	set_zoom_level(clampf(fit_zoom, min_zoom, 1.0))
	global_position = rect.get_center()
	_clamp_camera_position()


func get_map_rect() -> Rect2:
	return _map_rect


func set_input_blocked(blocked: bool) -> void:
	_input_blocked = blocked
	if blocked:
		_stop_motion()


func _refresh_options() -> void:
	if _camera_revision == GameOptions.camera_revision:
		return
	_camera_revision = GameOptions.camera_revision
	_smooth_pan = GameOptions.get_value("camera_smoothing") == 1.0
	_smooth_speed = GameOptions.get_value("camera_smoothing_speed") / 100.0
	_mouse_sensitivity = GameOptions.get_value("camera_mouse_sensitivity") / 100.0
	_wasd_sensitivity = GameOptions.get_value("camera_wasd_sensitivity") / 100.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_stop_motion()


func _stop_motion() -> void:
	if _dragging:
		MousePointerManagerClass.reset_to_default()
	_dragging = false
	_drag_button = MOUSE_BUTTON_NONE
	_empty_pan_remaining = Vector2.ZERO
	_pan_velocity = Vector2.ZERO
	_pan_hold_time = 0.0
	_target_zoom = zoom.x
	_zoom_in_progress = false


func _ui_owns_input() -> bool:
	var editor := get_node_or_null(^"../HUD/UiLayoutEditor")
	var focus := get_viewport().gui_get_focus_owner()
	return (editor != null and editor.is_editing_mode()) or focus is LineEdit or focus is TextEdit \
		or get_last_exclusive_window() != get_window()


## 仅 Main 完成空地、选择和工具判定后授权。按下只记录起点，越过阈值才抓图。
func begin_empty_pan(screen_pos: Vector2) -> void:
	if _input_blocked or _ui_owns_input() or _drag_button != MOUSE_BUTTON_NONE:
		return
	_drag_button = MOUSE_BUTTON_LEFT
	_last_mouse_position = screen_pos
	_empty_pan_remaining = Vector2.ZERO


func cancel_empty_pan() -> void:
	_empty_pan_remaining = Vector2.ZERO
	if _drag_button == MOUSE_BUTTON_LEFT:
		_drag_button = MOUSE_BUTTON_NONE
		if _dragging:
			_dragging = false
			MousePointerManagerClass.reset_to_default()


func is_input_blocked() -> bool:
	return _input_blocked


func set_zoom_level(level: float) -> void:
	_target_zoom = clampf(level, min_zoom, max_zoom)
	zoom = Vector2.ONE * _target_zoom
	_zoom_in_progress = false
	_clamp_camera_position()


## Public map/minimap API: jump to a world location without residual camera drift.
func focus_world_position(world_position: Vector2) -> void:
	cancel_empty_pan()
	global_position = world_position
	_clamp_camera_position()
	_pan_velocity = Vector2.ZERO
	_target_zoom = zoom.x
	_zoom_in_progress = false
	_zoom_focus_world = global_position
	_zoom_focus_screen = _viewport_center()


func zoom_by_step(screen_position: Vector2, direction: int) -> void:
	if direction == 0:
		return

	var zoom_direction := 1.0 if direction > 0 else -1.0
	var target_zoom := clampf(_target_zoom + zoom_direction * zoom_step, min_zoom, max_zoom)
	if is_equal_approx(target_zoom, _target_zoom):
		return

	# Every interpolated zoom frame recomputes position from this anchor, keeping the
	# world point under the pointer stable instead of zooming around screen center.
	_zoom_focus_world = screen_to_world(screen_position)
	_zoom_focus_screen = screen_position
	_zoom_anchor_centered = false
	_target_zoom = target_zoom
	_zoom_in_progress = true


func pan_by_screen_delta(screen_delta: Vector2) -> void:
	var world_delta := Vector2(
		screen_delta.x / maxf(zoom.x, 0.001),
		screen_delta.y / maxf(zoom.y, 0.001)
	)
	_refresh_options()
	var pan_delta := -world_delta * drag_speed * _mouse_sensitivity
	global_position += pan_delta
	_pan_velocity = pan_delta * 55.0 if _smooth_pan else Vector2.ZERO
	_clamp_camera_position()


func screen_to_world(screen_position: Vector2) -> Vector2:
	return global_position + (screen_position - _viewport_center()) / Vector2(
		maxf(zoom.x, 0.001), maxf(zoom.y, 0.001)
	)


func world_to_screen(world_position: Vector2) -> Vector2:
	return _viewport_center() + (world_position - global_position) * zoom


func screen_to_cell(screen_position: Vector2) -> Vector2i:
	var local_position := screen_to_world(screen_position) - map_origin
	return Vector2i(floori(local_position.x / cell_size), floori(local_position.y / cell_size))


func world_to_cell(world_position: Vector2) -> Vector2i:
	var local_position := world_position - map_origin
	return Vector2i(floori(local_position.x / cell_size), floori(local_position.y / cell_size))


func cell_to_world_center(cell: Vector2i) -> Vector2:
	return map_origin + (Vector2(cell) + Vector2.ONE * 0.5) * cell_size


func is_cell_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < map_columns and cell.y >= 0 and cell.y < map_rows


## 只接管已授权的手势，拖到 HUD 上松开也能释放。普通点击继续走 Main 的光标处理。
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		cancel_empty_pan()
	if _drag_button != MOUSE_BUTTON_LEFT:
		return
	if _ui_owns_input():
		cancel_empty_pan()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_drag_button = MOUSE_BUTTON_NONE
		if _dragging:
			_dragging = false
			MousePointerManagerClass.reset_to_default()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		var movement: Vector2 = event.position - _last_mouse_position
		if not _dragging:
			# 按物理像素判定，窗口伸缩不会改变误触距离。
			if get_viewport().get_screen_transform().basis_xform(movement).length() < EMPTY_PAN_THRESHOLD_PX:
				return
			_stop_motion()
			_drag_button = MOUSE_BUTTON_LEFT
			_dragging = true
			MousePointerManagerClass.set_drag_active(true)
		_last_mouse_position = event.position
		_refresh_options()
		_empty_pan_remaining -= movement * drag_speed * _mouse_sensitivity / zoom
		if not _smooth_pan:
			_advance_empty_pan(0.0)
		get_viewport().set_input_as_handled()


func _advance_empty_pan(delta: float) -> void:
	# 跟随累计位移，松手后只补齐剩余距离，避免最后一次鼠标事件产生额外惯性。
	# 先限制目标，抵达边缘后反向拖动无需抵消越界距离。
	var movement := _bounded_position(global_position + _empty_pan_remaining) - global_position
	if _smooth_pan and (movement * zoom).length() > 0.1:
		_empty_pan_remaining = movement * exp(-24.0 * _smooth_speed * delta)
	else:
		_empty_pan_remaining = Vector2.ZERO
	global_position += movement - _empty_pan_remaining


func _unhandled_input(event: InputEvent) -> void:
	if _input_blocked or _ui_owns_input():
		return

	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		# 左键（含空格组合）统一由 Main 拾取，避免抢走建筑、工人和铺路按下事件。
		if mouse_event.button_index == MOUSE_BUTTON_MIDDLE and mouse_event.pressed:
			_dragging = mouse_event.pressed
			_drag_button = mouse_event.button_index
			_last_mouse_position = mouse_event.position
			MousePointerManagerClass.set_drag_active(true)
			get_viewport().set_input_as_handled()
			return
		if _dragging and not mouse_event.pressed and mouse_event.button_index == _drag_button:
			_dragging = false
			_drag_button = MOUSE_BUTTON_NONE
			MousePointerManagerClass.set_drag_active(false)
			get_viewport().set_input_as_handled()
			return

		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by_step(mouse_event.position, 1)
			get_viewport().set_input_as_handled()
			return

		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by_step(mouse_event.position, -1)
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion and _dragging:
		var motion_event := event as InputEventMouseMotion
		var screen_delta := motion_event.position - _last_mouse_position
		_last_mouse_position = motion_event.position
		pan_by_screen_delta(screen_delta)
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_HOME:
		focus_world_position(_map_rect.get_center())
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _input_blocked or _ui_owns_input():
		_stop_motion()
		return
	_refresh_options()
	# 小镇倍速只推进模拟，相机始终使用原始帧时间。
	if _empty_pan_remaining != Vector2.ZERO:
		_advance_empty_pan(delta)
	if _dragging and _drag_button == MOUSE_BUTTON_LEFT:
		return
	_update_smooth_zoom(delta)
	var pan_direction := _keyboard_pan_direction()
	# Holding the key accumulates hold time; speed scales linearly from 1x up to the
	# configured multiplier, and resets as soon as every pan key is released.
	if pan_direction.length_squared() > 0.0:
		_pan_hold_time = minf(_pan_hold_time + delta, keyboard_pan_accel_time)
	else:
		_pan_hold_time = 0.0
	var speed_multiplier := lerpf(1.0, keyboard_pan_max_multiplier, _pan_hold_time / maxf(keyboard_pan_accel_time, 0.001))
	# keyboard_pan_speed is screen pixels/sec; dividing by zoom keeps the on-screen
	# pan speed identical at every zoom level (velocity itself stays in world units).
	var world_pan_speed := keyboard_pan_speed * speed_multiplier / maxf(zoom.x, 0.001)
	var keyboard_speed := world_pan_speed * _wasd_sensitivity
	var desired_velocity := pan_direction * keyboard_speed
	if not _smooth_pan:
		_pan_velocity = desired_velocity
	elif desired_velocity.length_squared() > 0.0:
		_pan_velocity = _pan_velocity.move_toward(desired_velocity, keyboard_speed * 9.0 * _smooth_speed * delta)
	elif _pan_velocity.length_squared() > 0.0:
		_pan_velocity = _pan_velocity.move_toward(Vector2.ZERO, pan_damping * world_pan_speed * _smooth_speed * delta)
	if _pan_velocity.length_squared() > 0.01:
		global_position += _pan_velocity * delta
		_clamp_camera_position()


func _update_smooth_zoom(delta: float) -> void:
	if not _zoom_in_progress:
		return
	var blend := 1.0 - exp(-zoom_smoothing * delta)
	var next_zoom := lerpf(zoom.x, _target_zoom, blend)
	if absf(next_zoom - _target_zoom) < 0.002:
		next_zoom = _target_zoom
		_zoom_in_progress = false
	zoom = Vector2.ONE * next_zoom
	# While WASD is held, pan owns global_position and zoom anchors on the viewport
	# center (zoom-only change, no position write), so the two never fight.
	if _keyboard_pan_direction().length_squared() > 0.0:
		_zoom_anchor_centered = true
	else:
		if _zoom_anchor_centered:
			# Re-anchor to the current pointer before resuming pointer-anchored zoom;
			# with zoom unchanged this frame the formula below yields no position jump.
			var pointer := get_viewport().get_mouse_position()
			_zoom_focus_world = screen_to_world(pointer)
			_zoom_focus_screen = pointer
			_zoom_anchor_centered = false
		global_position = _zoom_focus_world - (_zoom_focus_screen - _viewport_center()) / next_zoom
	_clamp_camera_position()


func _keyboard_pan_direction() -> Vector2:
	var direction := Vector2(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
	)
	return direction.normalized() if direction.length_squared() > 0.0 else Vector2.ZERO


func _build_map_rect() -> Rect2:
	return Rect2(map_origin, Vector2(cell_size * map_columns, cell_size * map_rows))


func _sanitize_settings() -> void:
	min_zoom = maxf(min_zoom, 0.01)
	max_zoom = maxf(max_zoom, min_zoom)
	zoom_step = maxf(zoom_step, 0.01)
	drag_speed = maxf(drag_speed, 0.0)
	cell_size = maxf(cell_size, 0.001)
	map_columns = maxi(map_columns, 1)
	map_rows = maxi(map_rows, 1)


func _viewport_center() -> Vector2:
	return get_viewport_rect().size * 0.5


func _clamp_camera_position() -> void:
	global_position = _bounded_position(global_position)


func _bounded_position(point: Vector2) -> Vector2:
	var zoom_scale := Vector2(maxf(zoom.x, 0.001), maxf(zoom.y, 0.001))
	var visible_size := get_viewport_rect().size / zoom_scale
	return Vector2(
		_clamp_axis(point.x, _map_rect.position.x, _map_rect.size.x, visible_size.x),
		_clamp_axis(point.y, _map_rect.position.y, _map_rect.size.y, visible_size.y)
	)


func _clamp_axis(value: float, map_start: float, map_size: float, visible_size: float) -> float:
	if map_size <= visible_size:
		return map_start + map_size * 0.5
	return clampf(value, map_start + visible_size * 0.5, map_start + map_size - visible_size * 0.5)


func _on_viewport_size_changed() -> void:
	_clamp_camera_position()
