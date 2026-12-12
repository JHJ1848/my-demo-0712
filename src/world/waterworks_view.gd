extends Node2D

## 世界坐标与 Roads 共用。只消费网格快照，施工、通行与入库均由业务层裁定。
const Grid := preload("res://src/world/build_grid.gd")
const FlowShader := preload("res://src/world/waterworks_flow.gdshader")
const ART := "res://assets/processed/main/waterworks/"
const DIRECTIONS := {Vector2i.RIGHT: "xp", Vector2i.LEFT: "xm", Vector2i.DOWN: "yp", Vector2i.UP: "ym"}
const PREVIEW_Z := (Grid.WORLD_COLUMNS - 1) * 8 + 2 # Main.WORLD_DEPTH_PREVIEW_Z_INDEX
const HALF_CHANNEL := 0.46 # 石沿仍在半宽 0.48 格的道路盖板内

class Site extends Node2D:
	var record: Dictionary
	var wheel: Sprite2D
	var trough: MeshInstance2D
	var plates: Node2D
	var crossings: Dictionary[Vector2i, Vector2i] = {}
	var outline: Node2D
	var meter: Node2D
	var contact: Node2D

var _grid: Grid
var _basis: Transform2D
var _textures: Dictionary[String, Texture2D] = {}
var _sites: Dictionary[int, Site] = {}
var _preview: Site
var _running: Dictionary[int, Sprite2D] = {}
var _channels: Dictionary[int, Site] = {}
var _flow := ShaderMaterial.new()
var _wake := ShaderMaterial.new()
var _dry := ShaderMaterial.new()
var _revision := -1
var _rate := 1.0
var _seconds := 0.0


func configure(grid: Grid) -> void:
	_grid = grid
	var zero := grid.cell_to_world_center(Vector2i.ZERO)
	_basis = Transform2D(grid.cell_to_world_center(Vector2i.RIGHT) - zero,
			grid.cell_to_world_center(Vector2i.DOWN) - zero, Vector2.ZERO)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_flow.shader = FlowShader
	_wake.shader = FlowShader
	_wake.set_shader_parameter("wheel_contact", true)
	_dry.shader = FlowShader
	_dry.set_shader_parameter("dry", true)
	_revision = grid.get_navigation_revision()
	set_process(false)


func sync(records: Dictionary) -> void:
	for id: int in _sites.keys():
		if not records.has(id):
			_remove_site(id)
	for id: int in records:
		var record: Dictionary = records[id]
		var site: Site = _sites.get(id)
		# 存档切换可能复用 id，进度原地更新则不重铺桥面与渠网。
		if site and not _same_route(site.record, record):
			_remove_site(id)
			site = null
		if not site:
			site = _build(record, false)
			_sites[id] = site
			if site.wheel:
				_channels[id] = site
			_set_complete(site, id, record.complete)
		elif site.record.complete != record.complete:
			_set_complete(site, id, record.complete)
		if site.record.progress != record.progress:
			site.record.progress = record.progress
			site.meter.queue_redraw()
	_watch_roads()


func _same_route(a: Dictionary, b: Dictionary) -> bool:
	return a.kind == b.kind and a.anchor == b.anchor and a.axis == b.axis and a.entry == b.entry \
		and a.exit == b.exit and a.cells == b.cells and a.channel == b.channel


func _remove_site(id: int) -> void:
	_running.erase(id)
	_channels.erase(id)
	_sites[id].free()
	_sites.erase(id)


func preview(plan: Dictionary) -> void:
	if _preview:
		if _preview.record == plan:
			return
		_preview.free()
		_preview = null
	if not plan.is_empty():
		_preview = _build(plan, true)
	_watch_roads()


func set_rate(rate: float) -> void:
	_rate = maxf(0.0, rate)


func _watch_roads() -> void:
	set_process(not _channels.is_empty() or (_preview != null and _preview.plates != null))
	_refresh_roads()


# 空场和纯桥场不调度。只有占地版本变化才重新检查已有渠格。
func _refresh_roads() -> void:
	var revision := _grid.get_navigation_revision()
	if _revision == revision:
		return
	_revision = revision
	for site: Site in _channels.values():
		_update_crossings(site)
	if _preview and _preview.plates:
		_update_crossings(_preview)


func _update_crossings(site: Site) -> void:
	var crossings: Dictionary[Vector2i, Vector2i] = {}
	var previous: Vector2i = site.record.anchor
	for cell: Vector2i in site.record.channel:
		if _grid.get_placement_at(cell).get("metadata", {}).get("kind") == "road":
			crossings[cell] = cell - previous
		previous = cell
	if crossings != site.crossings:
		site.crossings = crossings
		site.plates.queue_redraw()


func _process(delta: float) -> void:
	_refresh_roads()
	if _running.is_empty() or _rate == 0.0:
		return
	var previous := _frame()
	# 8 秒恰好 5 轮图集、水纹也整周期回绕。暂停时两者共用的相位不动。
	_seconds = fposmod(_seconds + delta * _rate, 8.0)
	_flow.set_shader_parameter("seconds", _seconds)
	_wake.set_shader_parameter("seconds", _seconds)
	var frame := _frame()
	if frame != previous:
		for id in _running:
			_running[id].frame = frame


