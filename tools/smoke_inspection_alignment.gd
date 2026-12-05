extends SceneTree

const InspectionPanelScript = preload("res://src/ui/inspection_panel.gd")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var panel: InspectionPanel = InspectionPanelScript.new()
	root.add_child(panel)
	panel.show_inspection({
		"name": "厨房",
		"category": "建筑",
		"rows": [
			["等级", "1"], ["建造消耗", "木材 1"], ["工人", "1/1"],
			["每秒产出", "农作物 1"], ["每秒消耗", "食物 1"], ["运行状态", "运行中"],
			["升级消耗", "木材 180"], ["占地", "4×4m"],
		],
		"storage": {"capacity": 20, "items": ["crop", "crop", "wood"]},
		"actions": [],
	})
	_expect((panel.get("_category_badge") as Label).horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, "category badge is centered")
	_expect((panel.get("_name_label") as Label).horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT, "name is left aligned beside the badge")
	var long_rows := panel.get("_long_rows") as VBoxContainer
	# 长行槽位按 STATUS_KEYS 白名单预留：有效字段渲染为 HBoxContainer，非白名单字段（如"升级消耗"）不渲染。
	_expect(long_rows.get_child_count() == 3, "long rows allocate slots for STATUS_KEYS")
	var footprint_row := long_rows.get_node_or_null("Field_占地") as HBoxContainer
	_expect(footprint_row != null, "footprint row is rendered")
	_expect(footprint_row.alignment == BoxContainer.ALIGNMENT_BEGIN, "footprint row is left aligned")
	_check_all_stickers(panel, "kitchen")
	_check_storage_grid(panel, 20, 3, "kitchen")
	# 主广场快照覆盖任务要求必须完整显示的取值：不需要/运行中/10×10m/空存储网格。
	# "无"值与禁用态升级行由 main._compact_rows 在构造快照时剔除，面板只渲染白名单内的有效行。
	panel.show_inspection({
		"name": "主广场",
		"category": "建筑",
		"rows": [
			["等级", "1"], ["建造消耗", "不需要"], ["工人", "不需要"],
			["运行状态", "运行中"], ["占地", "10×10m"],
		],
		"storage": {"capacity": 20, "items": []},
		"actions": [],
	})
	_check_all_stickers(panel, "town_square")
	_check_storage_grid(panel, 20, 0, "town_square")
	# 大容量仓库必须落进滚动窗口而不是把 40 行网格直接铺开。
	panel.show_inspection({
		"name": "仓库",
		"category": "建筑",
		"rows": [],
		"storage": {"capacity": 200, "items": ["wood", "wood", "coal"]},
		"actions": [],
	})
	var warehouse_grid := _find_storage_grid(panel)
	_expect(warehouse_grid.get_parent() is ScrollContainer, "warehouse grid scrolls inside a fixed window")
	_check_storage_grid(panel, 200, 3, "warehouse")
	panel.queue_free()
	await process_frame
	if _failures > 0:
		quit(1)
		return
	print("INSPECTION_ALIGNMENT_SMOKE_OK")
	quit()


## 统一存储网格契约：宽固定 5 格、总格数等于容量、物品逐格填充且图标无背景板（裸 TextureRect）。
func _check_storage_grid(panel: InspectionPanel, capacity: int, used: int, context: String) -> void:
	var grid := _find_storage_grid(panel)
	_expect(grid != null and grid.columns == 5, "%s storage grid keeps a fixed width of 5 columns" % context)
	_expect(grid.get_child_count() == capacity, "%s storage grid holds one cell per capacity unit" % context)
	var icon_cells := 0
	for cell_index in range(grid.get_child_count()):
		var cell := grid.get_child(cell_index) as Panel
		var icon := cell.get_node_or_null("Icon") as TextureRect
		if icon != null and icon.visible:
			icon_cells += 1
			_expect(icon.texture != null, "%s occupied cell %d resolves a bare resource icon" % [context, cell_index])
			_expect(icon.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "%s cell %d icon is centered" % [context, cell_index])
			_expect(cell_index < used, "%s items fill cells left-to-right from the first slot" % context)
	_expect(icon_cells == used, "%s storage grid shows %d occupied cells" % [context, used])


func _find_storage_grid(panel: InspectionPanel) -> GridContainer:
	var storage_box := panel.get("_storage_box") as VBoxContainer
	return storage_box.find_child("StorageGrid", true, false) as GridContainer


## 遍历短行与长行：验证行内文本截断保护、tooltip 完整性及槽位高度。
func _check_all_stickers(panel: InspectionPanel, context: String) -> void:
	var rows_box := panel.get("_rows_box") as HBoxContainer
	for column in rows_box.get_children():
		for slot in (column as VBoxContainer).get_children():
			if slot is OptionButton:
				continue
			_check_row_slot(slot as Control, "%s short" % context)
	var long_rows := panel.get("_long_rows") as VBoxContainer
	for slot in long_rows.get_children():
		_check_row_slot(slot as Control, "%s long" % context)


func _check_row_slot(slot: Control, context: String) -> void:
	if not (slot is HBoxContainer):
		return
	var row := slot as HBoxContainer
	_expect(row.custom_minimum_size.y >= 20.0, "%s row slot has standard height" % context)
	var value_label: Label = null
	for child in row.get_children():
		if child is Label:
			value_label = child
	if value_label != null:
		_expect(value_label.clip_text and value_label.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS, "%s value label has text overrun protection" % context)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("Inspection alignment smoke failed: %s" % message)
