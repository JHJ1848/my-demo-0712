extends Control
class_name MinimapControl

const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const TownMapArt = preload("res://src/ui/town_map_art.gd")
const PanelAssets = preload("res://src/ui/panel_assets.gd")
const Road = preload("res://src/world/road_network.gd")

signal expand_requested
signal close_requested
signal world_position_requested(world_position: Vector2)

class MinimapProjection:
	var center: Vector2
	var rx: float
	var ry: float
	var worldCenter: Vector2
	var halfWorldWidth: float
	var halfWorldHeight: float
	var cameraOffset := Vector2.ZERO
	var zoom: float

var _world_rect := Rect2(0, 0, 9600, 9600)
var _camera_world_position := _world_rect.get_center()
var _camera_zoom := Vector2.ONE
var _viewport_base_size := Vector2(1280, 720)
var _registry
var _scenario_id := ""
var _cached_elements := {}
var _zoom_level := 1.0
var _smallZoom := 1.0
var _expanded := false
var _is_dragging := false
var _dragStart := Vector2.ZERO
var _dragCenter := Vector2.ZERO
var _panCenter := Vector2.ZERO
var _panning := false
var _mapClip := Control.new()
var _mapContent := Node2D.new()
var _art := TownMapArt.new()
var _frame := Node2D.new()
var _frameDraws := 0
var _top_bar := HBoxContainer.new()
var _legend := HBoxContainer.new()
var _zoom_toggle_button: Button
var _expandButton: Button
var _zoomOut: Button
var _zoomIn: Button
var _title := Label.new()
var _hint := Label.new()
var map_buttons: Array[Button] = []


func _ready() -> void:
	custom_minimum_size = Vector2(210, 158)
	mouse_force_pass_scroll_events = false
	clip_contents = true
	# 内部子节点与旧 F10 布局隔离，所有投影内容共用同一硬裁剪区。
	_mapClip.name = "MapClip"
	_mapClip.draw.connect(func(): _mapClip.draw_rect(Rect2(Vector2.ZERO, _mapClip.size), Color("102b30")))
	_mapClip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mapClip.clip_contents = true
	_mapClip.show_behind_parent = true
	add_child(_mapClip, false, Node.INTERNAL_MODE_FRONT)
	_mapClip.add_child(_mapContent)
	_mapContent.add_child(_art)
	_mapClip.add_child(_frame)
	_frame.draw.connect(_draw_camera_frame)
	_setup_top_bar()
	resized.connect(_layoutMapClip)
	_layoutMapClip()


func _layoutMapClip() -> void:
	var area := _map_rect()
	if not area.has_area():
		return
	_mapClip.position = area.position
	_mapClip.size = area.size
	var p := _mapProjection(area)
	_art.layout(_world_rect, Vector2(p.rx / p.halfWorldWidth, p.ry / p.halfWorldHeight) * p.zoom, _expanded, p.zoom)
	_updateOffset()
	queue_redraw()


func _updateOffset() -> void:
	# 相机平移只更新裁剪层内的整体变换。1× 地图连变换都不需要更新。
	var p := _mapProjection(_map_rect())
	_mapContent.position = _mapClip.size * 0.5 - p.cameraOffset * p.zoom
	_frame.queue_redraw()


func get_map_stats() -> Dictionary:
	var counts := _art.stats.duplicate()
	counts["camera_redraws"] = _frameDraws
	for key in ["roads", "resources", "buildings", "workers"]:
		counts[key] = _art.groups[_art.get(key)].size()
	return counts


func configure(world_rect: Rect2) -> void:
	if not world_rect.has_area():
		return
	_world_rect = world_rect
	_camera_world_position = _clamp_to_world(_camera_world_position)
	if is_node_ready():
		_layoutMapClip()


func bind_world(world: Node2D) -> void:
	# HUD 的 _ready 比主场景早，必须在世界生成或读档后重新取得实际范围。
	configure(world.get_node("BuildGrid").get_world_bounds())
	_art.bind_world(world, _cached_elements)


func set_viewport_world_base_size(viewport_size: Vector2) -> void:
	if not viewport_size.is_equal_approx(_viewport_base_size):
		_viewport_base_size = viewport_size
		_frame.queue_redraw()


func set_camera_world_position(world_position: Vector2) -> void:
	var clamped := _clamp_to_world(world_position)
	if not clamped.is_equal_approx(_camera_world_position):
		_camera_world_position = clamped
		if not _expanded and _zoom_level > 1.0:
			_updateOffset()
		else:
			_frame.queue_redraw()


