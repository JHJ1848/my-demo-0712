extends SceneTree

const InspectionPanelScript = preload("res://src/ui/inspection_panel.gd")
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
	_expect(backdrop.texture != null and backdrop.texture.get_size() == Vector2(382, 442), "native detail texture loads")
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
	var action_skin := recruit.get_theme_stylebox("normal") as StyleBoxTexture
	_expect(action_skin.texture != null and action_skin.texture.get_size() == Vector2(96, 36), "native action texture loads")
	_expect(recruit.get_theme_constant("outline_size") == 0, "action labels use no outline")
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
	_expect(selector.get_theme_constant("outline_size") == 0, "recipe field uses no outline")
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

	if _failures == 0:
		print("INSPECTION_LAYOUT_SMOKE_OK")
	quit(0 if _failures == 0 else 1)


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


func _has_label(panel: InspectionPanel, expected: String) -> bool:
	for label: Label in panel.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text == expected:
			return true
	return false


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
