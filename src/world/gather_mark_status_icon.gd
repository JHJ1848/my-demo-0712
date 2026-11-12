extends Node2D
class_name GatherMarkStatusIcon

## 资源点"已标记采集"状态图标：世界空间正朝下金边红箭头，垂直上下轻盈浮动。
const SELECTED_TEXTURE := preload("res://assets/processed/common/selected.png")
const ICON_WORLD_SIZE := 32.0
const BOB_SPEED := 4.2
const BOB_AMPLITUDE := 4.5

var _elapsed := 0.0


func _ready() -> void:
	z_index = 100
	z_as_relative = false


func _process(delta: float) -> void:
	# 累加时间并驱动垂直上下轻盈浮动，无须旋转
	_elapsed = fmod(_elapsed + delta, TAU * 100.0)
	queue_redraw()


func _draw() -> void:
	var size := SELECTED_TEXTURE.get_size()
	var side := mini(size.x, size.y)
	var region := Rect2((size.x - side) * 0.5, (size.y - side) * 0.5, side, side)
	var draw_size := Vector2.ONE * ICON_WORLD_SIZE
	var offset_y := sin(_elapsed * BOB_SPEED) * BOB_AMPLITUDE
	var dest_rect := Rect2(Vector2(-draw_size.x * 0.5, -draw_size.y * 0.5 + offset_y), draw_size)
	draw_texture_rect_region(SELECTED_TEXTURE, dest_rect, region)
