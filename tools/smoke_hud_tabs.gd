extends SceneTree

## HUD tab action names must stay aligned with the receiver bridge.
const MainScene := preload("res://src/main.tscn")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var main := MainScene.instantiate()
	root.add_child(main)
	for _frame in 8:
		await process_frame
	var expected_tabs := {"basic": "基础", "production": "生产"}
	var hud := main.get_node("HUD") as CanvasLayer
	var rail := hud.get_node("Backdrop/BuildTabs/BuildTabRail")
	for action: String in expected_tabs:
		main.handle_ui_action(action)
		await process_frame
		var selected := hud.get("_selected_build_tab") as Button
		var label := selected.get_node("Label") as Label
		_expect(main.get("_active_build_category") == expected_tabs[action] and label.text == expected_tabs[action], "%s action selects the matching visible tab" % action)
	var production_cards: Array = main.get("_card_buttons").duplicate()
	for action in ["storage", "trade", "decoration"]:
		main.handle_ui_action(action)
		await process_frame
		_expect(not rail.has_node("BuildTab_%s" % action) and main.get("_active_build_category") == "生产"
			and main.get("_card_buttons") == production_cards, "%s has no clickable tab and keeps the production cards" % action)
	_finish()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
		return
	_failures += 1
	printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_hud_tabs: PASS")
		quit(0)
	else:
		printerr("smoke_hud_tabs: %d check(s) failed" % _failures)
		quit(1)
