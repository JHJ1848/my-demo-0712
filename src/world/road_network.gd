extends RefCounted

## 单一道路布设对象：逐格铺路 + 四邻居位掩码自动选贴图（autotile）。
## 道路逻辑占地 1m = 1 格，经 BuildGrid 占格（metadata kind=="road"），不计费、不注册产出。

const TEXTURE_STRAIGHT := preload("res://assets/processed/main/road/item-001.png")
const TEXTURE_CORNER := preload("res://assets/processed/main/road/item-004.png")
const TEXTURE_T := preload("res://assets/processed/main/road/item-007.png")
const TEXTURE_CROSS := preload("res://assets/processed/main/road/item-011.png")
const TEXTURE_END := preload("res://assets/processed/main/road/item-012.png")
const TEXTURE_SINGLE := preload("res://assets/processed/main/road/road_tile.png")
const MapItemClickFeedbackClass = preload("res://src/world/map_item_click_feedback.gd")
const RoadTrafficTrackerClass := preload("res://src/world/road_traffic_tracker.gd")
const STONE_BLEND_START := 0.5
const MUD_TINT := Color(0.6, 0.45, 0.3)
const PREVIEW_COLOR_BUILD_NEW := Color(0.25, 0.95, 0.55, 0.65)
const PREVIEW_COLOR_BUILD_EXISTING := Color(0.45, 0.85, 1.0, 0.45)
const PREVIEW_COLOR_DELETE := Color(1.0, 0.25, 0.25, 0.65)
const PREVIEW_COLOR_INVALID := Color(1.0, 0.25, 0.25, 0.65)

## 方向位掩码：E=Vector2i(1,0)（屏幕右下）、W=(-1,0)（屏幕左上）、S=(0,1)（屏幕左下）、N=(0,-1)（屏幕右上）。
const BIT_E := 1
const BIT_W := 2
const BIT_S := 4
const BIT_N := 8
const NEIGHBOR_OFFSETS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## 每片型独立均匀缩放：片型包围盒≈1 格菱形包围盒（32×16px，取 min(32/w,16/h) 不外溢），
## 道路连接端点尽量落在共享边中点（手绘贴图出射角与网格轴不完全一致，端点误差 ≤4px，
## 相邻片端点互相探入形成连续衔接；0.55 统一缩放曾让单片长达 3 格、逐格堆叠穿帮）。
const SCALE_STRAIGHT := 16.0 / 72.0 # ≈0.222 → 25.1×16.0
const SCALE_CORNER := 16.0 / 124.0 # ≈0.129 → 15.7×16.0
const SCALE_T := 16.0 / 137.0 # ≈0.117 → 20.9×16.0
const SCALE_CROSS := 16.0 / 111.0 # ≈0.144 → 23.9×16.0
const SCALE_END := 16.0 / 82.0 # ≈0.195 → 20.1×16.0

# 朝向约束（关键）：2:1 等距下格坐标 90° 旋转不是屏幕刚体变换，禁止 Sprite2D.rotation = PI/2。
# 可用对称变换仅 identity / flip_h / flip_v / flip_h+flip_v，对应格空间的主对角线镜像
# (E↔S,W↔N)、副对角线镜像 (E↔N,S↔W)、180° 旋转 (E↔W,S↔N)。
# 贴图基准朝向（运行时截图标定，结论见 history/road-autotile.md）：
#   item-001 直行：连接 S↔N（屏幕左下↔右上）；flip_h 得 E↔W 轴向。
#   item-004 转弯：连接 E+N（开口朝屏幕右）；flip_h 得 S+W（开口朝屏幕左）。
#     几何限制：{E,S} 与 {W,N} 两种转弯不在 flip 对称轨道内，无精确贴图，
#     以最近朝向兜底（接通其中一侧），详见 history/road-autotile.md 遗留问题。
#   item-007 三叉：连接 E+W+S、缺口朝 N；flip 组合覆盖全部 4 个缺口朝向。
#   item-011 十字：四向连通，朝向对称，无需 flip。
#   item-012 路尽头：开口朝 S（屏幕左下）、圆头封口朝 N；flip 组合覆盖全部 4 向。

