extends Node2D
class_name BuildGrid

const WorkerNavigationGrid := preload("res://src/world/worker_navigation_grid.gd")
const WaterworksNetwork := preload("res://src/world/waterworks_network.gd")
const PlacementGridOverlay = preload("res://src/world/placement_grid_overlay.gd")
const GameOptions = preload("res://src/world/town_game_options.gd")

## Isometric logical grid: the world is 300x300, while the first camera view
## only exposes roughly 50x50 diamonds.
const WORLD_COLUMNS := 300
const WORLD_ROWS := 300
const CENTER_CELL := Vector2i.ZERO
const MIN_CELL := Vector2i(-floori(WORLD_COLUMNS / 2.0), -floori(WORLD_ROWS / 2.0))
const MAX_CELL := MIN_CELL + Vector2i(WORLD_COLUMNS - 1, WORLD_ROWS - 1)
const DEFAULT_CELL_SIZE := 16.0
## Ground-plane edges follow the processed building art's 30-degree isometric projection.
const ISOMETRIC_HALF_HEIGHT_RATIO := 0.5773502691896257
const START_VIEW_COLUMNS := 50
const START_VIEW_ROWS := 50

@export var cell_size: float = DEFAULT_CELL_SIZE
@export var world_origin := Vector2(724.0, 0.0)
@export var grid_color := Color(0.86, 0.96, 0.76, 0.68)
@export var occupied_color := Color(0.96, 0.64, 0.24, 0.38)
@export var resource_color := Color(0.29, 0.71, 0.94, 0.42)
@export var preview_valid_color := Color(0.35, 0.95, 0.54, 0.34)
@export var preview_invalid_color := Color(0.95, 0.25, 0.24, 0.38)
@export var role_highlight_color := Color(1.0, 0.84, 0.28, 0.30)
@export var item_hover_highlight_color := Color(0.55, 0.78, 0.92, 0.16)

var camera: Camera2D
var _half_width := DEFAULT_CELL_SIZE
var _half_height := DEFAULT_CELL_SIZE * ISOMETRIC_HALF_HEIGHT_RATIO
var _occupied: Dictionary = {} # Vector2i -> placement id
var resource_cells: Dictionary[Vector2i, int] = {} # 每格仍存活的资源点数量
var _resource_areas: Dictionary = {} # 热点 id -> Rect2i
var water_cells: Dictionary[Vector2i, bool] = {}
var waterworks: Dictionary = {}
var _waterwork_cells: Dictionary[Vector2i, int] = {}
var _channel_map: AStarGrid2D
var _placements: Dictionary = {} # int -> placement metadata
var _next_id := 1
var _navigation_revision := 0 # 占地或通行权改变时，工人和拖路各自重查路线。
var _navigation: WorkerNavigationGrid
var _preview_enabled := false
var _preview_origin := Vector2i.ZERO
var _preview_size := Vector2i(4, 4)
var _preview_valid := false
var _preview_ignored_id: int = -1
var _placement_cursor := Vector2i.ZERO
var _has_explicit_cursor := false
var _overlay := PlacementGridOverlay.new()
var _overlay_dirty := true
var _option_revision := -1
var _last_zoom := 0.0
var _role_highlight_cells: Array[Vector2i] = []
var _item_hover_highlight_cells: Array[Vector2i] = []


func configure(configured_camera: Camera2D, configured_cell_size: float = DEFAULT_CELL_SIZE) -> void:
	camera = configured_camera
	cell_size = maxf(configured_cell_size, 1.0)
	_half_width = cell_size
	_half_height = cell_size * ISOMETRIC_HALF_HEIGHT_RATIO
	_overlay_dirty = true
	queue_redraw()


func world_to_cell(world_position: Vector2) -> Vector2i:
	# Inverse of the isometric projection around the diamond centre.
	var local_position := world_position - world_origin
	var column := local_position.x / (2.0 * _half_width) + local_position.y / (2.0 * _half_height) - 0.5
	var row := local_position.y / (2.0 * _half_height) - local_position.x / (2.0 * _half_width) - 0.5
	return Vector2i(floori(column + 0.5), floori(row + 0.5))


