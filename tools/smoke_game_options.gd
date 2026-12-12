extends SceneTree

## Exercise the real HUD and embedded options window in a disposable user directory.
const HudScene = preload("res://src/ui/main_hud.tscn")
const Options = preload("res://src/world/town_game_options.gd")
const Music = preload("res://src/audio/background_music.gd")
const Fixture = preload("res://tools/smoke_ui_layout.gd")
# Keep the expected text independent of the panel's unit metadata.
const VALUE_SUFFIX := {
	"master_volume": "%", "coverage_band_ratio": " 倍",
	"camera_smoothing_speed": "%", "camera_mouse_sensitivity": "%", "camera_wasd_sensitivity": "%",
	"scarcity_refresh_s": " 秒", "demand_horizon_s": " 秒", "wait_half_s": " 秒",
	"distance_half_cells": " 格", "run_entry_cells": " 格", "grid_radius": " 格",
	"gather_rate": " 件/秒", "grid_major_width": " 像素",
}
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var path := Fixture.create_fixture_user_dir()
	if path.is_empty():
		quit(1)
		return
	var host := Node.new()
	root.add_child(host)
	var completed = await _check_options(host)
	paused = false
	if completed != true:
		_expect(false, "options checks interrupted")
	_expect(Fixture.close_fixture(host, path), "private settings directory cleaned")
	print("smoke_game_options: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_options(host: Node) -> bool:
	Options.reset_defaults()
	root.gui_embed_subwindows = true
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640, 360)
	var music := Music.new()
	music.name = "BackgroundMusic"
	music.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(music)
	music.set_music_volume(0.37)
	var track := music.get_music_state()
	var hud = HudScene.instantiate()
	host.add_child(hud)
	for frame in 8:
		await process_frame
	var entry: Button = hud.get_node("SettingsEntry")
	var menu: Control = hud.get_node("ShortcutMenuOverlay")
	var game: Button = menu.find_child("GameOptions", true, false)
	var close_menu: Button = menu.find_child("Settings", true, false)
	var panel: Window = hud.get_node("GameOptionsPanel")
	var viewport := root.get_visible_rect()
	_expect(entry.is_visible_in_tree() and viewport.encloses(entry.get_global_rect()), "settings is reachable at 640 × 360")
	_expect(not hud.has_node("AutoGatherToggle") and not hud._layout_editor.get_registered_names().has("AutoGatherToggle"), "old auto-gather control is absent from HUD and F10 roots")
	_click(entry)
	for frame in 3:
		await process_frame
	_check_menu(menu)
	_expect(paused and not host.can_process() and game.can_process(), "settings pauses the game while dialog buttons remain active")
	_check_dimmer(hud, menu)
	_click(game)
	for frame in 3:
		await process_frame
	_expect(panel.visible and panel.exclusive and paused and panel.can_process() and not menu.visible
		and hud.get_node("SettingsBackdrop").visible, "game options replaces menu above the same paused, darkened game")
	_expect(Rect2i(Vector2i.ZERO, root.size).encloses(Rect2i(panel.position, panel.size))
		and (panel.position + panel.size / 2).distance_to(root.size / 2) <= 2, "options centered and inside compact viewport")
	var fields: Dictionary = panel._fields
	var specs := Options.get_definitions()
	_expect(fields.size() == specs.size() and not fields.has("demand_half_life_s"), "every live option is represented once")
	var groups := {}
	for spec: Dictionary in specs:
		if spec.key == "camera_smoothing":
			var toggle := fields[spec.key] as Button
			_expect(toggle != null and toggle.toggle_mode and toggle.button_pressed and toggle.text == "已开启"
				and toggle.accessibility_name == "平滑移动", "camera smoothing uses an accessible toggle, enabled by default")
			continue
		var field := fields.get(spec.key) as HSlider
		_expect(field != null, "%s uses an HSlider" % spec.key)
		if field == null:
			return false
		var row := field.get_parent()
		var section := row.get_parent()
		groups[section.get_instance_id()] = true
		var labels := row.find_children("*", "Label", true, false)
		_expect(labels.size() == 2 and labels[0].text == str(spec.label).trim_suffix("（秒）")
			and labels[1].name == &"CurrentValue", "%s shows only its caption and current value" % spec.key)
		_expect(section.get_child(0).text == spec.group and not field.accessibility_name.is_empty()
			and is_equal_approx(field.value, spec.default) and is_equal_approx(field.min_value, spec.min)
			and is_equal_approx(field.max_value, spec.max) and is_equal_approx(field.step, spec.step)
			and _value_shown(field, spec.default), "%s group, range, step and current value" % spec.key)
		if str(spec.key).begins_with("resource_priority_"):
			_expect(row.get_child(0) is TextureRect and row.get_child(0).texture != null, "%s has its resource icon" % spec.key)
	_expect(groups.size() >= 5 and panel.find_children("*", "LineEdit", true, false).is_empty(), "grouped slider controls replace numeric text entry")
	var scroll: ScrollContainer = panel._scroll
	var last: HSlider = fields[specs[-1].key]
	scroll.ensure_control_visible(last)
	await process_frame
	var reset: Button = panel.find_child("ResetDefaults", true, false)
	_expect(scroll.scroll_vertical > 0 and scroll.get_global_rect().encloses(last.get_global_rect()) and reset.get_global_rect().end.y <= panel.size.y, "last option scrolls fully into view while reset remains visible")
	_expect(last.get_parent().get_node("CurrentValue").get_global_rect().end.x + 4 <= scroll.get_v_scroll_bar().get_global_rect().position.x, "scroll track leaves the slider and readout unobstructed")
	var volume: HSlider = fields.master_volume
	var smoothing: Button = fields.camera_smoothing
	var simulation_revision := Options.revision
	fields.camera_smoothing_speed.value = 150
	fields.camera_mouse_sensitivity.value = 75
	fields.camera_wasd_sensitivity.value = 125
	smoothing.button_pressed = false
	_expect(smoothing.text == "已关闭" and not fields.camera_smoothing_speed.editable
		and fields.camera_mouse_sensitivity.editable and fields.camera_wasd_sensitivity.editable
		and Options.revision == simulation_revision, "toggle gates smoothing speed only without re-dispatching workers")
	var master := AudioServer.get_bus_index("Master")
	_expect(volume.min_value == 0 and volume.max_value == 100 and volume.step == 1 and volume.value == 100
		and _master_is(master, 1.0), "master defaults to 100 percent over the full 0–100 range")
	volume.value = 0
	_expect(AudioServer.is_bus_mute(master) and _value_shown(volume, 0) and music.get_music_state() == track, "zero mutes Master and preserves independent playback")
	volume.value = 42
	_expect(_master_is(master, 0.42) and _value_shown(volume, 42) and music.get_music_state() == track, "master gain changes without changing the track, pause state or music gain")
	var radius: HSlider = fields.grid_radius
	radius.value = 17
	fields.grid_fade_power.value = 1.25
	fields.grid_major_width.value = 2.75
	_expect(_value_shown(fields.grid_fade_power, 1.25) and _value_shown(fields.grid_major_width, 2.75),
		"quarter steps preserve precision with and without a unit")
	var refresh: HSlider = fields.scarcity_refresh_s
	_expect(refresh.min_value == 1 and refresh.max_value == 5 and refresh.step == 4
		and refresh.accessibility_name.contains("1 或 5 秒"), "refresh slider offers exactly two choices")
	for seconds in [1, 2, 3, 4, 5]:
		refresh.value = seconds
		_expect(refresh.value in [1.0, 5.0] and refresh.value == Options.get_value("scarcity_refresh_s")
			and _value_shown(refresh, refresh.value), "only 1 or 5 seconds is displayed and committed for %d" % seconds)
	refresh.drag_ended.emit(true)
	var persisted := ConfigFile.new()
	_expect(persisted.load(Options.PATH) == OK and persisted.get_value("game", "grid_radius") == 17
		and persisted.get_value("game", "scarcity_refresh_s") == 5 and persisted.get_value("game", "master_volume") == 42, "drag release flushes settings to disk")
	_expect(persisted.get_value("game", "camera_smoothing") == 0 and persisted.get_value("game", "camera_smoothing_speed") == 150
		and persisted.get_value("game", "camera_mouse_sensitivity") == 75 and persisted.get_value("game", "camera_wasd_sensitivity") == 125,
		"camera options persist together with game settings")
	fields.demand_weight_5s.value = 0
	fields.demand_weight_10s.value = 0
	fields.demand_weight_30s.value = 0
	_expect(fields.demand_weight_30s.value == Options.get_value("demand_weight_30s") and fields.demand_weight_30s.value > 0
		and _value_shown(fields.demand_weight_30s, fields.demand_weight_30s.value), "rejected all-zero weights display the accepted value")
	radius.value = 18
	panel.find_child("Close", true, false).pressed.emit()
	await process_frame
	_expect(menu.visible and paused and persisted.load(Options.PATH) == OK and persisted.get_value("game", "grid_radius") == 18, "close commits the pending slider edit and returns to paused settings")
	_click(game)
	await process_frame
	_expect(panel.visible and radius.value == 18 and refresh.value == 5 and volume.value == 42, "reopening retains committed values")
	_expect(not smoothing.button_pressed and _value_shown(fields.camera_smoothing_speed, 150)
		and _value_shown(fields.camera_mouse_sensitivity, 75) and _value_shown(fields.camera_wasd_sensitivity, 125), "camera options survive reopening")
	root.size = Vector2i(360, 300)
	for frame in 4:
		await process_frame
	_expect(panel.size.x <= 360 and panel.size.y <= 300 and reset.get_global_rect().end.y <= panel.size.y, "open options remain usable after a narrow-window resize")
	for key in ["camera_smoothing", "camera_smoothing_speed", "camera_mouse_sensitivity", "camera_wasd_sensitivity"]:
		var camera_field: Control = fields[key]
		scroll.ensure_control_visible(camera_field)
		await process_frame
		_expect(scroll.get_global_rect().encloses(camera_field.get_global_rect())
			and camera_field.get_parent().get_global_rect().end.x <= scroll.get_v_scroll_bar().get_global_rect().position.x,
			"%s stays within the narrow settings window" % key)
	reset.pressed.emit()
	for spec: Dictionary in specs:
		if spec.key == "camera_smoothing":
			_expect(smoothing.button_pressed and fields.camera_smoothing_speed.editable, "reset re-enables camera smoothing")
			continue
		_expect(is_equal_approx(fields[spec.key].value, spec.default) and _value_shown(fields[spec.key], spec.default), "reset restores %s" % spec.key)
	_expect(_master_is(master, 1.0) and music.get_music_state() == track, "reset restores Master while preserving music state")
	var disk := ConfigFile.new()
	_expect(disk.load(Options.PATH) == OK and not disk.has_section("game"), "reset removes persisted overrides")
	_escape()
	await process_frame
	_expect(not panel.visible and menu.visible and paused, "Escape returns to paused settings")
	# Production scales a 1980 × 1080 canvas into the physical desktop window.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size = Vector2i(1980, 1080)
	root.size = Vector2i(640, 360)
	for frame in 4:
		await process_frame
	var entry_pixels := root.get_final_transform() * entry.get_global_rect()
	var board: Control = hud.get_node("TopResourceBoard")
	_expect(entry_pixels.size.x >= 44 and not entry_pixels.intersects(root.get_final_transform() * board.get_global_rect()), "stretched desktop canvas keeps a touch-sized settings entry clear of stock")
	_check_menu(menu)
	_click(game)
	await process_frame
	for pixels in [Vector2i(640, 360), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(3840, 2160), Vector2i(1280, 720)]:
		root.size = pixels
		for frame in 3:
			await process_frame
		var content := panel.get_child(0) as Control
		var physical_panel := panel.get_screen_transform() * panel.get_visible_rect()
		var text_scale := (panel.get_screen_transform() * content.get_global_transform()).get_scale().x
		_expect(panel.visible and Rect2(Vector2.ZERO, Vector2(root.size)).encloses(physical_panel)
			and physical_panel.get_center().distance_to(Vector2(pixels) * 0.5) <= 2 and text_scale > 0.95, "embedded options centered with readable text at %s" % pixels)
		_expect(content.get_global_rect().is_equal_approx(panel.get_visible_rect()), "content covers the complete window at %s" % pixels)
	panel.find_child("Close", true, false).pressed.emit()
	await process_frame
	_click(close_menu)
	await process_frame
	_expect(not menu.visible and not paused and host.can_process(), "close restores running simulation")
	paused = true
	_click(entry)
	await process_frame
	_expect(menu.visible and paused, "settings also opens from an already paused game")
	_click(close_menu)
	await process_frame
	_expect(not menu.visible and paused and not hud.get_node("SettingsBackdrop").visible, "close removes the backdrop and preserves an existing pause")
	music.stop()
	await create_timer(0.10, true, false, true).timeout
	return true


