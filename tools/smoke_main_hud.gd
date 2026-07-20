extends SceneTree

## Six-region HUD contract: roots remain independent while construction controls stay
## inside their one shared bottom wood frame.
const MainScene := preload("res://src/main.tscn")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	var main := MainScene.instantiate()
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
	var tabs := bottom.find_child("BuildTabs", true, false) as HBoxContainer
	_expect(tabs != null and tabs.get_child_count() == 5, "construction module contains five tabs")
	var expected_tabs := ["基础", "生产", "存储", "贸易", "装饰"]
	for index in expected_tabs.size():
		_expect((tabs.get_child(index) as Button).text == expected_tabs[index], "tab %s is labelled" % expected_tabs[index])
	for index in 4:
		(tabs.get_child(index) as Button).emit_signal("pressed")
		await process_frame
		_expect(main.get("_active_build_category") == expected_tabs[index], "%s tab switches the construction catalog" % expected_tabs[index])
	var item_bar := main.get_node("HUD/BottomPanel/Margin/Content/ItemBar") as HBoxContainer
	_expect(item_bar.get_child_count() > 0, "active category has construction cards")
	for card in item_bar.get_children():
		_expect(_contains_control_type(card, Label) and _contains_control_type(card, TextureRect), "construction card contains its name and texture presentation")
	var resources: Dictionary = hud.get("_resource_bars")
	_expect(resources.size() == 11, "resource board projects ten economy resources and residents")
	for resource in ["gold", "wood", "coal", "crop", "food", "iron_ore", "copper_ore", "iron_ingot", "copper_ingot", "water", "residents"]:
		var bar: Control = resources[resource]
		_expect(bar.get("icon_size") == Vector2(30.0, 30.0), "%s resource group uses compact two-row icon geometry" % resource)
	var residents: Control = resources["residents"]
	_expect(residents.get("amount_text") == "5/8", "resident card projects live workers over task-square housing capacity")
	var strip := hud.find_child("ResourceStrip", true, false) as GridContainer
	_expect(strip != null and strip.columns == 6, "resource board wraps eleven cards in a six-column grid")
	var inspection := hud.find_child("InspectionPanel", true, false)
	hud.call("show_inspection", {"name": "工坊", "category": "生产", "texture": null, "rows": [["每秒产出", "木材 2"]], "actions": []})
	var detail_name := inspection.get("_name_label") as Label
	_expect(detail_name != null and detail_name.text == "工坊", "inspection accepts an item image and meaningful fields snapshot")
	_expect((inspection.get("_details") as Control).visible, "inspection shows selected item fields")
	var hint := hud.get_node("HintPanel") as Control
	_expect(is_equal_approx(hint.get_global_rect().position.x, inspection.get_global_rect().position.x), "hint aligns to the inspection left edge")
	_expect(hint.get_global_rect().end.y < bottom.get_global_rect().position.y, "hint leaves a safe gap above construction module (%s < %s)" % [hint.get_global_rect().end.y, bottom.get_global_rect().position.y])
	settings.emit_signal("pressed")
	await process_frame
	_expect((hud.find_child("ShortcutMenuOverlay", true, false) as Control).visible, "settings entry opens the existing menu surface")
	settings.emit_signal("pressed")
	await process_frame
	_expect(bottom.visible, "construction module remains independent of shortcut overlay")
	_finish()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
		return
	_failures += 1
	printerr("FAIL: %s" % message)


func _contains_control_type(node: Node, type: Variant) -> bool:
	for child in node.get_children():
		if is_instance_of(child, type) or _contains_control_type(child, type):
			return true
	return false


func _finish() -> void:
	if _failures == 0:
		print("smoke_main_hud: PASS")
		quit(0)
	else:
		printerr("smoke_main_hud: %d check(s) failed" % _failures)
		quit(1)