func cell_to_world_center(cell: Vector2i) -> Vector2:
	return world_origin + Vector2(
		(cell.x - cell.y) * _half_width,
		(cell.x + cell.y + 1) * _half_height,
	)


func footprint_anchor(origin: Vector2i, footprint: Vector2i) -> Vector2:
	# Put the sprite's bottom centre on the lowest vertex of its footprint.
	return world_origin + Vector2(
		(origin.x - origin.y + footprint.x - footprint.y) * _half_width,
		(origin.x + origin.y + footprint.x + footprint.y) * _half_height,
	)


func clamp_origin(origin: Vector2i, footprint: Vector2i) -> Vector2i:
	return Vector2i(
		clampi(origin.x, MIN_CELL.x, MAX_CELL.x - maxi(footprint.x, 1) + 1),
		clampi(origin.y, MIN_CELL.y, MAX_CELL.y - maxi(footprint.y, 1) + 1),
	)


func is_footprint_in_bounds(origin: Vector2i, footprint: Vector2i) -> bool:
	return footprint.x > 0 and footprint.y > 0 \
		and origin.x >= MIN_CELL.x and origin.y >= MIN_CELL.y \
		and origin.x + footprint.x - 1 <= MAX_CELL.x \
		and origin.y + footprint.y - 1 <= MAX_CELL.y


func get_world_bounds() -> Rect2:
	# The logical centre cell projects to the centre of the 300x300 diamond field.
	return Rect2(
		world_origin - Vector2(WORLD_COLUMNS * _half_width, WORLD_ROWS * _half_height),
		Vector2(WORLD_COLUMNS * _half_width * 2.0, WORLD_ROWS * _half_height * 2.0),
	)


func can_place(origin: Vector2i, footprint: Vector2i, override_roads: bool = false, ignored_placement_id: int = -1) -> bool:
	if not is_footprint_in_bounds(origin, footprint):
		return false
	for y in footprint.y:
		for x in footprint.x:
			var cell := Vector2i(origin.x + x, origin.y + y)
			# 水面是固定地形，覆盖道路和移动时忽略自身都不能绕过它。
			# 单格查询也用于步行和道路，干岸与盖板允许通行，建筑另在落位时检查。
			if water_cells.has(cell) or (footprint != Vector2i.ONE and _waterwork_cells.has(cell)):
				return false
			if _occupied.has(cell):
				var placement_id: int = _occupied[cell]
				# 移动建筑预览校验：忽略建筑自身当前占用的网格
				if ignored_placement_id > 0 and placement_id == ignored_placement_id:
					continue
				if not override_roads:
					return false
				else:
					var placement: Dictionary = _placements.get(placement_id, {})
					if placement.get("metadata", {}).get("kind") != "road":
						return false
	return true


func get_navigation_revision() -> int:
	return _navigation_revision


func is_resource_cell(cell: Vector2i) -> bool:
	return resource_cells.has(cell)


func waterwork_at(cell: Vector2i) -> int:
	return _waterwork_cells.get(cell, -1)


func is_bridge_cell(cell: Vector2i) -> bool:
	var id := waterwork_at(cell)
	return id != -1 and water_cells.has(cell) and waterworks[id].kind != "wheel" and waterworks[id].complete


func install_waterwork(record: Dictionary) -> bool:
	if not record.get("id") is int or record.id < 0 or waterworks.has(record.id):
		return false
	if not record.get("complete") is bool or not record.has("progress"):
		return false
	if not WaterworksNetwork.fits_grid(self, record, {}):
		return false
	waterworks[record.id] = record
	_set_waterwork_cells(record, true)
	return true


func finish_waterwork(id: int) -> void:
	if not waterworks.has(id):
		return
	var record: Dictionary = waterworks[id]
	record.complete = true
	record.progress = 1.0
	_sync_crossing(record, true)


