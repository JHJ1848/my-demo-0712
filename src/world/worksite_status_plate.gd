extends Node2D

const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const PanelAssets = preload("res://src/ui/panel_assets.gd")
const BuildingSpriteAnchor = preload("res://src/world/animated_building_sprite.gd")

## World-space, read-only production status: selected details or an autonomous state icon.
const RESOURCE_ORDER := ["crop", "food", "wood", "coal", "gold", "stone", "iron_ore", "plank"]
const STATUS_FRAME_TEXTURE := preload("res://assets/ui/processed/production-status-frame-v2.png")
## 世界层生产建筑状态牌微缩资源图标（36x36 规格，按 18x18 渲染，缩放比 0.5 防混叠；顶栏 51x51 使用 64x64 的 resource-icon-*.png）
const RESOURCE_ICON_TEXTURES := {
	"crop": preload("res://assets/ui/processed/resource-icon-crop-sm.png"),
	"food": preload("res://assets/ui/processed/resource-icon-food-sm.png"),
	"wood": preload("res://assets/ui/processed/resource-icon-wood-sm.png"),
	"coal": preload("res://assets/ui/processed/resource-icon-coal-sm.png"),
	"gold": preload("res://assets/ui/processed/resource-icon-gold-sm.png"),
	"stone": preload("res://assets/ui/processed/resource-icon-stone-sm.png"),
	"iron_ore": preload("res://assets/ui/processed/resource-icon-iron-ore-sm.png"),
	"iron_ingot": preload("res://assets/ui/processed/resource-icon-iron-ingot-sm.png"),
	"copper_ore": preload("res://assets/ui/processed/resource-icon-copper-ore-sm.png"),
	"copper_ingot": preload("res://assets/ui/processed/resource-icon-copper-ingot-sm.png"),
	"water": preload("res://assets/ui/processed/resource-icon-water-sm.png"),
	"residents": preload("res://assets/ui/processed/resource-icon-residents-sm.png"),
}

const STATUS_INPUT_TEXTURE := preload("res://assets/ui/processed/production-status-input-v2.png")
const STATUS_OUTPUT_TEXTURE := preload("res://assets/ui/processed/production-status-output-v2.png")
const STATUS_WORKER_TEXTURE := preload("res://assets/ui/processed/production-status-worker-v2.png")
const STATUS_OPERATING_TEXTURE := preload("res://assets/ui/processed/production-status-operating-v2.png")
const STATUS_STOPPED_TEXTURE := preload("res://assets/ui/processed/production-status-stopped-v2.png")
const SELECTED_PANEL_WIDTH := 194.0
const FRAME_CAP_WIDTH := 16.0
const FRAME_CENTER_SOURCE_X := 68.0
const RESOURCE_ICON_SIZE := 18.0
const STATE_ICON_SIZE := 54.0
const RECRUIT_RADIUS := 24.0
const RECRUIT_AMBER := Color("#ffc160")

var _building_sprite: Sprite2D
var _economy
var _placement_id := -1
var _snapshot_key := ""
var _selected := false
var _operational := false
var _needs_workers := false
var _recruitment_check: Callable
var _rotation := 0.0
var _refresh_timer := 0.0
var _last_building_pos := Vector2.INF
var _last_building_scale := Vector2.ZERO


func configure(building_sprite: Sprite2D, economy, placement_id: int) -> void:
	_building_sprite = building_sprite
	_economy = economy
	_placement_id = placement_id
	z_index = 4000
	z_as_relative = false
	_refresh_timer = 0.0
	refresh()


func set_selected(value: bool) -> void:
	if _selected == value:
		return
	_selected = value
	_snapshot_key = ""
	_refresh_timer = 0.0
	refresh()


func set_recruitment_check(entry_is_open: Callable) -> void:
	_recruitment_check = entry_is_open
	refresh()


