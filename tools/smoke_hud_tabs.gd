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
	var expected_tabs := ["基础", "生产", "存储", "贸易", "装饰"]
	var tab_actions := ["basic", "production", "storage", "trade", "decoration"]
	var hud := main.get_node("HUD") as CanvasLayer
	for index in tab_actions.size():
		main.handle_ui_action(tab_actions[index])
		await process_frame
		var hint_text := (hud.get_node("HintPanel/Hint") as Label).text
		_expect(not hint_text.contains("未识别的 HUD 操作"), "%s tab action is recognized" % expected_tabs[index])
		if index < 4:
			_expect(main.get("_active_build_category") == expected_tabs[index], "%s tab action selects its category" % expected_tabs[index])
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
