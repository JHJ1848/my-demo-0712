extends RefCounted

const Art := preload("res://src/world/resource_art.gd")
const Feedback := preload("res://src/world/map_item_click_feedback.gd")
const MAX_SWAY := 0.016 # 占纹理宽度的比例，空间索引也按此预留。
const IMPACT_SECONDS := 0.12

class Impact:
	var start_frame: int
	var elapsed: float
	var offset: float
	var limit: float
	var material := ShaderMaterial.new()
	var glow: ShaderMaterial

	func set_offset(value: float) -> void:
		offset = value
		var sway := Vector2(offset, limit)
		material.set_shader_parameter("sway", sway)
		glow.set_shader_parameter("sway", sway)

var _active: Dictionary[Sprite2D, Impact] = {}


func strike(sprite: Sprite2D) -> void:
	if not is_instance_valid(sprite) or sprite.is_queued_for_deletion() or not sprite.has_meta("tree_root"):
		return
	var impact := _active.get(sprite) as Impact
	if impact == null:
		impact = Impact.new()
		# 在地皮上角以上开始弯曲，留足树根、草丛与固定阴影的余量。
		var root := Art.tree_root(sprite.texture)
		impact.limit = (root.y - Art.ground_width(sprite.texture) * 0.36) / sprite.texture.get_height()
		impact.material.shader = Feedback.RESOURCE_SHADER
		impact.glow = sprite.get_node(Feedback.HOVER_GLOW_NAME).material
		sprite.material = impact.material
		_active[sprite] = impact
	# 落斧当帧直接给出峰值，多人命中同一棵树只重启一次回正。
	impact.start_frame = Engine.get_process_frames()
	impact.elapsed = 0.0
	impact.set_offset(MAX_SWAY)


func advance(seconds: float) -> void:
	if _active.is_empty() or seconds <= 0.0:
		return
	var frame := Engine.get_process_frames()
	for sprite: Sprite2D in _active.keys():
		var impact := _active[sprite]
		# 3× 或低帧率下，同帧的模拟步长也不能吞掉刚发生的撞击。
		if impact.start_frame == frame:
			continue
		impact.elapsed += seconds
		if impact.elapsed >= IMPACT_SECONDS:
			remove(sprite)
		else:
			impact.set_offset(MAX_SWAY * (1.0 - smoothstep(0.0, IMPACT_SECONDS, impact.elapsed)))


func remove(sprite: Sprite2D) -> void:
	var impact := _active.get(sprite) as Impact
	if impact:
		impact.set_offset(0.0)
		sprite.material = null
		_active.erase(sprite)


## 与着色器共用纵向权重。逆向取点后仍走原图的透明位图缓存。
func displacement(sprite: Sprite2D, y: float) -> float:
	var impact := _active.get(sprite) as Impact
	if impact == null:
		return 0.0
	var size := sprite.texture.get_size()
	return size.x * impact.offset * (1.0 - smoothstep(0.0, impact.limit, y / size.y))
