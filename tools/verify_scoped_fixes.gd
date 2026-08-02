extends SceneTree

const BuildGridClass = preload("res://src/world/build_grid.gd")
const RoadNetworkClass = preload("res://src/world/road_network.gd")
const WorkerManagerClass = preload("res://src/world/worker_manager.gd")
const RegistryClass = preload("res://src/world/world_element_registry.gd")
const MainHudScene = preload("res://src/ui/main_hud.tscn")


class FakeTrafficTracker:
	func register_worker(_worker_id: String, _cell: Vector2i, _elapsed: float) -> void:
		pass

	func set_worker_cell(_worker_id: String, _cell: Vector2i) -> void:
		pass

	func record_arrival(_worker_id: String, _cell: Vector2i, _elapsed: float, _is_empty_ground: bool) -> int:
		return 0


func _init() -> void:
	_verify_worker_center_anchor_and_grid_depth()
	_verify_animation_frame_foot_offset()
	await _verify_construction_tray_visibility()
	print("SCOPED_FIXES_SMOKE PASS")
	quit()


func _verify_worker_center_anchor_and_grid_depth() -> void:
	var grid := BuildGridClass.new()
	grid.world_origin = Vector2.ZERO
	assert(grid.place(Vector2i(-5, -5), Vector2i(10, 10), {"definition_index": 12}) > 0, "Task Plaza footprint registers")
	var small_house_origin := Vector2i(6, -2)
	var small_house_footprint := Vector2i(4, 4)
	assert(grid.place(small_house_origin, small_house_footprint, {"definition_index": 0}) > 0, "small house footprint registers")
	var small_building_cell := Vector2i(12, -6)
	assert(grid.place(small_building_cell, Vector2i.ONE, {"definition_index": 0}) > 0, "1x1 building footprint registers")
	var cell := Vector2i(-3, 6)
	var center_anchor := grid.cell_to_world_center(cell)
	var road_network := RoadNetworkClass.new(Node2D.new(), grid)
	var main = load("res://src/main.gd").new()
	main.grid = grid
	main._registry = RegistryClass.new()
	var resource_cell := Vector2i(0, 8)
	assert(main._registry.register({
		"id": "smoke.resource.tree",
		"scenario": main.SCENARIO_ID,
		"kind": "decoration",
		"cell": resource_cell,
		"footprint": Vector2i.ONE,
		"world_position": grid.footprint_anchor(resource_cell, Vector2i.ONE),
		"asset_id": "smoke-resource",
		"metadata": {"resource_key": "wood", "resource_remaining": 1},
	})["ok"], "resource footprint registers")
	var worker_manager := WorkerManagerClass.new()
	worker_manager.configure(grid, null, FakeTrafficTracker.new(), road_network, null, Callable(), Callable(main, "_worker_render_z_index"))
	var sprite := Sprite2D.new()
	sprite.texture = load("res://assets/processed/main/role/item-001.png") as Texture2D
	sprite.set_meta("worker_id", "worker-test")
	worker_manager.register_worker("worker-test", sprite, cell)
	assert(sprite.position == center_anchor, "worker feet use the yellow diamond centre")
	assert(sprite.z_index == main._worker_render_z_index(cell), "worker registration uses its logical grid-depth key")
	assert(worker_manager.get_highlight_cells() == [cell], "centre anchor publishes its original logical cell")
	main._worker_manager = worker_manager
	main._road_network = road_network
	assert(main._grid_cells_for_item(sprite) == [cell], "worker hover uses the logical cell")
	var task_plaza_static := Sprite2D.new()
	main._apply_static_render_depth(task_plaza_static, Vector2i(-5, -5), Vector2i(10, 10))
	assert(main._footprint_depth_twice(Vector2i(-5, -5), Vector2i(10, 10)) == -2, "Task Plaza uses its exact footprint centre without integer-cell truncation")
	assert(task_plaza_static.z_index == main._footprint_render_z_index(Vector2i(-5, -5), Vector2i(10, 10)), "Task Plaza uses its centered footprint depth")
	var small_house_static := Sprite2D.new()
	main._apply_static_render_depth(small_house_static, small_house_origin, small_house_footprint)
	assert(main._footprint_depth_twice(small_house_origin, small_house_footprint) == 14, "small house centre depth is exact")
	assert(small_house_static.z_index == main._footprint_render_z_index(small_house_origin, small_house_footprint), "small house uses its centered footprint depth")
	var small_building_static := Sprite2D.new()
	main._apply_static_render_depth(small_building_static, small_building_cell, Vector2i.ONE)
	assert(main._footprint_depth_twice(small_building_cell, Vector2i.ONE) == main._cell_depth_twice(small_building_cell), "1x1 building centre is its actual cell")
	var resource_static := Sprite2D.new()
	main._apply_static_render_depth(resource_static, resource_cell, Vector2i.ONE)
	assert(resource_static.z_index == main._footprint_render_z_index(resource_cell, Vector2i.ONE), "resource uses its actual resource cell")
	assert(small_house_static.z_index > task_plaza_static.z_index, "lower projected building footprint has higher priority")
	var task_shared_depth_cell := Vector2i(5, -6)
	assert(main._worker_render_z_index(Vector2i(-3, -6)) < task_plaza_static.z_index, "north worker stays behind Task Plaza")
	assert(main._worker_render_z_index(task_shared_depth_cell) == task_plaza_static.z_index + 1, "same-depth worker wins the deterministic static tie")
	assert(main._worker_render_z_index(Vector2i(5, 5)) > task_plaza_static.z_index, "south worker has higher projected depth than Task Plaza")
	var small_house_shared_depth_cell := Vector2i(10, -3)
	assert(main._worker_render_z_index(small_house_shared_depth_cell) == small_house_static.z_index + 1, "same-depth worker wins the small house tie")
	assert(main._worker_render_z_index(small_building_cell) == small_building_static.z_index + 1, "same-depth worker wins the 1x1 building tie")
	assert(main._footprint_depth_twice(resource_cell, Vector2i.ONE) == main._cell_depth_twice(resource_cell), "1x1 resource centre is its actual cell")
	assert(main._worker_render_z_index(resource_cell + Vector2i.UP) < resource_static.z_index, "north worker stays behind resource")
	assert(main._worker_render_z_index(resource_cell) == resource_static.z_index + 1, "worker on a resource cell wins the resource tie")
	var movement_cell := Vector2i(-3, 5)
	var worker: Dictionary = worker_manager._workers["worker-test"]
	worker["route"] = [cell, movement_cell]
	worker["route_index"] = 1
	worker_manager._workers["worker-test"] = worker
	worker_manager._dispatch_pending = false
	worker_manager._process(1.0)
	assert(sprite.position == grid.cell_to_world_center(movement_cell), "movement targets the next yellow diamond centre")
	assert(sprite.z_index == main._worker_render_z_index(movement_cell), "arrival recalculates universal worker depth")
	assert(worker_manager.get_worker_snapshot("worker-test")["cell"] == movement_cell, "arrival changes the logical cell only after reaching its centre")
	sprite.position = center_anchor.lerp(grid.cell_to_world_center(movement_cell), 0.5)
	worker_manager._publish_worker_cells_if_changed()
	assert(worker_manager.get_highlight_cells() == [movement_cell], "mid-step keeps the current logical cell")
	assert(worker_manager.begin_drag("worker-test"), "worker starts a live depth-preview drag")
	worker_manager.update_drag("worker-test", grid.cell_to_world_center(Vector2i(-3, -6)))
	assert(sprite.z_index == main._worker_render_z_index(Vector2i(-3, -6)) and worker_manager.get_worker_snapshot("worker-test")["cell"] == movement_cell, "dragging over a north cell previews its depth without changing logic")
	worker_manager.update_drag("worker-test", grid.cell_to_world_center(small_house_shared_depth_cell))
	assert(sprite.z_index == small_house_static.z_index + 1 and worker_manager.get_worker_snapshot("worker-test")["cell"] == movement_cell, "dragging over a house tie cell previews its coordinate depth")
	worker_manager.update_drag("worker-test", grid.cell_to_world_center(resource_cell))
	assert(sprite.z_index == resource_static.z_index + 1 and worker_manager.get_worker_snapshot("worker-test")["cell"] == movement_cell, "dragging over a resource cell previews the resource tie")
	worker_manager.cancel_drag("worker-test")
	assert(sprite.position == grid.cell_to_world_center(movement_cell) and sprite.z_index == main._worker_render_z_index(movement_cell), "drag cancel restores the logical cell centre and depth")
	assert(worker_manager.begin_drag("worker-test"), "worker can start a second depth-preview drag")
	worker_manager.update_drag("worker-test", grid.cell_to_world_center(Vector2i(-3, -6)))
	var drag_result := worker_manager.end_drag("worker-test", resource_cell)
	assert(drag_result["ok"] and sprite.position == grid.cell_to_world_center(resource_cell) and sprite.z_index == resource_static.z_index + 1, "drag drop reconciles the resource logical cell centre and depth")
	var resource_worker := Sprite2D.new()
	worker_manager.register_worker("resource-depth", resource_worker, resource_cell)
	assert(resource_worker.z_index == resource_static.z_index + 1, "worker registration applies the resource depth tie")


