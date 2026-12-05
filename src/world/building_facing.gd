extends RefCounted

# 地图 +X、+Y 分别投影向右下、左下。旧农场和仓库的大门在左下立面。
static func base_direction(index: int) -> Vector2i:
	return Vector2i.DOWN if index in [1, 5] else Vector2i.RIGHT


static func direction(index: int, turns: int, mirrored: bool) -> Vector2i:
	var facing := base_direction(index)
	for step in turns:
		facing = Vector2i(-facing.y, facing.x)
	return Vector2i(facing.y, facing.x) if mirrored else facing


static func footprint(size: Vector2i, turns: int, mirrored: bool) -> Vector2i:
	return Vector2i(size.y, size.x) if (turns % 2 == 1) != mirrored else size


# 偶数边的两个中央格中固定选一个，再随整栋变换，四转或两次镜像后精确归位。
static func door(origin: Vector2i, size: Vector2i, index: int, turns: int, mirrored: bool) -> Vector2i:
	var original := footprint(size, turns, mirrored)
	var edge := Vector2i(original.x, original.y / 2)
	if base_direction(index) == Vector2i.DOWN:
		edge = Vector2i(original.x / 2, original.y)
	for step in turns:
		edge = Vector2i(original.y - 1 - edge.y, edge.x)
		original = Vector2i(original.y, original.x)
	if mirrored:
		edge = Vector2i(edge.y, edge.x)
	return origin + edge