func remove_waterwork(id: int) -> void:
	if not waterworks.has(id):
		return
	var record: Dictionary = waterworks[id]
	waterworks.erase(id)
	_set_waterwork_cells(record, false)


## 桥头和渠格单独预留，铺路、拆路都不能清掉水利设施。
func _set_waterwork_cells(record: Dictionary, installed: bool) -> void:
	var dry: Array = record.channel if record.kind == "wheel" else [record.entry, record.exit]
	for cell: Vector2i in record.cells + dry:
		if installed:
			_waterwork_cells[cell] = record.id
		else:
			_waterwork_cells.erase(cell)
	if _channel_map != null:
		for cell: Vector2i in dry:
			_channel_map.set_point_solid(cell, installed)
	_sync_crossing(record, installed)
	_refresh_preview()


## 通桥只改变工人通行权，河床始终禁建、禁铺路、禁开渠。
func _sync_crossing(record: Dictionary, installed: bool) -> void:
	_navigation_revision += 1
	if _navigation != null and record.kind != "wheel":
		for cell: Vector2i in record.cells:
			_navigation.set_point_solid(cell, is_resource_cell(cell) or not (installed and record.complete))


## 首次选水车才创建渠网。之后增量同步建筑与设施，盖板道路不改变渠网。
func channel_map() -> AStarGrid2D:
	if _channel_map == null:
		_channel_map = AStarGrid2D.new()
		_channel_map.region = Rect2i(MIN_CELL, Vector2i(WORLD_COLUMNS, WORLD_ROWS))
		_channel_map.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		_channel_map.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
		_channel_map.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
		_channel_map.update()
		for cell in water_cells:
			_channel_map.set_point_solid(cell)
		for cell in _waterwork_cells:
			_channel_map.set_point_solid(cell)
		for placement: Dictionary in _placements.values():
			if placement.metadata.get("kind") != "road":
				_channel_map.fill_solid_region(Rect2i(placement.origin, placement.size))
	return _channel_map


## 读档时沿用已恢复的占地；首查以后只同步成功落下或移除的矩形。
func find_worker_path(start: Vector2i, target: Vector2i) -> Array[Vector2i]:
	# 旧档工人可从被覆盖的起点走出。倒查路径时不能把资源格当作终点。
	if is_resource_cell(target):
		return []
	# 工人允许从被新建筑覆盖的起点走出，不能同样穿过拆桥后的水面。
	if water_cells.has(start) and not is_bridge_cell(start) or water_cells.has(target) and not is_bridge_cell(target):
		return []
	if _navigation == null:
		_navigation = WorkerNavigationGrid.new(Rect2i(MIN_CELL, Vector2i(WORLD_COLUMNS, WORLD_ROWS)))
		for cell in water_cells:
			if not is_bridge_cell(cell):
				_navigation.set_point_solid(cell)
		for placement: Dictionary in _placements.values():
			_navigation.set_occupancy(Rect2i(placement.origin, placement.size), placement.metadata.get("kind") == "road", true)
		# 旧档道路与资源可能重叠。保留路权重，最后覆盖通行性。
		for cell in resource_cells:
			_navigation.set_point_solid(cell)
	return _navigation.find_path(start, target)


func place(origin: Vector2i, footprint: Vector2i, metadata: Dictionary = {}) -> int:
	return place_with_id(_next_id, origin, footprint, metadata)


