extends SceneTree

## 在隔离 user:// 运行。固定种子和目标，分别记录回调耗时、返回到下一帧的间隔和随后两帧。
const Scene = preload("res://src/main.tscn")
const Fixture = preload("res://tools/smoke_game_save.gd")
var main


func _initialize() -> void:
	call_deferred("_run")

func _measure(label: String, action: Callable) -> Variant:
	await process_frame
	var start := Time.get_ticks_usec()
	var result: Variant = action.call()
	var end := Time.get_ticks_usec()
	var intervals := []
	var last := end
	for frame in 3:
		await process_frame
		var now := Time.get_ticks_usec()
		intervals.append(snappedf((now - last) / 1000.0, 0.001))
		last = now
	print("BENCH ", label, " action_ms=", (end - start) / 1000.0, " following_ms=", intervals)
	return result

func _screen(origin: Vector2i, size: Vector2i) -> Vector2:
	return main.camera.world_to_screen(main.grid.cell_to_world_center(origin + size / 2))

func _seed_tree(id: int, cell: Vector2i) -> void:
	main._register_decoration(id, "tree", main.DECORATION_ASSETS.tree[0], cell)

func _run() -> void:
	node_added.connect(Fixture.silence_fixture_music)
	main = Scene.instantiate()
	main.save_path = "user://actions-%s.json" % Time.get_ticks_usec()
	main.generation_seed = 1
	root.add_child(main)
	main._worker_manager.set_dispatch_seed(4)
	for i in 8:
		await process_frame
	var state: Dictionary = main._economy.export_state()
	state.completed_building_ids = ["residence"]
	main._economy.import_state(state)
	for building: int in [0, 13]:
		for trial in 2:
			var label := "%s/%s" % ["house" if building == 0 else "mill", "cold" if trial == 0 else "warm"]
			var cell := Vector2i(24 + trial * 26, 32 + building * 3)
			var size: Vector2i = main.BUILDING_FOOTPRINTS[building]
			var screen := _screen(cell, size)
			var actual: Vector2i = main._placement_origin_for_screen(screen, size)
			var move_screen := _screen(cell + Vector2i(10, 0), size)
			var target: Vector2i = main._placement_origin_for_screen(move_screen, size)
			var tree_id := 80000 + building * 10 + trial * 2
			_seed_tree(tree_id, actual)
			_seed_tree(tree_id + 1, target)
			await _measure(label + "/preview", main._select_building.bind(building))
			await _measure(label + "/place", main._place_selected.bind(screen))
			var id: int = main._selected_placed_id
			if id <= 0 or main.grid.get_placement(id).get("origin") != actual:
				printerr("FAIL placement ", label)
				quit(1)
				return
			await _measure(label + "/grab", func():
				main._pressed_building_id = id
				main._enter_building_move()
			)
			await _measure(label + "/drop", main._finish_building_drag.bind(move_screen))
			if main.grid.get_placement(id).get("origin") != target:
				printerr("FAIL move ", label)
				quit(1)
				return
	var tree: Dictionary
	for item: Dictionary in main.get_decoration_snapshot():
		if item.metadata.get("resource_key") == "wood" and not item.metadata.get("gather_marked", false):
			tree = item
			break
	for i in 2:
		if not main.toggle_resource_collection(tree.id):
			printerr("FAIL mark setup")
			quit(1)
			return
		if not await _measure("cancel-mark/%d" % i, main.cancel_resource_collection.bind(tree.id)):
			printerr("FAIL cancel mark")
			quit(1)
			return
	main.free()
	print("profile_building_actions: PASS")
	quit(0)
