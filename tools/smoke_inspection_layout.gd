extends SceneTree

const InspectionPanelScript = preload("res://src/ui/inspection_panel.gd")
const SaveFixture = preload("res://tools/smoke_game_save.gd")
const TooltipPlacement = preload("res://src/ui/tooltip_placement.gd")
const PREVIEW = preload("res://assets/ui/processed/resource-icon-wood.png")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_size = Vector2i(1280, 720)
	root.size = root.content_scale_size
	var panel := InspectionPanelScript.new()
	root.add_child(panel)
	var backdrop := panel.get_node("PanelBackdrop") as TextureRect
	_expect(backdrop != null and backdrop.size == Vector2(382, 442), "vector detail panel frame has target geometry")
	var actions: Array[String] = []
	var selections: Array[String] = []
	panel.action_requested.connect(func(action: String) -> void: actions.append(action))
	panel.production_selected.connect(func(recipe: String) -> void: selections.append(recipe))

	var square := {
		"name": "任务广场", "category": "建筑", "texture": PREVIEW,
		"rows": [["等级", "1"], ["工人", "不需要"], ["运行状态", "运行中"], ["占地", "10×10m"]],
		"storage": {"capacity": 20, "items": []},
		"actions": [
			{"label": "招聘", "action": "recruit_worker", "enabled": true},
			{"label": "移动", "action": "移动", "enabled": false, "tooltip": "主广场不可移动"},
			{"label": "删除", "action": "删除", "disabled": true},
		],
	}
	await _show_and_check(panel, square)
	var original_cell := panel.find_child("StorageGrid", true, false).get_child(0)
	var recruit := panel.find_child("Action_recruit_worker", true, false) as Button
	var move := panel.find_child("Action_移动", true, false) as Button
	var remove := panel.find_child("Action_删除", true, false) as Button
	var action_skin := recruit.get_theme_stylebox("normal")
	_expect(action_skin is TownUiTheme.TownSkin and recruit.size == Vector2(96, 36), "material action button retains its size")
	_expect(recruit.get_theme_constant("outline_size") == 1, "light action labels retain a dark outline")
	_expect(move.disabled and remove.disabled and not recruit.disabled, "both disabled snapshot forms work")
	_expect(move.get_meta(TooltipPlacement.TEXT_META) == "主广场不可移动", "disabled action retains its hover reason")
	move.pressed.emit()
	remove.pressed.emit()
	panel.action_requested.connect(func(_action: String) -> void: panel.show_inspection(square), Object.CONNECT_ONE_SHOT)
	recruit.pressed.emit()
	_expect(actions == ["recruit_worker"], "only the enabled town square action dispatches")
	_expect(recruit.is_queued_for_deletion() and recruit.get_parent() == null, "a synchronous refresh detaches the emitting action before freeing it")

	var production := {
		"name": "矿石精炼与铸造工坊", "category": "建筑", "texture": PREVIEW,
		"rows": [["等级", "3"], ["工人", "12 / 16"], ["每秒消耗", "煤炭 12，铁矿 125，铜矿 60，水 4"],
			["每秒产出", "铁锭 2.5，铜锭 40，金币 60000"], ["运行状态", "维护不足"], ["占地", "10×10m"]],
		"production_options": [
			{"id": "iron", "name": "精炼合金", "output_per_second": {"iron_ingot": 2}},
			{"id": "mixed", "name": "铜铁共冶及铸造副产品回收与二次精炼工艺", "output_per_second": {"iron_ingot": 2.5, "copper_ingot": 40, "gold": 60000}},
		],
		"selected_production_id": "mixed",
		"storage": {"capacity": 200, "items": ["iron_ingot", "copper_ingot", "gold"]},
		"actions": [
			{"label": "升级", "action": "升级", "enabled": true},
			{"label": "移动", "action": "移动", "enabled": true},
			{"label": "删除", "action": "删除", "enabled": true},
		],
	}
	await _show_and_check(panel, production)
	var selector := panel.find_child("ProductionSelector", true, false) as OptionButton
	_expect(selector.selected == 1 and selector.clip_text and not selector.fit_to_longest_item, "long recipe does not drive the selector width")
	_expect(selector.get_theme_constant("outline_size") == 1, "light recipe text retains a dark outline")
	var description := str(selector.get_meta(TooltipPlacement.TEXT_META))
	_expect(description.contains("铁锭 2.5/s") and description.contains("铜锭 40/s") and description.contains("金币 60000/s"), "recipe tooltip preserves every amount")
	selector.item_selected.emit(0)
	_expect(selections == ["iron"], "recipe selection dispatches its ID")
	var production_grid := panel.find_child("StorageGrid", true, false) as GridContainer
	var scroll := production_grid.get_parent() as ScrollContainer
	_expect(scroll.size.y < production_grid.size.y and not scroll.mouse_force_pass_scroll_events, "large inventory scrolls without passing wheel input")

	production.erase("production_options")
	await _show_and_check(panel, production)
	_expect(_has_label(panel, "铁锭 2.5，铜锭 40，金币 60000"), "static output keeps separate resource names and values")
	production.rows.append_array([["厂内原料", "无需原料"], ["待运成品", "铁锭 23、铜锭 40、金币 60000"]])
	await _show_and_check(panel, production)
	_expect(_has_label(panel, "无需原料"), "a recipe without input shows the supplied explanation")
	_check_bin(panel, "待运成品", "iron_ingot", 23)
	_check_bin(panel, "待运成品", "copper_ingot", 40)
	_check_bin(panel, "待运成品", "gold", 60000)
	var output_row := panel.find_child("Field_待运成品", true, false) as Control
	await process_frame
	var last_good := output_row.find_child("gold", true, false) as Control
	_expect(output_row is HFlowContainer and output_row.get_global_rect().grow(0.1).encloses(last_good.get_global_rect()), "the last buffered resource wraps inside the narrow status column")
	var structured := production.duplicate(true)
	structured.rows[-1][1] = "按车间库存显示"
	structured["factory_stock"] = {"待运成品": {"iron_ingot": 23}}
	panel.show_inspection(structured)
	_check_bin(panel, "待运成品", "iron_ingot", 23)
	output_row = panel.find_child("Field_待运成品", true, false) as Control
	_expect(output_row.get_meta(TooltipPlacement.TEXT_META) == "待运成品 · 按车间库存显示", "the tooltip keeps the row text while the icon and quantity use the resource ID")
	await _show_and_check(panel, {
		"name": "工人 1", "category": "角色", "texture": PREVIEW, "rows": [["位置", "9, -3"]],
		"storage": {"capacity": 20, "items": ["wood", "crop", "coal"]},
	})
	var grid := panel.find_child("StorageGrid", true, false) as GridContainer
	_expect(grid.get_child_count() == 200 and grid.get_child(0) == original_cell, "worker inventory reuses the existing cell pool")
	_expect((grid.get_child(19) as Control).visible and not (grid.get_child(20) as Control).visible and _has_label(panel, "存储 3/20"), "worker shows current inventory and capacity")
	_expect(not (panel.find_child("ActionsRow", true, false) as Control).visible, "empty action slots reserve space without showing buttons")

	var resource := {
		"name": "松树", "category": "资源点", "texture": PREVIEW,
		"rows": [["资源", "木材"], ["存储", "1200000"], ["位置", "25, -13"]],
		"actions": [{"label": "采集", "action": "采集", "enabled": true}],
	}
	await _show_and_check(panel, resource)
	var before_mark := _inspection_slots(panel)
	_expect(_has_label(panel, "1200000") and not _has_label(panel, "已标记"), "unmarked site shows its actual stock and leaves its status slot blank")
	(panel.find_child("Action_采集", true, false) as Button).pressed.emit()
	_expect(actions == ["recruit_worker", "采集"], "single resource action still dispatches")
	resource["rows"].append(["状态", "已标记"])
	resource["actions"] = [{"label": "取消标记", "action": "取消采集", "enabled": true}]
	await _show_and_check(panel, resource)
	_expect(_has_label(panel, "已标记") and _inspection_slots(panel) == before_mark, "marking does not shift status, storage, or actions")
	for label: Label in panel.find_children("*", "Label", true, false):
		if label.is_visible_in_tree():
			_expect(label.get_theme_constant("outline_size") == 0, "inspection label is drawn without an outline")
	panel.clear_inspection()
	panel.set_expanded(false, false)
	_check_collapsed(panel)

	# The HUD positions the scaled rect before F10 can replay a saved transform.
	var hud_dock := Vector2(24.0, 216.0)
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2.ONE * 0.8
	panel.global_position += hud_dock - panel.get_global_rect().position
	panel.set_drawer_dock_x(hud_dock.x)
	_expect(panel.get_global_rect().position.is_equal_approx(hud_dock), "registering the HUD dock preserves the scaled rect")
	panel.set_expanded(false, false)
	_check_collapsed(panel)
	panel.set_expanded(true)
	await _await_drawer_animation(panel)
	_expect(panel.get_global_rect().position.is_equal_approx(hud_dock), "animated reopening returns to the HUD dock")

	panel.global_position += Vector2(37.0, 11.0)
	var edited_dock := panel.get_global_rect().position
	panel.set_expanded(true, false)
	_expect(panel.get_global_rect().position.is_equal_approx(edited_dock), "refresh respects a position applied by F10")
	panel.set_expanded(false, false)
	panel.set_expanded(true, false)
	_expect(panel.get_global_rect().position.is_equal_approx(edited_dock), "collapse and reopen retain the F10 position")
	root.content_scale_size = Vector2i(1000, 720)
	root.size = root.content_scale_size
	await process_frame
	panel.set_expanded(false)
	await _await_drawer_animation(panel)
	_check_collapsed(panel)
	var handle := panel.get_node("DrawerToggle") as Button
	var click := InputEventMouseButton.new()
	click.position = handle.get_global_rect().get_center()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)
	await _await_drawer_animation(panel)
	_expect(panel.get_global_rect().position.is_equal_approx(edited_dock), "clicking the exposed handle reopens at the edited dock")
	panel.free()
	await _check_open_sawmill()

	if _failures == 0:
		print("INSPECTION_LAYOUT_SMOKE_OK")
	quit(0 if _failures == 0 else 1)


