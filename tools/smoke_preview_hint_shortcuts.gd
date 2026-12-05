extends SceneTree

## Preview-mode contract: the build readout follows the visible sprite top; H mirrors the planned entrance; Q cancels.
const MainScene := preload("res://src/main.tscn")
const HINT_GAP := 12.0

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	node_added.connect(preload("res://tools/smoke_game_save.gd").silence_fixture_music)
	root.size = Vector2i(1980, 1080)
	root.content_scale_size = root.size
	var main := MainScene.instantiate()
	root.add_child(main)
	for _frame in 12:
		await process_frame

	main._select_building(0)
	await process_frame
	_expect(main.get("_preview_enabled"), "selecting a card enters build preview")
	var footprint: Vector2i = main._building_definitions[main.get("_selected_index")]["size"]
	var preview_origin: Vector2i = main._placement_origin_for_screen(Vector2(990.0, 680.0), footprint)
	main.grid.set_preview(preview_origin, footprint, true)
	var preview := main.get_node("World/PlacementPreview") as Sprite2D
	preview.position = main._building_visible_bottom_anchor(preview.texture, preview_origin, footprint, preview.scale)
	_expect(main.has_method("_preview_visible_top_screen_position"), "preview exposes its visible top in screen space")
	_expect(main.has_method("_refresh_preview_construction_info"), "preview refresh owns construction hint anchoring")
	if main.has_method("_refresh_preview_construction_info"):
		main._refresh_preview_construction_info()
		_assert_hint_above_preview(main, "hint is positioned above the preview")
		var camera := main.get_node("Camera2D") as Camera2D
		camera.global_position += Vector2(48.0, 24.0)
		main._refresh_preview_construction_info()
		_assert_hint_above_preview(main, "hint follows the preview after camera pan")

	var footprint_before: Vector2i = main._building_definitions[main.get("_selected_index")]["size"]
	var mirror := _key(KEY_H)
	main._unhandled_input(mirror)
	_expect(preview.flip_h, "H mirrors the preview visual")
	_expect(main._building_definitions[main.get("_selected_index")]["size"] == footprint_before, "H leaves the build footprint unchanged")
	_expect(main.grid.get_preview_size() == footprint_before, "H leaves placement validation footprint unchanged")

	main._unhandled_input(_key(KEY_Q))
	_expect(not main.get("_preview_enabled") and not preview.visible, "Q clears preview and returns to browse mode")
	var construction_info := main.get_node("HUD/ConstructionInfo") as Control
	_expect(not construction_info.visible, "Q clears the construction hint")
	main.free()
	_finish()


func _assert_hint_above_preview(main, message: String) -> void:
	var construction_info := main.get_node("HUD/ConstructionInfo") as Control
	var preview_top: Vector2 = main._preview_visible_top_screen_position()
	_expect(construction_info.visible and construction_info.get_global_rect().end.y <= preview_top.y - HINT_GAP + 0.5, "%s (hint bottom %.1f, preview top %.1f)" % [message, construction_info.get_global_rect().end.y, preview_top.y])


func _key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	return event


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
		return
	_failures += 1
	printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_preview_hint_shortcuts: PASS")
		quit(0)
	else:
		printerr("smoke_preview_hint_shortcuts: %d check(s) failed" % _failures)
		quit(1)
