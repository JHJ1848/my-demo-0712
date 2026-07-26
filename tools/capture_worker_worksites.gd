extends SceneTree

const MainScene := preload("res://src/main.tscn")
const SELECTED_OUTPUT_PATH := "res://artifacts/screenshots/worker-production-worksite-1280x720.png"
const UNSELECTED_OUTPUT_PATH := "res://artifacts/screenshots/worker-production-worksite-unselected-1280x720.png"
const ACCEPTANCE_SAVE_PATH := "user://capture-worker-worksite-world.json"


func _init() -> void:
	call_deferred("_run_capture")


func _run_capture() -> void:
	_delete_acceptance_save()
	var main := MainScene.instantiate()
	main.save_path = ACCEPTANCE_SAVE_PATH
	root.add_child(main)
	await process_frame
	var origin := Vector2i(7, 0)
	var definition_index := 3 # 铁匠铺：煤炭消耗 + 金币产出，画面可同时验证两枚资源图标。
	var definition: Dictionary = main._building_definitions[definition_index]
	var placement_id: int = main.grid.place(origin, definition["size"], {
		"definition_index": definition_index,
		"name": definition["name"],
		"cost": definition["cost"],
		"production": definition["production"],
	})
	var registered: bool = placement_id > 0 and main._economy.place_building(placement_id, definition_index)["ok"]
	if not registered:
		print("worker capture: placement failed")
		quit(1)
		return
	var sprite: Sprite2D = main._add_building(definition["texture"], main.grid.footprint_anchor(origin, definition["size"]), definition["size"])
	sprite.set_meta("placement_id", placement_id)
	main._placed_buildings[placement_id] = sprite
	main._register_new_worksite(placement_id, origin, definition["size"], definition_index)
	main._exit_build_mode()
	main.camera.set_zoom_level(1.1)
	main.camera.focus_world_position(sprite.position + Vector2(0.0, -35.0))
	var manager = main.get_node("WorkerManager")
	for _step in 100:
		manager._process(0.1)
	var target: Vector2i = origin + definition["size"]
	var worker: Dictionary = manager.get_worker_snapshot("worker-1")
	var plate = main.get_worksite_status_plate(placement_id)
	main._selected_placed_id = placement_id
	await process_frame
	var selected_image := await _capture_image()
	var selected_error: Error = selected_image.save_png(ProjectSettings.globalize_path(SELECTED_OUTPUT_PATH))
	var selected_icons_valid: bool = is_instance_valid(plate) and plate.get_resource_icon_count() == 2 and is_instance_valid(plate.get_node_or_null("coalIcon")) and is_instance_valid(plate.get_node_or_null("goldIcon"))
	var selected_icon_count: int = plate.get_resource_icon_count() if is_instance_valid(plate) else -1
	main._selected_placed_id = -1
	await process_frame
	var unselected_image := await _capture_image()
	var unselected_error: Error = unselected_image.save_png(ProjectSettings.globalize_path(UNSELECTED_OUTPUT_PATH))
	var operating: bool = main._economy.get_building_snapshot(placement_id).get("is_operational", false)
	var unselected_valid: bool = is_instance_valid(plate) and plate.get_resource_icon_count() == 1 and operating
	var accepted: bool = selected_error == OK and unselected_error == OK and selected_image.get_size() == Vector2i(1280, 720) and unselected_image.get_size() == Vector2i(1280, 720) and worker["cell"] == target and selected_icons_valid and unselected_valid
	print("worker capture: target=%s worker_cell=%s selected_icons=%d selected_valid=%s unselected_valid=%s selected_size=%s unselected_size=%s operating=%s selected_error=%s unselected_error=%s" % [target, worker["cell"], selected_icon_count, selected_icons_valid, unselected_valid, selected_image.get_size(), unselected_image.get_size(), operating, selected_error, unselected_error])
	_delete_acceptance_save()
	quit(0 if accepted else 1)


func _capture_image() -> Image:
	await process_frame
	var image: Image = root.get_viewport().get_texture().get_image()
	image.linear_to_srgb()
	return image


func _delete_acceptance_save() -> void:
	if FileAccess.file_exists(ACCEPTANCE_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ACCEPTANCE_SAVE_PATH))
