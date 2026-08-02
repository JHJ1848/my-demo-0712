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
	# 像素拾取断言已由 smoke_hover_pick 覆盖（真实场景建筑/装饰/角色）；
	# 本用例聚焦点击反馈：连续点击后恢复非单位基础比例。
	MapItemClickFeedbackClass.play(sprite)
	await create_timer(0.06).timeout
	MapItemClickFeedbackClass.play(sprite)
	await create_timer(0.5).timeout
	_expect(sprite.scale.is_equal_approx(Vector2(0.75, 1.25)), "连续点击后恢复非单位基础比例")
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
