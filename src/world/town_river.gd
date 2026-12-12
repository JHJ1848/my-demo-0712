extends Node2D

const Grid := preload("res://src/world/build_grid.gd")
const RiverShader := preload("res://src/world/town_river.gdshader")
const BankTexture := preload("res://assets/processed/main/water/river-bank.png")
const BankShader := preload("res://src/world/river_bank.gdshader")
const PROJECTION := Vector2(1.0, Grid.ISOMETRIC_HALF_HEIGHT_RATIO)
const STEP := 6.0
const BANK := 38.0
const MOUTH := Vector2(-618, -126)
const INLET := Vector2(-746, -222)
const MOUTH_WIDTH := 3.2
const INVALID := -1
const DRY := 0
const SINGLE := 1
const CURRENT := 2

## 每个断面为地平面位置、贝塞尔切线、满河宽度（米）。出口延伸到镜头边界之外。
const MAIN := [
	[Vector2(-187, -772), Vector2(-16, 148), 7.8],
	[Vector2(-368, -473), Vector2(-145, 77), 3.6],
	[MOUTH, Vector2(-12, 170), 6.7],
	[Vector2(-445, 217), Vector2(2, 176), 4.4],
	[Vector2(-768, 678), Vector2(12, 207), 7.5],
	[Vector2(-589, 1062), Vector2(90, 154), 5.2],
	[Vector2(-688, 1650), Vector2(-134, 207), 9.2],
	[Vector2(-555, 2230), Vector2(190, 175), 5.5],
	[Vector2(-262, 2710), Vector2(-22, 208), 8.0],
	[Vector2(-634, 3360), Vector2(-60, 295), 6.0],
	[Vector2(-497, 4050), Vector2(-52, 278), 10.5],
	[Vector2(-731, 5100), Vector2(-75, 333), 11.0],
]
const TRIBUTARY := [
	[Vector2(-800, -594), Vector2(0, 82), 5.5],
	[Vector2(-844, -360), Vector2(11, 74), 1.9],
	[INLET, Vector2(48, 36), MOUTH_WIDTH],
	[MOUTH, Vector2(48, 36), MOUTH_WIDTH],
]

static var _saved_masks := {}
var _sprites: Array[Dictionary] = []


## 早期单河、双泉档都只记了 west_river。只对未标版本的存档按完整占地辨别河形。
static func resolve_layout(registry: WorldElementRegistry, metadata: Dictionary) -> int:
	var wet = metadata.get("west_river", false)
	if not wet is bool:
		return INVALID
	var version = metadata.get("west_river_version", DRY)
	if not (version is int or version is float):
		return INVALID
	if not wet:
		return DRY if version == DRY else INVALID
	if metadata.has("west_river_version"):
		if version != SINGLE and version != CURRENT:
			return INVALID
		return int(version) if _fits(registry, int(version)) else INVALID
	if _fits(registry, CURRENT):
		return CURRENT
	return SINGLE if _fits(registry, SINGLE) else INVALID


## 首页预检发生在 Main 入树之前。用相同的格心采样生成只读掩码，不改活动地图或候选档。
static func _fits(registry: WorldElementRegistry, layout: int) -> bool:
	if not _saved_masks.has(layout):
		var grid := Grid.new()
		grid.world_origin = Vector2.ZERO
		if layout == CURRENT:
			_sample_channel(grid, TRIBUTARY, false)
		_sample_channel(grid, MAIN, layout == SINGLE)
		_saved_masks[layout] = grid.water_cells
		grid.free()
	var wet: Dictionary = _saved_masks[layout]
	for kind in ["building", "road", "decoration"]:
		for element in registry.elements_by_kind_readonly(kind, "main"):
			var cell: Array = element.get("cell", [])
			var size: Array = element.get("footprint", [1, 1])
			if cell.size() != 2 or size[0] > Grid.WORLD_COLUMNS or size[1] > Grid.WORLD_ROWS:
				return false
			for y in int(size[1]):
				for x in int(size[0]):
					if wet.has(Vector2i(cell[0] + x, cell[1] + y)):
						return false
	return true