func _frame() -> int:
	return floori(_seconds * 10.0) % 16


func _build(record: Dictionary, ghost: bool) -> Site:
	var site := Site.new()
	site.name = "Preview" if ghost else "Waterwork%d" % record.id
	site.record = record.duplicate(true)
	site.z_as_relative = false
	site.z_index = PREVIEW_Z if ghost else 0
	add_child(site)
	site.outline = Node2D.new()
	site.outline.name = "Footprint"
	site.outline.z_index = 1 if ghost else -6
	site.outline.draw.connect(_draw_footprint.bind(site, ghost))
	site.add_child(site.outline)
	# 选到陆地时只标光标格。已算出路线但缺料或不可达时仍显示整条红色方案。
	if ghost and not record.ok and not record.has("cells"):
		return site
	if record.kind == "wheel":
		_build_wheel(site, ghost)
	else:
		_build_bridge(site, ghost)
	if ghost:
		site.modulate = Color(0.76, 1.0, 0.88, 0.72) if record.ok else Color(1.0, 0.36, 0.30, 0.72)
	else:
		site.contact = Node2D.new()
		site.contact.name = "WaterContact"
		site.contact.z_index = -11 # 河面上、道路下，预览不投影
		if site.wheel:
			site.contact.material = _wake
		site.contact.draw.connect(_draw_contact.bind(site))
		site.add_child(site.contact)
		site.meter = Node2D.new()
		site.meter.name = "Progress"
		site.meter.z_index = PREVIEW_Z + 1
		site.meter.position = _grid.cell_to_world_center(record.anchor) + Vector2.UP * 70.0
		if not site.wheel:
			site.meter.position = _grid.cell_to_world_center(record.entry).lerp(_grid.cell_to_world_center(record.exit), 0.5) + Vector2.UP * 26.0
		site.meter.draw.connect(_draw_progress.bind(site))
		site.add_child(site.meter)
	return site


func _set_complete(site: Site, id: int, complete: bool) -> void:
	site.record.complete = complete
	site.outline.visible = not complete
	site.meter.visible = not complete
	site.contact.visible = complete
	if site.wheel:
		site.trough.material = _flow if complete else _dry
		site.wheel.frame = _frame() if complete else 0
		if complete:
			_running[id] = site.wheel
		else:
			_running.erase(id)
	for child in site.get_children():
		if child != site.meter and child != site.outline:
			child.self_modulate = Color.WHITE if complete else Color(1.0, 0.83, 0.55, 0.52)


func _sprite(site: Site, cell: Vector2i, key: String, depth: int) -> Sprite2D:
	var part := Sprite2D.new()
	# 与西河一样只取正式运行图。悬停换格时复用同朝向的图集，不重复解码。
	if not _textures.has(key):
		_textures[key] = load(ART + key + ".png")
	part.texture = _textures[key]
	part.position = _grid.cell_to_world_center(cell)
	part.scale = Vector2.ONE * 0.5
	part.z_index = depth
	site.add_child(part)
	return part


func _build_bridge(site: Site, ghost: bool) -> void:
	var r := site.record
	var axis: Vector2i = r.axis
	var suffix := "-x" if axis.x else "-y"
	var material: String = r.kind.get_slice("_", 0)
	# 按屏幕远到近铺设，接岸只在两端各放一次。桥上工人始终在桥面之上。
	var cells: Array = [r.entry] + r.cells + [r.exit]
	if axis.x + axis.y < 0:
		cells.reverse()
	for cell: Vector2i in cells:
		var segment := "-end" if cell == r.entry or cell == r.exit else "-bridge"
		_sprite(site, cell, material + segment + suffix, 0 if ghost else -8)


func _build_wheel(site: Site, ghost: bool) -> void:
	var r := site.record
	var cell: Vector2i = r.anchor
	# 对齐 Main 单格静态实体深度，工人同格时高一层。
	var depth := (Grid.WORLD_COLUMNS + cell.x + cell.y) * 4
	site.wheel = _sprite(site, cell, "wheel-" + DIRECTIONS[r.axis], 0 if ghost else depth)
	site.wheel.name = "Wheel"
	site.wheel.hframes = 4
	site.wheel.vframes = 4
	site.wheel.offset = Vector2(0, -48) # 单帧 (128,176) 落在湿格中心
	site.trough = MeshInstance2D.new()
	site.trough.name = "Channel"
	site.trough.mesh = _channel_mesh(r)
	site.trough.material = _flow
	site.trough.z_index = -2 if ghost else -9
	site.add_child(site.trough)
	site.plates = Node2D.new()
	site.plates.name = "RoadCovers"
	site.plates.z_index = -1 if ghost else -8
	site.plates.draw.connect(_draw_plates.bind(site))
	site.add_child(site.plates)
	_update_crossings(site)


