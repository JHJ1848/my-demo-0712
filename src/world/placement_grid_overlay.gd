extends RefCounted

## 资源在场景里是装饰节点，按占地分桶，光标移动时只查附近的桶。
const BUCKET_SIZE := 10
const MAJOR_INTERVAL := 10

var resource_buckets := {}
var buildings: Array[Rect2i] = []
var resources: Array[Rect2i] = []
var minor_points := PackedVector2Array()
var minor_colors := PackedColorArray()
var major_points := PackedVector2Array()
var major_colors := PackedColorArray()


func set_resources(entries: Array) -> void:
	resource_buckets.clear()
	for entry: Dictionary in entries:
		set_hotspot(entry.id, Rect2i(entry.origin, entry.size), true)


func set_hotspot(id: Variant, rect: Rect2i, present: bool) -> void:
	for by in range(_bucket(rect.position.y), _bucket(rect.end.y - 1) + 1):
		for bx in range(_bucket(rect.position.x), _bucket(rect.end.x - 1) + 1):
			var key := Vector2i(bx, by)
			if present:
				resource_buckets.get_or_add(key, {})[id] = rect
			elif resource_buckets.has(key):
				resource_buckets[key].erase(id)
				if resource_buckets[key].is_empty():
					resource_buckets.erase(key)


func _bucket(cell: int) -> int:
	return floori(float(cell) / BUCKET_SIZE)


func rebuild(grid, cursor: Vector2i, ignored_id: int, radius: int, fade: float) -> void:
	var center := Vector2(cursor) + Vector2(0.5, 0.5)
	var world := Rect2i(grid.MIN_CELL, grid.MAX_CELL - grid.MIN_CELL + Vector2i.ONE)
	var search := Rect2i(cursor, Vector2i.ONE).grow(radius).intersection(world)
	var nearby_buildings := {}
	var nearby_resources := {}
	for y in range(search.position.y, search.end.y):
		for x in range(search.position.x, search.end.x):
			var id: int = grid._occupied.get(Vector2i(x, y), -1)
			if id == -1 or id == ignored_id or nearby_buildings.has(id):
				continue
			var placement: Dictionary = grid.get_placement(id)
			var rect := Rect2i(placement["origin"], placement["size"])
			if placement["metadata"].get("kind") != "road" and _nearby(rect, center, radius):
				nearby_buildings[id] = rect
	if search.has_area():
		for by in range(_bucket(search.position.y), _bucket(search.end.y - 1) + 1):
			for bx in range(_bucket(search.position.x), _bucket(search.end.x - 1) + 1):
				var bucket: Dictionary = resource_buckets.get(Vector2i(bx, by), {})
				for id in bucket:
					if _nearby(bucket[id], center, radius):
						nearby_resources[id] = bucket[id]
	buildings.assign(nearby_buildings.values())
	resources.assign(nearby_resources.values())

	# 同一列的热点共用一次水平距离计算。按占地几何中心而非左上角淡出。
	var columns := {center.x: [center.y]}
	var bounds := Rect2i(cursor, Vector2i.ONE)
	for rect: Rect2i in buildings + resources:
		var middle := Vector2(rect.position) + Vector2(rect.size) * 0.5
		if not columns.has(middle.x):
			columns[middle.x] = []
		columns[middle.x].append(middle.y)
		bounds = bounds.expand(Vector2i(middle.floor()))
		bounds = bounds.expand(Vector2i(middle.ceil()))
	var vertices := Rect2i(world.position, world.size + Vector2i.ONE)
	bounds = bounds.grow(radius + 1).intersection(vertices)
	var xs := columns.keys()
	xs.sort()
	minor_points.clear()
	minor_colors.clear()
	major_points.clear()
	major_colors.clear()
	var previous := PackedFloat32Array()
	for y in range(bounds.position.y, bounds.end.y):
		var row := _strength_row(y, bounds.position.x, bounds.size.x, xs, columns, radius, fade)
		for i in row.size():
			var cell := Vector2i(bounds.position.x + i, y)
			if i > 0 and row[i] > 0.0 and row[i - 1] > 0.0:
				_add_edge(grid, cell - Vector2i.RIGHT, cell, y, (row[i - 1] + row[i]) * 0.5)
			if not previous.is_empty() and row[i] > 0.0 and previous[i] > 0.0:
				_add_edge(grid, cell - Vector2i.DOWN, cell, cell.x, (previous[i] + row[i]) * 0.5)
		previous = row


func _nearby(rect: Rect2i, cursor: Vector2, radius: int) -> bool:
	var nearest := cursor.clamp(Vector2(rect.position), Vector2(rect.end))
	return cursor.distance_squared_to(nearest) <= radius * radius


## 同一水平线上的距离平方都是抛物线。只保留各中心成为最近点的区间，
## 每个顶点只算一次透明度；密集树林也不会为每棵树重复画一张网。
func _strength_row(y: int, left: int, width: int, xs: Array, columns: Dictionary, radius: int, fade: float) -> PackedFloat32Array:
	var sites: Array[Vector2] = []
	var starts: Array[float] = []
	for x: float in xs:
		var dy := float(radius)
		for cy: float in columns[x]:
			dy = minf(dy, absf(y - cy))
		if dy >= radius:
			continue
		var dy2 := dy * dy
		var start := -INF
		while not sites.is_empty():
			var last := sites[-1]
			start = (x + last.x) * 0.5 + (dy2 - last.y) / (2.0 * (x - last.x))
			if start > starts[-1]:
				break
			sites.pop_back()
			starts.pop_back()
		sites.append(Vector2(x, dy2))
		starts.append(-INF if sites.size() == 1 else start)
	var row := PackedFloat32Array()
	row.resize(width)
	if sites.is_empty():
		return row
	var nearest := 0
	for i in width:
		var x := left + i
		while nearest + 1 < sites.size() and starts[nearest + 1] <= x:
			nearest += 1
		var dx := x - sites[nearest].x
		var distance := sqrt(dx * dx + sites[nearest].y)
		if distance < radius:
			row[i] = pow(1.0 - distance / radius, fade)
	return row


func _add_edge(grid, a: Vector2i, b: Vector2i, fixed_coordinate: int, strength: float) -> void:
	var color: Color = grid.grid_color
	color.a *= strength
	if fixed_coordinate % MAJOR_INTERVAL == 0:
		major_points.append(grid._cell_top(a))
		major_points.append(grid._cell_top(b))
		major_colors.append(color)
	else:
		minor_points.append(grid._cell_top(a))
		minor_points.append(grid._cell_top(b))
		minor_colors.append(color)