func place_with_id(placement_id: int, origin: Vector2i, footprint: Vector2i, metadata: Dictionary = {}) -> int:
	if placement_id <= 0 or _placements.has(placement_id):
		return -1
	# 如果是道路，不允许覆盖其他道路；如果是建筑，外层需自行确保在 place 前已移除道路
	var is_road: bool = metadata.get("kind") == "road"
	if not is_road and _waterwork_cells.has(origin):
		return -1
	if not can_place(origin, footprint, not is_road):
		return -1
	# 建筑允许先落位再清场，只有新路必须在写入任何占格前避开资源。
	if is_road:
		for y in footprint.y:
			for x in footprint.x:
				if is_resource_cell(origin + Vector2i(x, y)):
					return -1
	_placements[placement_id] = {
		"id": placement_id,
		"origin": origin,
		"size": footprint,
		"metadata": metadata.duplicate(true),
	}
	_next_id = maxi(_next_id, placement_id + 1)
	for y in footprint.y:
		for x in footprint.x:
			_occupied[Vector2i(origin.x + x, origin.y + y)] = placement_id
	_navigation_revision += 1
	if _navigation != null:
		_navigation.set_occupancy(Rect2i(origin, footprint), is_road, true)
	if _channel_map != null and not is_road:
		_channel_map.fill_solid_region(Rect2i(origin, footprint))
	_refresh_preview()
	return placement_id


func remove_at(cell: Vector2i) -> Dictionary:
	if not _occupied.has(cell):
		return {}
	var placement_id: int = _occupied[cell]
	var placement: Dictionary = _placements.get(placement_id, {})
	if placement.is_empty():
		return {}
	var origin: Vector2i = placement["origin"]
	var footprint: Vector2i = placement["size"]
	if _navigation != null:
		_navigation.set_occupancy(Rect2i(origin, footprint), placement.metadata.get("kind") == "road", false)
	for y in footprint.y:
		for x in footprint.x:
			var covered := origin + Vector2i(x, y)
			_occupied.erase(covered)
			if _navigation != null and is_resource_cell(covered):
				_navigation.set_point_solid(covered)
	_placements.erase(placement_id)
	_navigation_revision += 1
	if _channel_map != null and placement.metadata.get("kind") != "road":
		_channel_map.fill_solid_region(Rect2i(origin, footprint), false)
	_refresh_preview()
	return placement


func _refresh_preview(occupancy_changed := true) -> void:
	if occupancy_changed:
		_overlay_dirty = true
	_preview_valid = _preview_enabled and not _waterwork_cells.has(_preview_origin) and can_place(_preview_origin, _preview_size, true, _preview_ignored_id)
	queue_redraw()


func get_placement(placement_id: int) -> Dictionary:
	return _placements.get(placement_id, {})


func get_placement_at(cell: Vector2i) -> Dictionary:
	if not _occupied.has(cell):
		return {}
	var placement_id: int = _occupied[cell]
	return _placements.get(placement_id, {})


## 全部占地记录枚举（存档导出用），返回深拷贝。
func get_placement_snapshot() -> Array:
	var result: Array = []
	for placement_id in _placements:
		result.append(_placements[placement_id].duplicate(true))
	return result


## The pointer can lie anywhere inside a large preview, including past a clamped map edge.
func set_placement_cursor(cell: Vector2i) -> void:
	_has_explicit_cursor = true
	_move_cursor(cell)


func _move_cursor(cell: Vector2i) -> void:
	if _placement_cursor != cell:
		_placement_cursor = cell
		_overlay_dirty = true
		if _preview_enabled:
			queue_redraw()


## The scene supplies real, remaining resource footprints on world mutations.
func set_resource_hotspots(entries: Array) -> void:
	var areas := {}
	for entry: Dictionary in entries:
		areas[entry.id] = Rect2i(entry.origin, entry.size)
	if areas == _resource_areas:
		return
	for id in _resource_areas:
		if areas.get(id) != _resource_areas[id]:
			_change_resource_area(_resource_areas[id], -1)
	for id in areas:
		if _resource_areas.get(id) != areas[id]:
			_change_resource_area(areas[id], 1)
	_resource_areas = areas
	_navigation_revision += 1
	_overlay.set_resources(entries)
	_overlay_dirty = true
	if _preview_enabled:
		queue_redraw()


## 清场或采空只更新原占地。重复通知不能释放另一处资源。
func remove_resource_hotspot(id: String, origin: Vector2i, size: Vector2i) -> void:
	var area := Rect2i(origin, size)
	if _resource_areas.get(id) != area:
		return
	_resource_areas.erase(id)
	_change_resource_area(area, -1)
	_navigation_revision += 1
	_overlay.set_hotspot(id, area, false)
	_overlay_dirty = true
	if _preview_enabled:
		queue_redraw()


