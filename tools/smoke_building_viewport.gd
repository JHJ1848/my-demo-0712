extends "res://tools/smoke_building_facing.gd"


func _run() -> void:
	node_added.connect(Fixture.silence_fixture_music)
	_open()
	_check(root.max_size == Vector2i.ZERO, "no physical size cap")
	_check(root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS and root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND, "equal scale with expanded viewport")
	main._select_building(0)
	for pixels in [Vector2i(1280, 720), Vector2i(1600, 1200), Vector2i(3440, 1440), Vector2i(3840, 2160)]:
		root.size = pixels
		await process_frame
		await process_frame
		var bounds := root.get_visible_rect().size
		var canvas := root.get_final_transform()
		var physical := Vector2(pixels)
		print("physical=", root.size," logical=", bounds," transform=", canvas)
		_check(root.size == pixels and absf(bounds.aspect()-physical.aspect()) < .003, "fills %s" % pixels)
		# 引擎按整逻辑像素截断扩展轴，例如 16: 9 高度为 1113 而非 1113.75。
		var uniform := minf(pixels.x / 1980.0, pixels.y / 1080.0)
		_check((physical / uniform - bounds).length() < 1.0 and canvas.origin.length() < 1.0 and (canvas * bounds).distance_to(physical) < 1.0, "uniform scale within integer viewport rounding")
		for ratio in [Vector2(.17, .24), Vector2(.5, .5), Vector2(.84, .71)]:
			var screen: Vector2 = canvas.affine_inverse() * (physical * ratio)
			var world: Vector2 = main.camera.screen_to_world(screen)
			_check(main.camera.world_to_screen(world).distance_to(screen) < .01, "screen round trip")
			var cell: Vector2i = main.grid.world_to_cell(world)
			var expected: Vector2i = main.grid.clamp_origin(cell-Vector2i(2, 2), Vector2i(4, 4))
			_check(main._placement_origin_for_screen(screen, Vector2i(4, 4)) == expected, "pointer selects projected footprint")
			_check((main.grid.get_global_transform_with_canvas() * main.grid.to_local(world)).distance_to(screen) < 1.0, "actual scene projection")
	main.free()
	print("smoke_building_viewport: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
