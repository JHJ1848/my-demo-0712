extends SceneTree

## hover 拾取正确性与纹理回读上界烟测（重构指导 步骤 5）。
## 断言：①已知格上建筑/装饰/角色拾取结果正确；②连续拾取 get_image 计数不增长；
## ③建造预览稳态帧 get_image 计数为 0 增长（纹理指标全部走缓存）。
const MainScene := preload("res://src/main.tscn")
const TextureMetricsCacheClass := preload("res://src/world/texture_metrics_cache.gd")
const SAVE_PATH := "user://smoke-hover-pick.json"

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_delete_save()
	var main = MainScene.instantiate()
	main.save_path = SAVE_PATH
	main.generation_seed = 9173
	root.add_child(main)
	await process_frame
	main.set_process(false)
	main._worker_manager.set_process(false)

	# ① 已知格拾取正确性。
	var pick_points: Array[Vector2] = []
	var placement_id: int = main._placed_buildings.keys()[0]
	var placement: Dictionary = main.grid.get_placement(placement_id)
	var building_sprite: Sprite2D = main._placed_buildings[placement_id]
	_expect(main._pick_grid_item_at(placement["origin"]) == building_sprite, "已知格拾取返回建筑精灵")
	var building_screen: Vector2 = main.camera.world_to_screen(main.grid.cell_to_world_center(placement["origin"]))
	_expect(main._pick_item_at_screen(building_screen) == building_sprite, "建筑占地中心屏幕拾取返回建筑精灵")
	pick_points.append(building_screen)

	var role_sprite: Sprite2D = _first_sprite(main.role_layer)
	_expect(role_sprite != null, "场景存在角色精灵")
	if role_sprite != null:
		# 取角色层首子节点：拾取循环按子节点序返回，首节点不会被兄弟抢占。
		var role_point := _opaque_screen_point(main, role_sprite)
		_expect(role_point != Vector2.INF, "角色贴图存在不透明像素")
		if role_point != Vector2.INF:
			_expect(main._pick_item_at_screen(role_point) == role_sprite, "角色贴图像素屏幕拾取返回角色精灵")
			pick_points.append(role_point)

	var decoration_sprite: Sprite2D = _first_sprite(main.decoration_layer)
	_expect(decoration_sprite != null, "场景存在装饰精灵")
	if decoration_sprite != null:
		# 精灵原点在菱形底部顶点，登记格由资源记录提供。
		var deco_cell: Vector2i = decoration_sprite.get_meta("grid_cell")
		var record: Dictionary = main._registry.get_element(decoration_sprite.get_meta("registry_id"))
		_expect(record.get("cell") == [deco_cell.x, deco_cell.y]
			and main._decoration_hit_index.candidates(deco_cell).has(decoration_sprite),
			"装饰登记格 %s 已注册进拾取格索引" % deco_cell)
		var deco_point := _opaque_screen_point(main, decoration_sprite)
		_expect(deco_point != Vector2.INF, "装饰贴图存在不透明像素")
		if deco_point != Vector2.INF:
			var pixel_cell: Vector2i = main.grid.world_to_cell(main.camera.screen_to_world(deco_point))
			_expect(main._decoration_hit_index.candidates(pixel_cell).has(decoration_sprite),
				"装饰不透明像素所在格 %s 包含原精灵候选" % pixel_cell)
			var deco_hit: Sprite2D = main._pick_item_at_screen(deco_point)
			# 屏幕拾取允许同点较高 z 的装饰优先命中。
			_expect(deco_hit != null and deco_hit.get_parent() == main.decoration_layer, "装饰贴图像素屏幕拾取命中装饰精灵")
			pick_points.append(deco_point)

	# ② 连续 100 次拾取纹理回读计数不增长（先跑一轮预热建立 BitMap 缓存）。
	for point in pick_points:
		main._pick_item_at_screen(point)
	var calls_before: int = TextureMetricsCacheClass.get_image_calls
	for _i in 100:
		for point in pick_points:
			main._pick_item_at_screen(point)
	_expect(TextureMetricsCacheClass.get_image_calls == calls_before, "连续 100 次拾取 get_image 计数不增长（%d）" % calls_before)

	# ③ 建造预览稳态帧纹理回读为 0（进入建造模式会一次性计算预览纹理指标，先预热两帧）。
	main._select_building(1)
	main._process(0.016)
	main._process(0.016)
	var preview_calls_before: int = TextureMetricsCacheClass.get_image_calls
	for _i in 30:
		main._process(0.016)
	_expect(TextureMetricsCacheClass.get_image_calls == preview_calls_before, "预览稳态 30 帧 get_image 计数零增长（%d）" % preview_calls_before)
	main._exit_build_mode()

	main.queue_free()
	await process_frame
	_delete_save()
	_finish()


func _first_sprite(layer: Node2D) -> Sprite2D:
	for child in layer.get_children():
		var sprite := child as Sprite2D
		if sprite != null and sprite.visible:
			return sprite
	return null


## 在贴图矩形内采样首个不透明像素，返回其屏幕坐标；全透明返回 Vector2.INF。
func _opaque_screen_point(main: Node, sprite: Sprite2D) -> Vector2:
	var size := Vector2(sprite.texture.get_size())
	var top_left := sprite.offset - (size * 0.5 if sprite.centered else Vector2.ZERO)
	for row in 12:
		for column in 12:
			var local := top_left + size * Vector2((column + 0.5) / 12.0, (row + 0.5) / 12.0)
			var world := sprite.to_global(local)
			if main._sprite_hit_at(sprite, world):
				return main.camera.world_to_screen(world)
	return Vector2.INF


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_hover_pick: all checks passed")
		quit(0)
	else:
		printerr("smoke_hover_pick: %d check(s) failed" % _failures)
		quit(1)


func _delete_save() -> void:
	for path in [SAVE_PATH, SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