# 锚点（texture 像素）：贴图中的特征点，需对齐到格中心或共享边中点。
# 路尽头的特征点是开口中心（底缘 x≈44），锚到唯一连接方向的边中点，保证圆头留在本格内；
# 其余片型特征点为贴图中心（路口中心），锚到格中心。锚点随 flip 同步镜像，通过 position 施加
# （offset 会改变 flip 镜像轴，禁用）。
const ANCHOR_CENTER := Vector2(-1, -1) # 负值哨兵：取贴图中心
const ANCHOR_END_OPENING := Vector2(44, 80)

var _road_layer: Node2D
var _grid: BuildGrid
var _road_cells: Dictionary = {} # Vector2i -> Sprite2D
var _overlay_cells: Dictionary = {} # Vector2i -> {sprite, traffic}
var _mask_table: Dictionary = {} # int -> {texture, flip_h, flip_v, anchor}
var _preview_layer: Node2D
var _preview_pool: Array[Sprite2D] = []
var _build_map: AStarGrid2D
var _build_revision := -1


func _init(road_layer: Node2D, grid: BuildGrid) -> void:
	_road_layer = road_layer
	# y-sort：屏幕下方格的道路压在上方格之上（同一格带内按 y 序叠画）。
	_road_layer.y_sort_enabled = true
	_grid = grid
	_mask_table = _build_mask_table()


func place_road(cell: Vector2i) -> bool:
	if _road_cells.has(cell) or _grid.is_resource_cell(cell):
		return false
	if _grid.place(cell, Vector2i.ONE, {"kind": "road"}) < 0:
		return false
	remove_road_overlay(cell)
	var container := Node2D.new()
	var sprite := Sprite2D.new()
	# 挂载元数据供 get_road_cell O(1) 反查
	sprite.set_meta("road_cell", cell)
	container.add_child(sprite)
	_road_layer.add_child(container)
	_road_cells[cell] = sprite
	_refresh(cell)
	_refresh_neighbors(cell)
	return true


func remove_road(cell: Vector2i) -> bool:
	if not _road_cells.has(cell):
		return false
	_grid.remove_at(cell)
	var sprite: Sprite2D = _road_cells[cell]
	if sprite != null and is_instance_valid(sprite):
		if sprite.has_meta("road_cell"):
			sprite.remove_meta("road_cell")
		if sprite.get_parent() and sprite.get_parent() != _road_layer:
			sprite.get_parent().queue_free()
		else:
			sprite.queue_free()
	_road_cells.erase(cell)
	_refresh_neighbors(cell)
	return true


func update_road_overlay(cell: Vector2i, traffic_count: int) -> void:
	if traffic_count < 1 or traffic_count >= RoadTrafficTrackerClass.TARGET_TRAFFIC or _grid.is_resource_cell(cell):
		remove_road_overlay(cell)
		return
	var data: Dictionary = _overlay_cells.get(cell, {})
	if data.get("traffic", 0) == traffic_count:
		return
	if data.is_empty():
		var sprite := Sprite2D.new()
		_road_layer.add_child(sprite)
		data = {"sprite": sprite}
		_overlay_cells[cell] = data
	data["traffic"] = traffic_count
	_refresh_road_overlay(cell, data)


func _refresh_road_overlay(cell: Vector2i, data: Dictionary) -> void:
	var maturity := get_road_maturity(cell)
	# Mud and stone use the same tile. Blending its tint keeps total opacity equal to maturity.
	var stone_blend := maxf(0.0, inverse_lerp(STONE_BLEND_START, 1.0, maturity))
	var tint := MUD_TINT.lerp(Color.WHITE, stone_blend)
	tint.a = maturity
	var resolved: Dictionary = resolve(cell) if maturity > STONE_BLEND_START else resolve_mud(cell)
	var sprite: Sprite2D = data["sprite"]
	sprite.texture = resolved["texture"]
	sprite.scale = resolved["scale"]
	sprite.position = resolved["position"]
	sprite.modulate = tint


