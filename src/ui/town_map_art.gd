extends Node2D

## 地物与人物各自保留绘制命令。画布原点在世界中心，平移只修改父变换。
const Mark = preload("res://src/world/gather_mark_status_icon.gd")
const Construction = preload("res://src/world/animated_building_sprite.gd")
const Assets = preload("res://src/ui/panel_assets.gd")
const Grid = preload("res://src/world/build_grid.gd")
var terrain := Polygon2D.new()
var waterLayer := Node2D.new()
var _channels := Node2D.new()
var _decks := Node2D.new()
var _wheels := Node2D.new()
var _waterView: Node2D
var _detailedWater := false
var _grid: Grid
var _waterRevision := -1
var _waterState := {}
var _waterIcons := {}
var roads := Node2D.new()
var resources := Node2D.new()
var buildings := Node2D.new()
var workers := Node2D.new()
var world: Node2D
var markers: Dictionary
var groups := {}
var _dirty := {}
var _sampleTime := 0.0
var _workerPositions := {}
var _scaleFactor := 1.0
var _expanded := false
var stats := {"static_redraws": 0, "road_redraws": 0, "building_redraws": 0, "worker_redraws": 0, "layer_scans": 0,
	"water_redraws": 0, "waterworks": 0, "channel_cells": 0, "bridge_cells": 0}


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	terrain.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	terrain.color = Color("70915b")
	add_child(terrain)
	# 浅渠在路面下，桥头压住接岸路面，水车在桥前，工人在最上层。
	add_child(waterLayer)
	add_child(_channels)
	waterLayer.draw.connect(_paintWaterworks)
	_decks.y_sort_enabled = true
	_wheels.y_sort_enabled = true
	for layer: Node2D in [roads, resources, buildings, workers]:
		add_child(layer)
		if layer == roads:
			add_child(_decks)
		elif layer == buildings:
			add_child(_wheels)
		groups[layer] = []
		layer.draw.connect(_paint.bind(layer))


func bind_world(source: Node2D, elements: Dictionary) -> void:
	markers = elements
	if source == world:
		refresh()
		return
	world = source
	_grid = world.get_node("BuildGrid")
	_waterView = world.get_node("Waterworks")
	_syncWaterworks()
	terrain.texture = world.get_node("Background").texture
	terrain.color = Color.WHITE
	# 河道没有静态 PNG。只共享现有网格、材质和岸边实例，不复制模拟逻辑。
	var river := world.get_node_or_null("WestRiver")
	if river:
		terrain.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		for part in river.get_children():
			var view: Node2D
			if part is MeshInstance2D:
				view = MeshInstance2D.new()
				view.mesh = part.mesh
			elif part is MultiMeshInstance2D:
				view = MultiMeshInstance2D.new()
				view.multimesh = part.multimesh
				view.texture = part.texture
			else:
				continue
			view.material = part.material
			view.name = part.name
			view.transform = river.transform * part.transform
			terrain.add_child(view)
	for key in ["Roads", "Decorations", "Buildings", "Roles"]:
		world.get_node(key).child_order_changed.connect(_invalidate.bind(key))
	refresh()


func refresh() -> void:
	if world:
		for key in ["Roads", "Decorations", "Buildings", "Roles"]:
			_invalidate(key)


func _invalidate(key: String) -> void:
	# 一次建拆可能连续增删多个孩子，等外观、朝向与业务元数据写完后一次重建。
	if _dirty.is_empty():
		_rebuild.call_deferred()
	_dirty[key] = true


