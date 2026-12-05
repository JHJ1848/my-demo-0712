extends SceneTree

## Exercises the formal scene with a private save file and paused simulation.
const SaveFixture := preload("res://tools/smoke_game_save.gd")
const MainScene := preload("res://src/main.tscn")
const WORKER_ID := "worker-1"
const CARGO_WOOD := 7

var _save_path := "user://smoke-restore-move-contract-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	node_added.connect(SaveFixture.silence_fixture_music)
	paused = true
	var main := _load_world()
	main._economy.refund({"wood": 30})
	var expected_wood: int = int(main._economy.get_snapshot()["wood"]) - 13
	# Model 13 wood already spent and 7 wood deducted for a delivery still in flight.
	if _expect(main._economy.charge({"wood": 13}) and main._economy.take_logistics_goods(0, "wood", CARGO_WOOD) == CARGO_WOOD, "fixture spends 13 wood and physically picks up seven more"):
		main._worker_manager.restore_marked_delivery(WORKER_ID, {"wood": CARGO_WOOD})
		main.free() # Normal scene exit saves the debited stock and the in-flight cargo.

		main = _load_world()
		var restored_worker: Dictionary = main._worker_manager.get_worker_snapshot(WORKER_ID)
		_expect(main._economy.get_snapshot().wood == expected_wood - CARGO_WOOD and main._economy.get_total_stock().wood == expected_wood and restored_worker.cargo.get("wood") == CARGO_WOOD, "reload retains exactly seven wood in the pack before delivery")
		_expect(SaveFixture.step_until(main, func(): return main._economy.get_snapshot().wood == expected_wood) and main._worker_manager.get_worker_snapshot(WORKER_ID).cargo.is_empty(), "the carrier delivers exactly once and empties the pack")
		main.free()

		main = _load_world()
		_expect(main._economy.get_snapshot()["wood"] == expected_wood, "resaving and reloading does not refund the wood again")
		_check_move(main)
	main.free()
	if _failures == 0:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_save_path))
		print("smoke_restore_move_contract: PASS")
	else:
		printerr("smoke_restore_move_contract: %d check(s) failed, save: %s" % [_failures, _save_path])
	quit(0 if _failures == 0 else 1)


func _load_world() -> Node:
	var main := MainScene.instantiate()
	main.save_path = _save_path
	main.generation_seed = 1
	root.add_child(main)
	return main


func _check_move(main) -> void:
	# 与工位夹具一致。暂停模拟后立即销毁场景，确认音没有时间自然结束。
	for player: AudioStreamPlayer in main.ui_sound_effects.get_children():
		player.stream = null
	var footprint: Vector2i = main.BUILDING_FOOTPRINTS[0]
	var plaza: Dictionary = main.get_town_square_placement()
	if not _expect(not plaza.is_empty() and not main._building_definitions.is_empty(), "formal scene initialized for move checks"):
		return
	var plaza_origin: Vector2i = plaza["origin"]
	var origin := plaza_origin - Vector2i(footprint.x, 0)
	main._economy.refund({"wood": 100})
	main._select_building(0)
	main._place_selected(_screen_at_origin(main, origin, footprint))
	var placement_id: int = main._selected_placed_id
	if not _expect(placement_id > 0 and main.grid.get_placement(placement_id).get("origin") == origin, "residence starts next to the plaza"):
		return

	main._begin_selected_building_move()
	main._place_selected(_screen_at_origin(main, origin, footprint))
	_expect(main._moving_placement_id == -1 and main.grid.get_placement(placement_id).get("origin") == origin, "confirming at the original origin ends the move in place")

	main._selected_placed_id = placement_id
	main._begin_selected_building_move()
	# Both shifts overlap the original residence. Only the shift toward the plaza hits another building.
	main._place_selected(_screen_at_origin(main, origin + Vector2i.RIGHT, footprint))
	_expect(main._moving_placement_id == placement_id and main.grid.get_placement(placement_id).get("origin") == origin, "overlap with the plaza is rejected without moving the residence")
	var destination := origin + Vector2i.LEFT
	main._place_selected(_screen_at_origin(main, destination, footprint))
	_expect(main._moving_placement_id == -1 and main.grid.get_placement(placement_id).get("origin") == destination, "overlap with the residence alone succeeds and keeps the placement ID")


func _screen_at_origin(main, origin: Vector2i, footprint: Vector2i) -> Vector2:
	var pointer_cell := origin + Vector2i(floori(footprint.x * 0.5), floori(footprint.y * 0.5))
	return main.camera.world_to_screen(main.grid.cell_to_world_center(pointer_cell))


func _expect(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
	return condition