## 实际送货、生产与提货走经济信号，选中一次后面板应持续显示三个独立库存。
func _check_open_sawmill() -> void:
	const MILL := 41
	const MINE := 42
	var path := "user://sawmill-inspection-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	paused = true
	node_added.connect(SaveFixture.silence_fixture_music)
	var main := SaveFixture.MainScene.instantiate()
	main.save_path = path
	root.add_child(main)
	SaveFixture.add_legacy_site(main, MILL, 13, Vector2i(-20, 0))
	SaveFixture.add_legacy_site(main, MINE, 10, Vector2i(20, 0))
	main.free()
	main = SaveFixture.MainScene.instantiate()
	main.save_path = path
	root.add_child(main)
	# 正式 HUD 先捕获 F10 默认布局并折叠抽屉，之后才进行玩家的第一次选择。
	await process_frame
	await process_frame
	main._select_building_for_inspection(MILL)
	var panel: InspectionPanel = main.hud._inspection_panel
	panel.set_expanded(true, false)
	var economy: Node = main._economy
	_check_bin(panel, "厂内原料", "wood", 0)
	_check_bin(panel, "待运成品", "plank", 0)
	_expect(panel._snapshot.get("factory_stock", {}) == {"厂内原料": {"wood": 0}, "待运成品": {"plank": 0}},
		"the formal sawmill snapshot includes both stock IDs at zero")
	_expect(_has_label(panel, "等候原料送达"), "the open inspector shows the economic reason before delivery")
	economy.register_collected_cargo("wood", 18)
	_expect(economy.put_logistics_goods(MILL, "wood", 18), "wood reaches the sawmill")
	_check_bin(panel, "厂内原料", "wood", 18)
	economy.set_assigned_workers(MILL, 1, 1)
	for cycle in 4:
		economy.run_production_tick()
	_check_bin(panel, "厂内原料", "wood", 10)
	# 按本厂独立货仓（0/20）新规，加工厂产出的 4 块木板直接存入本厂自带 storage_inventory。
	_check_bin(panel, "待运成品", "plank", 0)
	_expect(int(economy.get_building_snapshot(MILL).storage_inventory.get("plank", 0)) == 4, "four finished planks are stored directly into the sawmill own storage_inventory")
	_expect(_has_label(panel, "运行中") and _has_label(panel, "独立货仓 4/20"), "production runs with ten wood remaining and four planks in sawmill storage 4/20")
	for viewport_size in [Vector2i(1280, 720), Vector2i(1000, 720)]:
		root.content_scale_size = viewport_size
		root.size = viewport_size
		await process_frame
		await process_frame
		var status := panel.find_child("StatusSection", true, false) as Control
		var storage := panel.find_child("StorageSection", true, false) as Control
		var actions := panel.find_child("ActionsRow", true, false) as Control
		_expect(root.get_visible_rect().encloses(panel.get_global_rect()) and not status.get_global_rect().intersects(storage.get_global_rect())
			and status.get_global_rect().end.y <= actions.get_global_rect().position.y, "factory regions fit %s: panel %s, status %s, storage %s, actions %s" % [
				viewport_size, panel.get_global_rect(), status.get_global_rect(), storage.get_global_rect(), actions.get_global_rect()])
		for key in ["厂内原料", "待运成品"]:
			var row := panel.find_child("Field_" + key, true, false) as Control
			if row:
				_expect(status.get_global_rect().grow(0.1).encloses(row.get_global_rect())
					and row.get_global_rect().grow(0.1).encloses(row.get_child(1).get_global_rect()), "the complete %s amount fits %s" % [key, viewport_size])
	_expect(economy.take_logistics_goods(MILL, "plank", 4) == 4
		and int(economy.get_building_snapshot(MILL).storage_inventory.get("plank", 0)) == 0, "all four finished planks are collected from sawmill own storage_inventory")
	_check_bin(panel, "待运成品", "plank", 0)
	_check_bin(panel, "厂内原料", "wood", 10)
	economy.refund({"stone": 3})
	_expect(economy.deposit_storage(MILL, "stone", 3).ok and economy.take_logistics_goods(0, "stone", 3) == 3
		and economy.put_logistics_goods(MILL, "stone", 3), "a separate shipment fills three ordinary storage slots")
	_expect(panel._is_expanded and _has_label(panel, "独立货仓 3/20"), "the same open inspector shows ordinary cargo independently")
	_check_bin(panel, "厂内原料", "wood", 10)

	economy.set_assigned_workers(MINE, 1, 1)
	economy.run_production_tick()
	_expect(int(economy.get_building_snapshot(MINE).storage_inventory.get("stone", 0)) == 2, "mine stone output is stored directly into the mine own storage_inventory")
	economy.select_production_option(MINE, "coal_mining")
	main._select_building_for_inspection(MINE)
	var input_row := panel.find_child("Field_厂内原料", true, false) as Control
	var output_row := panel.find_child("Field_待运成品", true, false) as Control
	_expect(input_row != null and _has_label(input_row, "无需原料"), "the mine still shows the no-input label")
	_check_bin(panel, "待运成品", "coal", 0)
	_expect(_has_label(panel, "独立货仓 2/20"), "the mine inspector shows 2/20 stored stone in its own storage")
	_expect(output_row != null and output_row.get_child_count() == 2
		and output_row.get_child(1).name == "coal"
		and output_row.get_meta(TooltipPlacement.TEXT_META) == "待运成品 · 煤炭 0",
		"the switched mine recipe retains its current output slot and tooltip after stone enters own storage")
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check_bin(panel: InspectionPanel, field: String, resource: String, amount: int) -> void:
	var row := panel.find_child("Field_" + field, true, false) as Control
	var pair := row.find_child(resource, true, false) as Control if row else null
	_expect(pair != null and pair.is_visible_in_tree() and _has_label(pair, str(amount))
		and (pair.get_child(0) as TextureRect).texture == InspectionPanelScript.PanelAssets.resourceIcon(resource),
		"%s shows the actual %s icon and quantity %d" % [field, resource, amount])


