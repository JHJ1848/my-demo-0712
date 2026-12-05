extends Node2D

# 以入口格为尾端。顶面沿地面两轴投影，侧壁沿屏幕竖直方向挤出。
const OUTLINE := [Vector2(0, -0.35), Vector2(1.15, -0.35), Vector2(1.15, -0.78),
	Vector2(2.45, 0), Vector2(1.15, 0.78), Vector2(1.15, 0.35), Vector2(0, 0.35)]
var _along := Vector2.ZERO
var _across := Vector2.ZERO


func show_entry(grid: BuildGrid, cell: Vector2i, direction: Vector2i) -> void:
	position = grid.cell_to_world_center(cell)
	visible = true
	var along := grid.cell_to_world_center(cell + direction) - position
	if along == _along:
		return
	_along = along
	_across = grid.cell_to_world_center(cell + Vector2i(-direction.y, direction.x)) - position
	queue_redraw()


func _draw() -> void:
	var base := PackedVector2Array()
	for point in OUTLINE:
		base.append(_along * point.x + _across * point.y)
	var lift := Vector2.UP * _along.length() * 0.26
	draw_colored_polygon(Transform2D(0, Vector2(1, 3)) * base, Color("12231788"))
	var top := Transform2D(0, lift) * base
	for i in base.size():
		var next := (i + 1) % base.size()
		if base[next].x >= base[i].x:
			continue
		var wall := PackedVector2Array([base[i], base[next], top[next], top[i]])
		draw_colored_polygon(wall, Color("208641") if base[next].y < base[i].y else Color("125a37"))
		draw_line(base[i], base[next], Color("143e24"), 1.6, true)
	draw_colored_polygon(top, Color("6dec43"))
	draw_colored_polygon(PackedVector2Array([top[2], top[3], top[4], (top[1] + top[5]) * 0.5]), Color("a6fb59"))
	top.append(top[0])
	draw_polyline(top, Color("153e26"), 3.0, true)
	draw_polyline(top, Color("ddff99"), 1.1, true)
