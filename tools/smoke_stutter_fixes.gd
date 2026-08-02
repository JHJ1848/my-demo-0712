extends SceneTree

const MainScene := preload("res://src/main.tscn")
const RegistryClass := preload("res://src/world/world_element_registry.gd")
const SAVE_PATH := "user://smoke-stutter-fixes.json"

var _failures := 0


func _init() -> void:
	_delete_save()
	var main = MainScene.instantiate()
	main.save_path = SAVE_PATH
	root.add_child(main)
	await process_frame
	main.set_process(false)
	main._worker_manager.set_process(false)
	_verify_animation_cache(main)
	await _verify_batched_resource_persistence(main)
	if _failures == 0:
		print("smoke_stutter_fixes: all checks passed")
	_delete_save()
	quit(0 if _failures == 0 else 1)


func _verify_animation_cache(main) -> void:
	var manager = main._worker_manager
	_expect(main._assets["role_idle"].size() == 8, "idle keeps all 8 prepared frames")
	_expect(main._assets["role_walk_front"].size() == 9 and main._assets["role_walk_back"].size() == 9, "walking keeps both 9-frame art sets")
	_expect(manager._animation_foot_offsets.size() == 26, "worker setup caches the 26 unique animation-frame foot offsets once")
	var worker_id: String = manager.get_worker_ids()[0]
	var worker: Dictionary = manager.get_worker_snapshot(worker_id)
	var sprite: Sprite2D = worker["sprite"]
	var original_position := sprite.position
	var original_scale := sprite.scale
	manager._elapsed = 0.25
	manager._update_walk_animation(sprite, Vector2(-1.0, 1.0))
	_expect(sprite.position == original_position and sprite.scale == original_scale, "walk updates preserve logical position and original scale")
	_expect(sprite.flip_h, "walk updates preserve horizontal direction flipping")
	var used_bottom := float(sprite.texture.get_image().get_used_rect().end.y)
	var anchored_bottom := (used_bottom + sprite.offset.y - sprite.texture.get_height() * 0.5) * sprite.scale.y
	_expect(is_zero_approx(anchored_bottom), "cached walk offset keeps the opaque bottom on the foot anchor")
	var idle_paths := {}
	for frame_index in 8:
		manager._elapsed = float(frame_index) / manager.IDLE_ANIM_FPS
		manager._set_idle_frame(sprite, {"is_flipped_h": true})
		idle_paths[sprite.texture.resource_path] = true
	_expect(idle_paths.size() == 8 and sprite.flip_h, "idle cycles all 8 frames and preserves the last facing flip")
	_expect(manager._animation_foot_offsets.size() == 26, "animation updates reuse the setup cache without growing it")
	_expect(main.role_layer.y_sort_enabled, "worker role layer keeps y-sort enabled")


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
	var restored = RegistryClass.new()
	_expect(restored.load(SAVE_PATH)["ok"] and _remaining(restored, "test.resource.partial") == 60, "flush and reload retain the final batched stock")
	_expect(main._persist_gather_mark_change("test.resource.partial", false, true), "explicit unmark still persists immediately")
	_expect(not registry.is_dirty(), "explicit mark changes leave no pending dirty data")
	var depletion: Dictionary = main.harvest_marked_resource("test.resource.deplete", 20)
	_expect(depletion["ok"] and not registry.has_element("test.resource.deplete") and not registry.is_dirty(), "resource depletion removes and persists immediately")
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