func remove_road_overlay(cell: Vector2i) -> void:
	if _overlay_cells.has(cell):
		_overlay_cells[cell]["sprite"].queue_free()
		_overlay_cells.erase(cell)


func has_any_stone_road(cell: Vector2i) -> bool:
	return get_road_maturity(cell) > STONE_BLEND_START


func has_road(cell: Vector2i) -> bool:
	return _road_cells.has(cell)


## Returns the shared 0..1 opacity and speed bonus from live traffic or a formed road.
func get_road_maturity(cell: Vector2i) -> float:
	# 旧档可能同时登记了资源与道路。保留原路，资源采空前禁用加速与扩路。
	if _grid.is_resource_cell(cell):
		return 0.0
	if has_road(cell):
		return 1.0
	if _overlay_cells.has(cell) and _grid.can_place(cell, Vector2i.ONE):
		return float(_overlay_cells[cell]["traffic"]) / RoadTrafficTrackerClass.TARGET_TRAFFIC
	return 0.0


func get_road_sprite(cell: Vector2i) -> Sprite2D:
	return _road_cells.get(cell)


func get_road_cell(sprite: Sprite2D) -> Variant:
	if sprite != null and sprite.has_meta("road_cell"):
		return sprite.get_meta("road_cell")
	# 兜底旧实例或无元数据情况
	for cell in _road_cells:
		if _road_cells[cell] == sprite:
			return cell
	return null


func resolve_mud(cell: Vector2i) -> Dictionary:
	var tex := TEXTURE_SINGLE
	var tex_width := maxf(1.0, float(tex.get_width()))
	var tex_height := maxf(1.0, float(tex.get_height()))
	var target_width := _grid.cell_size * 2.0
	var target_height := _grid.cell_size * 2.0 * 0.5773502691896257
	var scale := Vector2(target_width / tex_width, target_height / tex_height) * 1.01
	return {
		"texture": tex,
		"scale": scale,
		"position": _grid.cell_to_world_center(cell),
	}

## 按当前四邻居连通状态解析 cell 应显示的片型与最终世界坐标；预览直接复用该结果（含 flip）。
func resolve(cell: Vector2i) -> Dictionary:
	var tex := TEXTURE_SINGLE
	var tex_width := maxf(1.0, float(tex.get_width()))
	var tex_height := maxf(1.0, float(tex.get_height()))
	var target_width := _grid.cell_size * 2.0
	var target_height := _grid.cell_size * 2.0 * 0.5773502691896257
	var scale := Vector2(target_width / tex_width, target_height / tex_height) * 1.01
	return {
		"texture": tex,
		"scale": scale,
		"position": _grid.cell_to_world_center(cell),
	}


func _refresh(cell: Vector2i) -> void:
	if _road_cells.has(cell):
		var sprite: Sprite2D = _road_cells[cell]
		var resolved: Dictionary = resolve(cell)
		sprite.texture = resolved["texture"]
		sprite.scale = Vector2.ONE * resolved["scale"]
		
		var container = sprite.get_parent()
		if container and container != _road_layer:
			var cell_center = _grid.cell_to_world_center(cell)
			container.position = cell_center
			sprite.position = resolved["position"] - cell_center
		else:
			sprite.position = resolved["position"]
			
	if _overlay_cells.has(cell) and has_any_stone_road(cell):
		_refresh_road_overlay(cell, _overlay_cells[cell])


func _refresh_neighbors(cell: Vector2i) -> void:
	for offset in NEIGHBOR_OFFSETS:
		_refresh(cell + offset)


func _piece(texture: Texture2D, flip_h: bool, flip_v: bool, scale: float, anchor: Vector2 = ANCHOR_CENTER) -> Dictionary:
	return {"texture": texture, "flip_h": flip_h, "flip_v": flip_v, "scale": scale, "anchor": anchor}


