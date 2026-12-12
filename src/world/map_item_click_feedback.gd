class_name MapItemClickFeedback
extends RefCounted

## Map items animate their visual sprite only; parent collision and grid state stay unchanged.
const BASE_SCALE_META := "map_item_click_base_scale"
const BASE_MODULATE_META := "map_item_click_base_modulate"
const TWEEN_META := "map_item_click_tween"
const HOVER_GLOW_NAME := "MapItemHoverGlow"
const RESOURCE_SHADER := preload("res://src/world/resource_tree_motion.gdshader")
## 悬浮资源点/角色/建筑共用的统一透明度倍率。
const HOVER_ALPHA_MULTIPLIER := 0.8
const HOVER_OUTLINE_SHADER := "shader_type canvas_item;\nvoid fragment() {\n\tfloat center = texture(TEXTURE, UV).a;\n\tvec2 step = TEXTURE_PIXEL_SIZE * 1.5;\n\tfloat edge = max(max(texture(TEXTURE, UV + vec2(step.x, 0.0)).a, texture(TEXTURE, UV - vec2(step.x, 0.0)).a), max(texture(TEXTURE, UV + vec2(0.0, step.y)).a, texture(TEXTURE, UV - vec2(0.0, step.y)).a));\n\tfloat outline = (1.0 - center) * edge;\n\tCOLOR = vec4(1.0, 1.0, 1.0, outline * 0.9);\n}"

## 静态共享 Shader 实例，杜绝为每个精灵重复编译 Shader 造成的卡顿与显存浪费
static var _shared_glow_shader: Shader = null

static func _get_shared_glow_shader() -> Shader:
	if _shared_glow_shader == null:
		_shared_glow_shader = Shader.new()
		_shared_glow_shader.code = HOVER_OUTLINE_SHADER
	return _shared_glow_shader


static func prepare(sprite: Sprite2D) -> void:
	if sprite.has_meta(TWEEN_META):
		var previous: Tween = sprite.get_meta(TWEEN_META)
		if previous and previous.is_valid():
			previous.kill()
	sprite.set_meta(BASE_SCALE_META, sprite.scale)
	if not sprite.has_meta(BASE_MODULATE_META):
		sprite.set_meta(BASE_MODULATE_META, sprite.modulate)
	sync_hover_glow(sprite)


static func set_hovered(sprite: Sprite2D, hovered: bool) -> void:
	if not is_instance_valid(sprite):
		return
	if not sprite.has_meta(BASE_MODULATE_META):
		return
	sync_hover_glow(sprite)
	var base_modulate: Color = sprite.get_meta(BASE_MODULATE_META)
	sprite.modulate = Color(base_modulate.r, base_modulate.g, base_modulate.b, base_modulate.a * HOVER_ALPHA_MULTIPLIER) if hovered else base_modulate
	var glow := sprite.get_node_or_null(HOVER_GLOW_NAME) as Sprite2D
	if glow:
		glow.visible = hovered


static func play(sprite: Sprite2D) -> void:
	if not sprite.has_meta(BASE_SCALE_META):
		prepare(sprite)
	var previous: Tween = null
	if sprite.has_meta(TWEEN_META):
		previous = sprite.get_meta(TWEEN_META)
	if previous and previous.is_valid():
		previous.kill()
	var base_scale: Vector2 = sprite.get_meta(BASE_SCALE_META)
	sprite.scale = base_scale
	var tween := sprite.create_tween()
	sprite.set_meta(TWEEN_META, tween)
	tween.tween_property(sprite, "scale", base_scale * 0.97, 0.04).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "scale", base_scale * 1.065, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "scale", base_scale, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


# 运转时拾取与轮廓共用机械层的当前帧。
static func visible_frame(sprite: Sprite2D) -> Sprite2D:
	var motion := sprite.get_node_or_null("BuildingActivity/Mechanism") as Sprite2D
	return motion if motion and motion.visible else sprite


static func sync_hover_glow(sprite: Sprite2D) -> void:
	var glow := sprite.get_node_or_null(HOVER_GLOW_NAME) as Sprite2D
	if glow == null:
		glow = Sprite2D.new()
		glow.name = HOVER_GLOW_NAME
		glow.z_index = -1
		var material := ShaderMaterial.new()
		if sprite.get_meta("display_kind", "") in ["tree", "stone", "grass"]:
			material.shader = RESOURCE_SHADER
			material.set_shader_parameter("halo", true)
		else:
			material.shader = _get_shared_glow_shader()
		glow.material = material
		glow.visible = false
		sprite.add_child(glow)
	sprite = visible_frame(sprite)
	glow.texture = sprite.texture
	glow.hframes = sprite.hframes
	glow.vframes = sprite.vframes
	glow.frame = sprite.frame
	glow.offset = sprite.offset
	glow.centered = sprite.centered
	glow.flip_h = sprite.flip_h
	glow.flip_v = sprite.flip_v
	glow.scale = Vector2.ONE