func _check_menu(menu: Control) -> void:
	var box := menu.get_global_rect()
	var view := root.get_visible_rect()
	_expect(menu.is_visible_in_tree() and view.encloses(box) and box.get_center().distance_to(view.get_center()) <= 2, "settings menu centered inside viewport")
	var buttons := menu.find_children("*", "Button", true, false)
	_expect(buttons.size() == 6, "exactly six menu actions")
	for name in ["Shop", "Technology", "Restart", "Slots", "GameOptions", "Settings"]:
		var button := menu.find_child(name, true, false) as Button
		_expect(button != null and button.is_visible_in_tree() and not button.disabled and button.get_global_rect().has_area()
			and box.encloses(button.get_global_rect()) and button.can_process()
			and _hover(button.get_global_rect().get_center()) == button, "reachable action %s" % name)


func _check_dimmer(hud: CanvasLayer, menu: Control) -> void:
	var view := root.get_visible_rect()
	var blocker := _hover(Vector2(2, 2))
	_expect(blocker is ColorRect and hud.is_ancestor_of(blocker) and not menu.is_ancestor_of(blocker)
		and blocker.mouse_filter == Control.MOUSE_FILTER_STOP and blocker.get_global_rect().encloses(view)
		and blocker.color.get_luminance() < 0.5 and blocker.color.a > 0 and blocker.color.a < 1, "dark full-screen backdrop intercepts input outside the menu")


func _hover(point: Vector2) -> Control:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	return root.gui_get_hovered_control()


func _click(button: Button) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_rect().get_center()
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _master_is(bus: int, gain: float) -> bool:
	return not AudioServer.is_bus_mute(bus) and is_equal_approx(AudioServer.get_bus_volume_linear(bus), gain)


func _value_shown(slider: HSlider, expected: float) -> bool:
	var label := slider.get_parent().get_node("CurrentValue") as Label
	var suffix: String = VALUE_SUFFIX.get(str(slider.get_parent().name), "")
	return label.text == String.num(expected).trim_suffix(".0") + suffix and is_equal_approx(slider.value, expected)


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)