func set_camera_zoom(z: Vector2) -> void:
	if not z.is_equal_approx(_camera_zoom):
		_camera_zoom = z
		_frame.queue_redraw()


func set_registry(registry, scenario_id: String) -> void:
	if _registry:
		_registry.element_registered.disconnect(_cache_element)
		_registry.element_updated.disconnect(_cache_element)
		_registry.element_removed.disconnect(_removeElement)
		_registry.registry_reloaded.disconnect(_rebuild_cache)
	_registry = registry
	_scenario_id = scenario_id
	if _registry:
		_registry.element_registered.connect(_cache_element)
		_registry.element_updated.connect(_cache_element)
		_registry.element_removed.connect(_removeElement)
		_registry.registry_reloaded.connect(_rebuild_cache)
	_rebuild_cache()


func _rebuild_cache() -> void:
	_cached_elements.clear()
	if _registry:
		for kind in ["road", "decoration", "building", "role"]:
			for element in _registry.elements_by_kind_readonly(kind, _scenario_id):
				_cache_element(element)
	_art.refresh()


func _cache_element(element: Dictionary) -> void:
	if element.scenario != _scenario_id or not element.has("world_position"):
		_removeElement(element)
		return
	var kind: String = element.kind
	var metadata: Dictionary = element.get("metadata", {})
	var record := {"kind": kind, "pos": Vector2(element.world_position[0], element.world_position[1]),
		"marked": metadata.get("gather_marked", false), "mirrored": metadata.get("mirrored", false),
		"asset_id": element.get("asset_id", ""), "building": metadata.get("is_constructing", false)}
	if _cached_elements.get(element.id) == record:
		return
	_cached_elements[element.id] = record
	_refreshKind(kind)


func _removeElement(element: Dictionary) -> void:
	if _cached_elements.erase(element.id):
		_refreshKind(element.kind)


func _refreshKind(kind: String) -> void:
	match kind:
		"role": _art.workers.queue_redraw()
		"building": _art.buildings.queue_redraw()
		"road": _art.roads.queue_redraw()
		"decoration": _art.resources.queue_redraw()


func _setup_top_bar() -> void:
	_top_bar.name = "MinimapTopBar"
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_left = 6
	_top_bar.offset_top = 2
	_top_bar.offset_right = -6
	_top_bar.offset_bottom = 28
	_top_bar.add_theme_constant_override("separation", 6)
	add_child(_top_bar, false, Node.INTERNAL_MODE_BACK)
	_title.text = "矿镇地图"
	TownUiTheme.apply_label(_title, 16, TownUiTheme.TEXT_TITLE)
	_top_bar.add_child(_title)
	_hint.name = "HomeHint"
	_hint.text = "H 回城"
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TownUiTheme.apply_label(_hint, 13, TownUiTheme.TEXT_PRIMARY)
	_top_bar.add_child(_hint)
	_zoom_toggle_button = _button("ZoomToggle", "1×", "wood", _on_zoom_toggle_pressed, 38)
	_expandButton = _button("ExpandMap", "全屏", "teal", expand_requested.emit, 52)
	_zoomOut = _button("ZoomOut", "−", "wood", _stepZoom.bind(0.5), 46)
	_zoomIn = _button("ZoomIn", "+", "wood", _stepZoom.bind(2.0), 46)
	_button("Locate", "当前视野", "teal", _locate, 106)
	_button("Close", "关闭", "red", close_requested.emit, 96)
	_legend.name = "Legend"
	_legend.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_legend.offset_top = -41
	_legend.alignment = BoxContainer.ALIGNMENT_CENTER
	_legend.add_theme_constant_override("separation", 10)
	add_child(_legend, false, Node.INTERNAL_MODE_BACK)
	_legendItem("建筑", PanelAssets.buildingThumbnail(0, true))
	_legendItem("施工", PanelAssets.texture("ui.build-tray.category.base.map"))
	_legendItem("道路", Road.TEXTURE_SINGLE)
	_legendItem("水系", PanelAssets.resourceIcon("water"))
	_legendItem("资源", PanelAssets.resourceIcon("wood"))
	_legendItem("男工", PanelAssets.texture("ui.worker-portrait.0.map"))
	_legendItem("女工", PanelAssets.texture("ui.worker-portrait.1.map"))
	_legendItem("采集", TownMapArt.Mark.SELECTED_TEXTURE)
	_legendItem("视野", null)
	set_expanded(false)