func _show_and_check(panel: InspectionPanel, snapshot: Dictionary) -> void:
	panel.show_inspection(snapshot)
	panel.set_expanded(true, false)
	await process_frame
	await process_frame
	var safe := panel.get_global_rect().grow(-26.0)
	_expect(panel.size == Vector2(382, 442), "panel keeps its native size")
	var last_bottom := safe.position.y
	for section_name in ["TitleRow", "SummaryRow", "ProductionRow", "StatusAndStorage", "ActionsSection"]:
		var section := panel.find_child(section_name, true, false) as Control
		if not section.visible:
			continue
		var rect := section.get_global_rect()
		_expect(safe.encloses(rect) and rect.position.y >= last_bottom, "%s %s fits its own section" % [snapshot["name"], section_name])
		last_bottom = rect.end.y
		if section is HBoxContainer:
			var last_right := rect.position.x
			for child: Control in section.get_children():
				if not child.visible:
					continue
				var child_rect := child.get_global_rect()
				_expect(rect.encloses(child_rect) and child_rect.position.x >= last_right, "%s %s keeps its children in separate columns" % [snapshot["name"], section_name])
				last_right = child_rect.end.x

	var slots := panel.find_child("ActionsRow", true, false) as HBoxContainer
	if slots.is_visible_in_tree():
		_expect(slots.get_child_count() == 3, "three action slots including placeholders")
		for slot: Control in slots.get_children():
			_expect(slot.size == Vector2(96, 36) and safe.encloses(slot.get_global_rect()), "native action slots fit the safe rect")
	var scroll := panel.find_child("StorageGrid", true, false).get_parent() as ScrollContainer
	if scroll.is_visible_in_tree():
		var storage_section := panel.find_child("StorageSection", true, false) as Control
		_expect(storage_section.get_global_rect().encloses(scroll.get_global_rect()), "inventory scroll fits the storage section")


