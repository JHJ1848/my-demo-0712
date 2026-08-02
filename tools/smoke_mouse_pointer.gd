extends SceneTree

const MousePointerManagerClass = preload("res://src/ui/mouse_pointer_manager.gd")

var _failures := 0


func _initialize() -> void:
	_run_checks()


func _run_checks() -> void:
	# 1. 验证初始化与 0.7x 物理尺寸
	MousePointerManagerClass.setup_custom_cursors()
	var default_tex := MousePointerManagerClass.get_scaled_default_texture()
	var grab_tex := MousePointerManagerClass.get_scaled_grab_texture()
	
	var raw_default := load("res://assets/ui/cursor_default.png") as Texture2D
	var raw_grab := load("res://assets/ui/cursor_grab.png") as Texture2D
	
	var expected_default_w := int(roundf(raw_default.get_width() * 0.7))
	var expected_default_h := int(roundf(raw_default.get_height() * 0.7))
	var expected_grab_w := int(roundf(raw_grab.get_width() * 0.7))
	var expected_grab_h := int(roundf(raw_grab.get_height() * 0.7))
	
	_expect(default_tex.get_width() == expected_default_w and default_tex.get_height() == expected_default_h,
		"默认指针缩放为 0.7 倍率 (%dx%d)" % [expected_default_w, expected_default_h])
	_expect(grab_tex.get_width() == expected_grab_w and grab_tex.get_height() == expected_grab_h,
		"拖拽指针缩放为 0.7 倍率 (%dx%d)" % [expected_grab_w, expected_grab_h])
	
	# 2. 验证指针热点设置
	var grab_hotspot := MousePointerManagerClass.get_grab_hotspot()
	var default_hotspot := MousePointerManagerClass.get_default_hotspot()
	_expect(default_hotspot == Vector2(5, 1),
		"默认/点击指针热点保持顶点 (5, 1)")
	_expect(grab_hotspot == Vector2(14, 14),
		"拖拽指针热点在 0.7 缩放基础上平滑偏置为 (14, 14)")
	
	# 3. 验证点击与状态切换
	var press_event := InputEventMouseButton.new()
	press_event.button_index = MOUSE_BUTTON_LEFT
	press_event.pressed = true
	MousePointerManagerClass.handle_mouse_button_event(press_event)
	
	var release_event := InputEventMouseButton.new()
	release_event.button_index = MOUSE_BUTTON_LEFT
	release_event.pressed = false
	MousePointerManagerClass.handle_mouse_button_event(release_event)
	
	MousePointerManagerClass.set_drag_active(true)
	MousePointerManagerClass.set_drag_active(false)
	MousePointerManagerClass.reset_to_default()
	
	_finish()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_mouse_pointer: all checks passed")
		quit(0)
	else:
		printerr("smoke_mouse_pointer: %d check(s) failed" % _failures)
		quit(1)