func _verify_animation_frame_foot_offset() -> void:
	var sprite := Sprite2D.new()
	sprite.texture = load("res://assets/processed/main/role/item-001.png") as Texture2D
	sprite.scale = Vector2.ONE * 2.0
	sprite.position = Vector2(57.0, 83.0)
	var original_scale := sprite.scale
	var original_position := sprite.position
	var walk_texture := load("res://assets/processed/main/role_anim/front/001.png") as Texture2D
	sprite.set_meta("walk_frames_front", [walk_texture])
	var worker_manager := WorkerManagerClass.new()
	worker_manager._cache_animation_frame_foot_offsets(sprite)
	worker_manager._update_walk_animation(sprite, Vector2.DOWN)
	assert(sprite.scale == original_scale, "walk frame preserves static scale")
	assert(sprite.position == original_position, "walk frame preserves logical foot position")
	var used_bottom := float(walk_texture.get_image().get_used_rect().end.y)
	var anchored_bottom := (used_bottom + sprite.offset.y - walk_texture.get_height() * 0.5) * sprite.scale.y
	assert(is_zero_approx(anchored_bottom), "walk frame opaque bottom stays at the foot anchor")


func _verify_construction_tray_visibility() -> void:
	var hud := MainHudScene.instantiate()
	root.add_child(hud)
	await process_frame
	hud.set_construction_tray_visible(false)
	assert(not hud.get_node("BottomPanel").is_visible_in_tree(), "BottomPanel hides")
	assert(not hud.get_node("Backdrop").is_visible_in_tree(), "reparented Backdrop hides")
	assert(not hud.get_node("Backdrop/BuildTabs").is_visible_in_tree(), "BuildTabs hide with tray")
	hud.set_construction_tray_visible(true)
	assert(hud.get_node("BottomPanel").is_visible_in_tree(), "BottomPanel restores")
	assert(hud.get_node("Backdrop").is_visible_in_tree(), "Backdrop restores")
	assert(hud.get_node("Backdrop/BuildTabs").is_visible_in_tree(), "BuildTabs restore with tray")
	hud.queue_free()
