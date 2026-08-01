extends SceneTree

## Visual-geometry contract for the compact bottom tray and readable inspection labels.
const MainScene := preload("res://src/main.tscn")
const InspectionPanelScript := preload("res://src/ui/inspection_panel.gd")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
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
	var tabs := tray.get_node("Backdrop/BuildTabs") as Control
	var cards := main.get("_card_buttons") as Array
	var inspection := hud.get("_inspection_panel") as Control

	_expect(tray.custom_minimum_size.y == 152.0, "bottom tray keeps the native 152px frame height")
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
	_expect(_has_vertical_text_rail(tabs), "build categories use a vertical text-only rail")
	_expect(_cards_are_framed_image_over_label(cards), "building cards use wood frames with image above name")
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
	_expect((inspection.get("_category_badge") as Label).get_theme_font_size("font_size") >= InspectionPanelScript.DETAIL_META_FONT_SIZE, "inspection category badge is readable")
	_expect((inspection.get("_name_label") as Label).get_theme_font_size("font_size") >= InspectionPanelScript.DETAIL_NAME_FONT_SIZE, "inspection title is readable")
	inspection.call("show_inspection", {"name": "任务广场", "category": "建筑", "rows": [["等级", "1"], ["状态", "运行中"]], "actions": [{"action": "upgrade", "label": "升级"}]})
	await process_frame
	var rows := inspection.get("_rows_box") as HBoxContainer
	var row_label := rows.get_child(0).get_child(0).get_node("Content/Key") if false else null
	var action_label := (inspection.get("_actions") as HBoxContainer).get_child(0).get_node("Label") as Label
	_expect(_smallest_detail_font(inspection) >= InspectionPanelScript.DETAIL_ROW_FONT_SIZE, "inspection detail fields are readable")
	_expect(action_label.get_theme_font_size("font_size") >= InspectionPanelScript.DETAIL_BUTTON_FONT_SIZE, "inspection action labels are readable")
	_finish()


func _has_vertical_text_rail(tabs: Control) -> bool:
	var expected_labels := ["基础", "生产", "存储", "贸易", "装饰"]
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
		if _has_texture_rect(tab):
			return false
	var selected_style := (rail.get_child(0) as Button).get_theme_stylebox("normal") as StyleBoxTexture
	var inactive := rail.get_child(1) as Button
	return selected_style != null and selected_style.texture.resource_path.ends_with("panel_task_card_02.png") and inactive.modulate.r < 1.0


func _cards_are_framed_image_over_label(cards: Array) -> bool:
	if cards.is_empty():
		return false
	for card in cards:
		var button := card as Button
		if button == null:
			return false
		var frame := button.get_node_or_null("Frame") as PanelContainer
		if frame == null or frame.get_theme_stylebox("panel") is not StyleBoxTexture:
			return false
		if button.z_index < 1 or frame.z_index < 1:
			return false
		var stack := _find_vbox(frame)
		if stack == null or stack.get_child_count() < 2:
			return false
		if stack.get_child(0) is not CenterContainer or stack.get_child(1) is not Label:
			return false
		var image_center := stack.get_child(0) as CenterContainer
		if image_center.get_child_count() != 1 or image_center.get_child(0) is not TextureRect:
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


func _has_texture_rect(node: Node) -> bool:
	for child in node.get_children():
		if child is TextureRect or _has_texture_rect(child):
			return true
	return false


func _find_vbox(node: Node) -> VBoxContainer:
	for child in node.get_children():
		if child is VBoxContainer:
			return child
		var nested := _find_vbox(child)
		if nested:
			return nested
	return null


func _send_key(main: Node, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = keycode
	main.call("_unhandled_input", event)


func _smallest_detail_font(inspection: Control) -> int:
	var smallest := 999
	for label in _labels_under(inspection.get("_rows_box") as Control):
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