## 不改道路权重。最后一个资源移除时仍须保留新建筑、未通桥水面的阻挡。
func _change_resource_area(area: Rect2i, delta: int) -> void:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			var count: int = resource_cells.get(cell, 0) + delta
			if count == 0:
				resource_cells.erase(cell)
			else:
				resource_cells[cell] = count
			if _navigation != null:
				var blocked := count > 0 or (not can_place(cell, Vector2i.ONE, true) and not is_bridge_cell(cell))
				_navigation.set_point_solid(cell, blocked)


func set_preview(origin: Vector2i, size: Vector2i, enabled: bool, ignored_placement_id: int = -1) -> void:
	var next_ignored_id := ignored_placement_id if enabled else -1
	if _preview_enabled == enabled and _preview_origin == origin and _preview_size == size and _preview_ignored_id == next_ignored_id:
		return
	if _preview_ignored_id != next_ignored_id:
		_overlay_dirty = true
	_preview_enabled = enabled
	_preview_origin = origin
	_preview_size = size
	_preview_ignored_id = next_ignored_id
	# 预览时，假定建筑总是可以覆盖道路，并支持忽略自身占地进行微移
	_refresh_preview(false)
	_update_z_index_depth()


func get_preview_origin() -> Vector2i:
	return _preview_origin


func get_preview_size() -> Vector2i:
	return _preview_size


func is_preview_valid() -> bool:
	return _preview_valid


func get_occupied_count() -> int:
	return _placements.size()


## Role cells are visual-only and intentionally never participate in occupancy checks.
func set_role_highlight_cells(cells: Array) -> void:
	var next_cells: Array[Vector2i] = []
	for cell in cells:
		if cell is Vector2i and not next_cells.has(cell):
			next_cells.append(cell)
	next_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	if next_cells == _role_highlight_cells:
		return
	_role_highlight_cells = next_cells
	queue_redraw()


## Hover cells are visual-only; BuildGrid remains the geometry authority for item selection.
func set_item_hover_highlight_cells(cells: Array) -> void:
	var next_cells: Array[Vector2i] = []
	for cell in cells:
		if cell is Vector2i and not next_cells.has(cell):
			next_cells.append(cell)
	next_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	if next_cells == _item_hover_highlight_cells:
		return
	_item_hover_highlight_cells = next_cells
	queue_redraw()


var _worksite_drag_highlight_origin := Vector2i.ZERO
var _worksite_drag_highlight_size := Vector2i.ZERO
var _worksite_drag_highlight_valid := false
var _worksite_drag_highlight_enabled := false


func set_worksite_drag_highlight(origin: Vector2i, size: Vector2i, has_open_slot: bool, enabled: bool) -> void:
	if _worksite_drag_highlight_enabled == enabled and _worksite_drag_highlight_origin == origin and _worksite_drag_highlight_size == size and _worksite_drag_highlight_valid == has_open_slot:
		return
	_worksite_drag_highlight_enabled = enabled
	_worksite_drag_highlight_origin = origin
	_worksite_drag_highlight_size = size
	_worksite_drag_highlight_valid = has_open_slot
	_update_z_index_depth()
	queue_redraw()


func _update_z_index_depth() -> void:
	if _preview_enabled or _worksite_drag_highlight_enabled:
		z_index = 4000
		z_as_relative = false
	else:
		z_index = 0
		z_as_relative = true


func _process(_delta: float) -> void:
	if not _preview_enabled or not camera:
		return
	if not _has_explicit_cursor:
		_move_cursor(world_to_cell(get_global_mouse_position()))
	if _option_revision != GameOptions.revision or _last_zoom != camera.zoom.x:
		queue_redraw()


func _refresh_overlay() -> void:
	if _overlay_dirty or _option_revision != GameOptions.revision:
		_overlay.rebuild(self, _placement_cursor, _preview_ignored_id, int(GameOptions.get_value("grid_radius")), GameOptions.get_value("grid_fade_power"))
		_overlay_dirty = false
		_option_revision = GameOptions.revision


