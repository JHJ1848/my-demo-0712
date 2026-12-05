extends SceneTree

const MainScene := preload("res://src/main.tscn")
const RegistryClass := preload("res://src/world/world_element_registry.gd")
const SAVE_PATH := "user://smoke-stutter-fixes.json"

var _failures := 0


func _init() -> void:
	_delete_save()
	node_added.connect(preload("res://tools/smoke_game_save.gd").silence_fixture_music)
	var main = MainScene.instantiate()
	main.save_path = SAVE_PATH
	root.add_child(main)
	await process_frame
	main.set_process(false)
	main._worker_manager.set_process(false)
	_verify_animation_cache(main)
	_verify_traffic_snapshots()
	await _verify_batched_resource_persistence(main)
	if _failures == 0:
		print("smoke_stutter_fixes: all checks passed")
	_delete_save()
	quit(0 if _failures == 0 else 1)


func _verify_animation_cache(main) -> void:
	var manager = main._worker_manager
	_expect(not main._assets.has("role_idle"), "idle does not load loose frames")
	_expect(main._assets["role_walk_front"].size() == 9 and main._assets["role_walk_back"].size() == 9, "walking keeps both 9-frame art sets")
	_expect(manager._animation_foot_offsets.size() == 36, "worker setup caches the 36 male and female walk animation-frame foot offsets once")
	var worker_id: String = manager.get_worker_ids()[0]
	var worker: Dictionary = manager.get_worker_snapshot(worker_id)
	var sprite: Sprite2D = worker["sprite"]
	var original_position := sprite.position
	var original_scale := sprite.scale
	manager._elapsed = 0.25
	manager._update_walk_animation(sprite, Vector2(-1.0, 1.0))
	_expect(sprite.position == original_position and sprite.scale == original_scale, "walk updates preserve logical position and original scale")
	_expect(sprite.flip_h, "walk updates preserve horizontal direction flipping")
	_expect(sprite.offset.is_equal_approx(Vector2(0, -30.07)), "prepared walk art keeps its baked ground pivot")
	var poses := {}
	for tick in 8:
		manager._elapsed = tick * 0.25
		manager._set_standing_frame({"sprite": sprite, "facing_row": 7})
		poses[(sprite.texture as AtlasTexture).region] = true
	_expect(poses.size() == 8 and not sprite.flip_h, "idle cycles eight native-lit frames without growing the cache")
	_expect(manager._animation_foot_offsets.size() == 36, "animation updates reuse the setup cache without growing it")
	_expect(main.role_layer.y_sort_enabled, "worker role layer keeps y-sort enabled")


func _verify_traffic_snapshots() -> void:
	var tracker = preload("res://src/world/road_traffic_tracker.gd").new()
	var registry := RegistryClass.new()
	var save_file := SAVE_PATH + ".traffic"
	var town_name := '镇 "A" {材料}'
	tracker.import_state({"candidates": [[1, 2]], "claimed": [[3, 4]], "total_steps": 7})
	var first: Dictionary = tracker.export_state()
	registry.store_game_state("state", "main", {"town_name": town_name}, first)
	registry.save_async_if_dirty(save_file)
	tracker.record_arrival("one", Vector2i(1, 2), 0.1, true)
	var same: Dictionary = tracker.export_state()
	_expect(is_same(first.candidates, same.candidates) and same.total_steps == 8, "existing road candidates share their immutable array while footsteps advance")
	tracker.record_arrival("one", Vector2i(2, 2), 0.2, true)
	var latest: Dictionary = tracker.export_state()
	_expect(first.candidates == [[1, 2]] and latest.candidates == [[1, 2], [2, 2]], "a new road candidate preserves the snapshot already queued")
	registry.store_game_state("state", "main", {"town_name": town_name}, latest)
	registry.save_async_if_dirty(save_file)
	var invalid := registry.store_game_state("state", "main", {"goods": {1: 3}}, latest)
	_expect(not invalid.ok and invalid.reason == "invalid_metadata_key", "game metadata still rejects non-string goods keys")
	registry.flush_async_saves()
	var reader := RegistryClass.new()
	_expect(reader.load(save_file).ok and reader.get_element("state").metadata == JSON.parse_string(JSON.stringify({"town_name": town_name, "traffic": latest})), "the last atomic file preserves both coordinate arrays, steps and escaped text")
	tracker.import_state({"candidates": [[9, 8], [7, 6]], "claimed": [], "total_steps": 1})
	registry.store_game_state("state", "main", {"town_name": town_name}, tracker.export_state())
	_expect(registry.save_if_dirty(save_file).ok and reader.load(save_file).ok and reader.get_element("state").metadata.traffic.candidates == [[9.0, 8.0], [7.0, 6.0]], "same-length reload invalidates the previous coordinate cache")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))


