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
var _overlay_cells: Dictionary = {} # Vector2i -> Sprite2D
var _mask_table: Dictionary = {} # int -> {texture, flip_h, flip_v, anchor}


func _init(road_layer: Node2D, grid: BuildGrid) -> void:
	_road_layer = road_layer
	# y-sort：屏幕下方格的道路压在上方格之上（同一格带内按 y 序叠画）。
	_road_layer.y_sort_enabled = true
	_grid = grid
	_mask_table = _build_mask_table()


func place_road(cell: Vector2i) -> bool:
	if _road_cells.has(cell):
		return false
	if _grid.place(cell, Vector2i.ONE, {"kind": "road"}) < 0:
		return false
	var container := Node2D.new()
	var sprite := Sprite2D.new()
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
	if sprite.get_parent() and sprite.get_parent() != _road_layer:
		sprite.get_parent().queue_free()
	else:
		sprite.queue_free()
	_road_cells.erase(cell)
	_refresh_neighbors(cell)
	return true


func update_road_overlay(cell: Vector2i, traffic_count: int) -> void:
	if traffic_count >= 10 or traffic_count < 1:
		remove_road_overlay(cell)
		return
		
	var data: Dictionary = _overlay_cells.get(cell, {})
	var old_traffic: int = data.get("traffic", 0)
	
	if data.is_empty():
		var container := Node2D.new()
		var mud := Sprite2D.new()
		var stone := Sprite2D.new()
		container.add_child(mud)
		container.add_child(stone)
		_road_layer.add_child(container)
		data = {"container": container, "mud": mud, "stone": stone, "traffic": traffic_count}
		_overlay_cells[cell] = data
	else:
		data["traffic"] = traffic_count
		
	var mud: Sprite2D = data["mud"]
	var stone: Sprite2D = data["stone"]
	var container: Node2D = data["container"]
	
	if traffic_count <= 5:
		mud.modulate = Color(0.6, 0.45, 0.3, float(traffic_count) / 5.0) # 泥路颜色：褐色 + 透明度
		stone.modulate.a = 0.0
	else:
		var stone_a := float(traffic_count - 5) / 5.0
		stone.modulate = Color(1.0, 1.0, 1.0, stone_a)
		mud.modulate = Color(0.6, 0.45, 0.3, 1.0 - stone_a)
		
	var mud_res: Dictionary = resolve_mud(cell)
	mud.texture = mud_res["texture"]
	mud.scale = Vector2.ONE * mud_res["scale"]
	
	var cell_center := _grid.cell_to_world_center(cell)
	container.position = cell_center
	mud.position = mud_res["position"] - cell_center
	
	if traffic_count >= 6:
		var stone_res: Dictionary = resolve(cell)
		stone.texture = stone_res["texture"]
		stone.scale = Vector2.ONE * stone_res["scale"]
		stone.position = stone_res["position"] - cell_center
	else:
		stone.texture = null
		
	if (old_traffic < 6 and traffic_count >= 6) or (old_traffic >= 6 and traffic_count < 6):
		_refresh_neighbors(cell)


func remove_road_overlay(cell: Vector2i) -> void:
	if _overlay_cells.has(cell):
		var data: Dictionary = _overlay_cells[cell]
		var old_traffic: int = data.get("traffic", 0)
		data["container"].queue_free()
		_overlay_cells.erase(cell)
		if old_traffic >= 6:
			_refresh_neighbors(cell)


func has_any_stone_road(cell: Vector2i) -> bool:
	return _road_cells.has(cell) or (_overlay_cells.has(cell) and _overlay_cells[cell].get("traffic", 0) >= 6)


func has_road(cell: Vector2i) -> bool:
	return _road_cells.has(cell)


func get_road_sprite(cell: Vector2i) -> Sprite2D:
	return _road_cells.get(cell)


func get_road_cell(sprite: Sprite2D) -> Variant:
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
			
	if _overlay_cells.has(cell):
		var data: Dictionary = _overlay_cells[cell]
		if data.get("traffic", 0) >= 6:
			var stone: Sprite2D = data["stone"]
			var stone_res: Dictionary = resolve(cell)
			stone.texture = stone_res["texture"]
			stone.scale = Vector2.ONE * stone_res["scale"]
			var cell_center = _grid.cell_to_world_center(cell)
			stone.position = stone_res["position"] - cell_center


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
