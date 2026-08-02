class_name DecorationHitIndex
extends RefCounted

## 装饰拾取空间索引：cell -> 该格装饰精灵列表，hover 拾取从全层遍历降为格候选。
## 装饰按精灵可视矩形覆盖的全部格子注册（含树冠向上/侧向溢出格），
## 保证任意可见像素的格坐标都能取到该精灵候选；精灵 queue_free 时经 tree_exiting 自动注销。
var _sprites_by_cell := {} # Vector2i -> Array[Sprite2D]
var _cells_by_sprite := {} # int(instance_id) -> Array[Vector2i]


func insert(sprite: Sprite2D, cells: Array[Vector2i]) -> void:
	remove(sprite)
	_cells_by_sprite[sprite.get_instance_id()] = cells
	for cell in cells:
		var list: Array = _sprites_by_cell.get_or_add(cell, [])
		list.append(sprite)
	if not sprite.tree_exiting.is_connected(remove.bind(sprite)):
		sprite.tree_exiting.connect(remove.bind(sprite))


func remove(sprite: Sprite2D) -> void:
	var id := sprite.get_instance_id()
	if not _cells_by_sprite.has(id):
		return
	var cells: Array = _cells_by_sprite[id]
	_cells_by_sprite.erase(id)
	for cell in cells:
		var list: Array = _sprites_by_cell.get(cell, [])
		list.erase(sprite)
		if list.is_empty():
			_sprites_by_cell.erase(cell)


## 命中格候选：装饰已按全部覆盖格注册，单格候选即可覆盖任意可见像素。
func candidates(cell: Vector2i) -> Array:
	return _sprites_by_cell.get(cell, [])


## 兼容旧调用的邻域候选：在单格基础上并入上方向邻格，调用方需要更宽候选集时使用。
func candidates_near(cell: Vector2i) -> Array:
	var result: Array = []
	for neighbor in [cell, cell + Vector2i(0, -1), cell + Vector2i(-1, 0), cell + Vector2i(-1, -1), cell + Vector2i(1, -1), cell + Vector2i(-1, 1)]:
		var list: Array = _sprites_by_cell.get(neighbor, [])
		for sprite in list:
			if is_instance_valid(sprite) and sprite.visible and not result.has(sprite):
				result.append(sprite)
	# 视觉最上层优先：按 z_index 降序，与全层遍历时代的前后关系保持一致语义。
	result.sort_custom(func(a, b): return a.z_index > b.z_index)
	return result