func _verify_batched_resource_persistence(main) -> void:
	var registry = RegistryClass.new()
	main._registry = registry
	_expect(_register_resource(registry, "test.resource.partial", 100), "register partial-harvest resource")
	_expect(_register_resource(registry, "test.resource.deplete", 20), "register depletion resource")
	_expect(registry.save(SAVE_PATH)["ok"], "write persistence baseline")
	var baseline_text := FileAccess.get_file_as_string(SAVE_PATH)
	var first: Dictionary = main.harvest_marked_resource("test.resource.partial", 20)
	var second: Dictionary = main.harvest_marked_resource("test.resource.partial", 20)
	_expect(first["ok"] and second["ok"] and second["remaining"] == 60, "two partial harvests update stock in memory")
	_expect(registry.is_dirty(), "partial harvest stock remains dirty")
	_expect(FileAccess.get_file_as_string(SAVE_PATH) == baseline_text, "partial harvests do not synchronously rewrite the world")
	_expect(not main._resource_stock_save_timer.is_stopped(), "partial harvests share one pending debounce timer")
	await create_timer(main.RESOURCE_STOCK_SAVE_DEBOUNCE_SECONDS + 0.1).timeout
	_expect(not registry.is_dirty(), "debounce timeout clears the registry dirty flag")
	registry.flush_async_saves()
	var restored = RegistryClass.new()
	_expect(restored.load(SAVE_PATH)["ok"] and _remaining(restored, "test.resource.partial") == 60, "flush and reload retain the final batched stock")
	_expect(main._persist_gather_mark_change("test.resource.partial", false, true), "explicit unmark still persists immediately")
	_expect(not registry.is_dirty(), "explicit mark changes leave no pending dirty data")
	_expect(restored.load(SAVE_PATH).ok and not restored.get_element("test.resource.partial").metadata.gather_marked, "a separate reader immediately sees manual cancellation")
	var depletion: Dictionary = main.harvest_marked_resource("test.resource.deplete", 20)
	_expect(depletion["ok"] and not registry.has_element("test.resource.deplete"), "depletion removes the resource in the harvesting callback")
	await process_frame
	registry.flush_async_saves()
	_expect(restored.load(SAVE_PATH).ok and not restored.has_element("test.resource.deplete"), "a separate reader sees depletion after its deferred snapshot and atomic write finish")
	_expect(main._persist_gather_mark_change("test.resource.partial", true, true), "resource can be marked again for exit-flush check")
	var final_partial: Dictionary = main.harvest_marked_resource("test.resource.partial", 20)
	_expect(final_partial["ok"] and final_partial["remaining"] == 40 and registry.is_dirty(), "final partial harvest is pending before scene reload")
	main.queue_free()
	await process_frame
	var exit_restored = RegistryClass.new()
	_expect(exit_restored.load(SAVE_PATH)["ok"] and _remaining(exit_restored, "test.resource.partial") == 40, "normal scene unload flushes final stock before reload")


func _register_resource(registry, element_id: String, remaining: int) -> bool:
	return registry.register({
		"id": element_id,
		"scenario": "main",
		"kind": "decoration",
		"metadata": {
			"display_kind": "tree",
			"resource_key": "wood",
			"resource_remaining": remaining,
			"gather_marked": true,
			"gather_mark_auto": false,
		},
	})["ok"]


func _remaining(registry, element_id: String) -> int:
	return int(registry.get_element(element_id).get("metadata", {}).get("resource_remaining", -1))


func _delete_save() -> void:
	for path in [SAVE_PATH, SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