## 两条河共享一张程序噪声贴图和同一份禁建格，先铺支流，再在汇口混合主河。
func build(grid: Grid, layout := CURRENT) -> void:
	name = "WestRiver"
	z_index = -15
	position = grid.world_origin
	var noise := FastNoiseLite.new()
	noise.frequency = 0.12
	noise.fractal_octaves = 3
	var image := noise.get_seamless_image(256, 256)
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	if layout == CURRENT:
		_add_channel(grid, TRIBUTARY, texture, true, false)
	_add_channel(grid, MAIN, texture, false, layout == SINGLE)
	# 两处出泉口用不同的岩组围合，汇口留出可辨认的缓流浅滩。
	var rng := RandomNumberGenerator.new()
	rng.seed = 172
	_sprite(Vector2(-217, -835), 4, Vector2.DOWN, rng)
	_sprite(Vector2(-179, -845), 3, Vector2.DOWN, rng)
	_sprite(Vector2(-244, -823), 1, Vector2.DOWN, rng)
	if layout == SINGLE:
		_build_bank(texture)
		return
	_sprite(Vector2(-778, -630), 3, Vector2.DOWN, rng)
	_sprite(Vector2(-740, -618), 0, Vector2.DOWN, rng)
	_sprite(Vector2(-603, -83), 4, Vector2(0.4, 0.92), rng)
	_sprite(Vector2(-561, -140), 0, Vector2.DOWN, rng)
	_sprite(Vector2(-584, -184), 2, Vector2.DOWN, rng)
	_build_bank(texture)


## 单河版使用原来六个控制点及两端潭口的半径函数，保留原来的 794 格。
static func _sample_channel(grid: Grid, knots: Array, single: bool) -> Array[Dictionary]:
	if single:
		knots = knots.slice(0, 6)
	var course := Curve2D.new()
	for knot in knots:
		course.add_point(knot[0], -knot[1], knot[1])
	var offsets := PackedFloat32Array()
	for knot in knots:
		offsets.append(course.get_closest_offset(knot[0]))
	var length := course.get_baked_length()
	var sections: Array[Dictionary] = []
	var segment := 0
	var travel := 0.0
	# 地平面上一格的边长是菱形半宽的 √2 倍。
	var half_meter := grid.cell_size / sqrt(2.0)
	var count := ceili(length / STEP)
	for i in range(-24, count + 1):
		var s := length * i / count
		var frame := course.sample_baked_with_rotation(maxf(0.0, s))
		var center := frame.origin + frame.x * minf(0.0, s)
		if segment + 2 < knots.size() and s > offsets[segment + 1]:
			segment += 1
		var blend := smoothstep(offsets[segment], offsets[segment + 1], s)
		var width := lerpf(knots[segment][2], knots[segment + 1][2], blend)
		var radius := width * half_meter
		if single:
			var offset := maxf(s, 0.0)
			var channel := 62.0 + 10.0 * sin(offset * 0.013) + 6.0 * sin(offset * 0.034) + 3.0 * cos(offset * 0.077)
			radius = lerpf(93.0, channel, smoothstep(0.0, 144.0, minf(offset, length - offset)))
		# 弧长按断面宽度累积为等时坐标，窄段加速、宽潭减速，过弯和变宽处保持相位连续。
		if i > 0:
			travel += length / count * width / 5.0
		if i >= 0:
			_mark_water(grid, center, radius)
		sections.append({"s": s, "frame": frame, "center": center, "radius": radius,
			"flow": s if i < 0 or single else travel})
	return sections


