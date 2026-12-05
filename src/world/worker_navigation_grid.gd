extends AStarGrid2D

const OPEN_COST := 8
const ROAD_COST := 1

var _columns := PackedInt32Array()
var _rows := PackedInt32Array()
var _x_cost := PackedInt32Array()
var _y_cost := PackedInt32Array()
var _offset: Vector2i
var _roads_changed := true


func _init(bounds: Rect2i) -> void:
	region = bounds
	_offset = bounds.position
	diagonal_mode = DIAGONAL_MODE_NEVER
	default_compute_heuristic = HEURISTIC_MANHATTAN
	update()
	fill_weight_scale_region(region, OPEN_COST)
	_columns.resize(region.size.x)
	_rows.resize(region.size.y)


func set_occupancy(area: Rect2i, road: bool, occupied: bool) -> void:
	fill_solid_region(area, occupied and not road)
	if not road:
		return
	fill_weight_scale_region(area, ROAD_COST if occupied else OPEN_COST)
	var delta := 1 if occupied else -1
	for x in range(area.position.x, area.end.x):
		_columns[x - _offset.x] += delta * area.size.y
	for y in range(area.position.y, area.end.y):
		_rows[y - _offset.y] += delta * area.size.x
	_roads_changed = true


## 相邻两列都没有道路时，跨列一步必花 8，否则至少花 1；跨行同理。
## 两轴前缀差之和是任意四邻路线的代价下界，仍会选择真正较便宜的绕路。
func _axis_cost(road_counts: PackedInt32Array) -> PackedInt32Array:
	var costs := PackedInt32Array()
	costs.resize(road_counts.size())
	for i in range(1, costs.size()):
		var step := ROAD_COST if road_counts[i - 1] or road_counts[i] else OPEN_COST
		costs[i] = costs[i - 1] + step
	return costs


func _estimate_cost(from: Vector2i, to: Vector2i) -> float:
	var dx := _x_cost[from.x - _offset.x] - _x_cost[to.x - _offset.x]
	var dy := _y_cost[from.y - _offset.y] - _y_cost[to.y - _offset.y]
	return absi(dx) + absi(dy)


func _has_exit(start: Vector2i) -> bool:
	for direction: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var neighbor := start + direction
		if is_in_boundsv(neighbor) and not is_point_solid(neighbor):
			return true
	return false


func find_path(start: Vector2i, target: Vector2i) -> Array[Vector2i]:
	if not is_in_boundsv(start) or not _has_exit(start):
		return []
	if _roads_changed:
		_x_cost = _axis_cost(_columns)
		_y_cost = _axis_cost(_rows)
		_roads_changed = false
	# 新建筑可能刚覆盖工人的起点。允许他走出一次，其他查询仍视作占地。
	var covered := is_point_solid(start)
	if covered:
		set_point_solid(start, false)
	# 进入格计价正反向仅差两端常数，倒查能快速排除被围住的空入口。
	var path := get_id_path(target, start)
	if covered:
		set_point_solid(start)
	path.reverse()
	return path
