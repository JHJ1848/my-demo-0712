extends SceneTree

## 信息层状态框统一锚点烟测：
## 建造进度条 / 状态图标 / 资源面板的底边都必须停在建筑可见顶边上方 GAP 处。
const AnimSprite = preload("res://src/world/animated_building_sprite.gd")
const Metrics = preload("res://src/world/texture_metrics_cache.gd")
const Plate = preload("res://src/world/worksite_status_plate.gd")
const BUILDING_TEXTURE = preload("res://assets/processed/main/building/building_anim.png")

const EXPECTED_GAP := 10.0
const BAR_HEIGHT := 24.0
const ICON_HEIGHT := 54.0

class FakeEconomy extends RefCounted:
	func get_building_snapshot(_placement_id: int) -> Dictionary:
		return {}


func _init() -> void:
	var errors: Array[String] = []
	var sprite := AnimSprite.new()
	sprite.texture = BUILDING_TEXTURE
	sprite.hframes = 4
	sprite.vframes = 2
	sprite.scale = Vector2(0.8, 1.2)
	sprite.position = Vector2(500.0, 300.0)
	sprite.setup_alignment()

	# 建筑可见顶边（世界坐标）：锚点规则的统一基准。
	var frame_size := Vector2i(BUILDING_TEXTURE.get_width() / sprite.hframes, BUILDING_TEXTURE.get_height() / sprite.vframes)
	var alpha := BUILDING_TEXTURE.get_image().get_region(Rect2i(Vector2i.ZERO, frame_size)).get_used_rect()
	var expected_top := sprite.position.y - alpha.size.y * sprite.scale.y
	var actual_top := sprite.position.y + AnimSprite.visible_top_local_y(sprite) * sprite.scale.y
	if not is_equal_approx(actual_top, expected_top):
		errors.append("visible_top_local_y mismatch: %s vs %s" % [actual_top, expected_top])

	# 1) 建造进度条：root 原点是进度条中心，底边 = 顶边 - GAP。
	sprite.update_status_bar(true, 0.0, "收集建材 0%")
	var bar_root := sprite.get_node("FloatingProgressBar") as Control
	var bar_bottom := sprite.position.y + bar_root.position.y * sprite.scale.y + BAR_HEIGHT * 0.5
	if not is_equal_approx(bar_bottom, expected_top - EXPECTED_GAP):
		errors.append("progress bar bottom mismatch: %s vs %s" % [bar_bottom, expected_top - EXPECTED_GAP])

	# 2) 状态图标（未选中）：图标居中绘制，底边 = 顶边 - GAP。
	var plate := Plate.new()
	plate.configure(sprite, FakeEconomy.new(), 1)
	var icon_bottom := plate.position.y + ICON_HEIGHT * 0.5
	if not is_equal_approx(icon_bottom, expected_top - EXPECTED_GAP):
		errors.append("status icon bottom mismatch: %s vs %s" % [icon_bottom, expected_top - EXPECTED_GAP])
	if not is_equal_approx(plate.position.x, sprite.position.x):
		errors.append("plate x mismatch: %s vs %s" % [plate.position.x, sprite.position.x])

	# 3) 资源面板（选中）：面板居中绘制，底边 = 顶边 - GAP。
	plate.set_selected(true)
	var panel_h: float = Plate.STATUS_FRAME_TEXTURE.get_height()
	var panel_bottom := plate.position.y + panel_h * 0.5
	if not is_equal_approx(panel_bottom, expected_top - EXPECTED_GAP):
		errors.append("selected panel bottom mismatch: %s vs %s" % [panel_bottom, expected_top - EXPECTED_GAP])

	# 4) 静态建筑精灵（_add_item 的 offset 形式）复用 TextureMetricsCache 扣除顶部透明留白。
	var static_sprite := Sprite2D.new()
	static_sprite.texture = BUILDING_TEXTURE
	static_sprite.offset = Vector2(0.0, -BUILDING_TEXTURE.get_height() * 0.5 + 12.0)
	var static_rects := Metrics.get_frame_used_rects(static_sprite.texture, 1, 1)
	var static_used_top := float(static_rects[0].position.y) if not static_rects.is_empty() and static_rects[0].size.y > 0 else 0.0
	var static_top := static_sprite.offset.y - BUILDING_TEXTURE.get_height() * 0.5 + static_used_top
	if not is_equal_approx(AnimSprite.visible_top_local_y(static_sprite), static_top):
		errors.append("static sprite top mismatch: %s vs %s" % [AnimSprite.visible_top_local_y(static_sprite), static_top])

	static_sprite.free()
	plate.free()
	sprite.free()
	if errors.is_empty():
		print("STATUS_OVERLAY_ANCHOR_SMOKE PASS top=%.2f bar_bottom=%.2f icon_bottom=%.2f panel_bottom=%.2f" % [expected_top, bar_bottom, icon_bottom, panel_bottom])
		quit(0)
	else:
		for e in errors:
			printerr("STATUS_OVERLAY_ANCHOR_SMOKE FAIL: %s" % e)
		quit(1)