func _rebuild() -> void:
	if not is_instance_valid(world):
		return
	if _dirty.has("Roads"):
		var tiles: Array[Sprite2D] = []
		for item in world.get_node("Roads").get_children():
			if item is Sprite2D:
				tiles.append(item)
				if not item.item_rect_changed.is_connected(roads.queue_redraw):
					item.item_rect_changed.connect(roads.queue_redraw)
			elif item.name != &"RoutePreviewLayer" and item.get_child_count() and item.get_child(0).has_meta("road_cell"):
				tiles.append(item.get_child(0))
		groups[roads] = tiles
		roads.queue_redraw()
	if _dirty.has("Decorations"):
		var nature: Array[Sprite2D] = []
		for item in world.get_node("Decorations").get_children():
			if item is Sprite2D and item.has_meta("registry_id"):
				nature.append(item)
				if not item.texture_changed.is_connected(resources.queue_redraw):
					item.texture_changed.connect(resources.queue_redraw)
		nature.sort_custom(_frontLast)
		groups[resources] = nature
		resources.queue_redraw()
	if _dirty.has("Buildings") or _dirty.has("Roles"):
		# 广场和工人同在 Roles；注册表 role_N 是去重的占地格，不是人物 ID。
		var structures: Array[Sprite2D] = []
		var people: Array[Sprite2D] = []
		for key in ["Buildings", "Roles"]:
			for item in world.get_node(key).get_children():
				if not item is Sprite2D:
					continue
				if item.has_meta("worker_id"):
					people.append(item)
				elif item.has_meta("placement_id"):
					structures.append(item)
					if not item.texture_changed.is_connected(buildings.queue_redraw):
						item.texture_changed.connect(buildings.queue_redraw)
						item.frame_changed.connect(buildings.queue_redraw)
		structures.sort_custom(_frontLast)
		groups[buildings] = structures
		groups[workers] = people
		_workerPositions.clear()
		buildings.queue_redraw()
		workers.queue_redraw()
	stats.layer_scans += 1
	_dirty.clear()


func _frontLast(a: Sprite2D, b: Sprite2D) -> bool:
	return a.position.y < b.position.y


func _process(delta: float) -> void:
	if _grid and _waterRevision != _grid.get_navigation_revision():
		_syncWaterworks()
	_sampleTime += delta
	if _sampleTime < 0.1 or not is_visible_in_tree():
		return
	_sampleTime = 0.0
	# 固定采用各自的正面行走帧。只在缩略图位置有变化时更新，原地待机不刷图。
	for item in groups[workers]:
		if not is_instance_valid(item):
			continue
		var sprite: Sprite2D = item
		var point := (sprite.position * _scaleFactor).round()
		if _workerPositions.get(sprite) != point:
			_workerPositions[sprite] = point
			workers.queue_redraw()


func layout(bounds: Rect2, pixels: Vector2, expanded: bool, zoom: float) -> void:
	position = -bounds.get_center() * pixels
	scale = pixels
	_scaleFactor = pixels.x
	_expanded = expanded
	var detailed := expanded and zoom >= 4.0
	if detailed != _detailedWater:
		_detailedWater = detailed
		_rebuildWaterDetails()
	var c := bounds.get_center()
	terrain.polygon = PackedVector2Array([Vector2(c.x, bounds.position.y), Vector2(bounds.end.x, c.y),
		Vector2(c.x, bounds.end.y), Vector2(bounds.position.x, c.y)])
	terrain.uv = terrain.polygon
	terrain.position = Vector2.ZERO
	waterLayer.queue_redraw()
	for layer: Node2D in groups:
		layer.queue_redraw()


## 仅在网格占用版本变化时核对设施。道路变化、施工秒拍与移动相机均无需重画渠道。
func _syncWaterworks() -> void:
	_waterRevision = _grid.get_navigation_revision()
	var state := {}
	for id in _grid.waterworks:
		state[id] = _grid.waterworks[id].complete
	if state != _waterState:
		_waterState = state
		if _detailedWater:
			_rebuildWaterDetails()
		waterLayer.queue_redraw()


## 仅在远近景切换或设施变更时取一次实景。沿用原图的足点、轴向、桥头和渠网，
## 不复制施工脚本，也不订阅水车动画。水渠与场景共享材质，暂停及水色一致。
func _rebuildWaterDetails() -> void:
	for layer: Node2D in [_channels, _decks, _wheels]:
		for child in layer.get_children():
			child.free()
	if not _detailedWater:
		return
	for id in _waterState:
		var site := _waterView.get_node("Waterwork%d" % id)
		for part in site.get_children():
			if part is MeshInstance2D:
				var channel := MeshInstance2D.new()
				channel.mesh = part.mesh
				channel.material = part.material
				channel.transform = part.global_transform
				channel.self_modulate = part.self_modulate
				_channels.add_child(channel)
			elif part is Sprite2D:
				var sprite := Sprite2D.new()
				sprite.texture = part.texture
				sprite.transform = part.global_transform
				sprite.offset = part.offset
				sprite.hframes = part.hframes
				sprite.vframes = part.vframes
				sprite.self_modulate = part.self_modulate
				var layer := _wheels if part.name == &"Wheel" else _decks
				layer.add_child(sprite)


