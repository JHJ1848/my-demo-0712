extends Node

const Network := preload("res://src/world/waterworks_network.gd")
const View := preload("res://src/world/waterworks_view.gd")
const Validator := preload("res://src/world/save_slot_validator.gd")
const Economy := preload("res://src/economy/economy.gd")
const ThemeKit := preload("res://src/ui/ui_theme.gd")
const Grid := preload("res://src/world/build_grid.gd")
const Workers := preload("res://src/world/worker_manager.gd")
const NAMES := {"wheel": "水车与引水渠", "wood_bridge": "木桥", "stone_bridge": "石桥"}
const WORK_SECONDS := 4.0

var kind := ""
var _town
var _grid: Grid
var _workers: Workers
var _economy: Economy
var _view := View.new()
var _dialog := ConfirmationDialog.new()
var _pending_removal := -1
var _retry_finish_at := {}
var _next_id := Validator.FIRST_WATERWORK_ID
var _blocked := {}
var _plan := {}
var _revision := -1
var _message := ""
var _ok := false


func configure(town) -> void:
	_town = town
	_grid = town.grid
	_workers = town._worker_manager
	_economy = town._economy
	_view.name = "Waterworks"
	_grid.get_parent().add_child(_view)
	_view.configure(_grid)
	_view.set_rate(town._simulation_speed.rate)
	town._simulation_speed.changed.connect(_view.set_rate)
	town._registry.element_removed.connect(_invalidate_obstacles)
	town._registry.element_registered.connect(_invalidate_obstacles)
	_economy.resources_changed.connect(_refresh_cost)
	_dialog.name = "WaterworkRemovalDialog"
	_dialog.title = "删除水利设施"
	_dialog.ok_button_text = "确认删除"
	_dialog.min_size = Vector2i(400, 168)
	ThemeKit.configure_confirmation(_dialog)
	_dialog.add_theme_stylebox_override("panel", ThemeKit.surface("dark-wood", 26, 20))
	_dialog.get_label().horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dialog.get_label().vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dialog.confirmed.connect(_confirm_removal)
	_dialog.canceled.connect(func() -> void: _pending_removal = -1)
	town.hud.add_child(_dialog)


func status() -> Dictionary:
	return {"kind": kind, "message": _message, "ok": _ok}


func select(value: String) -> void:
	kind = value if NAMES.has(value) else ""
	_revision = -1
	_blocked.clear()
	_clear_preview()
	_town._hover_dirty = true


func _clear_preview() -> void:
	_plan = {}
	_view.preview({})
	_ok = false
	_message = "" if kind.is_empty() else "%s · 请选择河段" % NAMES[kind]


func _invalidate_obstacles(element: Dictionary) -> void:
	if not kind.is_empty() and element.kind == "decoration":
		_revision = -1


func _plaza() -> Rect2i:
	var site: Dictionary = _town.get_town_square_placement()
	return Rect2i(site.origin, site.size)


func update_preview(screen: Vector2) -> void:
	if _town._road_pointer_blocked(screen) or _town.camera.is_dragging():
		if not _plan.is_empty():
			_clear_preview()
		return
	var hover := _grid.world_to_cell(_town.camera.screen_to_world(screen))
	if _revision == _grid.get_navigation_revision() and _plan.get("hover") == hover:
		return
	if _revision == -1:
		_blocked = Validator.blocked_cells(_town._registry, _town.SCENARIO_ID, "decoration")
	_revision = _grid.get_navigation_revision()
	_plan = Network.plan(_grid, kind, hover, _plaza(), _blocked)
	_plan["hover"] = hover
	if _plan.ok and not _orient_for_workers():
		_plan.ok = false
		_plan.reason = "工人无法从广场到达施工岸"
	if not _plan.ok:
		_message = "%s · %s" % [NAMES[kind], _plan.reason]
		_ok = false
		_view.preview(_plan)
		return
	_refresh_cost({})


## 桥未完工时不能借桥抵达工地。必要时调换两岸，同时反转轴和有序桥面。
func _orient_for_workers() -> bool:
	var start: Vector2i = _town._town_square_center_cell()
	if not _grid.find_worker_path(start, _plan.entry).is_empty():
		return true
	if kind == "wheel" or _grid.find_worker_path(start, _plan.exit).is_empty():
		return false
	var previous: Vector2i = _plan.entry
	_plan.entry = _plan.exit
	_plan.exit = previous
	_plan.axis = -_plan.axis
	_plan.cells.reverse()
	_plan.anchor = _plan.cells.front()
	return true


func _refresh_cost(_snapshot: Dictionary) -> void:
	if not _plan.get("ok", false):
		return
	var cost := Economy.waterwork_cost(_plan)
	var check := _economy.validate_affordability(cost)
	var description := "渠长 %d 格 · 通水后 +1 水/秒" % _plan.channel.size() if kind == "wheel" \
			else "跨度 %d/%d 格" % [_plan.cells.size(), Network.SPANS[kind]]
	_message = "%s · %s · 需 %s" % [NAMES[kind], description, _town._format_cost_delta(cost, "")]
	_ok = check.ok
	if not _ok:
		_message += " · " + check.reason
	var preview := _plan.duplicate()
	preview.ok = _ok
	_view.preview(preview)


func handle_input(event: InputEvent) -> bool:
	if kind.is_empty():
		return false
	if event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE, KEY_Q]:
		select("")
		return true
	if not event is InputEventMouseButton or event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return false
	if not event.pressed or event.is_canceled() or _town._road_pointer_blocked(event.position):
		return true
	if event.button_index == MOUSE_BUTTON_RIGHT:
		select("")
	else:
		update_preview(event.position)
		if _ok:
			_build()
	return true


