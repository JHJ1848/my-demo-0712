extends Node2D
class_name GatherMarkStatusIcon

## 资源点"已标记采集"状态图标：与生产建筑状态牌同层级的世界空间标识，绕中心旋转。
const SELECTED_TEXTURE := preload("res://assets/processed/common/selected.png")
const ICON_WORLD_SIZE := 32.0
const ROTATION_SPEED := 2.4

var _rotation := 0.0


func _ready() -> void:
	z_index = 100
	z_as_relative = false


func _process(delta: float) -> void:
	_rotation = fmod(_rotation + delta * ROTATION_SPEED, TAU)
	queue_redraw()


func _draw() -> void:
	var size := SELECTED_TEXTURE.get_size()
	# 源图为 1536×1024 横版，取中心正方形区域避免拉伸。
	var side := mini(size.x, size.y)
	var region := Rect2((size.x - side) * 0.5, (size.y - side) * 0.5, side, side)
	var draw_size := Vector2.ONE * ICON_WORLD_SIZE
	draw_set_transform(Vector2.ZERO, _rotation)
	draw_texture_rect_region(SELECTED_TEXTURE, Rect2(-draw_size * 0.5, draw_size), region)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