func refresh() -> void:
	if not is_instance_valid(_building_sprite):
		return
	var snapshot: Dictionary = _economy.get_building_snapshot(_placement_id)
	var needs_workers: bool = int(snapshot.get("present_workers", 0)) < int(snapshot.get("required_workers", 0)) \
		and not snapshot.get("is_constructing", false) and _recruitment_check.is_valid() and _recruitment_check.call()
	if _needs_workers != needs_workers:
		_needs_workers = needs_workers
		queue_redraw()
	var snapshot_key := "%s|%s|%d|%d|%s|%s" % [snapshot.get("upkeep_per_second", {}), snapshot.get("production", {}), snapshot.get("assigned_workers", 0), snapshot.get("required_workers", 0), snapshot.get("is_operational", false), _selected]
	if snapshot_key != _snapshot_key:
		_snapshot_key = snapshot_key
		_rebuild_content(snapshot)
	_update_anchor_position()


func _update_anchor_position() -> void:
	if not is_instance_valid(_building_sprite):
		return
	_last_building_pos = _building_sprite.position
	_last_building_scale = _building_sprite.scale
	# 与建造进度条同一锚点：状态牌底边停在建筑可见顶边上方 GAP 处（世界坐标）。
	var overlay_height := float(STATUS_FRAME_TEXTURE.get_height()) if _selected else STATE_ICON_SIZE
	var top_world := _building_sprite.position.y + BuildingSpriteAnchor.visible_top_local_y(_building_sprite) * _building_sprite.scale.y
	position = Vector2(_building_sprite.position.x, top_world - BuildingSpriteAnchor.STATUS_TOP_GAP - overlay_height * 0.5)


func get_resource_icon_count() -> int:
	if not _selected:
		return 1
	var count := 0
	for child in get_children():
		if child.name.ends_with("Icon"):
			count += 1
	return count


func get_worker_text() -> String:
	var label := get_node_or_null("Workers") as Label
	return label.text if label else ""


func _process(delta: float) -> void:
	if not _selected and not _needs_workers and _operational:
		_rotation = fmod(_rotation + delta * 4.2, TAU)
		queue_redraw()

	_refresh_timer += delta
	# 状态快照按选定模式分级节流（0.1s / 0.25s），避免几十座建筑每帧全量快照深拷贝与字符串构建
	var interval := 0.1 if _selected else 0.25
	if _refresh_timer >= interval:
		_refresh_timer = 0.0
		refresh()
	elif is_instance_valid(_building_sprite) and (_building_sprite.position != _last_building_pos or _building_sprite.scale != _last_building_scale):
		_update_anchor_position()


func _rebuild_content(snapshot: Dictionary) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_operational = snapshot.get("is_operational", false)
	# 与状态牌使用同一份到岗、供料、暂停判断。
	var activity := _building_sprite.get_node_or_null("BuildingActivity")
	if activity:
		activity.set_running(_operational)
	queue_redraw()
	if not _selected:
		return
	_add_amounts(snapshot.get("upkeep_per_second", {}), -SELECTED_PANEL_WIDTH * 0.5 + 46.0, -26.0)
	_add_amounts(snapshot.get("production", {}), -SELECTED_PANEL_WIDTH * 0.5 + 46.0, 6.0)
	_add_text("Workers", "%d/%d" % [snapshot.get("assigned_workers", 0), snapshot.get("required_workers", 0)], Vector2(SELECTED_PANEL_WIDTH * 0.5 - 35.0, -6.0), Color("#f8f1d1"))


func _add_amounts(amounts: Dictionary, start_x: float, y: float) -> void:
	var x := start_x
	for resource in RESOURCE_ORDER:
		if not amounts.has(resource):
			continue
		_add_resource_amount(resource, amounts[resource], Vector2(x, y))
		x += 31.0
	if x == start_x:
		_add_text("None", "—", Vector2(x, y), Color("#9aadb9"))


func _add_resource_amount(resource: String, amount, local_position: Vector2) -> void:
	var texture: Texture2D = RESOURCE_ICON_TEXTURES.get(resource)
	if resource == "plank":
		texture = PanelAssets.resourceIcon(resource)
	if texture == null:
		_add_text("%sAmount" % resource, "板%s" % amount, local_position, Color("#f8f1d1"))
		return
	var icon := Sprite2D.new()
	icon.name = "%sIcon" % resource
	icon.texture = texture
	icon.scale = Vector2.ONE * RESOURCE_ICON_SIZE / icon.texture.get_width()
	icon.position = local_position + Vector2(RESOURCE_ICON_SIZE * 0.5, 9.0)
	add_child(icon)
	_add_text("%sAmount" % resource, str(amount), local_position + Vector2(20.0, 0.0), Color("#f8f1d1"))


