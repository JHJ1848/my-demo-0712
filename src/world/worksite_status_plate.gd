extends Node2D

## World-space, read-only production status: selected details or an autonomous state icon.
const RESOURCE_ORDER := ["crop", "food", "wood", "coal", "gold"]
const STATUS_FRAME_TEXTURE := preload("res://assets/ui/processed/production-status-frame-v2.png")
const STATUS_INPUT_TEXTURE := preload("res://assets/ui/processed/production-status-input-v2.png")
const STATUS_OUTPUT_TEXTURE := preload("res://assets/ui/processed/production-status-output-v2.png")
const STATUS_WORKER_TEXTURE := preload("res://assets/ui/processed/production-status-worker-v2.png")
const STATUS_OPERATING_TEXTURE := preload("res://assets/ui/processed/production-status-operating-v2.png")
const STATUS_STOPPED_TEXTURE := preload("res://assets/ui/processed/production-status-stopped-v2.png")

var _building_sprite: Sprite2D
var _economy
var _placement_id := -1
var _snapshot_key := ""
var _selected := false
var _operational := false
var _rotation := 0.0


func configure(building_sprite: Sprite2D, economy, placement_id: int) -> void:
	_building_sprite = building_sprite
	_economy = economy
	_placement_id = placement_id
	z_index = 12
	refresh()


func set_selected(value: bool) -> void:
	if _selected == value:
		return
	_selected = value
	_snapshot_key = ""
	refresh()


func refresh() -> void:
	if not is_instance_valid(_building_sprite):
		return
	var snapshot: Dictionary = _economy.get_building_snapshot(_placement_id)
	var snapshot_key := "%s|%s|%d|%d|%s|%s" % [snapshot.get("upkeep_per_second", {}), snapshot.get("production", {}), snapshot.get("assigned_workers", 0), snapshot.get("required_workers", 0), snapshot.get("is_operational", false), _selected]
	if snapshot_key != _snapshot_key:
		_snapshot_key = snapshot_key
		_rebuild_content(snapshot)
	position = _building_sprite.position + Vector2(0.0, -_building_sprite.texture.get_height() * _building_sprite.scale.y - 50.0)


func get_resource_icon_count() -> int:
	return 3 if _selected else 1


func get_worker_text() -> String:
	var label := get_node_or_null("Workers") as Label
	return label.text if label else ""


func _process(delta: float) -> void:
	if not _selected and _operational:
		_rotation = fmod(_rotation + delta * 4.2, TAU)
		queue_redraw()
	refresh()


func _rebuild_content(snapshot: Dictionary) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_operational = snapshot.get("is_operational", false)
	queue_redraw()
	if not _selected:
		return
	var panel_size := STATUS_FRAME_TEXTURE.get_size()
	_add_amounts(snapshot.get("upkeep_per_second", {}), -panel_size.x * 0.5 + 46.0, -26.0)
	_add_amounts(snapshot.get("production", {}), -panel_size.x * 0.5 + 46.0, 6.0)
	_add_text("Workers", "%d/%d" % [snapshot.get("assigned_workers", 0), snapshot.get("required_workers", 0)], Vector2(panel_size.x * 0.5 - 50.0, -6.0), Color("#f8f1d1"))


func _add_amounts(amounts: Dictionary, start_x: float, y: float) -> void:
	var x := start_x
	for resource in RESOURCE_ORDER:
		if not amounts.has(resource):
			continue
		_add_text("%sAmount" % resource, str(amounts[resource]), Vector2(x, y), Color("#f8f1d1"))
		x += 31.0
	if x == start_x:
		_add_text("None", "—", Vector2(x, y), Color("#9aadb9"))


func _add_text(node_name: String, text: String, local_position: Vector2, color: Color) -> void:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.position = local_position
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("#17212b"))
	label.add_theme_constant_override("outline_size", 2)
	add_child(label)


func _draw() -> void:
	if not _selected:
		var state_texture: Texture2D = STATUS_OPERATING_TEXTURE if _operational else STATUS_STOPPED_TEXTURE
		var state_size := state_texture.get_size()
		if _operational:
			draw_set_transform(Vector2.ZERO, _rotation)
		draw_texture(state_texture, -state_size * 0.5)
		if _operational:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var panel_size := STATUS_FRAME_TEXTURE.get_size()
	var panel_position := -panel_size * 0.5
	draw_texture(STATUS_FRAME_TEXTURE, panel_position)
	draw_texture(STATUS_INPUT_TEXTURE, panel_position + Vector2(10.0, 4.0))
	draw_texture(STATUS_OUTPUT_TEXTURE, panel_position + Vector2(10.0, 36.0))
	draw_texture(STATUS_WORKER_TEXTURE, panel_position + Vector2(panel_size.x - 88.0, 20.0))