# 横断面按格空间法线生成，再投影到世界。转角共享一对斜接顶点，UV.x 始终沿引水方向递增。
func _channel_mesh(record: Dictionary) -> ArrayMesh:
	var cells: Array = record.channel
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	var direction := Vector2(record.axis)
	var normal := Vector2(-direction.y, direction.x)
	for i in range(-1, cells.size() + 1):
		var center: Vector2
		var cross := normal
		var distance := float(i)
		if i == -1:
			center = _grid.cell_to_world_center(record.entry) - _basis * direction * 0.5
			distance = -0.5
		elif i == cells.size():
			center = _grid.cell_to_world_center(record.exit) + _basis * direction * 0.5
			distance -= 0.5
		else:
			center = _grid.cell_to_world_center(cells[i])
			if i + 1 < cells.size():
				direction = Vector2(cells[i + 1] - cells[i])
				var next_normal := Vector2(-direction.y, direction.x)
				if next_normal != normal:
					cross += next_normal
				normal = next_normal
		for side in [-1.0, 1.0]:
			points.append(center + _basis * cross * (side * HALF_CHANNEL))
			uv.append(Vector2(distance, side))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return mesh


func _draw_contact(site: Site) -> void:
	var r := site.record
	var axis := Vector2(r.axis)
	var along := _basis * axis
	if site.wheel:
		# 局部 UV 的 +X 朝向河心，只在桨叶入水侧显出碎浪。
		var center := _grid.cell_to_world_center(r.anchor) + Vector2.DOWN * 2.0
		var across := _basis * Vector2(-axis.y, axis.x)
		var uv := PackedVector2Array([Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)])
		var corners := PackedVector2Array()
		for p in uv:
			corners.append(center + (across * p.y - along * p.x) * 1.55)
		site.contact.draw_primitive(corners, PackedColorArray([Color.WHITE]), uv)
	else:
		# 以一整跨绘制静态软影，避免每个桥段接缝处叠黑。两端收在湿格内。
		var start := _grid.cell_to_world_center(r.cells.front()) + Vector2.DOWN * 6.0
		var end := _grid.cell_to_world_center(r.cells.back()) + Vector2.DOWN * 6.0
		for i in 5:
			var extent := along * (0.48 - 0.055 * i)
			site.contact.draw_line(start - extent, end + extent, Color(0.03, 0.12, 0.13, 0.065), 32.0 - i * 3.0, true)


func _draw_plates(site: Site) -> void:
	var layer := site.plates
	for cell in site.crossings:
		var direction := Vector2(site.crossings[cell])
		# 横板完整覆盖渠口，榫缝与两道铁箍仍跟随所在格投影。
		var center := _grid.cell_to_world_center(cell)
		var along := _basis * direction
		var across := _basis * Vector2(-direction.y, direction.x)
		for i in 4:
			var a := center + along * (i * 0.25 - 0.5)
			var b := a + along * 0.25
			var v := across * 0.48
			layer.draw_colored_polygon(PackedVector2Array([a - v, b - v, b + v, a + v]), Color("ad8354") if i % 2 else Color("92693f"))
			layer.draw_line(a - v, a + v, Color("503825"), 0.85, true)
			layer.draw_line(a - v + along * 0.05, a + v + along * 0.05, Color("e0bc82"), 0.55, true)
		for side in [-0.36, 0.36]:
			var edge: Vector2 = center + across * side
			layer.draw_line(edge - along * 0.5, edge + along * 0.5, Color("514d41"), 1.35, true)


func _draw_footprint(site: Site, ghost: bool) -> void:
	var r := site.record
	var valid: bool = not ghost or r.ok
	var color := Color("ffbf59") if not ghost else (Color("84ffd1") if valid else Color("ff5447"))
	var cells: Array = [r.hover] if not r.has("cells") else [r.entry] + r.cells
	if r.has("exit") and r.exit != r.entry:
		cells.append(r.exit)
	for cell: Vector2i in cells:
		var center := _grid.cell_to_world_center(cell)
		var corners := PackedVector2Array()
		for delta in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			corners.append(center + _basis * delta)
		site.outline.draw_colored_polygon(corners, Color(color, 0.16 if valid else 0.46))
		corners.append(corners[0])
		site.outline.draw_polyline(corners, color, 1.25, true)
		if not valid and cell == r.hover:
			site.outline.draw_line(center - Vector2(4, 4), center + Vector2(4, 4), color, 2.0)
			site.outline.draw_line(center - Vector2(4, -4), center + Vector2(4, -4), color, 2.0)


func _draw_progress(site: Site) -> void:
	site.meter.draw_rect(Rect2(-20, -3, 40, 6), Color("362719"))
	site.meter.draw_rect(Rect2(-19, -2, 38 * site.record.progress, 4), Color("ffbf58"))
	site.meter.draw_rect(Rect2(-20, -3, 40, 6), Color("efd2a2"), false, 0.8)
