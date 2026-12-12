extends SceneTree

const MineScenarioClass = preload("res://src/scenarios/mine/mine_scenario.gd")
const WorldElementRegistryClass = preload("res://src/world/world_element_registry.gd")
var _smoke_path := "user://mine-persistence-smoke-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var count = _run_checks()
	_remove_smoke_files()
	# quit() takes effect at the end of the iteration. Report and exit exactly once.
	if _failures == 0 and count is int and count > 0:
		print("MINE_PERSISTENCE_SMOKE_OK count=%d" % count)
		quit(0)
	else:
		if _failures == 0:
			push_error("MINE_PERSISTENCE_SMOKE_FAILED checks did not complete")
		quit(1)


func _run_checks() -> int:
	var first = WorldElementRegistryClass.new()
	for element in MineScenarioClass.preset_elements():
		_expect(first.register(element)["ok"], "preset registration")
	_expect(first.save(_smoke_path)["ok"], "first save")
	var expected := _sorted_snapshot(first.snapshot())
	var restored = WorldElementRegistryClass.new()
	var load_result: Dictionary = restored.load(_smoke_path)
	_expect(load_result["ok"] and load_result["loaded"], "second registry load")
	_expect(_sorted_snapshot(restored.snapshot()) == expected, "snapshot equality")
	_expect(_has_all_kinds(restored.snapshot()), "five element kinds")
	_expect(_records_match_projection(restored.snapshot()), "record fields and cell projection")
	return expected.size()


func _sorted_snapshot(snapshot: Array) -> Array:
	snapshot.sort_custom(func(left: Dictionary, right: Dictionary) -> bool: return left["id"] < right["id"])
	return snapshot


func _has_all_kinds(snapshot: Array) -> bool:
	for kind in ["building", "road", "role", "decoration", "resource"]:
		var found := false
		for element in snapshot:
			if element["kind"] == kind:
				found = true
				break
		if not found:
			return false
	return true


func _records_match_projection(snapshot: Array) -> bool:
	for element in snapshot:
		for field in ["id", "scenario", "cell", "world_position", "footprint", "asset_id", "metadata"]:
			if not element.has(field):
				return false
		if element["scenario"] != "mine":
			return false
		var cell: Array = element["cell"]
		var position: Array = element["world_position"]
		var expected := MineScenarioClass.GRID_ORIGIN + Vector2(
			(cell[0] - cell[1]) * MineScenarioClass.TILE_SIZE.x * 0.5,
			(cell[0] + cell[1]) * MineScenarioClass.TILE_SIZE.y * 0.5,
		)
		if not is_equal_approx(position[0], expected.x) or not is_equal_approx(position[1], expected.y):
			return false
	return true


func _expect(value: bool, label: String) -> void:
	if value:
		return
	_failures += 1
	push_error("MINE_PERSISTENCE_SMOKE_FAILED %s" % label)


func _remove_smoke_files() -> void:
	for suffix: String in ["", ".tmp", ".commit"]:
		var path := _smoke_path + suffix
		if FileAccess.file_exists(path):
			_expect(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK, "cleanup %s" % path)
