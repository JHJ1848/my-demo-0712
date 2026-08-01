extends SceneTree

const MainScene := preload("res://src/main.tscn")
const TownUiTheme := preload("res://src/ui/ui_theme.gd")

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
	_expect(empty_label.get_theme_color("font_outline_color") == TownUiTheme.OUTLINE_COLOR, "inspection labels use the shared theme outline color")
	inspection.call("show_inspection", {"name": "Test", "category": "Test", "rows": [], "actions": [{"action": "upgrade", "label": "Test"}]})
	var action_label := (inspection.get("_actions") as Control).get_child(0).get_node("Label") as Label
	_expect(action_label.get_theme_constant("outline_size") == 1, "action labels keep the shared 1px outline")
	_expect(action_label.get_theme_color("font_outline_color") == TownUiTheme.OUTLINE_COLOR, "action labels keep the shared theme outline color")
	# 分类标签为 BuildTabRail 下带 Label 的按钮列，逐条确认没有手动道路分类。
	var tabs := hud.get("_build_tabs") as Control
	for tab in (tabs.get_node("BuildTabRail") as VBoxContainer).get_children():
		_expect(not ((tab as Button).get_node("Label") as Label).text.contains("道路"), "build tabs exclude manual roads")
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
	# 角色背包走统一存储网格：宽 5 格、20 容量、7 个农作物裸图标从首格向右填充。
	_expect(_contains_labels(_labels_under(inspection), ["存储 7/20"]), "worker details project live cargo through the storage header")
	var grid := (inspection.get("_storage_box") as Control).find_child("StorageGrid", true, false) as GridContainer
	_expect(grid.columns == 5 and grid.get_child_count() == 20, "worker storage grid is 5 columns wide with one cell per capacity unit")
	_expect(_occupied_cells(grid) == 7, "worker storage grid shows seven bare item icons")
	worker["cargo"] = {}
	workers[worker_id] = worker
	worker_manager.set("_workers", workers)
	_show_worker_details(main, worker_id)
	_expect(_contains_labels(_labels_under(inspection), ["存储 0/20"]), "worker details project the real empty cargo state")
	grid = (inspection.get("_storage_box") as Control).find_child("StorageGrid", true, false) as GridContainer
	_expect(_occupied_cells(grid) == 0, "empty cargo leaves every storage cell without an icon")
	_finish()


func _occupied_cells(grid: GridContainer) -> int:
	var occupied := 0
	for cell in grid.get_children():
		if cell.has_node("Icon"):
			occupied += 1
	return occupied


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
