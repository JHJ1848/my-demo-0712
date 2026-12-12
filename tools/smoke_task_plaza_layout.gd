extends SceneTree

const Layout := preload("res://src/world/task_plaza_layout.gd")
const Navigation := preload("res://src/world/worker_navigation_grid.gd")
const Grid := preload("res://src/world/build_grid.gd")
const Roads := preload("res://src/world/road_network.gd")
const ORIGIN := Vector2i(-11, 6)
const AREA := Rect2i(ORIGIN, Vector2i(15, 15))
const MAP := [
	"...............",
	"...........###.",
	"..#######..###.",
	"..########.###.",
	"..########.....",
	"..########.....",
	"..########.....",
	"..########.....",
	"..########.....",
	"..#######......",
	"..###..........",
	"..........###..",
	"....####..###..",
	"....####..###..",
	"...............",
]

var failures := 0
var checks := 0


func _initialize() -> void:
	var inside := Navigation.new(AREA)
	var outside := Navigation.new(AREA.grow(1))
	Layout.setNavigation(inside, ORIGIN, true)
	Layout.setNavigation(outside, ORIGIN, true)
	var grid := Grid.new()
	var layer := Node2D.new()
	var roads := Roads.new(layer, grid)
	var plaza := grid.place(ORIGIN, Layout.SIZE, {"definition_index": 12, "starter": true})
	_check(plaza > 0 and Layout.SIZE == AREA.size, "single 15x15 building")
	var paved := 0
	var exits := 0
	for y in MAP.size():
		for x in MAP[y].length():
			var local := Vector2i(x, y)
			var cell := ORIGIN + local
			var walkable: bool = MAP[y][x] == "."
			_check(Layout.isPaved(local) == walkable and inside.is_point_solid(cell) != walkable, "layout %s" % local)
			_check(not grid.can_place(cell, Vector2i.ONE, true) and grid.get_placement_at(cell).id == plaza, "reserved %s" % local)
			_check(not roads.place_road(cell) and not roads.has_road(cell) and not roads.can_start_extension(cell)
				and not roads.remove_road(cell), "no editable road %s" % local)
			if not walkable:
				continue
			paved += 1
			_check(inside.get_point_weight_scale(cell) == Navigation.ROAD_COST, "road cost %s" % local)
			# 只在 15×15 内寻路，无法借助外围空地绕过断开的通道。
			if cell != ORIGIN:
				_check(_validRoute(inside.find_path(ORIGIN, cell), ORIGIN, cell), "reachable %s" % local)
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var neighbor := cell + step
				if AREA.has_point(neighbor):
					continue
				exits += 1
				_check(not Layout.isPaved(neighbor - ORIGIN) and outside.get_point_weight_scale(neighbor) == Navigation.OPEN_COST
					and outside.find_path(cell, neighbor) == [cell, neighbor]
					and outside.find_path(neighbor, cell) == [neighbor, cell], "two-way exit %s" % neighbor)
	_check(paved == 134 and exits == 60, "134 paved, 91 blocked, 60 outward steps")
	_check(layer.get_child_count() == 0 and grid.get_occupied_count() == 1, "no road sprites or extra placements")
	_check(grid.place(ORIGIN - Vector2i(4, 4), Vector2i(5, 5)) < 0, "one tile of overlap blocks housing")
	_check(inside.find_path(ORIGIN + Vector2i(10, 0), ORIGIN + Vector2i(10, 10)).size() == 11, "counter and crates passage")
	_check(inside.find_path(ORIGIN + Vector2i(1, 11), ORIGIN + Vector2i(9, 11)).size() == 9, "notice and timber passage")
	var from := ORIGIN + Vector2i(-1, -1)
	var to := ORIGIN + Vector2i(15, -1)
	_check(outside.find_path(from, to).has(ORIGIN + Vector2i(7, 0)), "road cost attracts a longer path through plaza")
	Layout.setNavigation(outside, ORIGIN, false)
	_check(outside.find_path(from, to).size() == 17 and outside.get_point_weight_scale(ORIGIN) == Navigation.OPEN_COST
		and not outside.is_point_solid(ORIGIN + Vector2i(7, 7)), "removing test mask restores open costs and hall")
	grid.free()
	layer.free()
	print("PLAZA layout paved=%d blocked=%d exits=%d checks=%d failures=%d" % [paved, AREA.get_area() - paved, exits, checks, failures])
	quit(1 if failures else 0)


func _validRoute(path: Array[Vector2i], start: Vector2i, target: Vector2i) -> bool:
	if path.is_empty() or path.front() != start or path.back() != target:
		return false
	for i in range(1, path.size()):
		if (path[i] - path[i - 1]).length_squared() != 1 or not Layout.isPaved(path[i] - ORIGIN):
			return false
	return true


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