func _paintWaterworks() -> void:
	if not _grid:
		return
	stats.water_redraws += 1
	stats.waterworks = _grid.waterworks.size()
	stats.channel_cells = 0
	stats.bridge_cells = 0
	for record: Dictionary in _grid.waterworks.values():
		var wheel: bool = record.kind == "wheel"
		stats.channel_cells += record.channel.size()
		if not wheel:
			stats.bridge_cells += record.cells.size()
		if _detailedWater:
			continue
		var points := PackedVector2Array()
		var glyph := _grid.cell_to_world_center(record.anchor)
		var color := Color("5ad9ec")
		if wheel:
			points.append(glyph)
			for cell: Vector2i in record.channel:
				points.append(_grid.cell_to_world_center(cell))
		else:
			points.append(_grid.cell_to_world_center(record.entry))
			points.append(_grid.cell_to_world_center(record.exit))
			glyph = (points[0] + points[1]) * 0.5
			color = Color("e7ad61") if record.kind == "wood_bridge" else Color("ced7d8")
		var width := maxf(_grid.cell_size * (0.65 if wheel else 1.0), (1.4 if wheel else 2.5) / _scaleFactor)
		waterLayer.draw_polyline(points, Color("253638"), width + 1.5 / _scaleFactor)
		waterLayer.draw_polyline(points, color if record.complete else Color("ffb64f"), width)
		if not _waterIcons.has(record.kind):
			_waterIcons[record.kind] = Assets.texture("ui.waterworks." + record.kind)
		var texture: Texture2D = _waterIcons[record.kind]
		var size := texture.get_size()
		size *= (18.0 if _expanded else 6.0) / (_scaleFactor * maxf(size.x, size.y))
		waterLayer.draw_texture_rect(texture, Rect2(glyph - size * 0.5, size), false)


func _paint(layer: Node2D) -> void:
	if layer == workers:
		stats.worker_redraws += 1
	elif layer == buildings:
		stats.building_redraws += 1
	elif layer == roads:
		stats.road_redraws += 1
	else:
		stats.static_redraws += 1
	var marked: Array[Vector2] = []
	# 拆除与合并重建之间可能穿插一次绘制。类型赋值也会检查对象，必须先判活。
	for item in groups[layer]:
		if not is_instance_valid(item) or not item.visible or not item.texture:
			continue
		var sprite: Sprite2D = item
		var point := sprite.global_position
		var texture := sprite.texture
		var rect := sprite.get_rect()
		var tileScale := sprite.scale.abs()
		if layer == workers:
			texture = sprite.get_meta("walk_frames_front")[0]
			rect = Rect2(sprite.get_meta("prerender_offset") - texture.get_size() * 0.5, texture.get_size())
		# 近看按足点与真实占地绘制，远看只抬高可辨识下限，不移动落点。
		var minimum := 4.0 if _expanded else 2.8
		if layer == workers:
			minimum = 16.0 if _expanded else 5.0
		elif layer == buildings:
			minimum = 22.0 if _expanded else 10.0
			# 广场与十名开局工人共用 Roles 层，保留屋顶的辨识空间。
			if not _expanded and sprite.get_parent().name == &"Roles":
				minimum = 14.0
		elif layer == roads:
			minimum = 1.5
		tileScale *= maxf(1.0, minimum / (rect.size.x * tileScale.x * _scaleFactor))
		var dest := Rect2(point + rect.position * tileScale, rect.size * tileScale)
		if sprite.flip_h and layer != workers:
			dest.size.x *= -1.0
		if sprite.hframes > 1 or sprite.vframes > 1:
			layer.draw_texture_rect_region(texture, dest, Rect2(Vector2(sprite.frame_coords) * rect.size, rect.size))
		else:
			layer.draw_texture_rect(texture, dest, false, sprite.modulate if layer == roads else Color.WHITE)
		if layer == resources and markers.get(sprite.get_meta("registry_id"), {}).get("marked", false):
			marked.append(Vector2(point.x, dest.position.y))
		elif layer == buildings and sprite is Construction:
			var edge := 2.0 / _scaleFactor
			layer.draw_line(point - Vector2(absf(dest.size.x) * 0.45, 0), point + Vector2(absf(dest.size.x) * 0.45, 0), Color("ffb64f"), edge)
	for point in marked:
		var side := (14.0 if _expanded else 7.0) / _scaleFactor
		layer.draw_texture_rect(Mark.SELECTED_TEXTURE, Rect2(point - Vector2(side * 0.5, side), Vector2.ONE * side), false)
