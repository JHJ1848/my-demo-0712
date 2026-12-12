extends Node2D

const Art = preload("res://src/world/foundation_art.gd")
const Feedback = preload("res://src/world/map_item_click_feedback.gd")

# 烟口坐标基于整帧左上角。住宅按四张原画标定，加工厂由母模投影导出。
const HOUSE := [
	Vector2(145.3, 17.6) / 320.0, Vector2(212.7, 39.6) / 320.0,
	Vector2(174.6, 78.5) / 320.0, Vector2(107.3, 56.5) / 320.0,
]
const MILL := [Vector2(.4708,.0787), Vector2(.7154,.2052), Vector2(.5292,.3714), Vector2(.2846,.2448)]
# 四向模型的烟口像素，以 320×320 静帧为基准。
const MODEL_STACKS := {
	2: [Vector2(152, 33), Vector2(221, 63), Vector2(168, 103), Vector2(99, 72)],
	14: [Vector2(165, 30), Vector2(224, 71), Vector2(155, 105), Vector2(96, 65)],
}
const STACKS := {
	3: [Vector2(.278,.09)],
	4: [Vector2(.364,.278), Vector2(.496,.228)],
	8: [Vector2(.668,.21)], 9: [Vector2(.659,.20)],
}
# 旧厂固定烟团的裁区和烟口中心。只合成一次运行时遮罩，拾取、描边和停工共用同一轮廓。
const BAKED := {
	"item-005.png": [[Rect2i(95,0,44,93), Vector2i(117,92)], [Rect2i(139,0,80,76), Vector2i(160,75)]],
	"item-009.png": [[Rect2i(178,0,86,67), Vector2i(207,66)]],
	"item-010.png": [[Rect2i(182,0,100,65), Vector2i(213,64)]],
}
static var _clean := {}
static var _puff: GradientTexture2D
static var _fade: Gradient
static var _growth: Curve
var _motion: Sprite2D
var _stacks: Array[CPUParticles2D] = []
var _running := false
var _elapsed := 0.0


static func still(path: String) -> Texture2D:
	var cuts: Array = BAKED.get(path.get_file(), [])
	if cuts.is_empty():
		return load(path)
	if not _clean.has(path):
		var image := (load(path) as Texture2D).get_image()
		for cut in cuts:
			image.fill_rect(cut[0], Color(0, 0, 0, 0))
			for y in range(-6, 7):
				for x in range(-14, 15):
					var radius := Vector2(x / 14.0, y / 6.0).length()
					if radius <= 1.0:
						image.set_pixelv(cut[1] + Vector2i(x,y), Color("#332820") if radius < .81 else Color("#916946"))
		image.fix_alpha_edges()
		image.generate_mipmaps()
		_clean[path] = ImageTexture.create_from_image(image)
	return _clean[path]


static func attach(sprite: Sprite2D, index: int, turns: int) -> void:
	if index not in [0, 10, 13] and not STACKS.has(index) and not Art.MODELS.has(index):
		return
	var activity = sprite.get_node_or_null("BuildingActivity")
	if activity == null:
		activity = new()
		activity.name = "BuildingActivity"
		sprite.add_child(activity)
		activity.set_process(false)
	activity._align(sprite, index, turns)


func _align(sprite: Sprite2D, index: int, turns: int) -> void:
	if index in [10, 13] or Art.MODELS.has(index):
		if not _motion:
			_motion = Sprite2D.new()
			_motion.name = "Mechanism"
			_motion.hframes = 6 if Art.MODELS.has(index) else 8
			_motion.visible = false
			add_child(_motion)
		_motion.texture = load(sprite.texture.resource_path.get_basename() + "-working.png")
		# 六列模型为四行，旧矿井和加工厂仍沿用八列图集。
		_motion.vframes = _motion.texture.get_height() / sprite.texture.get_height()
		_motion.offset = sprite.offset
		_motion.flip_h = sprite.flip_h
	var mouths: Array = STACKS.get(index, [])
	if index == 0:
		mouths = [HOUSE[turns]]
	elif index == 13:
		mouths = [MILL[turns]]
	elif MODEL_STACKS.has(index):
		mouths = [MODEL_STACKS[index][turns] / 320.0]
	for i in mouths.size():
		if i >= _stacks.size():
			_stacks.append(_make_stack(index == 0))
		var uv: Vector2 = mouths[i]
		if sprite.flip_h:
			uv.x = 1.0 - uv.x
		var stack := _stacks[i]
		stack.position = sprite.get_rect().position + uv * sprite.get_rect().size
		stack.scale = Vector2.ONE * sprite.texture.get_width() / 320.0
		stack.restart()
		stack.emitting = _running
	if index == 0:
		set_running(true)


# 静帧继续作为存档、详情和布局基准。只在实际开工时显示机械层。
func set_running(value: bool) -> void:
	if value == _running:
		return
	_running = value
	for stack in _stacks:
		stack.emitting = value
	if _motion:
		var sprite := get_parent() as Sprite2D
		_motion.visible = value
		sprite.self_modulate.a = 0.0 if value else 1.0
		_elapsed = 0.0
		_motion.frame = 0
		set_process(value)
		Feedback.sync_hover_glow(sprite)


func _process(delta: float) -> void:
	_elapsed += delta * (10.0 if _motion.hframes == 6 else 8.0)
	var next := floori(_elapsed) % (_motion.hframes * _motion.vframes)
	if next != _motion.frame:
		_motion.frame = next
		(get_parent().get_node("MapItemHoverGlow") as Sprite2D).frame = next


func _make_stack(domestic: bool) -> CPUParticles2D:
	if not _puff:
		_puff = GradientTexture2D.new()
		_puff.width = 32
		_puff.height = 32
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(.5,.5)
		_puff.fill_to = Vector2(1,.5)
		_puff.gradient = Gradient.new()
		_puff.gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0)])
		_fade = Gradient.new()
		_fade.set_color(0, Color(1,1,1,0))
		_fade.add_point(.17, Color(1,1,1,.74))
		_fade.set_color(2, Color(1,1,1,0))
		_growth = Curve.new()
		_growth.add_point(Vector2(0,.23))
		_growth.add_point(Vector2(1,1))
	var stack := CPUParticles2D.new()
	stack.emitting = false
	stack.local_coords = true
	stack.amount = 12
	stack.lifetime = 1.9
	stack.texture = _puff
	stack.color = Color("#fff1dc") if domestic else Color("#c0b6a9")
	stack.color_ramp = _fade
	stack.scale_amount_curve = _growth
	stack.scale_amount_min = 1.2
	stack.scale_amount_max = 2.0
	stack.direction = Vector2.UP
	stack.spread = 13
	stack.initial_velocity_min = 32
	stack.initial_velocity_max = 46
	stack.gravity = Vector2(21, -7)
	add_child(stack)
	return stack
