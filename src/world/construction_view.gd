extends RefCounted

const Stages = preload("res://src/world/construction_stages.gd")
const Site = preload("res://src/world/animated_building_sprite.gd")


## 同朝向工地和预览复用 Godot 的资源缓存。末栋释放后不再持有整张图集。
static func sheet(view: Texture2D) -> Texture2D:
	return load(Stages.sheet_path(view.resource_path)) as Texture2D


## 预览已经按目标朝向的成品图定好投影，不能复制原朝向的基点。
static func preview_site(preview: Sprite2D, site: Site, index: int, adjustment: float) -> void:
	if Stages.is_staged(index):
		preview.texture = sheet(preview.texture)
	elif site.total_frames > 1:
		preview.texture = site.texture
		preview.scale = site.scale
		preview.offset = site.offset
	elif not site.fixed_base:
		preview.offset.y += adjustment
	preview.hframes = site.hframes
	preview.vframes = site.vframes
	preview.frame = site.frame


## 仅真实竣工触发。尘粒沿两条近侧地基散开，继承建筑层的暂停，结束即释放。
static func settle(building: Sprite2D, half_size: Vector2) -> void:
	var dust := CPUParticles2D.new()
	dust.name = "ConstructionDust"
	dust.emitting = false
	dust.one_shot = true
	dust.amount = 16
	dust.lifetime = 0.48
	dust.explosiveness = 0.88
	dust.local_coords = true
	var points := PackedVector2Array()
	for i in range(-8, 9):
		var t := float(i) / 10.0
		points.append(Vector2(t, -absf(t)) * half_size / building.scale)
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_POINTS
	dust.emission_points = points
	var puff := GradientTexture2D.new()
	puff.width = 32
	puff.height = 32
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1, 0.5)
	puff.gradient = Gradient.new()
	puff.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	dust.texture = puff
	dust.color_ramp = Gradient.new()
	dust.color_ramp.colors = PackedColorArray([Color("#d5b88d88"), Color("#e1ccaa00")])
	dust.direction = Vector2.UP
	dust.spread = 50
	dust.initial_velocity_min = 20
	dust.initial_velocity_max = 42
	dust.gravity = Vector2(0, 36)
	dust.finished.connect(dust.queue_free)
	building.add_child(dust)
	dust.emitting = true
