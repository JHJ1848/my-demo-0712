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
	# 长贴纸按 keys 白名单渲染：rows 里有"占地"一张，"升级消耗"不在白名单内。
	_expect(long_rows.get_child_count() == 1, "only whitelisted long rows render")
	_expect((long_rows.get_child(0) as HBoxContainer).alignment == BoxContainer.ALIGNMENT_BEGIN, "footprint row is left aligned")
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
		if cell.has_node("Icon"):
			icon_cells += 1
			var icon := cell.get_node("Icon") as TextureRect
			_expect(icon.texture != null, "%s occupied cell %d resolves a bare resource icon" % [context, cell_index])
			_expect(icon.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "%s cell %d icon is centered" % [context, cell_index])
			_expect(cell_index < used, "%s items fill cells left-to-right from the first slot" % context)
	_expect(icon_cells == used, "%s storage grid shows %d occupied cells" % [context, used])


func _find_storage_grid(panel: InspectionPanel) -> GridContainer:
	var storage_box := panel.get("_storage_box") as VBoxContainer
	return storage_box.find_child("StorageGrid", true, false) as GridContainer


## 遍历短贴纸与长贴纸：文字必须落在撕边内侧，长贴纸宽度必须一致。
func _check_all_stickers(panel: InspectionPanel, context: String) -> void:
	var rows_box := panel.get("_rows_box") as HBoxContainer
	for column in rows_box.get_children():
		for sticker in (column as VBoxContainer).get_children():
			if sticker is OptionButton:
				continue
			_check_sticker(sticker as Control, "%s short" % context)
	var long_rows := panel.get("_long_rows") as VBoxContainer
	var long_width := -1.0
	for wrapper in long_rows.get_children():
		var sticker := (wrapper as HBoxContainer).get_child(0) as Control
		if long_width < 0.0:
			long_width = sticker.custom_minimum_size.x
		_expect(sticker.custom_minimum_size.x == long_width, "%s long stickers share one width" % context)
		_check_sticker(sticker, "%s long" % context)


func _check_sticker(sticker: Control, context: String) -> void:
	var content := sticker.get_child(1) as HBoxContainer
	# 可用内宽 = 贴纸宽 - 撕边内缩（offset_right 为负值）。
	var inner_width := sticker.custom_minimum_size.x - content.offset_left + content.offset_right
	var separation := content.get_theme_constant("separation")
	var used := 0.0
	for child_index in range(content.get_child_count()):
		var child := content.get_child(child_index) as Control
		var label := child as Label
		if label == null:
			used += child.custom_minimum_size.x
		else:
			used += maxf(child.custom_minimum_size.x, _text_width(label))
		if child_index > 0:
			used += separation
	_expect(used <= inner_width, "%s sticker content fits inner width (%.1f <= %.1f, key=%s value=%s)" % [
		context, used, inner_width, (content.get_child(1) as Label).text, (content.get_child(2) as Label).text,
	])
	var key_label := content.get_child(1) as Label
	# 压缩键为 2 个汉字，键位最小宽度必须容得下 2 个当前字号的汉字。
	_expect(key_label.custom_minimum_size.x >= 2.0 * key_label.get_theme_font_size("font_size"), "%s key width holds two CJK glyphs" % context)


func _text_width(label: Label) -> float:
	var font := label.get_theme_font("font")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, label.get_theme_font_size("font_size")).x


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("Inspection alignment smoke failed: %s" % message)
