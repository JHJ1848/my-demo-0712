class_name MousePointerManager
extends RefCounted

## 统一指针缩放倍率与热点管理。
const POINTER_SCALE_FACTOR := 0.7

const RAW_DEFAULT_TEXTURE := preload("res://assets/ui/cursor_default.png")
const RAW_CLICK_TEXTURE := preload("res://assets/ui/cursor_click.png")
const RAW_GRAB_TEXTURE := preload("res://assets/ui/cursor_grab.png")

static var _scaled_default_texture: ImageTexture
static var _scaled_click_texture: ImageTexture
static var _scaled_grab_texture: ImageTexture

static var _default_hotspot := Vector2.ZERO
static var _click_hotspot := Vector2.ZERO
static var _grab_hotspot := Vector2.ZERO

static var _is_initialized := false
static var _is_left_pressed := false


static func setup_custom_cursors() -> void:
	if _is_initialized:
		_apply_current_cursors()
		return

	_scaled_default_texture = _scale_texture(RAW_DEFAULT_TEXTURE)
	_scaled_click_texture = _scale_texture(RAW_CLICK_TEXTURE)
	_scaled_grab_texture = _scale_texture(RAW_GRAB_TEXTURE)
	
	# 默认指针与点击指针热点：按 0.7 比例计算顶点 (原 Vector2(7, 2)) -> (5, 1)
	_default_hotspot = Vector2(roundf(7.0 * POINTER_SCALE_FACTOR), roundf(2.0 * POINTER_SCALE_FACTOR))
	_click_hotspot = _default_hotspot
	
	# 拖拽指针热点：在 0.7 缩放中心基础上向右下偏移渲染贴图，原点根据需要向右下移动。
	# 原为 (29, 30)，缩放后约为 (20, 21)，要求以右下角为中心，所以设为 (14, 14)
	_grab_hotspot = Vector2(14.0, 14.0)
	
	# 首页、加载页和小镇共用光标，只在根窗口退出时释放，避免晚于渲染服务销毁。
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.tree_exiting.connect(_release_custom_cursors, CONNECT_ONE_SHOT)
	_is_initialized = true
	_apply_current_cursors()


static func _release_custom_cursors() -> void:
	for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND, Input.CURSOR_DRAG, Input.CURSOR_CAN_DROP, Input.CURSOR_MOVE]:
		Input.set_custom_mouse_cursor(null, shape)
	_scaled_default_texture = null
	_scaled_click_texture = null
	_scaled_grab_texture = null
	_is_initialized = false
	_is_left_pressed = false


static func _scale_texture(raw: Texture2D) -> ImageTexture:
	var image := raw.get_image()
	var new_width := int(roundf(image.get_width() * POINTER_SCALE_FACTOR))
	var new_height := int(roundf(image.get_height() * POINTER_SCALE_FACTOR))
	image.resize(new_width, new_height, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)


static func _apply_current_cursors() -> void:
	var current_pointer := _scaled_click_texture if _is_left_pressed else _scaled_default_texture
	Input.set_custom_mouse_cursor(current_pointer, Input.CURSOR_ARROW, _default_hotspot)
	
	# 悬浮态（手型）始终保持点击贴图，不论是否按下
	Input.set_custom_mouse_cursor(_scaled_click_texture, Input.CURSOR_POINTING_HAND, _click_hotspot)
	
	Input.set_custom_mouse_cursor(_scaled_grab_texture, Input.CURSOR_DRAG, _grab_hotspot)
	Input.set_custom_mouse_cursor(_scaled_grab_texture, Input.CURSOR_CAN_DROP, _grab_hotspot)
	Input.set_custom_mouse_cursor(_scaled_grab_texture, Input.CURSOR_MOVE, _grab_hotspot)


static func handle_mouse_button_event(event: InputEvent, is_dragging_active: bool = false) -> void:
	if not _is_initialized:
		setup_custom_cursors()
		
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			var pressed := mouse_event.pressed
			if _is_left_pressed != pressed:
				_is_left_pressed = pressed
				_apply_current_cursors()


static func set_cursor_shape(shape: Input.CursorShape) -> void:
	if not _is_initialized:
		setup_custom_cursors()
	Input.set_default_cursor_shape(shape)


static func set_drag_active(active: bool) -> void:
	if active:
		set_cursor_shape(Input.CURSOR_DRAG)
	else:
		set_cursor_shape(Input.CURSOR_ARROW)


static func reset_to_default() -> void:
	_is_left_pressed = false
	if _is_initialized:
		_apply_current_cursors()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


static func get_pointer_scale() -> float:
	return POINTER_SCALE_FACTOR


static func get_grab_hotspot() -> Vector2:
	return _grab_hotspot


static func get_default_hotspot() -> Vector2:
	return _default_hotspot


## Native cursor dimensions are in screen pixels, independent of the HUD stretch.
static func get_cursor_rect(viewport: Viewport) -> Rect2:
	var mouse_position := viewport.get_mouse_position()
	if not _is_initialized:
		return Rect2(mouse_position, Vector2.ZERO)
	var texture: ImageTexture
	var hotspot: Vector2
	match Input.get_current_cursor_shape():
		Input.CURSOR_ARROW:
			texture = _scaled_click_texture if _is_left_pressed else _scaled_default_texture
			hotspot = _default_hotspot
		Input.CURSOR_POINTING_HAND:
			texture = _scaled_click_texture
			hotspot = _click_hotspot
		Input.CURSOR_DRAG, Input.CURSOR_CAN_DROP, Input.CURSOR_MOVE:
			texture = _scaled_grab_texture
			hotspot = _grab_hotspot
		_:
			return Rect2(mouse_position, Vector2.ZERO)
	var viewport_to_screen := viewport.get_screen_transform()
	var screen_rect := Rect2(viewport_to_screen * mouse_position - hotspot, texture.get_size())
	return viewport_to_screen.affine_inverse() * screen_rect


static func get_scaled_default_texture() -> ImageTexture:
	if not _is_initialized:
		setup_custom_cursors()
	return _scaled_default_texture


static func get_scaled_grab_texture() -> ImageTexture:
	if not _is_initialized:
		setup_custom_cursors()
	return _scaled_grab_texture
