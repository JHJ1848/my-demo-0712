extends SceneTree

const HudScene = preload("res://src/ui/main_hud.tscn")
const Options = preload("res://src/world/town_game_options.gd")
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var had_config := FileAccess.file_exists(Options.PATH)
	var original := FileAccess.get_file_as_bytes(Options.PATH) if had_config else PackedByteArray()
	Options.reset_defaults()
	root.gui_embed_subwindows = true
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640, 360)
	var hud = HudScene.instantiate()
	root.add_child(hud)
	for frame in 8:
		await process_frame
	var entry: Button = hud.get_node("SettingsEntry")
	var menu: Control = hud.get_node("ShortcutMenuOverlay")
	var game: Button = menu.find_child("GameOptions", true, false)
	var panel: Window = hud.get_node("GameOptionsPanel")
	var viewport := root.get_visible_rect()
	_expect(entry.is_visible_in_tree() and viewport.encloses(entry.get_global_rect()), "settings is reachable at 640 × 360")
	_expect(not hud.has_node("AutoGatherToggle") and not hud._layout_editor.get_registered_names().has("AutoGatherToggle"), "old auto-gather control is absent from HUD and F10 roots")
	entry.pressed.emit()
	await process_frame
	_expect(menu.visible and menu.get_global_rect().encloses(game.get_global_rect()) and viewport.encloses(menu.get_global_rect()), "all six menu actions fit the compact settings overlay")
	game.pressed.emit()
	for frame in 3:
		await process_frame
	_expect(panel.visible and panel.exclusive and Rect2i(Vector2i.ZERO, root.size).encloses(Rect2i(panel.position, panel.size)), "settings action opens a modal that fits its parent")
	var fields: Dictionary = panel._fields
	var specs := Options.get_definitions()
	_expect(fields.size() == specs.size() and not fields.has("demand_half_life_s"), "every live option is represented once")
	var groups := {}
	var checked_rows := true
	for spec: Dictionary in specs:
		var field: Control = fields[spec["key"]]
		var row := field.get_parent()
		var section := row.get_parent()
		groups[section.get_instance_id()] = true
		checked_rows = checked_rows and section.get_child(0).text == spec["group"]
		if field is SpinBox:
			checked_rows = checked_rows and is_equal_approx(field.value, spec["default"]) and is_equal_approx(field.min_value, spec["min"]) and is_equal_approx(field.max_value, spec["max"]) and is_equal_approx(field.step, spec["step"])
			checked_rows = checked_rows and not field.get_line_edit().accessibility_name.is_empty()
		if str(spec["key"]).begins_with("resource_priority_"):
			checked_rows = checked_rows and row.get_child(0) is TextureRect and row.get_child(0).texture != null
	_expect(checked_rows and groups.size() >= 5, "group captions, ranges, units, icons and committed values come from shared definitions")
	var scroll: ScrollContainer = panel._scroll
	var last: SpinBox = fields[specs[-1]["key"]]
	scroll.ensure_control_visible(last)
	await process_frame
	var reset: Button = panel.find_child("ResetDefaults", true, false)
	_expect(scroll.scroll_vertical > 0 and scroll.get_global_rect().encloses(last.get_global_rect()) and reset.get_global_rect().end.y <= panel.size.y, "last option scrolls fully into view while reset remains visible")
	_expect(last.get_global_rect().end.x + 4 <= scroll.get_v_scroll_bar().get_global_rect().position.x, "scroll track leaves the numeric step buttons unobstructed")
	var radius: SpinBox = fields["grid_radius"]
	radius.value = 17
	var refresh: OptionButton = fields["scarcity_refresh_s"]
	_expect(refresh.item_count == 2 and refresh.get_item_id(0) == 1 and refresh.get_item_id(1) == 5, "scarcity refresh allows only one or five seconds")
	refresh.select(1)
	refresh.item_selected.emit(1)
	var persisted := ConfigFile.new()
	_expect(persisted.load(Options.PATH) == OK and persisted.get_value("game", "grid_radius") == 17 and persisted.get_value("game", "scarcity_refresh_s") == 5, "edits are written to the persistent game configuration")
	fields["demand_weight_5s"].value = 0
	fields["demand_weight_10s"].value = 0
	fields["demand_weight_30s"].value = 0
	_expect(fields["demand_weight_30s"].value == Options.get_value("demand_weight_30s") and fields["demand_weight_30s"].value > 0, "rejected all-zero weights display the actual committed value")
	radius.get_line_edit().grab_focus()
	radius.get_line_edit().text = "18"
	panel.find_child("Close", true, false).pressed.emit()
	game.pressed.emit()
	_expect(panel.visible and radius.value == 18 and refresh.get_selected_id() == 5, "closing commits the active text field and reopening retains it")
	root.size = Vector2i(360, 300)
	for frame in 4:
		await process_frame
	_expect(panel.size.x <= 360 and panel.size.y <= 300 and reset.get_global_rect().end.y <= panel.size.y, "open options remain usable after a narrow-window resize")
	reset.pressed.emit()
	_expect(radius.value == 10 and refresh.get_selected_id() == 1 and fields["demand_weight_30s"].value == 30, "reset restores displayed defaults across groups")
	var disk := ConfigFile.new()
	_expect(disk.load(Options.PATH) == OK and not disk.has_section_key("game", "grid_radius"), "reset removes persisted overrides")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	await process_frame
	_expect(not panel.visible and menu.visible, "Escape returns from game options to settings")
	# Production scales a 1980 × 1080 canvas into the physical desktop window.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size = Vector2i(1980, 1080)
	root.size = Vector2i(640, 360)
	for frame in 4:
		await process_frame
	var entry_pixels := root.get_final_transform() * entry.get_global_rect()
	var board: Control = hud.get_node("TopResourceBoard")
	_expect(entry_pixels.size.x >= 44 and not entry_pixels.intersects(root.get_final_transform() * board.get_global_rect()), "stretched desktop canvas keeps a touch-sized settings entry clear of stock")
	game.pressed.emit()
	await process_frame
	var physical_panel := panel.get_screen_transform() * panel.get_visible_rect()
	_expect(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(physical_panel) and panel.get_screen_transform().get_scale().x > 0.95, "embedded options fit a physical 640 × 360 window with readable text")
	panel.find_child("Close", true, false).pressed.emit()
	print("%d options in %d groups" % [specs.size(), groups.size()])
	hud.queue_free()
	await process_frame
	if had_config:
		FileAccess.open(Options.PATH, FileAccess.WRITE).store_buffer(original)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
	print("smoke_game_options: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)
