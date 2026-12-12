extends RefCounted

const WorkerNavigationGrid := preload("res://src/world/worker_navigation_grid.gd")
const SIZE := Vector2i(15, 15)
const OBSTACLES := [
	Rect2i(2, 2, 7, 8), # 大厅
	Rect2i(9, 3, 1, 6), # 柜台
	Rect2i(2, 10, 3, 1), # 告示与旗杆
	Rect2i(4, 12, 4, 2), # 木材
	Rect2i(10, 11, 3, 3), # 石材
	Rect2i(11, 1, 3, 3), # 木箱
]


## 只回答广场局部格的通行属性。货物显示为空时也保留货位。
static func isPaved(localCell: Vector2i) -> bool:
	if not Rect2i(Vector2i.ZERO, SIZE).has_point(localCell):
		return false
	for obstacle: Rect2i in OBSTACLES:
		if obstacle.has_point(localCell):
			return false
	return true


## 每次登记或撤销占地时调用一次。铺地只用道路寻路代价，整块建筑占地仍归 BuildGrid。
static func setNavigation(navigation: WorkerNavigationGrid, origin: Vector2i, occupied: bool) -> void:
	assert(navigation.region.encloses(Rect2i(origin, SIZE)))
	for y in SIZE.y:
		for x in SIZE.x:
			var localCell := Vector2i(x, y)
			navigation.set_occupancy(Rect2i(origin + localCell, Vector2i.ONE), isPaved(localCell), occupied)
