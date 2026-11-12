extends Node2D
class_name BuildGrid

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
@export var grid_color := Color(0.86, 0.96, 0.76, 0.26)
@export var occupied_color := Color(0.92, 0.35, 0.28, 0.24)
@export var preview_valid_color := Color(0.35, 0.95, 0.54, 0.34)
@export var preview_invalid_color := Color(0.95, 0.25, 0.24, 0.38)
@export var role_highlight_color := Color(1.0, 0.84, 0.28, 0.30)
@export var item_hover_highlight_color := Color(0.55, 0.78, 0.92, 0.16)

var camera: Camera2D
var _half_width := DEFAULT_CELL_SIZE
var _half_height := DEFAULT_CELL_SIZE * ISOMETRIC_HALF_HEIGHT_RATIO
var _occupied: Dictionary = {} # Vector2i -> placement id
var _placements: Dictionary = {} # int -> placement metadata
var _next_id := 1
var _navigation_revision := 0 # successful building/road occupancy mutations invalidate route caches
var _preview_enabled := false
var _preview_origin := Vector2i.ZERO
var _preview_size := Vector2i(4, 4)
var _preview_valid := false
var _preview_ignored_id: int = -1
var _has_camera_state := false
var _last_camera_position := Vector2.ZERO
var _last_camera_zoom := Vector2.ONE
var _last_viewport_size := Vector2.ZERO
var _role_highlight_cells: Array[Vector2i] = []
var _item_hover_highlight_cells: Array[Vector2i] = []


func configure(configured_camera: Camera2D, configured_cell_size: float = DEFAULT_CELL_SIZE) -> void:
	camera = configured_camera
	cell_size = maxf(configured_cell_size, 1.0)
	_half_width = cell_size
	_half_height = cell_size * ISOMETRIC_HALF_HEIGHT_RATIO
	_has_camera_state = false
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


func place(origin: Vector2i, footprint: Vector2i, metadata: Dictionary = {}) -> int:
	return place_with_id(_next_id, origin, footprint, metadata)


func place_with_id(placement_id: int, origin: Vector2i, footprint: Vector2i, metadata: Dictionary = {}) -> int:
	if placement_id <= 0 or _placements.has(placement_id):
		return -1
	# 如果是道路，不允许覆盖其他道路；如果是建筑，外层需自行确保在 place 前已移除道路
	var is_road: bool = metadata.get("kind") == "road"
	if not can_place(origin, footprint, not is_road):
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
	_preview_valid = _preview_enabled and can_place(_preview_origin, _preview_size, true, _preview_ignored_id)
	queue_redraw()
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
	for y in footprint.y:
		for x in footprint.x:
			_occupied.erase(Vector2i(origin.x + x, origin.y + y))
	_placements.erase(placement_id)
	_navigation_revision += 1
	_preview_valid = _preview_enabled and can_place(_preview_origin, _preview_size, true, _preview_ignored_id)
	queue_redraw()
	return placement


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


func set_preview(origin: Vector2i, size: Vector2i, enabled: bool, ignored_placement_id: int = -1) -> void:
	var next_ignored_id := ignored_placement_id if enabled else -1
	if _preview_enabled == enabled and _preview_origin == origin and _preview_size == size and _preview_ignored_id == next_ignored_id:
		return
	_preview_enabled = enabled
	_preview_origin = origin
	_preview_size = size
	_preview_ignored_id = next_ignored_id
	# 预览时，假定建筑总是可以覆盖道路，并支持忽略自身占地进行微移
	_preview_valid = _preview_enabled and can_place(_preview_origin, _preview_size, true, _preview_ignored_id)
	_update_z_index_depth()
	queue_redraw()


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
	if not camera or not _preview_enabled:
		return
	var camera_position := camera.global_position
	var camera_zoom := camera.zoom
	var viewport_size := get_viewport_rect().size
	if _has_camera_state \
		and _last_camera_position.is_equal_approx(camera_position) \
		and _last_camera_zoom.is_equal_approx(camera_zoom) \
		and _last_viewport_size.is_equal_approx(viewport_size):
		return
	# Rebuild visible line ranges only after the camera transform or viewport changes.
	_has_camera_state = true
	_last_camera_position = camera_position
	_last_camera_zoom = camera_zoom
	_last_viewport_size = viewport_size
	queue_redraw()


func _draw() -> void:
	if not camera:
		return
	if not _preview_enabled:
		_draw_role_highlights()
		_draw_worksite_drag_highlight()
		return
	var zoom_scale := maxf(camera.zoom.x, 0.001)
	var viewport_size := get_viewport_rect().size / zoom_scale
	var half_view := viewport_size * 0.5
	var world_min := camera.global_position - half_view - Vector2.ONE * cell_size * 2.0
	var world_max := camera.global_position + half_view + Vector2.ONE * cell_size * 2.0
	var corners := [world_min, Vector2(world_max.x, world_min.y), world_max, Vector2(world_min.x, world_max.y)]
	var min_cell := MAX_CELL
	var max_cell := MIN_CELL
	for corner in corners:
		var cell := world_to_cell(corner)
		min_cell.x = mini(min_cell.x, cell.x)
		min_cell.y = mini(min_cell.y, cell.y)
		max_cell.x = maxi(max_cell.x, cell.x)
		max_cell.y = maxi(max_cell.y, cell.y)
	min_cell = Vector2i(clampi(min_cell.x - 2, MIN_CELL.x, MAX_CELL.x), clampi(min_cell.y - 2, MIN_CELL.y, MAX_CELL.y))
	max_cell = Vector2i(clampi(max_cell.x + 2, MIN_CELL.x, MAX_CELL.x), clampi(max_cell.y + 2, MIN_CELL.y, MAX_CELL.y))

	# Diamond borders form two straight line families, so draw each visible line once.
	for row in range(min_cell.y, max_cell.y + 2):
		draw_line(
			_cell_top(Vector2i(min_cell.x, row)),
			_cell_top(Vector2i(max_cell.x + 1, row)),
			grid_color,
			1.0,
			true,
		)
	for column in range(min_cell.x, max_cell.x + 2):
		draw_line(
			_cell_top(Vector2i(column, min_cell.y)),
			_cell_top(Vector2i(column, max_cell.y + 1)),
			grid_color,
			1.0,
			true,
		)
	_draw_role_highlights()

	# Iterate placement footprints instead of every occupied cell in the whole world.
	for placement_id in _placements:
		var placement: Dictionary = _placements[placement_id]
		var origin: Vector2i = placement["origin"]
		var footprint: Vector2i = placement["size"]
		if origin.x + footprint.x <= min_cell.x or origin.x > max_cell.x \
			or origin.y + footprint.y <= min_cell.y or origin.y > max_cell.y:
			continue
		for row in range(maxi(origin.y, min_cell.y), mini(origin.y + footprint.y, max_cell.y + 1)):
			for column in range(maxi(origin.x, min_cell.x), mini(origin.x + footprint.x, max_cell.x + 1)):
				draw_colored_polygon(_diamond(Vector2i(column, row)), occupied_color)

	if _preview_enabled:
		var preview_color := preview_valid_color if _preview_valid else preview_invalid_color
		for row in _preview_size.y:
			for column in _preview_size.x:
				draw_colored_polygon(_diamond(_preview_origin + Vector2i(column, row)), preview_color)
		var outline := _footprint_outline(_preview_origin, _preview_size)
		draw_polyline(outline, preview_color.lightened(0.35), 2.0, true)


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