func _build_mask_table() -> Dictionary:
	# mask bit: E=1, W=2, S=4, N=8。
	return {
		0: _piece(TEXTURE_STRAIGHT, false, false, SCALE_STRAIGHT), # 孤立格：直行默认朝向（S↔N）
		BIT_E: _piece(TEXTURE_END, true, false, SCALE_END, ANCHOR_END_OPENING), # 尽头，开口朝 E
		BIT_W: _piece(TEXTURE_END, false, true, SCALE_END, ANCHOR_END_OPENING), # 尽头，开口朝 W
		BIT_E | BIT_W: _piece(TEXTURE_STRAIGHT, true, false, SCALE_STRAIGHT), # 直行，E↔W 轴
		BIT_S: _piece(TEXTURE_END, false, false, SCALE_END, ANCHOR_END_OPENING), # 尽头，开口朝 S（基准）
		BIT_E | BIT_S: _piece(TEXTURE_CORNER, false, false, SCALE_CORNER), # 兜底：flip 轨道外，仅接通 E 侧
		BIT_S | BIT_W: _piece(TEXTURE_CORNER, true, false, SCALE_CORNER), # 转弯，连接 S+W
		BIT_E | BIT_W | BIT_S: _piece(TEXTURE_T, false, false, SCALE_T), # 三叉，缺口朝 N（基准）
		BIT_N: _piece(TEXTURE_END, true, true, SCALE_END, ANCHOR_END_OPENING), # 尽头，开口朝 N
		BIT_E | BIT_N: _piece(TEXTURE_CORNER, false, false, SCALE_CORNER), # 转弯，连接 E+N（基准）
		BIT_W | BIT_N: _piece(TEXTURE_CORNER, true, false, SCALE_CORNER), # 兜底：flip 轨道外，仅接通 W 侧
		BIT_E | BIT_W | BIT_N: _piece(TEXTURE_T, true, true, SCALE_T), # 三叉，缺口朝 S
		BIT_S | BIT_N: _piece(TEXTURE_STRAIGHT, false, false, SCALE_STRAIGHT), # 直行，S↔N 轴（基准）
		BIT_E | BIT_S | BIT_N: _piece(TEXTURE_T, true, false, SCALE_T), # 三叉，缺口朝 W
		BIT_W | BIT_S | BIT_N: _piece(TEXTURE_T, false, true, SCALE_T), # 三叉，缺口朝 E
		BIT_E | BIT_W | BIT_S | BIT_N: _piece(TEXTURE_CROSS, false, false, SCALE_CROSS), # 十字路口
	}


## 只有实体道路或工人已踩出的可见路径能延伸。空地仍归相机手势。
func can_start_extension(cell: Vector2i) -> bool:
	return get_road_maturity(cell) > 0.0 and _grid.can_place(cell, Vector2i.ONE, true)


## 拖路只比较四邻步数。已有道路和空地都保留单位权重，允许交叉而不向旧路绕行。
func find_build_route(start_cell: Vector2i, end_cell: Vector2i) -> Array[Vector2i]:
	if start_cell == end_cell or not can_start_extension(start_cell):
		return []
	if _grid.is_resource_cell(end_cell) or not _grid.can_place(end_cell, Vector2i.ONE, true):
		return []
	var revision := _grid.get_navigation_revision()
	if revision != _build_revision:
		_refresh_build_map()
		_build_revision = revision
	return _build_map.get_id_path(start_cell, end_cell)


## 复用图内存，只有占格改变才按单格可建规则更新障碍。桥上水面也不能铺路。
func _refresh_build_map() -> void:
	if _build_map == null:
		_build_map = AStarGrid2D.new()
		_build_map.region = Rect2i(BuildGrid.MIN_CELL, Vector2i(BuildGrid.WORLD_COLUMNS, BuildGrid.WORLD_ROWS))
		_build_map.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		_build_map.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
		_build_map.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
		_build_map.update()
	else:
		_build_map.fill_solid_region(_build_map.region, false)
	for cell in _grid.water_cells:
		_build_map.set_point_solid(cell)
	for cell in _grid.resource_cells:
		_build_map.set_point_solid(cell)
	for placement: Dictionary in _grid.get_placement_snapshot():
		if placement.metadata.get("kind") != "road":
			_build_map.fill_solid_region(Rect2i(placement.origin, placement.size))