func _button(key: String, caption: String, material: String, action: Callable, width: float) -> Button:
	var button := Button.new()
	button.name = key
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	var compact := key in ["ZoomToggle", "ExpandMap"]
	button.custom_minimum_size = Vector2(width, 26 if compact else 40)
	TownUiTheme.apply_button_theme(button, material)
	button.add_theme_font_size_override("font_size", 14 if compact else 19)
	if compact:
		for state in ["normal", "hover", "pressed", "disabled"]:
			button.get_theme_stylebox(state).set_content_margin_all(1)
	button.pressed.connect(action)
	_top_bar.add_child(button)
	map_buttons.append(button)
	return button


func _legendItem(caption: String, texture: Texture2D) -> void:
	var icon := TextureRect.new()
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.custom_minimum_size = Vector2(32, 32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = texture
	if caption == "视野":
		icon.draw.connect(func(): icon.draw_rect(Rect2(1, 8, 30, 20), Color("ffe06a"), false, 2))
	elif caption == "施工":
		icon.draw.connect(func(): icon.draw_line(Vector2(1, 35), Vector2(31, 35), Color("ffb64f"), 3))
	_legend.add_child(icon)
	var label := Label.new()
	label.text = caption
	TownUiTheme.apply_label(label, 18, TownUiTheme.TEXT_PRIMARY)
	_legend.add_child(label)


func set_expanded(active: bool) -> void:
	if active:
		_smallZoom = _zoom_level
	_expanded = active
	_is_dragging = false
	_panCenter = _world_rect.get_center()
	_title.text = "矿镇全图" if active else "矿镇地图"
	_hint.text = "滚轮缩放   拖动平移   点击定位   Esc 返回" if active else "H 回城"
	_title.add_theme_font_size_override("font_size", 26 if active else 16)
	_hint.add_theme_font_size_override("font_size", 17 if active else 13)
	_top_bar.offset_bottom = 44 if active else 28
	_top_bar.add_theme_constant_override("separation", 12 if active else 6)
	_legend.visible = active
	for button in map_buttons:
		button.visible = active if button != _expandButton and button != _zoom_toggle_button else not active
	set_process_input(active)
	_setZoom(1.0 if active else _smallZoom)


func _input(event: InputEvent) -> void:
	if not _expanded or not event is InputEventKey:
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed("ui_cancel"):
		close_requested.emit()


func _on_zoom_toggle_pressed() -> void:
	_setZoom(2.0 if _zoom_level == 1.0 else 1.0)


func _locate() -> void:
	_panCenter = _camera_world_position
	_setZoom(maxf(2.0, _zoom_level))


func _stepZoom(factor: float) -> void:
	_setZoom(_zoom_level * factor)


func _setZoom(level: float) -> void:
	_zoom_level = clampf(level, 1.0, 8.0 if _expanded else 2.0)
	_zoom_toggle_button.text = "%d×" % int(_zoom_level)
	if _expanded:
		_title.text = "矿镇全图  %d×" % int(_zoom_level)
		_zoomOut.disabled = _zoom_level == 1.0
		_zoomIn.disabled = _zoom_level == 8.0
	_layoutMapClip()


func _gui_input(event: InputEvent) -> void:
	var area := _map_rect()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and area.has_point(event.position):
				_is_dragging = true
				_panning = false
				_dragStart = event.position
				_dragCenter = _panCenter
				if not _expanded:
					world_position_requested.emit(_mouseWorld(event.position))
			elif not event.pressed and _is_dragging:
				_is_dragging = false
				if _expanded and not _panning and area.has_point(event.position) and not event.canceled:
					world_position_requested.emit(_mouseWorld(event.position))
		elif event.pressed and area.has_point(event.position) and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var factor := 2.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.5
			var level := clampf(_zoom_level * factor, 1.0, 8.0 if _expanded else 2.0)
			if _expanded:
				# 保持光标下的世界点稳定，避免靠近菱形边缘时二次反算被夹紧。
				var anchor := _mouseWorld(event.position)
				_panCenter = _limitCenter(anchor + (_panCenter - anchor) * (_zoom_level / level))
			if level != _zoom_level:
				_setZoom(level)
		accept_event()
	elif event is InputEventMouseMotion and _is_dragging:
		if not _expanded:
			world_position_requested.emit(_mouseWorld(event.position))
		elif _dragStart.distance_to(event.position) > 4.0 or _panning:
			_panning = true
			_panCenter = _limitCenter(_dragCenter - (event.position - _dragStart) / _art.scale)
			_updateOffset()
		accept_event()


func _limitCenter(point: Vector2) -> Vector2:
	var rel := (point - _world_rect.get_center()) / (_world_rect.size * 0.5)
	return _world_rect.get_center() + (point - _world_rect.get_center()) / maxf(1.0, absf(rel.x) + absf(rel.y))


func _mouseWorld(screen_pos: Vector2) -> Vector2:
	var projection := _mapProjection(_map_rect())
	var iso_pos := (screen_pos - projection.center) / projection.zoom + projection.cameraOffset

	var rel_x := iso_pos.x / maxf(projection.rx, 1.0)
	var rel_y := iso_pos.y / maxf(projection.ry, 1.0)

	# 曼哈顿范数约束在菱形草地内部
	var l1 := absf(rel_x) + absf(rel_y)
	if l1 > 1.0:
		rel_x /= l1
		rel_y /= l1

	var world_pos := Vector2(
		projection.worldCenter.x + rel_x * projection.halfWorldWidth,
		projection.worldCenter.y + rel_y * projection.halfWorldHeight
	)
	return world_pos


func _draw() -> void:
	var area := _map_rect()
	if not area.has_area():
		return
	draw_rect(area, TownUiTheme.BORDER_BRASS, false, 2.0)
	draw_rect(area.grow(-2), Color("5b897d"), false, 1.0)


func _cameraFrameRect() -> Rect2:
	var projection := _mapProjection(_map_rect())
	var half := _viewport_base_size / _camera_zoom * 0.5
	var start := _world_to_minimap_point(_camera_world_position - half, projection)
	var end := _world_to_minimap_point(_camera_world_position + half, projection)
	return Rect2(start - _mapClip.position, end - start)


func _draw_camera_frame() -> void:
	_frameDraws += 1
	var frame := _cameraFrameRect()
	_frame.draw_rect(frame, Color("ffe17a1a"))
	_frame.draw_rect(frame, Color("422a15"), false, 3.0)
	_frame.draw_rect(frame, Color("ffe06a"), false, 1.7)


func _mapProjection(mapRect: Rect2) -> MinimapProjection:
	# 绘制与点击反算共用同一套菱形尺寸、世界范围和相机偏移。
	const DIAMOND_SLOPE := 0.577350269 # tan(30°)
	var projection := MinimapProjection.new()
	projection.center = mapRect.get_center()
	projection.rx = (mapRect.size.x - 10.0) * 0.5
	projection.ry = projection.rx * DIAMOND_SLOPE
	if projection.ry * 2.0 > mapRect.size.y - 6.0:
		projection.ry = (mapRect.size.y - 6.0) * 0.5
		projection.rx = projection.ry / DIAMOND_SLOPE
	projection.worldCenter = _world_rect.get_center()
	projection.halfWorldWidth = maxf(_world_rect.size.x * 0.5, 1.0)
	projection.halfWorldHeight = maxf(_world_rect.size.y * 0.5, 1.0)
	projection.zoom = _zoom_level
	if _expanded or projection.zoom > 1.0:
		projection.cameraOffset = _worldToDiamond(_panCenter if _expanded else _camera_world_position, projection)
	return projection


func _worldToDiamond(worldPos: Vector2, projection: MinimapProjection) -> Vector2:
	var relativeX := (worldPos.x - projection.worldCenter.x) / projection.halfWorldWidth
	var relativeY := (worldPos.y - projection.worldCenter.y) / projection.halfWorldHeight
	return Vector2(relativeX * projection.rx, relativeY * projection.ry)


func _world_to_minimap_point(world_pos: Vector2, projection: MinimapProjection) -> Vector2:
	return _iso_to_screen(_worldToDiamond(world_pos, projection), projection)


func _iso_to_screen(iso: Vector2, projection: MinimapProjection) -> Vector2:
	return projection.center + (iso - projection.cameraOffset) * projection.zoom


func _clamp_to_world(world_position: Vector2) -> Vector2:
	return Vector2(
		clampf(world_position.x, _world_rect.position.x, _world_rect.end.x),
		clampf(world_position.y, _world_rect.position.y, _world_rect.end.y)
	)


func _map_rect() -> Rect2:
	if _expanded:
		return Rect2(Vector2(6, 54), size - Vector2(12, 100))
	return Rect2(Vector2(6, 32), size - Vector2(12, 38))
