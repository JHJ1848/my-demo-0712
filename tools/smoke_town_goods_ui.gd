extends SceneTree

const Assets = preload("res://src/ui/panel_assets.gd")
const PanelScript = preload("res://src/ui/inspection_panel.gd")
const Plate = preload("res://src/world/worksite_status_plate.gd")
const Economy = preload("res://src/economy/economy.gd")
const SaveFixture = preload("res://tools/smoke_game_save.gd")
var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1000, 720)
	for i in [1, 2, 14, 15, 16, 17]:
		_check(Assets.buildingThumbnail(i).get_size() == Vector2(120, 108), "standard card %d" % i)
		_check(Assets.buildingThumbnail(i, true).get_size() == Vector2(64, 58), "compact card %d" % i)
	var panel := PanelScript.new()
	root.add_child(panel)
	var goods := ["meat", "wool", "leather", "crafts"]
	var snapshot := {
		"id": 16, "name": "工作坊", "category": "建筑", "building_type": "workshop",
		"level": 3, "max_level": 4, "upgrade_cost": {"plank": 20, "stone": 10, "iron_ingot": 5},
		"upkeep_per_second": Economy.BUILDING_CATALOG[16].upkeep_per_second,
		"output_per_second": Economy.BUILDING_CATALOG[16].production,
		"rows": [["等级", "3"], ["工人", "1/1"], ["运行状态", "运行中"], ["占地", "5×5m"],
			["厂内原料", "羊毛 12345、皮革 23456、木板 34567、铁锭 45678"], ["待运成品", "手工品 56789"]],
		"storage": {"capacity": 20, "items": goods},
		"actions": [{"label": "升级", "action": "升级"}, {"label": "移动", "action": "移动"}, {"label": "删除", "action": "删除"}],
	}
	panel.show_inspection(snapshot)
	panel.set_expanded(true, false)
	await process_frame
	await process_frame
	for i in goods.size():
		var cell := panel._storage_grid.get_child(i)
		_check(cell.get_node("Icon").texture == Assets.resourceIcon(goods[i]), "storage %s" % goods[i])
	for key in ["wool", "leather", "plank", "iron_ingot", "crafts"]:
		var pair := panel._production_row.find_child(key, true, false)
		_check(pair != null and pair.get_child(0).texture == Assets.resourceIcon(key), "recipe %s" % key)
	_check(panel._actions_title.text.contains("木板 20") and panel._actions_title.text.contains("石材 10")
		and panel._actions_title.text.contains("铁锭 5"), "all upgrade materials")
	_check_visible_stock(panel)
	_check(panel.size == Vector2(382, 442) and panel.get_global_rect().encloses(panel._actions_row.get_global_rect()), "narrow actions fit")
	root.content_scale_size = Vector2i(1980, 1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	for pixels in [Vector2i(1024, 768), Vector2i(1280, 720), Vector2i(3840, 2160)]:
		root.size = pixels
		for frame in 4:
			await process_frame
		_check_visible_stock(panel)
		_check(panel._actions_title.get_theme_font_size("font_size") == (14 if pixels.x < 1500 else 12), "small-window type adapts and returns to native size")
		_check(panel.get_global_rect().encloses(panel._actions_row.get_global_rect()), "actions remain inside detail")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1000, 720)
	snapshot.upgrade_pending = true
	snapshot.materials = {"plank": 7}
	panel.show_inspection(snapshot, false)
	await process_frame
	await process_frame
	_check_visible_stock(panel)
	_check(panel._actions_title.text.contains("木板 7/20"), "delivered upgrade materials")
	snapshot.upgrade_pending = false
	snapshot.level = 4
	snapshot.upgrade_cost = {}
	panel.show_inspection(snapshot)
	var upgrade := panel.find_child("Action_升级", true, false) as Button
	_check(upgrade.disabled and upgrade.text == "已满级", "max level")
	panel.show_inspection({"name": "工人", "category": "角色", "rows": [], "storage": {"capacity": 5, "items": goods}})
	_check(panel._storage_grid.get_child(3).get_node("Icon").texture == Assets.resourceIcon("crafts"), "worker cargo")
	panel.free()

	var sprite := Sprite2D.new()
	var plate := Plate.new()
	root.add_child(plate)
	plate._building_sprite = sprite
	plate._selected = true
	for index in [16, 17]:
		var entry: Dictionary = Economy.BUILDING_CATALOG[index]
		plate._rebuild_content(entry)
		_check(plate.get_resource_icon_count() == entry.upkeep_per_second.size() + entry.production.size(), "all worksite icons %d" % index)
		for child in plate.get_children():
			if child is Label and child.name.ends_with("Amount"):
				_check(child.position.x + child.get_combined_minimum_size().x <= plate._panel_width * 0.5 - 70, "amount clears worker column")
	plate.free()
	sprite.free()
	await process_frame
	await _check_scene()
	print("TOWN_GOODS_UI %d failure(s)" % _failures)
	quit(1 if _failures else 0)


func _check_visible_stock(panel: InspectionPanel) -> void:
	var status := panel._long_rows.get_parent() as ScrollContainer
	_check(not status.get_h_scroll_bar().visible and not status.get_v_scroll_bar().visible, "stock fits without scrolling")
	for field in ["厂内原料", "待运成品"]:
		var flow := panel.find_child("Field_" + field, true, false) as HFlowContainer
		for item: Control in flow.get_children():
			_check(status.get_global_rect().grow(0.1).encloses(item.get_global_rect()), "%s fully visible in %s" % [item.name, field])


## 通过实际存档重建建筑并逐个打开，防止场景遗漏 UI 需要的配方、市场和升级字段。
func _check_scene() -> void:
	paused = true
	node_added.connect(SaveFixture.silence_fixture_music)
	var path := "user://town-goods-ui-%d.json" % Time.get_ticks_usec()
	var main := SaveFixture.MainScene.instantiate()
	main.save_path = path
	root.add_child(main)
	var indices := [1, 2, 14, 15, 16, 17]
	for i in indices.size():
		SaveFixture.add_legacy_site(main, 41 + i, indices[i], Vector2i(16, -24 + i * 8))
	main.free()
	main = SaveFixture.MainScene.instantiate()
	main.save_path = path
	root.add_child(main)
	await process_frame
	await process_frame
	var panel: InspectionPanel = main.hud._inspection_panel
	for i in indices.size():
		main._select_building_for_inspection(41 + i)
		panel.set_expanded(true, false)
		await process_frame
		await process_frame
		var entry: Dictionary = Economy.BUILDING_CATALOG[indices[i]]
		_check(panel._snapshot.get("building_type") == entry.id, "selected %s" % entry.id)
		_check(panel._actions_title.text.contains("木材") and panel._actions_title.text.contains("木板"), "level one materials %s" % entry.id)
		_check(panel.get_global_rect().encloses(panel._actions_row.get_global_rect()), "actions fit %s" % entry.id)
		_check_visible_stock(panel)
		if entry.id == "market":
			_check(panel.find_child("Field_最近成交", true, false) != null, "market shows last sale")
		else:
			for key in entry.upkeep_per_second.keys() + entry.production.keys():
				_check(panel._production_row.find_child(key, true, false) != null, "%s shows %s" % [entry.id, key])
	main.free()
	await process_frame


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: " + message)
