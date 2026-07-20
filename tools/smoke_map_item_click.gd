extends SceneTree

const MapItemClickFeedbackClass = preload("res://src/world/map_item_click_feedback.gd")

var _failures := 0


func _initialize() -> void:
	_run_checks()


func _run_checks() -> void:
	var layer := Node2D.new()
	root.add_child(layer)
	var sprite := Sprite2D.new()
	var texture := GradientTexture2D.new()
	texture.width = 40
	texture.height = 20
	sprite.texture = texture
	sprite.position = Vector2(100.0, 100.0)
	sprite.scale = Vector2(0.75, 1.25)
	layer.add_child(sprite)
	MapItemClickFeedbackClass.prepare(sprite)
	_expect(MapItemClickFeedbackClass.pick_sprite([layer], sprite.position) == sprite, "贴图命中返回地图物品")
	var back_layer := Node2D.new()
	back_layer.z_index = -2
	root.add_child(back_layer)
	var front_layer := Node2D.new()
	front_layer.z_index = 2
	root.add_child(front_layer)
	var back_sprite := Sprite2D.new()
	back_sprite.texture = texture
	back_sprite.position = Vector2(220.0, 100.0)
	back_layer.add_child(back_sprite)
	var front_sprite := Sprite2D.new()
	front_sprite.texture = texture
	front_sprite.position = back_sprite.position
	front_layer.add_child(front_sprite)
	_expect(MapItemClickFeedbackClass.pick_sprite([back_layer, front_layer], back_sprite.position) == front_sprite, "重叠贴图按父层最终 Z 选择前景")
	MapItemClickFeedbackClass.play(sprite)
	await create_timer(0.06).timeout
	MapItemClickFeedbackClass.play(sprite)
	await create_timer(0.5).timeout
	_expect(sprite.scale.is_equal_approx(Vector2(0.75, 1.25)), "连续点击后恢复非单位基础比例")
	_expect(MapItemClickFeedbackClass.pick_sprite([layer], Vector2(8.0, 8.0)) == null, "空白位置不命中物品")
	_finish()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_map_item_click: all checks passed")
		quit(0)
	else:
		printerr("smoke_map_item_click: %d check(s) failed" % _failures)
		quit(1)
