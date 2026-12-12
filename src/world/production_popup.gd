extends Node2D

const Anchor = preload("res://src/world/animated_building_sprite.gd")
const Plate = preload("res://src/world/worksite_status_plate.gd")
const PanelAssets = preload("res://src/ui/panel_assets.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const LIFETIME := 0.88
const ICON_SIZE := 22.0
const FONT_SIZE := TownUiTheme.FONT_ICON

var _items: Array[Dictionary] = []
var _width := 0.0
var _elapsed := 0.0
var _building: Sprite2D


func _init(output: Dictionary) -> void:
	z_as_relative = false
	z_index = 4001
	for resource: String in output:
		var amount := int(output[resource])
		if amount <= 0:
			continue
		var text := "+%d" % amount
		if not _items.is_empty():
			_width += 10.0
		_items.append({"x": _width, "icon": PanelAssets.resourceIcon(resource), "text": text})
		_width += ICON_SIZE + 3.0 + ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x


func _ready() -> void:
	_building = get_parent()
	_update_position()


func _process(delta: float) -> void:
	# 继承建筑层暂停，按真实时间上浮。3× 时相邻两批仍相隔约 26 屏幕像素。
	_elapsed += delta
	if _elapsed >= LIFETIME:
		queue_free()
		return
	_update_position()
	modulate.a = 1.0 - smoothstep(0.45, LIFETIME, _elapsed)


func _update_position() -> void:
	# 复用状态牌的可见顶边，抵消建筑和镜头缩放，让图标始终保持可读大小。
	var zoom := get_canvas_transform().get_scale().x
	scale = Vector2.ONE / (_building.scale.abs() * zoom)
	var gap := Anchor.STATUS_TOP_GAP + Plate.STATE_ICON_SIZE
	position.y = Anchor.visible_top_local_y(_building) - gap / _building.scale.y - (16.0 + _elapsed * 80.0) * scale.y


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for item in _items:
		var x: float = item.x - _width * 0.5
		draw_texture_rect(item.icon, Rect2(x, -ICON_SIZE * 0.5, ICON_SIZE, ICON_SIZE), false)
		var baseline := Vector2(x + ICON_SIZE + 3.0, FONT_SIZE * 0.35)
		draw_string_outline(font, baseline, item.text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 4, TownUiTheme.OUTLINE_COLOR)
		draw_string(font, baseline, item.text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TownUiTheme.TEXT_PRIMARY)