# 原独立 A* 尚未提交。现用等成本四邻网格，恢复旧权重时用下方实现替换 find_build_route。
# ## 在世界边界与可占格约束下计算道路修建推荐路径。
# ## 从起点已有道路出发，经空地或已有道路到达终点，通过带微小转向惩罚的 A* 算法生成平直连续路线。
# ## @param start_cell 路径起点，必须为已有道路
# ## @param end_cell 路径终点，必须在边界内且可通行（已有道路或可占格空地）
# ## @param max_nodes 最大搜索展开节点数，防止极端情况卡顿
# ## @return 包含起终点的完整有序坐标数组，若不可达或起点不合法则返回空数组
# func find_build_route(start_cell: Vector2i, end_cell: Vector2i, max_nodes: int = 4096) -> Array[Vector2i]:
# 	if not has_road(start_cell):
# 		return []
# 	if not _grid.is_footprint_in_bounds(end_cell, Vector2i.ONE):
# 		return []
# 	# 终点必须是已有道路或可建道路的空地，且避开建筑/障碍
# 	if not has_road(end_cell) and not _grid.can_place(end_cell, Vector2i.ONE):
# 		return []
# 	if start_cell == end_cell:
# 		var single: Array[Vector2i] = [start_cell]
# 		return single
#
# 	# 小顶堆元素：[f_score: float, g_score: float, cell: Vector2i, dir: Vector2i]
# 	var open_heap: Array = []
# 	var g_scores: Dictionary = {}
# 	var came_from: Dictionary = {}
# 	var came_dir: Dictionary = {}
#
# 	var initial_h := float(absi(start_cell.x - end_cell.x) + absi(start_cell.y - end_cell.y))
# 	_heap_push(open_heap, [initial_h, 0.0, start_cell, Vector2i.ZERO])
# 	g_scores[start_cell] = 0.0
# 	came_dir[start_cell] = Vector2i.ZERO
#
# 	var nodes_expanded := 0
# 	var reached := false
#
# 	while not open_heap.is_empty():
# 		var current_item: Array = _heap_pop(open_heap)
# 		var current_g: float = current_item[1]
# 		var current_cell: Vector2i = current_item[2]
# 		var current_dir: Vector2i = current_item[3]
#
# 		if current_g > g_scores.get(current_cell, INF):
# 			continue
#
# 		if current_cell == end_cell:
# 			reached = true
# 			break
#
# 		nodes_expanded += 1
# 		if nodes_expanded >= max_nodes:
# 			return []
#
# 		for offset in NEIGHBOR_OFFSETS:
# 			var next_cell: Vector2i = current_cell + offset
# 			if not _grid.is_footprint_in_bounds(next_cell, Vector2i.ONE):
# 				continue
#
# 			# 步代价：已有道路 1.0，可占格空地 1.35，不可占格阻挡跳过
# 			var step_cost := 0.0
# 			if has_road(next_cell):
# 				step_cost = 1.0
# 			elif _grid.can_place(next_cell, Vector2i.ONE):
# 				step_cost = 1.35
# 			else:
# 				continue
#
# 			# 转向微小惩罚(+0.05)：同向平直延伸不惩罚，转向轻微惩罚以偏好平滑直线
# 			var turn_penalty := 0.0
# 			if current_dir != Vector2i.ZERO and offset != current_dir:
# 				turn_penalty = 0.05
#
# 			var tentative_g: float = current_g + step_cost + turn_penalty
# 			if tentative_g < g_scores.get(next_cell, INF):
# 				g_scores[next_cell] = tentative_g
# 				came_from[next_cell] = current_cell
# 				came_dir[next_cell] = offset
# 				var h := float(absi(next_cell.x - end_cell.x) + absi(next_cell.y - end_cell.y))
# 				_heap_push(open_heap, [tentative_g + h, tentative_g, next_cell, offset])
#
# 	if not reached:
# 		return []
#
# 	# 从终点向起点回溯路径
# 	var route: Array[Vector2i] = []
# 	var curr: Vector2i = end_cell
# 	while curr != start_cell:
# 		route.append(curr)
# 		if not came_from.has(curr):
# 			return []
# 		curr = came_from[curr]
# 	route.append(start_cell)
# 	route.reverse()
# 	return route

