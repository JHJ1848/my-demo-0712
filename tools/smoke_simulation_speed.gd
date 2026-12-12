extends SceneTree

const Main = preload("res://src/main.tscn")

class ReferenceClock extends Node:
	var elapsed := 0.0

	func _process(delta: float) -> void:
		elapsed += delta

var _reference := ReferenceClock.new()
var _failed := 0
var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(25.0, true, false, true).timeout.connect(func(): quit(2))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1980, 1080)
	root.add_child(_reference)
	var main := Main.instantiate()
	main.save_path = "user://simulation-speed-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	main.generation_seed = 9173
	root.add_child(main)
	current_scene = main
	var bar: Control = main.get_node("HUD/SimulationSpeedBar")
	var gather: CheckBox = bar.get_node("AutoGather")
	var music: AudioStreamPlayer = main.get_node("BackgroundMusic")
	var pitch := AudioServer.playback_speed_scale
	for viewport_size in [Vector2i(1980, 1080), Vector2i(1000, 720), Vector2i(800, 600), Vector2i(1280, 720), Vector2i(1024, 768)]:
		if viewport_size == Vector2i(1280, 720):
			root.content_scale_size = Vector2i(1980, 1080)
			root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
			root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		root.size = viewport_size
		for frame in 6:
			await process_frame
		var rect := bar.get_global_rect()
		print("TIME view=", viewport_size, " bar=", rect)
		_check(root.get_visible_rect().encloses(rect), "speed bar in viewport")
		var tray: Rect2 = main.hud.get_node("BottomPanel").get_global_rect()
		var hints: Control = main.hud.get_node("HintPanel")
		_check(rect.end.y <= tray.position.y and rect.position.x < root.get_visible_rect().size.x / 4
			and (not hints.visible or hints.get_global_rect().end.y <= rect.position.y), "speed between messages and tray at " + str(viewport_size))
		_check(gather.is_visible_in_tree() and gather.text == "自动采集" and gather.button_pressed
			and bar.get_node("Speed3").get_global_rect().end.x <= gather.get_global_rect().position.x, "checked gathering follows 3×")
		for path in ["TownProgress", "TitlePlaque", "TopResourceBoard", "Minimap", "SettingsEntry", "HintPanel"]:
			var sibling: Control = main.hud.get_node(path)
			_check(not sibling.visible or not rect.intersects(sibling.get_global_rect()), "clear of " + path)
		for button: Button in bar.get_children():
			_check(button.shortcut == null and rect.encloses(button.get_global_rect()), "buttons fit without shortcuts")
	_check(main._simulation_speed.rate == 1, "starts at normal speed")
	_click(gather)
	_check(not gather.button_pressed and not main.get_town_automation_state().auto_gather_enabled, "pointer disables automatic gathering")
	await _measure(main, 1)
	_click(bar.get_node("Speed2"))
	await _measure(main, 2)
	_click(bar.get_node("Pause"))
	await _measure(main, 0)
	_click(gather)
	_check(gather.button_pressed and main.get_town_automation_state().auto_gather_enabled and main._simulation_speed.rate == 0,
		"pointer enables gathering without resuming the simulation")
	_check(not paused and main.hud.can_process() and main.camera.can_process(), "local pause leaves HUD and camera active")
	_check(not main.building_layer.can_process() and bar.get_node("Pause").text == "继续", "building animation paused")
	_check(root.gui_get_focus_owner() == null, "mouse click does not retain space key")
	for down in [true, false]:
		var space := InputEventKey.new()
		space.keycode = KEY_SPACE
		space.pressed = down
		root.push_input(space, true)
	_check(main._simulation_speed.rate == 0, "space does not change speed")
	await _visit_settings(main, 0)
	_click(bar.get_node("Pause"))
	_check(main._simulation_speed.rate == 2, "continue returns to previous speed")
	_click(bar.get_node("Pause"))
	_click(bar.get_node("Speed3"))
	await _measure(main, 3)
	await _visit_settings(main, 3)
	_check(music.playing and not music.stream_paused and music.pitch_scale == 1.0 and AudioServer.playback_speed_scale == pitch, "live music and audio unchanged")
	_click(bar.get_node("Speed1"))
	await _measure(main, 1)
	_click(bar.get_node("Speed3"))
	await process_frame
	var saved := _economy_time(main)
	_check(main.save_game_slot(1).ok, "save at 3x")
	_click(bar.get_node("Pause"))
	main.hud.get_node("SettingsEntry").pressed.emit()
	var menu = main.hud.get_node("ShortcutMenuOverlay")
	menu.actions.get_node("Slots").pressed.emit()
	var slots = main.hud.get_node("SaveSlotsPanel")
	var load_button: Button = slots.find_child("Slot1", true, false).get_node("Load")
	_check(paused and slots.visible and not load_button.disabled, "slot is valid while paused")
	load_button.pressed.emit()
	_check(paused and slots._confirmation.visible, "load confirmation remains modal")
	slots._confirmation.confirmed.emit()
	await scene_changed
	main = current_scene
	_check(not paused and Engine.time_scale == 1.0 and main._simulation_speed.rate == 1, "load starts at 1x")
	_check(absf(_economy_time(main) - saved) < 0.001, "loaded production phase preserved")
	for frame in 4:
		await process_frame
	main.get_node("HUD/SimulationSpeedBar/Speed3").pressed.emit()
	main.hud.get_node("SettingsEntry").pressed.emit()
	main.hud.get_node("ShortcutMenuOverlay").actions.get_node("Restart").pressed.emit()
	await scene_changed
	main = current_scene
	_check(not paused and Engine.time_scale == 1.0 and main._simulation_speed.rate == 1, "restart clears speed")
	for frame in 4:
		await process_frame
	await _measure(main, 1)
	main.queue_free()
	_reference.queue_free()
	await create_timer(0.4, true, false, true).timeout
	print("TIME checks=", _checks, " failed=", _failed)
	quit(1 if _failed else 0)


func _measure(main: Node, rate: int) -> void:
	var before := _reference.elapsed
	var workers: float = main._worker_manager._elapsed
	var economy := _economy_time(main)
	await create_timer(0.39, true, false, true).timeout
	var real := _reference.elapsed - before
	var moved: float = main._worker_manager._elapsed - workers
	var production := _economy_time(main) - economy
	print("TIME rate=%d real=%.4f workers=%.4f production=%.4f" % [rate, real, moved, production])
	_check(main._simulation_speed.rate == rate and Engine.time_scale == 1.0, "local speed only")
	_check(real > 0 and absf(moved - real * rate) < 0.001, "worker time")
	_check(absf(production - real * rate) < 0.001, "production time")


func _economy_time(main: Node) -> float:
	return main._economy.get_tick_count() + 1.0 - main._economy._timer.time_left


func _visit_settings(main: Node, rate: int) -> void:
	var menu = main.hud.get_node("ShortcutMenuOverlay")
	var before: float = main._worker_manager._elapsed
	var economy := _economy_time(main)
	main.hud.get_node("SettingsEntry").pressed.emit()
	menu.actions.get_node("GameOptions").pressed.emit()
	await process_frame
	_check(paused and main.hud.get_node("GameOptionsPanel").visible, "nested options")
	main.hud.get_node("GameOptionsPanel").hide()
	await process_frame
	_check(paused and menu.visible and before == main._worker_manager._elapsed and economy == _economy_time(main), "nested pause owns time")
	menu.actions.get_node("Settings").pressed.emit()
	_check(not paused and main._simulation_speed.rate == rate, "previous rate restored")


func _click(button: Button) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)


func _check(ok: bool, description: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		push_error(description)
