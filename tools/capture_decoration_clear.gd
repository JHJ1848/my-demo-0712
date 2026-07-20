extends SceneTree

const MainScene := preload("res://src/main.tscn")
const OUTPUT_PATH := "res://artifacts/screenshots/building-decoration-clear-1280x720.png"
const ACCEPTANCE_SAVE_PATH := "user://capture-decoration-clear-world.json"


func _initialize() -> void:
	_capture()


func _capture() -> void:
	_delete_acceptance_save()
	var main := MainScene.instantiate()
	main.save_path = ACCEPTANCE_SAVE_PATH
	root.add_child(main)
	await process_frame
	var screen_position := Vector2(550, 300)
	var footprint: Vector2i = main.BUILDING_FOOTPRINTS[2]
	var origin: Vector2i = main._placement_origin_for_screen(screen_position, footprint)
	await _replace_decorations(main, origin, footprint)
	main._select_building(2)
	main._place_selected(screen_position)
	for _frame in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_viewport().get_texture().get_image()
	image.linear_to_srgb()
	var error: Error = image.save_png(ProjectSettings.globalize_path(OUTPUT_PATH))
	var hint_rect: Rect2 = main.hint_label.get_global_rect()
	var accepted: bool = error == OK and image.get_size() == Vector2i(1280, 720) and hint_rect.size.y > 1.0 and main.hint_label.text.contains("收获")
	print("decoration capture: resources=%s decorations=%d hint=%s hint_rect=%s size=%s error=%s" % [main._economy.get_snapshot(), main.get_decoration_count(), main.hint_label.text, hint_rect, image.get_size(), error])
	_delete_acceptance_save()
	quit(0 if accepted else 1)


func _replace_decorations(main, origin: Vector2i, footprint: Vector2i) -> void:
	for child in main.decoration_layer.get_children():
		child.queue_free()
	main._registry.clear()
	_register_decoration(main, "capture.tree", "tree", origin)
	_register_decoration(main, "capture.grass", "grass", origin + Vector2i(footprint.x - 1, footprint.y - 1))
	_register_decoration(main, "capture.stone", "stone", origin + Vector2i(1, 1))
	_register_decoration(main, "capture.outside", "grass", Vector2i(13, 13))
	await process_frame


func _register_decoration(main, id: String, display_kind: String, cell: Vector2i) -> void:
	var asset_id: String = main.DECORATION_ASSETS[display_kind][0]
	main._registry.register({
		"id": id,
		"scenario": main.SCENARIO_ID,
		"kind": "decoration",
		"cell": cell,
		"world_position": main.grid.footprint_anchor(cell, Vector2i.ONE),
		"asset_id": asset_id,
		"metadata": {"display_kind": display_kind},
	})
	main._add_registered_decoration(id, display_kind, asset_id, cell)


func _delete_acceptance_save() -> void:
	if FileAccess.file_exists(ACCEPTANCE_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ACCEPTANCE_SAVE_PATH))