## 仅在已有道路图上做四邻 BFS 最短路径搜索待删除路段。
## 若终点不是道路，会自动尝试向附近道路吸附。
## @param start_cell 路径起点，必须为已有道路
## @param end_cell 路径终点，若非道路将尝试在半径 4 内吸附
## @return 包含起终点的待删除道路网格数组，不可达或无法吸附时返回空数组
func find_delete_route(start_cell: Vector2i, end_cell: Vector2i) -> Array[Vector2i]:
	if not has_road(start_cell):
		return []
	var target_cell := end_cell
	if not has_road(target_cell):
		var snapped = nearest_road_cell(target_cell, 4)
		if snapped == null:
			return []
		target_cell = snapped as Vector2i

	if start_cell == target_cell:
		var single: Array[Vector2i] = [start_cell]
		return single

	# 仅在已有道路图上做四邻 BFS
	var queue: Array[Vector2i] = [start_cell]
	var came_from: Dictionary = {start_cell: start_cell}
	var reached := false

	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		if current == target_cell:
			reached = true
			break

		for offset in NEIGHBOR_OFFSETS:
			var next_cell: Vector2i = current + offset
			if has_road(next_cell) and not came_from.has(next_cell):
				came_from[next_cell] = current
				queue.append(next_cell)

	if not reached:
		return []

	var route: Array[Vector2i] = []
	var curr: Vector2i = target_cell
	while curr != start_cell:
		route.append(curr)
		if not came_from.has(curr):
			return []
		curr = came_from[curr]
	route.append(start_cell)
	route.reverse()
	return route


## 查找距指定坐标曼哈顿距离最近的已有道路网格。
## @param target_cell 目标网格坐标
## @param max_radius 最大搜索曼哈顿半径（默认为 4）
## @return 最近的已有道路 Vector2i，若范围内无道路则返回 null
func nearest_road_cell(target_cell: Vector2i, max_radius: int = 4) -> Variant:
	if has_road(target_cell):
		return target_cell
	if max_radius < 1:
		return null
	for r in range(1, max_radius + 1):
		for dx in range(-r, r + 1):
			var rem := r - absi(dx)
			if rem == 0:
				var c := target_cell + Vector2i(dx, 0)
				if has_road(c):
					return c
			else:
				var c1 := target_cell + Vector2i(dx, rem)
				if has_road(c1):
					return c1
				var c2 := target_cell + Vector2i(dx, -rem)
				if has_road(c2):
					return c2
	return null


## 渲染修建或删除的路线实时高亮预览。
## 挂载于独立预览图层并池化复用精灵，不增加 _road_layer 道路计数，不干扰 _road_cells。
## @param cells 预览高亮网格数组
## @param mode 预览模式："build" 为修建，"delete" 为删除
## @param valid 路径是否有效合法，false 时整体红显
func show_route_preview(cells: Array[Vector2i], mode: String, valid: bool = true) -> void:
	if cells.is_empty():
		clear_route_preview()
		return

	if _preview_layer == null:
		_preview_layer = Node2D.new()
		_preview_layer.name = "RoutePreviewLayer"
		_preview_layer.z_index = 10

	if _preview_layer.get_parent() == null:
		_road_layer.add_child(_preview_layer)

	var needed := cells.size()
	while _preview_pool.size() < needed:
		var sprite := Sprite2D.new()
		_preview_layer.add_child(sprite)
		_preview_pool.append(sprite)

	for i in range(needed):
		var cell: Vector2i = cells[i]
		var sprite: Sprite2D = _preview_pool[i]
		var resolved: Dictionary = resolve(cell)
		sprite.texture = resolved["texture"]
		sprite.scale = resolved["scale"]
		sprite.position = resolved["position"]
		sprite.visible = true

		if mode == "delete":
			sprite.modulate = PREVIEW_COLOR_DELETE
		elif mode == "build":
			if not valid:
				sprite.modulate = PREVIEW_COLOR_INVALID
			elif has_road(cell):
				sprite.modulate = PREVIEW_COLOR_BUILD_EXISTING
			else:
				sprite.modulate = PREVIEW_COLOR_BUILD_NEW
		else:
			sprite.modulate = PREVIEW_COLOR_INVALID if not valid else PREVIEW_COLOR_BUILD_NEW

	for i in range(needed, _preview_pool.size()):
		_preview_pool[i].visible = false