func _add_text(node_name: String, text: String, local_position: Vector2, color: Color) -> void:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.position = local_position
	TownUiTheme.apply_text_style(label, TownUiTheme.FONT_SMALL, color)
	add_child(label)


func _draw() -> void:
	if _needs_workers:
		# Selected buildings keep their resource plate and put the badge just above it.
		var badge_y := -STATUS_FRAME_TEXTURE.get_height() * 0.5 - RECRUIT_RADIUS - 6.0 if _selected else 0.0
		_draw_recruitment_badge(Vector2(0.0, badge_y))
	if not _selected:
		if _needs_workers:
			return
		var state_texture: Texture2D = STATUS_OPERATING_TEXTURE if _operational else STATUS_STOPPED_TEXTURE
		var raw_size := state_texture.get_size()
		var scale_f := STATE_ICON_SIZE / maxf(raw_size.x, raw_size.y)
		var draw_size := raw_size * scale_f
		if _operational:
			draw_set_transform(Vector2.ZERO, _rotation)
		draw_texture_rect(state_texture, Rect2(-draw_size * 0.5, draw_size), false)
		if _operational:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var panel_position := Vector2(-SELECTED_PANEL_WIDTH * 0.5, -STATUS_FRAME_TEXTURE.get_height() * 0.5)
	# Keep the ornate caps at source pixel size and crop the wooden center to the compact width.
	draw_texture_rect_region(STATUS_FRAME_TEXTURE, Rect2(panel_position, Vector2(FRAME_CAP_WIDTH, STATUS_FRAME_TEXTURE.get_height())), Rect2(0.0, 0.0, FRAME_CAP_WIDTH, STATUS_FRAME_TEXTURE.get_height()))
	draw_texture_rect_region(STATUS_FRAME_TEXTURE, Rect2(panel_position + Vector2(FRAME_CAP_WIDTH, 0.0), Vector2(SELECTED_PANEL_WIDTH - FRAME_CAP_WIDTH * 2.0, STATUS_FRAME_TEXTURE.get_height())), Rect2(FRAME_CENTER_SOURCE_X, 0.0, SELECTED_PANEL_WIDTH - FRAME_CAP_WIDTH * 2.0, STATUS_FRAME_TEXTURE.get_height()))
	draw_texture_rect_region(STATUS_FRAME_TEXTURE, Rect2(panel_position + Vector2(SELECTED_PANEL_WIDTH - FRAME_CAP_WIDTH, 0.0), Vector2(FRAME_CAP_WIDTH, STATUS_FRAME_TEXTURE.get_height())), Rect2(STATUS_FRAME_TEXTURE.get_width() - FRAME_CAP_WIDTH, 0.0, FRAME_CAP_WIDTH, STATUS_FRAME_TEXTURE.get_height()))
	draw_texture(STATUS_INPUT_TEXTURE, panel_position + Vector2(10.0, 4.0))
	draw_texture(STATUS_OUTPUT_TEXTURE, panel_position + Vector2(10.0, 36.0))
	draw_texture(STATUS_WORKER_TEXTURE, panel_position + Vector2(SELECTED_PANEL_WIDTH - 70.0, 20.0))


func _draw_recruitment_badge(center: Vector2) -> void:
	draw_circle(center, RECRUIT_RADIUS, RECRUIT_AMBER, true, -1.0, true)
	draw_circle(center, RECRUIT_RADIUS - 2.5, TownUiTheme.PAPER_INK, true, -1.0, true)
	var avatar_size := STATUS_WORKER_TEXTURE.get_size().normalized() * 29.0
	var avatar_center := center + Vector2(-8.0, 0.0)
	draw_texture_rect(STATUS_WORKER_TEXTURE, Rect2(avatar_center - avatar_size * 0.5, avatar_size), false)
	var plus_center := center + Vector2(10.0, 1.0)
	draw_line(plus_center - Vector2(7.0, 0.0), plus_center + Vector2(7.0, 0.0), RECRUIT_AMBER, 4.0, true)
	draw_line(plus_center - Vector2(0.0, 7.0), plus_center + Vector2(0.0, 7.0), RECRUIT_AMBER, 4.0, true)
