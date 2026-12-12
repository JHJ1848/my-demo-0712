extends SceneTree

## Six-region HUD contract: roots remain independent while construction controls stay
## inside their one shared bottom wood frame.
const MainScene := preload("res://src/main.tscn")
const HudControllerClass = preload("res://src/ui/hud_controller.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const LayoutSmoke := preload("res://tools/smoke_ui_layout.gd")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var fixture_dir := LayoutSmoke.create_fixture_user_dir()
	if fixture_dir.is_empty():
		quit(1)
		return
	node_added.connect(preload("res://tools/smoke_game_save.gd").silence_fixture_music)
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	var main := MainScene.instantiate()
	main.save_path = "user://hud-smoke-town.json"
	root.add_child(main)
	for _frame in 8:
		await process_frame
	var hud := main.get_node("HUD") as CanvasLayer
	var editor := hud.find_child("UiLayoutEditor", true, false)
	if editor:
		editor.call("reset_to_defaults")
		await process_frame
	_expect(hud.find_child("TitlePlaque", true, false) is Control, "title plaque is an independent HUD root")
	_expect(hud.find_child("InspectionPanel", true, false) is Control, "inspection panel is an independent HUD root")
	_expect(hud.find_child("BottomPanel", true, false) is Control, "construction module is an independent HUD root")
	_expect(hud.find_child("TopResourceBoard", true, false) is Control, "resource board is an independent HUD root")
	_expect(hud.find_child("Minimap", true, false) is Control, "minimap is an independent HUD root")
	var settings := hud.find_child("SettingsEntry", true, false) as Button
	_expect(settings != null and settings.text == "设置", "right rail exposes a settings entry instead of backpack art")
	var bottom := hud.find_child("BottomPanel", true, false) as Control
	var tabs := hud.find_child("BuildTabs", true, false) as Panel
	var rail := tabs.get_node("BuildTabRail") as VBoxContainer
	# 适配开放独立货仓后补回的「存储」页签，校验四个激活建造分类。
	var expected_tabs := ["基础", "生产", "存储", "贸易"]
	_expect(rail.get_child_count() == expected_tabs.size(), "construction module exposes the four active categories")
	var item_bar := main.get_node_or_null("HUD/BottomPanel/Margin/Content/ItemBarScrollerWrapper/ItemBarScroller/ItemBar") as HBoxContainer
	if item_bar == null:
		item_bar = main.get_node_or_null("HUD/BottomPanel/Margin/Content/ItemBar") as HBoxContainer
	for index in expected_tabs.size():
		var tab := rail.get_child(index) as Button
		var tab_label := tab.get_node("Label") as Label
		_expect(tab.is_visible_in_tree() and not tab.disabled and tab_label.text == expected_tabs[index], "tab %s is visible and clickable" % expected_tabs[index])
		tab.pressed.emit()
		await process_frame
		_expect(main.get("_active_build_category") == expected_tabs[index], "%s tab switches the construction catalog" % expected_tabs[index])
		_expect(item_bar.get_child_count() > 0, "active category has construction cards")
		for card in item_bar.get_children():
			var art := card.get_node("Artwork") as TextureRect
			var status := card.get_node("ProgressLabel") as Label
			var unlock: Dictionary = main._economy.validate_building_unlock(card.get_meta("definition_index"))
			_expect(art.texture != null and card.modulate == Color.WHITE and art.self_modulate == (Color.WHITE if unlock.ok else Color.BLACK),
				"only locked building silhouettes are black")
			_expect(status.text == main._building_definitions[card.get_meta("definition_index")].name
				and card.disabled == (not unlock.ok), "building caption shows only the name")
			card.mouse_entered.emit()
			var tip: Label = hud._tooltip_title
			_expect(hud._build_card_tooltip.visible and tip.text.begins_with(status.text)
				and (unlock.ok or str(unlock.reason) in tip.text), "hover exposes the unlock requirement")
			card.mouse_exited.emit()
	var resources: Dictionary = hud.get("_resource_bars")
	var economy: Node = main.get("_economy")
	var resource_keys: Array = economy.get_snapshot().keys()
	_expect(resources.has_all(resource_keys) and resources.has("residents") and resources.size() == resource_keys.size() + 1, "resource board projects every stocked resource and residents")
	for resource in ["gold", "food", "water", "residents"]:
		var bar: Control = resources[resource]
		_expect(bar.get("icon_size") == Vector2(40.0, 40.0), "%s core resource card uses enlarged icon geometry" % resource)
	for resource in ["wood", "stone", "plank", "coal", "crop", "iron_ore", "copper_ore", "iron_ingot", "copper_ingot"]:
		var bar: Control = resources[resource]
		_expect(bar.get("icon_size") == Vector2(36.0, 36.0), "%s secondary resource card uses compact icon geometry" % resource)
	# 初始快照：资源栏卡片统一保持全彩 (Color.WHITE)，居民容量未满保持主题色。
	_expect((resources["wood"] as Control).modulate == Color.WHITE, "stocked resource stays fully tinted")
	_expect((resources["gold"] as Control).modulate == Color.WHITE, "empty resource card retains full tint")
	var residents: Control = resources["residents"]
	var worker_count: int = main.get("_worker_manager").get_worker_count()
	var capacity: int = main.get("_economy").get_housing_capacity()
	_expect(residents.get("amount_text") == "%d/%d" % [worker_count, capacity], "resident card projects live workers over task-square housing capacity")
	var residents_label := residents.get("_label") as Label
	var expected_color: Color = TownUiTheme.PAPER_LOSS if capacity > 0 and worker_count >= capacity else TownUiTheme.PAPER_INK
	_expect(residents_label.get_theme_color("font_color") == expected_color, "resident ink reflects live housing capacity")
	_expect(residents_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT, "resource amounts align left beside their icons")
	var wood_bar := resources["wood"] as ResourceValueBar
	var wood_meter := wood_bar.get_stock_meter()
	economy.refund({"wood": 20})
	economy.run_production_tick()
	var current_wood: int = economy.get_snapshot()["wood"]
	var previous_level := wood_meter.get_lit_segments()
	_expect(economy.charge({"wood": current_wood}), "test consumes the current wood stock")
	_expect(wood_meter.get_lit_segments() == previous_level, "inventory signal preserves the last timed scarcity level")
	economy.run_production_tick()
	_expect(wood_meter.change_direction == -1, "the next sample shows a down arrow for wood spending")
	_expect(wood_meter.get_lit_segments() == 1 and wood_meter.get_lit_color() == TownUiTheme.STOCK_METER_LOW, "zero wood after spending shows a one-bar shortage at refresh")
	economy.refund({"wood": 1})
	economy.run_production_tick()
	_expect(wood_meter.change_direction == 1, "resource receipt makes the wood arrow point up")
	economy.refund({"wood": 1000})
	economy.run_production_tick()
	_expect(wood_meter.get_lit_segments() == 6 - economy.get_resource_display_snapshot()["wood"]["level"], "the refreshed meter uses current stock and demand")
	_expect(wood_bar.amount_text == "1.0K", "surplus wood still shows its compact stock amount")
	var strip := hud.find_child("ResourceStrip", true, false) as GridContainer
	_expect(strip != null and strip.columns == 3, "resource board wraps its cards in a three-column grid")
	var inspection := hud.find_child("InspectionPanel", true, false) as Control
	hud.call("show_inspection", {"name": "工坊", "category": "生产", "texture": null, "rows": [["每秒产出", "木材 2"]], "actions": []})
	inspection.call("set_expanded", true, false)
	var detail_name := inspection.get("_name_label") as Label
	_expect(detail_name != null and detail_name.text == "工坊", "inspection accepts an item image and meaningful fields snapshot")
	_expect((inspection.get("_details") as Control).visible, "inspection shows selected item fields")
	var hint := hud.get_node("HintPanel") as Control
	var speed: Control = hud.get_node("SimulationSpeedBar")
	_expect(speed.is_visible_in_tree() and hint.get_global_rect().end.y <= speed.get_global_rect().position.y
		and speed.get_global_rect().end.y <= bottom.get_global_rect().position.y, "speed row between messages and construction tray")
	_expect(is_equal_approx(hint.get_global_rect().position.x, inspection.get_global_rect().position.x), "hint aligns to the inspection left edge")
	_expect(is_equal_approx(hint.get_global_rect().end.x, inspection.get_global_rect().end.x), "hint aligns to the inspection right edge")
	_expect(hint.get_global_rect().end.y < bottom.get_global_rect().position.y, "hint leaves a safe gap above construction module (%s < %s)" % [hint.get_global_rect().end.y, bottom.get_global_rect().position.y])
	settings.emit_signal("pressed")
	await process_frame
	_expect((hud.find_child("ShortcutMenuOverlay", true, false) as Control).visible, "settings entry opens the existing menu surface")
	settings.emit_signal("pressed")
	await process_frame
	_expect(bottom.visible, "construction module remains independent of shortcut overlay")
	# 资源点采集标记状态图标：标记后出现、取消后移除。
	var decoration_layer := main.get_node("World/Decorations") as Node2D
	var target_sprite: Sprite2D
	var target_element_id := ""
	for child in decoration_layer.get_children():
		if child is Sprite2D and child.has_meta("registry_id"):
			# 自动采集可能已抢先标记首个资源点，手动标记需从仍有存量的未标记点开始。
			var element_id := str(child.get_meta("registry_id"))
			var resource: Dictionary = main._resource_nodes.get_node(element_id)
			if resource.is_empty() or resource.remaining <= 0 or resource.marked:
				continue
			target_sprite = child
			target_element_id = element_id
			break
	_expect(target_sprite != null, "decoration layer exposes a selectable resource sprite")
	if target_sprite != null:
		_expect(main.toggle_resource_collection(target_element_id), "resource point accepts gather mark")
		await process_frame
		var icons: Dictionary = main.get("_gather_mark_icons")
		_expect(icons.has(target_element_id), "gather mark status icon appears above marked resource")
		var icon: Node2D = icons.get(target_element_id)
		# 多个资源点同时标记时同名节点会被自动追加序号，改以运行时类型 + 层级判断。
		_expect(icon is GatherMarkStatusIcon and icon.z_index == target_sprite.z_index + main.GRID_DEPTH_HALF_STEP_Z_STRIDE, "status icon draws one world overlay step above its resource")
		# 通过内部接口取消标记，验证图标同步移除。
		main.call("_set_gather_mark", target_element_id, false, false)
		main.call("_sync_gather_mark_icons")
		await process_frame
		_expect(not (main.get("_gather_mark_icons") as Dictionary).has(target_element_id), "status icon removed after unmark")
		# 玩家可手动取消采集标记，工人任务同步中止。
		_expect(main.toggle_resource_collection(target_element_id), "resource point accepts re-mark for cancel test")
		await process_frame
		_expect(main.cancel_resource_collection(target_element_id), "cancel_resource_collection clears the mark")
		await process_frame
		_expect(not (main.get("_gather_mark_icons") as Dictionary).has(target_element_id), "status icon removed after player cancel")
	if not LayoutSmoke.close_fixture(main, fixture_dir):
		_failures += 1
	_finish()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
		return
	_failures += 1
	printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_main_hud: PASS")
		quit(0)
	else:
		printerr("smoke_main_hud: %d check(s) failed" % _failures)
		quit(1)
