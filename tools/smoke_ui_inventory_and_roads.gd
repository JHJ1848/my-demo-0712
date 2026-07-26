extends SceneTree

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
	var hud := main.get_node("HUD") as CanvasLayer
	var inspection := hud.get("_inspection_panel") as Control
	var empty_label := inspection.get("_empty_label") as Label
	_expect(empty_label.get_theme_constant("outline_size") == 1, "inspection labels use a 1px outline")
	_expect(empty_label.get_theme_color("font_outline_color") == Color.BLACK, "inspection labels use a black outline")
	inspection.call("show_inspection", {"name": "Test", "category": "Test", "rows": [], "actions": [{"action": "upgrade", "label": "Test"}]})
	var action_label := (inspection.get("_actions") as Control).get_child(0).get_node("Label") as Label
	_expect(action_label.get_theme_constant("outline_size") == 1, "action labels keep the shared 1px outline")
	_expect(action_label.get_theme_color("font_outline_color") == Color.BLACK, "action labels keep the shared black outline")
	var tabs := hud.get("_build_tabs") as Control
	for tab in tabs.get_children():
		_expect(not (tab as Button).text.contains("道路"), "build tabs exclude manual roads")
	main.call("handle_ui_action", "basic")
	await process_frame
	var hint := hud.get_node("HintPanel/Hint") as Label
	_expect(not hint.text.contains("道路"), "build selection feedback excludes manual road prompts")
	var worker_manager: Node = main.get("_worker_manager")
	var worker_id := "worker-1"
	var workers: Dictionary = worker_manager.get("_workers")
	var worker: Dictionary = workers[worker_id]
	worker["cargo"] = {"crop": 7}
	workers[worker_id] = worker
	worker_manager.set("_workers", workers)
	_show_worker_details(main, worker_id)
	_expect(_contains_labels(_labels_under(inspection), ["携带", "农作物 7", "容量", "7/20"]), "worker details project live non-empty cargo and capacity")
	worker["cargo"] = {}
	workers[worker_id] = worker
	worker_manager.set("_workers", workers)
	_show_worker_details(main, worker_id)
	_expect(_contains_labels(_labels_under(inspection), ["携带", "空", "容量", "0/20"]), "worker details project the real empty cargo state")
	_finish()


func _show_worker_details(main: Node, worker_id: String) -> void:
	var sprite := main.get_node("World/Roles").get_children().filter(func(child: Node) -> bool: return str(child.get_meta("worker_id", "")) == worker_id)[0] as Sprite2D
	main.set("_pressed_worker_id", worker_id)
	main.set("_pressed_worker_sprite", sprite)
	main.call("_finish_worker_short_press")
	await process_frame


func _labels_under(node: Node) -> Array[String]:
	var result: Array[String] = []
	if node is Label:
		result.append((node as Label).text)
	for child in node.get_children():
		result.append_array(_labels_under(child))
	return result


func _contains_labels(labels: Array[String], expected: Array[String]) -> bool:
	for value in expected:
		if not labels.has(value):
			return false
	return true


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
		return
	_failures += 1
	printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_ui_inventory_and_roads: PASS")
		quit(0)
	else:
		printerr("smoke_ui_inventory_and_roads: %d check(s) failed" % _failures)
		quit(1)