func _draw() -> void:
	if not camera:
		return
	if not _preview_enabled:
		_draw_role_highlights()
		_draw_worksite_drag_highlight()
		return
	_refresh_overlay()
	_last_zoom = camera.zoom.x
	for rect: Rect2i in _overlay.buildings:
		_draw_footprint(rect, occupied_color)
	for rect: Rect2i in _overlay.resources:
		_draw_footprint(rect, resource_color)
	if not _overlay.minor_points.is_empty():
		draw_multiline_colors(_overlay.minor_points, _overlay.minor_colors, 0.85 / _last_zoom, true)
	if not _overlay.major_points.is_empty():
		draw_multiline_colors(_overlay.major_points, _overlay.major_colors, GameOptions.get_value("grid_major_width") / _last_zoom, true)
	_draw_role_highlights()
	_draw_footprint(Rect2i(_preview_origin, _preview_size), preview_valid_color if _preview_valid else preview_invalid_color)


func _draw_footprint(rect: Rect2i, color: Color) -> void:
	var outline := _footprint_outline(rect.position, rect.size)
	draw_colored_polygon(outline.slice(0, 4), color)
	draw_polyline(outline, Color(color.lightened(0.2), 0.9), 1.6 / _last_zoom, true)


func _draw_role_highlights() -> void:
	for cell in _role_highlight_cells:
		if is_footprint_in_bounds(cell, Vector2i.ONE):
			draw_colored_polygon(_diamond(cell), role_highlight_color)
			draw_polyline(_diamond(cell), role_highlight_color.lightened(0.28), 1.5, true)
	for cell in _item_hover_highlight_cells:
		if is_footprint_in_bounds(cell, Vector2i.ONE):
			draw_colored_polygon(_diamond(cell), item_hover_highlight_color)
			draw_polyline(_diamond(cell), Color(0.70, 0.88, 1.0, 0.58), 1.5, true)


func _draw_worksite_drag_highlight() -> void:
	if not _worksite_drag_highlight_enabled:
		return
	var fill_color := Color(0.35, 0.95, 0.54, 0.40) if _worksite_drag_highlight_valid else Color(0.95, 0.35, 0.28, 0.40)
	var border_color := Color(0.40, 1.0, 0.60, 0.90) if _worksite_drag_highlight_valid else Color(1.0, 0.30, 0.30, 0.90)
	for row in _worksite_drag_highlight_size.y:
		for column in _worksite_drag_highlight_size.x:
			var cell := _worksite_drag_highlight_origin + Vector2i(column, row)
			if is_footprint_in_bounds(cell, Vector2i.ONE):
				draw_colored_polygon(_diamond(cell), fill_color)
	var outline := _footprint_outline(_worksite_drag_highlight_origin, _worksite_drag_highlight_size)
	draw_polyline(outline, border_color, 2.5, true)


func _diamond(cell: Vector2i) -> PackedVector2Array:
	var top := _cell_top(cell)
	return PackedVector2Array([
		top,
		top + Vector2(_half_width, _half_height),
		top + Vector2(0.0, _half_height * 2.0),
		top + Vector2(-_half_width, _half_height),
		top,
	])


func _cell_top(cell: Vector2i) -> Vector2:
	return world_origin + Vector2(
		(cell.x - cell.y) * _half_width,
		(cell.x + cell.y) * _half_height,
	)


func _footprint_outline(origin: Vector2i, footprint: Vector2i) -> PackedVector2Array:
	var top_left := _diamond(origin)[0]
	var top_right := _diamond(origin + Vector2i(footprint.x - 1, 0))[1]
	var bottom_right := _diamond(origin + footprint - Vector2i.ONE)[2]
	var bottom_left := _diamond(origin + Vector2i(0, footprint.y - 1))[3]
	return PackedVector2Array([top_left, top_right, bottom_right, bottom_left, top_left])
