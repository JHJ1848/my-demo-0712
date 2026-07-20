extends SceneTree

const SCENE := preload("res://src/main.tscn")
const SAVE_PATH := "user://main-scenario-smoke.json"
const TEST_SEED := 71718


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_remove_save()
	var first := SCENE.instantiate()
	first.save_path = SAVE_PATH
	first.generation_seed = TEST_SEED
	root.add_child(first)
	await process_frame
	var first_snapshot: Array = first.get_decoration_snapshot()
	_assert(first_snapshot.size() == first.get_decoration_target_count(), "density target mismatch")
	_assert(first.get_building_count() == 0, "first load has authored buildings")
	_assert(first.get_road_count() == 0, "first load has authored roads")
	_assert(first.get_role_count() == 0, "first load has authored roles")
	var first_kinds: Dictionary = first.get_decoration_kind_counts()
	_assert(first_kinds["tree"] > 0 and first_kinds["stone"] > 0 and first_kinds["grass"] > 0, "missing decoration kind")
	for element in first_snapshot:
		var cell_data: Array = element["cell"]
		_assert(first.is_valid_decoration_cell(Vector2i(int(cell_data[0]), int(cell_data[1]))), "decoration outside valid land")
	var first_json := JSON.stringify(first_snapshot)
	first.queue_free()
	await process_frame

	var second := SCENE.instantiate()
	second.save_path = SAVE_PATH
	second.generation_seed = TEST_SEED + 1
	root.add_child(second)
	await process_frame
	var second_snapshot: Array = second.get_decoration_snapshot()
	_assert(JSON.stringify(second_snapshot) == first_json, "saved decoration positions changed on reload")
	_assert(second.get_building_count() == 0 and second.get_road_count() == 0 and second.get_role_count() == 0, "reload restored authored content")
	print("MAIN_SCENARIO_SMOKE PASS target=%d kinds=%s stable=true buildings=0 roads=0 roles=0" % [second.get_decoration_target_count(), str(second.get_decoration_kind_counts())])
	second.queue_free()
	await process_frame
	_remove_save()
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if condition:
		return
	push_error("MAIN_SCENARIO_SMOKE FAIL: " + message)
	_remove_save()
	quit(1)


func _remove_save() -> void:
	var absolute_path := ProjectSettings.globalize_path(SAVE_PATH)
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(absolute_path)
	if FileAccess.file_exists(SAVE_PATH + ".tmp"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH + ".tmp"))