func _inspection_slots(panel: InspectionPanel) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for node_name in ["Field_状态", "StorageSection", "ActionsRow"]:
		var slot := panel.find_child(node_name, true, false) as Control
		rects.append(slot.get_global_rect())
	return rects


func _await_drawer_animation(panel: InspectionPanel) -> void:
	var tween := panel.get("_drawer_tween") as Tween
	if tween == null or not tween.is_running():
		_expect(false, "drawer starts an animation before its endpoint is checked")
		return
	# A SceneTreeTimer can fire before the tween applies its final frame.
	await tween.finished
	await process_frame


func _check_collapsed(panel: InspectionPanel) -> void:
	var left := root.get_visible_rect().position.x
	var backdrop := panel.get_node("PanelBackdrop") as TextureRect
	var handle := panel.get_node("DrawerToggle") as Button
	var handle_rect := handle.get_global_rect()
	# Canvas transforms can leave a subpixel rounding remainder after a scaled slide.
	const PIXEL_TOLERANCE := 0.001
	_expect(absf(backdrop.get_global_rect().end.x - left) < PIXEL_TOLERANCE, "the collapsed paper is fully offscreen: %s" % backdrop.get_global_rect())
	_expect(absf(handle_rect.position.x - left) < PIXEL_TOLERANCE and root.get_visible_rect().grow(PIXEL_TOLERANCE).encloses(handle_rect), "only the full handle remains onscreen: %s" % handle_rect)


func _has_label(panel: Control, expected: String) -> bool:
	for label: Label in panel.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text == expected:
			return true
	return false


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