## 清理并隐藏路线预览精灵，复用精灵对象池，将预览容器从图层卸载以避免影响子节点计数。
func clear_route_preview() -> void:
	for sprite in _preview_pool:
		sprite.visible = false
	if _preview_layer != null and _preview_layer.get_parent() != null:
		_preview_layer.get_parent().remove_child(_preview_layer)


## 批量修建给定路径中的道路。
## 自动跳过已有道路网格，对未修建网格调用 place_road。
## @param cells 待修建的道路网格坐标列表
## @return 实际成功修建的道路网格坐标列表
func build_route(cells: Array[Vector2i]) -> Array[Vector2i]:
	# 预览期间可能新增占格或失去起点，先校验整条路线，避免障碍两侧各铺半截。
	if cells.size() < 2 or not can_start_extension(cells.front()):
		return []
	for index in cells.size():
		if _grid.is_resource_cell(cells[index]) or not _grid.can_place(cells[index], Vector2i.ONE, true):
			return []
		if index > 0 and (cells[index] - cells[index - 1]).length_squared() != 1:
			return []
	var built: Array[Vector2i] = []
	for cell in cells:
		if has_road(cell):
			continue
		if place_road(cell):
			built.append(cell)
	return built


## 批量删除给定网格列表中的已有道路。
## 逐格调用 remove_road 清理道路与占用。
## @param cells 待删除的道路网格坐标列表
## @return 实际成功删除的道路网格坐标列表
func remove_route(cells: Array[Vector2i]) -> Array[Vector2i]:
	var removed: Array[Vector2i] = []
	for cell in cells:
		if remove_road(cell):
			removed.append(cell)
	return removed


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _preview_layer != null and is_instance_valid(_preview_layer):
			if _preview_layer.get_parent() == null:
				_preview_layer.free()


# 上述旧版 A* 的堆操作，恢复旧算法时一并取消注释。
# func _heap_push(heap: Array, item: Array) -> void:
# 	heap.append(item)
# 	var idx := heap.size() - 1
# 	while idx > 0:
# 		var parent_idx := (idx - 1) >> 1
# 		if heap[idx][0] < heap[parent_idx][0]:
# 			var temp = heap[idx]
# 			heap[idx] = heap[parent_idx]
# 			heap[parent_idx] = temp
# 			idx = parent_idx
# 		else:
# 			break
#
#
# func _heap_pop(heap: Array) -> Array:
# 	var top: Array = heap[0]
# 	var last: Array = heap.pop_back()
# 	if not heap.is_empty():
# 		heap[0] = last
# 		var idx := 0
# 		var heap_size := heap.size()
# 		while true:
# 			var left := (idx << 1) + 1
# 			var right := left + 1
# 			var smallest := idx
# 			if left < heap_size and heap[left][0] < heap[smallest][0]:
# 				smallest = left
# 			if right < heap_size and heap[right][0] < heap[smallest][0]:
# 				smallest = right
# 			if smallest != idx:
# 				var temp = heap[idx]
# 				heap[idx] = heap[smallest]
# 				heap[smallest] = temp
# 				idx = smallest
# 			else:
# 				break
# 	return top
