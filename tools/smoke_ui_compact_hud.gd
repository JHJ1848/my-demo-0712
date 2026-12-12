extends SceneTree

## Visual-geometry contract for the compact bottom tray and readable inspection labels.
const MainScene := preload("res://src/main.tscn")
const InspectionPanelScript := preload("res://src/ui/inspection_panel.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	node_added.connect(preload("res://tools/smoke_game_save.gd").silence_fixture_music)
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var main := MainScene.instantiate()
	root.add_child(main)
	for _frame in 24:
		await process_frame
	var hud := main.get_node("HUD") as CanvasLayer
	var editor := hud.get_node("UiLayoutEditor") as Control
	if editor and editor.has_method("reset_to_defaults"):
		editor.call("reset_to_defaults")
		await process_frame
	var tray := hud.get_node("BottomPanel") as Control
	var tabs := hud.get_node("Backdrop/BuildTabs") as Control
	var cards := main.get("_card_buttons") as Array
	var inspection := hud.get("_inspection_panel") as Control

	_expect(tray.size.y == 182.0, "bottom tray keeps the native 182px frame height")
	_expect(_tray_is_inside_viewport(root, tray, tabs, cards), "bottom tray, category rail and first card stay inside 1280x720")
	root.size = Vector2i(1000, 720)
	root.content_scale_size = root.size
	hud.call("_layout_bottom_panel")
	await process_frame
	_expect(_tray_is_inside_viewport(root, tray, tabs, cards), "bottom tray, category rail and first card stay inside 1000x720")
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	hud.call("_layout_bottom_panel")
	await process_frame
	_expect(_has_vertical_category_rail(tabs), "build categories use an icon and label on a vertical rail")
	_expect(_cards_use_full_color_artwork(cards), "building cards show full-color artwork")
	main.call("_activate_ui_tab", "生产", {})
	await process_frame
	var category_before: String = main.get("_active_build_category")
	var index_before: int = main.get("_selected_index")
	var preview_before: bool = main.get_node("World/PlacementPreview").visible
	_send_key(main, KEY_B)
	_expect(not tray.visible, "B hides the construction tray")
	_send_key(main, KEY_B)
	_expect(tray.visible, "B shows the construction tray")
	_expect(main.get("_active_build_category") == category_before and main.get("_selected_index") == index_before and main.get_node("World/PlacementPreview").visible == preview_before, "B preserves selected category and preview state")
	# 详情面板字号契约对齐 inspection_panel.gd 的收敛字号体系：名称为最大标题，类别徽章为小字辅助。
	_expect((inspection.get("_category_badge") as Label).get_theme_font_size("font_size") >= TownUiTheme.FONT_SMALL, "inspection category badge is readable")
	_expect((inspection.get("_name_label") as Label).get_theme_font_size("font_size") >= InspectionPanelScript.DETAIL_NAME_FONT_SIZE, "inspection title is readable")
	inspection.call("show_inspection", {"name": "任务广场", "category": "建筑", "rows": [["等级", "1"], ["状态", "运行中"]], "actions": [{"action": "upgrade", "label": "升级"}]})
	await process_frame
	var action_button := inspection.find_child("Action_upgrade", true, false) as Button
	_expect(_smallest_detail_font(inspection) >= InspectionPanelScript.DETAIL_ROW_FONT_SIZE, "inspection detail fields are readable")
	_expect(action_button.get_theme_font_size("font_size") >= InspectionPanelScript.DETAIL_BUTTON_FONT_SIZE, "inspection action labels are readable")
	_finish()


func _has_vertical_category_rail(tabs: Control) -> bool:
	# 适配 4 页签建造纵轨（含「存储」页签）。
	var expected_labels := ["基础", "生产", "存储", "贸易"]
	var rail := tabs.get_node_or_null("BuildTabRail") as VBoxContainer
	if rail == null or tabs.size.x < 100.0 or rail.get_child_count() != expected_labels.size():
		return false
	for index in expected_labels.size():
		var tab := rail.get_child(index) as Button
		if tab == null or tab.custom_minimum_size.x < 100.0 or tab.custom_minimum_size.y < 19.0:
			return false
		var label := tab.find_child("Label", true, false) as Label
		if label == null or label.text != expected_labels[index] or label.get_theme_font_size("font_size") < 16:
			return false
		var icon := tab.get_node_or_null("Icon") as TextureRect
		if icon == null or icon.texture == null or tab.modulate != Color.WHITE:
			return false
	var selected := (rail.get_child(0) as Button).get_theme_stylebox("normal") as TownUiTheme.TownSkin
	var inactive := (rail.get_child(1) as Button).get_theme_stylebox("normal") as TownUiTheme.TownSkin
	return selected.material == "blue" and inactive.material == "wood"


func _cards_use_full_color_artwork(cards: Array) -> bool:
	if cards.is_empty():
		return false
	for card in cards:
		var button := card as Button
		if button == null:
			return false
		var art := button.get_node_or_null("Artwork") as TextureRect
		if art == null or art.texture == null or button.modulate != Color.WHITE:
			return false
	return true


func _tray_is_inside_viewport(root_node: Window, tray: Control, tabs: Control, cards: Array) -> bool:
	if cards.is_empty():
		return false
	var viewport_rect := Rect2(Vector2.ZERO, root_node.get_visible_rect().size)
	var tray_rect := tray.get_global_rect()
	var first_card := cards[0] as Control
	return (
		viewport_rect.encloses(tray_rect)
		and viewport_rect.encloses(tabs.get_global_rect())
		and viewport_rect.encloses(first_card.get_global_rect())
	)


func _send_key(main: Node, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = keycode
	main.call("_unhandled_input", event)


func _smallest_detail_font(inspection: Control) -> int:
	var smallest := 999
	for label in _labels_under(inspection.get("_long_rows") as Control):
		smallest = mini(smallest, label.get_theme_font_size("font_size"))
	return smallest if smallest != 999 else 0


func _labels_under(node: Control) -> Array[Label]:
	var labels: Array[Label] = []
	for child in node.get_children():
		if child is Label:
			labels.append(child)
		if child is Control:
			labels.append_array(_labels_under(child))
	return labels


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
		return
	_failures += 1
	printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_ui_compact_hud: PASS")
		quit(0)
	else:
		printerr("smoke_ui_compact_hud: %d check(s) failed" % _failures)
		quit(1)