func _add_channel(grid: Grid, knots: Array, texture: Texture2D, branch: bool, single: bool) -> void:
	var points := PackedVector2Array()
	var coords := PackedVector2Array()
	var colors := PackedColorArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = 712 if branch else 713
	var next_tuft := 0.0
	var next_rock := 165.0
	var sections := _sample_channel(grid, knots, single)
	for section in sections:
		var s: float = section.s
		var frame: Transform2D = section.frame
		var center: Vector2 = section.center
		var radius: float = section.radius
		for side: float in [-1.0, 1.0]:
			var across := side * (radius + BANK)
			points.append((center + frame.y * across) * PROJECTION)
			coords.append(Vector2(section.flow, across))
			colors.append(Color(radius / 128.0, 0, 0))
		if s >= next_tuft:
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var bank := center + frame.y * side * (radius - 5.0)
			if bank.distance_to(MOUTH) > 120.0:
				var kind := 0 if rng.randf() < 0.46 else 1
				_sprite(bank, kind, frame.x, rng)
				if radius > 49.0 and rng.randf() < 0.48:
					_sprite(bank + frame.x * 32.0 - frame.y * side * 23.0, 2, frame.x, rng)
			next_tuft += rng.randf_range(86, 186)
		if s >= next_rock:
			if radius > 38.0 and center.distance_to(MOUTH) > 80.0:
				var rock := center + frame.y * radius * rng.randf_range(-0.38, 0.38)
				_sprite(rock, rng.randi_range(3, 5), frame.x, rng)
			next_rock += rng.randf_range(200, 402)
	if single:
		# 末端接两个四分之一圆扇面，UV 横距从潭心向外递增，水线沿圆弧自然收口。
		var end: Dictionary = sections.back()
		var frame: Transform2D = end.frame
		for side: float in [-1.0, 1.0]:
			for i in 17:
				var angle := PI * (i - 16 if side < 0.0 else i) / 32.0
				var rim: Vector2 = Vector2.from_angle(angle) * (end.radius + BANK)
				points.append(frame.origin * PROJECTION)
				points.append((frame * rim) * PROJECTION)
				coords.append(Vector2(end.flow, 0))
				coords.append(Vector2(end.flow + rim.x, side * (end.radius + BANK)))
				colors.append(Color(end.radius / 128.0, 0, 0))
				colors.append(colors[-1])
	var water := ShaderMaterial.new()
	water.shader = RiverShader
	water.set_shader_parameter("grain", texture)
	water.set_shader_parameter("tributary", branch or single)
	water.set_shader_parameter("mouth", MOUTH)
	water.set_shader_parameter("inlet", INLET)
	water.set_shader_parameter("inlet_radius", MOUTH_WIDTH * grid.cell_size / sqrt(2.0))
	var surface := MeshInstance2D.new()
	surface.name = "Tributary" if branch else "Current"
	surface.mesh = _strip(points, colors, coords)
	surface.material = water
	add_child(surface)


func _strip(points: PackedVector2Array, colors: PackedColorArray, uv: PackedVector2Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return surface


## 只在建图时扫描河道附近的格心。留出半格岸边，水面波动不改变寻路或建造判定。
static func _mark_water(grid: Grid, center: Vector2, radius: float) -> void:
	var nearest := grid.world_to_cell(grid.world_origin + center * PROJECTION)
	var margin := radius + grid.cell_size
	var reach := ceili(margin / (grid.cell_size * sqrt(2.0)))
	var area := Rect2i(nearest, Vector2i.ONE).grow(reach).intersection(Rect2i(Grid.MIN_CELL, Grid.MAX_CELL - Grid.MIN_CELL + Vector2i.ONE))
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			var p := (grid.cell_to_world_center(cell) - grid.world_origin) / PROJECTION
			if p.distance_squared_to(center) <= margin * margin:
				grid.water_cells[cell] = true


func _sprite(foot: Vector2, kind: int, direction: Vector2, rng: RandomNumberGenerator) -> void:
	_sprites.append({
		"foot": foot * PROJECTION,
		"size": rng.randf_range(48, 60 if kind == 2 else 73),
		"data": Color(kind, rng.randf(), direction.x, direction.y),
	})


## 一批绘制所有透明精灵。近岸压住远岸，水流只改变石脚的浪花方向，不旋转模型。
func _build_bank(noise: Texture2D) -> void:
	_sprites.sort_custom(func(a, b): return a.foot.y < b.foot.y)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	batch.mesh = quad
	batch.instance_count = _sprites.size()
	for i in _sprites.size():
		var sprite := _sprites[i]
		var pose := Transform2D.IDENTITY.scaled(Vector2.ONE * sprite.size)
		pose.origin = sprite.foot
		batch.set_instance_transform_2d(i, pose)
		batch.set_instance_custom_data(i, sprite.data)
	var bank := MultiMeshInstance2D.new()
	bank.name = "RiverBank"
	bank.multimesh = batch
	bank.texture = BankTexture
	var bank_material := ShaderMaterial.new()
	bank_material.shader = BankShader
	bank_material.set_shader_parameter("grain", noise)
	bank.material = bank_material
	add_child(bank)
	_sprites.clear()
