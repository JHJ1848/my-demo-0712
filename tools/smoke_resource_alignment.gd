extends SceneTree

## 独立于场景定位逻辑，从素材量测点反算真实网格偏差。
const Fixture := preload("res://tools/smoke_ui_layout.gd")
const ANCHORS := {
	1: Vector2(129, 122.5) / Vector2(256, 168),
	2: Vector2(131.5, 310.5) / Vector2(256, 390),
	3: Vector2(128, 330) / Vector2(256, 386),
	4: Vector2(196.5, 321.5) / Vector2(384, 465),
	5: Vector2(195, 339.5) / Vector2(384, 477),
	16: Vector2(128.5, 130) / Vector2(256, 206),
	17: Vector2(127, 127) / Vector2(256, 206),
}
var checks := 0
var failures := 0
var main: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := Fixture.create_fixture_user_dir()
	if folder.is_empty():
		quit(1)
		return
	create_timer(45, true, false, true).timeout.connect(func(): quit(2))
	node_added.connect(preload("res://tools/smoke_game_save.gd").silence_fixture_music)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	paused = true
	main = preload("res://src/main.tscn").instantiate()
	main.generation_seed = 712
	root.add_child(main)
	current_scene = main
	main.hud.get_node("SimulationSpeedBar/AutoGather").button_pressed = false
	for frame in 8:
		await process_frame
	var samples := {}
	var max_error := 0.0
	for record in main.get_decoration_snapshot():
		var sprite: Sprite2D = main._decoration_sprites[record.id]
		var key := int(record.asset_id.get_file().get_basename().trim_prefix("item-"))
		var cell := Vector2i(record.cell[0], record.cell[1])
		var size := Vector2i(record.footprint[0], record.footprint[1])
		var first: Vector2 = main.grid.cell_to_world_center(cell)
		var last: Vector2 = main.grid.cell_to_world_center(cell + size - Vector2i.ONE)
		var point: Vector2 = sprite.to_global(sprite.get_rect().position + ANCHORS[key] * sprite.texture.get_size())
		var error := point.distance_to((first + last) / 2)
		max_error = maxf(max_error, error)
		_check(error < 0.01 and sprite.texture.resource_path == record.asset_id
			and sprite.get_meta("footprint") == size and sprite.get_meta("grid_cell") == cell, "base " + record.id)
		# 优先观察大占地与周围可站立的树，降低相邻树冠对遮挡判断的干扰。
		var expected := Vector2i.ONE if key == 1 else Vector2i(4, 4)
		if size == expected and main._worker_manager.is_walkable_cell(cell - Vector2i.ONE) and main._worker_manager.is_walkable_cell(cell + size) and main._worker_manager.is_walkable_cell(cell + Vector2i(size.x, 0)):
			if not samples.has(key) or cell.length_squared() < samples[key].get_meta("grid_cell").length_squared():
				samples[key] = sprite
	print("RESOURCE points=", checks, " max_world_error=", max_error, " samples=", samples.keys())
	_check(checks == 480, "all generated resources checked")
	for key in ANCHORS:
		if _check(samples.has(key), "representative item %03d" % key):
			await _check_marker(key, samples[key])
	if samples.has(2):
		await _check_occlusion(samples[2])
	current_scene = null
	_check(Fixture.close_fixture(main, folder), "private fixture cleaned up")
	await create_timer(0.2).timeout
	print("smoke_resource_alignment: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_marker(key: int, sprite: Sprite2D) -> void:
	var id: String = sprite.get_meta("registry_id")
	var cell: Vector2i = sprite.get_meta("grid_cell")
	var manager: Node = main._worker_manager
	var size: Vector2i = sprite.get_meta("footprint")
	for x in size.x:
		for y in size.y:
			var covered := cell + Vector2i(x, y)
			_check(main.grid.is_resource_cell(covered) and not manager.is_walkable_cell(covered), "blocked %s" % covered)
	if not _check(main.toggle_resource_collection(id) and main._gather_mark_icons.has(id), "red marker " + id):
		return
	var icon: Node2D = main._gather_mark_icons[id]
	var used := sprite.texture.get_image().get_used_rect()
	var top := sprite.to_global(sprite.get_rect().position + Vector2(used.get_center().x, used.position.y))
	var center: Vector2 = sprite.get_meta("ground_center")
	main.camera.set_zoom_level(2.0)
	main.camera.focus_world_position(center - Vector2(0, 32))
	main.camera.force_update_scroll()
	_check(absf(icon.global_position.x - top.x) < 0.01 and icon.global_position.y + icon.ICON_WORLD_SIZE / 2 + icon.BOB_AMPLITUDE < top.y
		and icon.z_index > sprite.z_index, "marker above opaque pixels " + id)
	print("RESOURCE item=", key, " cell=", cell, " texture=", sprite.texture.get_size(), " marker=", icon.global_position)
	# 复用场景蓝色资源占地和旁侧绿色预览，禁止在图像上另画参考线。
	main.grid.set_placement_cursor(cell + size / 2)
	main.grid.set_preview(cell + Vector2i(size.x, 0), Vector2i.ONE, true)
	_check(main.grid.is_preview_valid(), "valid adjacent green preview " + id)
	await _capture("resource-%03d" % key)
	main.grid.set_preview(Vector2i.ZERO, Vector2i.ONE, false)
	_check(main.cancel_resource_collection(id) and not main._gather_mark_icons.has(id), "marker removed " + id)


func _check_occlusion(pine: Sprite2D) -> void:
	var manager: Node = main._worker_manager
	var worker: String = manager.get_worker_ids().front()
	var sprite: Sprite2D = manager.get_worker_snapshot(worker, false).sprite
	var ring: Node2D = sprite.get_node("WorkerOcclusion")
	var cell: Vector2i = pine.get_meta("grid_cell")
	main.camera.focus_world_position(pine.get_meta("ground_center") - Vector2(0, 16))
	main.camera.force_update_scroll()
	for behind in [true, false]:
		var target := cell - Vector2i.ONE if behind else cell + Vector2i(4, 4)
		_check(manager.begin_drag(worker) and manager.end_drag(worker, target).ok, "worker stands outside tree on %s" % target)
		ring._process(0.0)
		if behind:
			_check(sprite.z_index < pine.z_index and ring.is_visible_in_tree() and ring.z_index > pine.z_index, "tree occludes worker, foot ring above tree")
		else:
			_check(sprite.z_index > pine.z_index and not ring.visible, "foreground worker loses ring")
		await _capture("worker-behind" if behind else "worker-front")


func _capture(key: String) -> void:
	if "--capture-alignment" not in OS.get_cmdline_user_args():
		return
	await RenderingServer.frame_post_draw
	var folder := "res://artifacts/screenshots/save-1212/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	_check(root.get_texture().get_image().save_png(folder + key + ".png") == OK, "capture " + key)


func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + message)
	return ok