## 落盘前不发布工单。写入失败连同支出流水、编号和注册表候选快照一起恢复。
func _build() -> void:
	var record := _plan.duplicate()
	for key in ["ok", "hover", "reason"]:
		record.erase(key)
	var id := _next_id
	while not _grid.get_placement(id).is_empty():
		id += 1
	record.merge({"id": id, "complete": false, "progress": 0.0})
	if not Network.validate(_grid, record, _plaza(), _blocked) or not _grid.install_waterwork(record):
		_revision = -1
		return
	var cost := Economy.waterwork_cost(record)
	var before := _economy.export_state()
	if not _economy.charge(cost):
		_grid.remove_waterwork(id)
		return
	var previous := _next_id
	_next_id = id + 1
	if not _town._save_world_if_dirty():
		_next_id = previous
		_grid.remove_waterwork(id)
		_economy.import_state(before)
		_sync()
		_save_failed()
		return
	_workers.add_waterwork_task(id, record.entry, self)
	_view.sync(_grid.waterworks)
	select("")
	_feedback("%s已开工 · 已扣 %s" % [NAMES[record.kind], _town._format_cost_delta(cost, "")])


func get_construction_status(id: int) -> Dictionary:
	return {"is_constructing": _grid.waterworks.has(id) and not _grid.waterworks[id].complete, "materials_complete": true}


func advance_building_construction(id: int, delta: float) -> bool:
	if not get_construction_status(id).is_constructing:
		return true
	if _retry_finish_at.has(id) and Time.get_ticks_msec() < _retry_finish_at[id]:
		return false
	var record: Dictionary = _grid.waterworks[id]
	var previous: float = record.progress
	record.progress = previous + delta / WORK_SECONDS
	# 逐帧浮点累加的尾差不能让存档写出 progress=1 但仍在施工的记录。
	if record.progress < 1.0 - 1e-10:
		_view.sync(_grid.waterworks)
		_town._queue_resource_stock_save()
		return false
	# 先提交完工快照，再开放桥面或启动供水。失败时保留在岸工单。
	record.progress = 1.0
	record.complete = true
	if not _town._save_world_if_dirty():
		record.complete = false
		record.progress = previous
		# 磁盘持续不可写时，避免每个模拟帧都同步写整张地图。
		_retry_finish_at[id] = Time.get_ticks_msec() + 1000
		_save_failed()
		return false
	_retry_finish_at.erase(id)
	_grid.finish_waterwork(id)
	_sync()
	_workers.mark_dispatch_pending()
	_feedback("%s已完工%s" % [NAMES[record.kind], " · 每秒供水 1" if record.kind == "wheel" else " · 已通行"])
	return true


## 轮面伸出湿格，先按当前帧的可见像素和绘制层级拾取，再查桥面、渠线和基座占格。
func _removal_target(world: Vector2) -> int:
	var front: View.Site
	for site: View.Site in _view.get_children():
		if not site.wheel or not site.record.has("id"):
			continue
		if (not front or site.wheel.z_index >= front.wheel.z_index) and _town._sprite_hit_at(site.wheel, world):
			front = site
	return front.record.id if front else _grid.waterwork_at(_grid.world_to_cell(world))


func request_removal(screen: Vector2) -> bool:
	var id := _removal_target(_town.camera.screen_to_world(screen))
	if id == -1:
		return false
	var record: Dictionary = _grid.waterworks[id]
	if not _workers.can_remove_waterwork(record):
		_feedback("工人正在过桥，请稍后再删除")
		return true
	_pending_removal = id
	_dialog.dialog_text = "确定删除「%s」？\n已投入的材料不会退回。" % NAMES[record.kind]
	_dialog.popup_centered()
	_dialog.get_cancel_button().grab_focus()
	return true


func _confirm_removal() -> void:
	var id := _pending_removal
	_pending_removal = -1
	if not _grid.waterworks.has(id):
		return
	var record: Dictionary = _grid.waterworks[id]
	if not _workers.can_remove_waterwork(record):
		_feedback("工人正在过桥，请稍后再删除")
		return
	_grid.remove_waterwork(id)
	if not _town._save_world_if_dirty():
		_grid.install_waterwork(record)
		_save_failed()
		return
	_workers.cancel_construction_task(id)
	_retry_finish_at.erase(id)
	_workers.mark_dispatch_pending()
	_sync()
	_feedback("已删除%s" % NAMES[record.kind])


func _feedback(message: String) -> void:
	# 其他工地完工时不能替换玩家当前悬停河段的报价。
	if kind.is_empty():
		_message = message
	_town._show_ui_feedback(message)


func _save_failed() -> void:
	_town._persist_game_meta()
	_feedback("水利设施保存失败，已恢复原状态")


func export_state() -> Dictionary:
	if _next_id == Validator.FIRST_WATERWORK_ID:
		return {}
	return {"next_id": _next_id, "records": _grid.waterworks.values()}


func import_state(state: Dictionary) -> bool:
	if state.is_empty():
		return true
	_next_id = int(state.next_id)
	for raw in state.records:
		var record := Validator.decode_waterwork(raw, _town.WORLD_CELL_BOUNDS, _next_id)
		if not _grid.install_waterwork(record):
			return false
		if not record.complete:
			_workers.add_waterwork_task(record.id, record.entry, self)
	_sync()
	return true


## 规划和恢复均已逐格校验连通性。网格锁定整条渠，只允许整座删除。
func _sync() -> void:
	var wheels := 0
	for record: Dictionary in _grid.waterworks.values():
		if record.kind == "wheel" and record.complete:
			wheels += 1
	_economy.set_active_waterwheels(wheels)
	_view.sync(_grid.waterworks)
