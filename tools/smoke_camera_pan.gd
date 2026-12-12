extends SceneTree

const Camera = preload("res://src/camera/camera_controller.gd")
const Options = preload("res://src/world/town_game_options.gd")
const Fixture = preload("res://tools/smoke_ui_layout.gd")
const SimulationSpeed = preload("res://src/world/simulation_speed.gd")
const CENTER := Vector2(5000, 5000)
const START := Vector2(200, 160)
var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var path := Fixture.create_fixture_user_dir()
	if path.is_empty():
		quit(1)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(800, 600)
	var host := Node.new()
	root.add_child(host)
	var camera := Camera.new()
	host.add_child(camera)
	camera.configure_grid(Vector2.ZERO, 100.0, 100, 100)
	camera.focus_world_position(CENTER)
	camera.set_process(false)
	var hud := CanvasLayer.new()
	hud.name = "HUD"
	host.add_child(hud)
	var editor := RuntimeUILayoutEditor.new()
	editor.name = "UiLayoutEditor"
	hud.add_child(editor)
	var button := Button.new()
	button.position = START + Vector2(90, -20)
	button.size = Vector2(110, 40)
	hud.add_child(button)
	await process_frame
	_button(MOUSE_BUTTON_LEFT, true)
	_move(40)
	_button(MOUSE_BUTTON_LEFT, false)
	_expect(camera.global_position == CENTER and not camera.is_dragging(), "ordinary left press needs Main authorization")
	camera.begin_empty_pan(START)
	_move(4)
	_expect(not camera.is_dragging() and camera.global_position == CENTER, "jitter remains a click")
	_button(MOUSE_BUTTON_LEFT, false)
	_move(20)
	_expect(not camera.is_dragging(), "short release disarms the pending gesture")
	camera.begin_empty_pan(START)
	_move(100)
	camera._process(0.016)
	var smooth_distance := CENTER.x - camera.global_position.x
	_expect(camera.is_dragging() and smooth_distance > 0 and smooth_distance < 100, "smooth drag approaches pointer")
	_button(MOUSE_BUTTON_LEFT, false, START + Vector2(100, 0))
	for frame in 36:
		camera._process(0.016)
	_expect(not camera.is_dragging() and absf(camera.position.x - 4900) < 0.01, "release over HUD settles exactly once")
	Options.set_value("camera_smoothing_speed", 200, false)
	camera.focus_world_position(CENTER)
	camera.begin_empty_pan(START)
	_move(100)
	camera._process(0.016)
	_expect(CENTER.x - camera.position.x > smooth_distance, "a higher smoothing speed responds faster")
	camera.focus_world_position(Vector2(400, 5000))
	camera.begin_empty_pan(START)
	_move(100)
	camera._process(0.016)
	_move(80)
	camera._process(0.016)
	_expect(camera.position.x > 400, "reversing from the left edge has no accumulated overshoot")
	camera.set_input_blocked(true)
	var locked := camera.position
	_move(150)
	camera.begin_empty_pan(START)
	_key(KEY_D, true)
	camera._process(0.1)
	_expect(not camera.is_dragging() and camera.position == locked, "blocking cancels drag, residual motion and held keys")
	_key(KEY_D, false)
	camera.set_input_blocked(false)
	Options.set_value("camera_smoothing", 0, false)
	Options.set_value("camera_mouse_sensitivity", 150, false)
	Options.set_value("camera_wasd_sensitivity", 50, false)
	camera.set_zoom_level(2)
	camera.focus_world_position(CENTER)
	camera.begin_empty_pan(START)
	_move(40)
	_button(MOUSE_BUTTON_LEFT, false)
	camera._process(0.1)
	_expect(camera.position == CENTER - Vector2(30, 0), "direct drag respects zoom and mouse sensitivity without glide")
	camera.focus_world_position(CENTER)
	_button(MOUSE_BUTTON_MIDDLE, true)
	_move(40, MOUSE_BUTTON_MASK_MIDDLE)
	_button(MOUSE_BUTTON_MIDDLE, false)
	_expect(camera.position == CENTER - Vector2(30, 0), "middle drag shares mouse sensitivity")
	_key(KEY_HOME, true)
	_key(KEY_HOME, false)
	_expect(camera.position == CENTER, "Home returns to the map center")
	_key(KEY_D, true)
	camera._process(0.1)
	_key(KEY_D, false)
	var distance := camera.position.x - CENTER.x
	camera._process(0.1)
	_expect(absf(distance - 25.1125) < 0.01 and camera.position.x == CENTER.x + distance, "WASD gain, zoom and original hold ramp are independent of mouse gain")
	var economy := SimulationSpeed.Economy.new()
	var workers := SimulationSpeed.Workers.new()
	var buildings := Node.new()
	host.add_child(economy)
	host.add_child(workers)
	host.add_child(buildings)
	var clock := SimulationSpeed.new(economy, workers, buildings)
	host.add_child(clock)
	for rate in [0, 1, 2, 3]:
		clock.select(rate)
		camera.focus_world_position(CENTER)
		_key(KEY_D, true)
		camera._process(0.1)
		_key(KEY_D, false)
		camera._process(0.1)
		_expect(clock.rate == rate and camera.can_process() and Engine.time_scale == 1
			and absf(camera.position.x - CENTER.x - distance) < 0.01, "unchanged WASD travel at simulation rate %d" % rate)
	camera.begin_empty_pan(START)
	_move(40)
	_key(KEY_F10, true)
	_key(KEY_F10, false)
	locked = camera.position
	_key(KEY_D, true)
	camera._process(0.1)
	_key(KEY_D, false)
	_expect(editor.is_editing_mode() and not camera.is_dragging() and camera.position == locked, "F10 takes ownership from active drag and WASD")
	editor.set_editing_mode(false)
	camera.begin_empty_pan(START)
	_move(40)
	paused = true
	paused = false
	_expect(not camera.is_dragging(), "settings pause clears gesture")
	camera.begin_empty_pan(START)
	camera.cancel_empty_pan()
	locked = camera.position
	_move(40)
	_expect(not camera.is_dragging() and camera.position == locked, "explicit cancel disarms pending gesture")
	_expect(Fixture.close_fixture(host, path), "private fixture removed")
	print("smoke_camera_pan: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _button(index: MouseButton, down: bool, point := START) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.position = point
	event.pressed = down
	root.push_input(event, true)


func _move(dx: float, mask := MOUSE_BUTTON_MASK_LEFT) -> void:
	var event := InputEventMouseMotion.new()
	event.position = START + Vector2(dx, 0)
	event.button_mask = mask
	root.push_input(event, true)


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
