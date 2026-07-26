extends SceneTree

const InspectionPanelScript = preload("res://src/ui/inspection_panel.gd")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var panel: InspectionPanel = InspectionPanelScript.new()
	root.add_child(panel)
	panel.show_inspection({
		"name": "厨房",
		"category": "建筑",
		"rows": [
			["等级", "1"], ["建造消耗", "木材 1"], ["工人", "1/1"],
			["每秒产出", "农作物 1"], ["每秒消耗", "食物 1"], ["运行状态", "运行中"],
			["升级消耗", "木材 180"], ["占地", "4×4m"], ["存储", "混存 · 0/20"],
		],
		"actions": [],
	})
	_expect((panel.get("_category_label") as Label).horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, "category is centered")
	_expect((panel.get("_name_label") as Label).horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, "name is centered")
	var long_rows := panel.get("_long_rows") as VBoxContainer
	_expect((long_rows.get_child(0) as HBoxContainer).alignment == BoxContainer.ALIGNMENT_BEGIN, "upgrade row is left aligned")
	_expect((long_rows.get_child(1) as HBoxContainer).alignment == BoxContainer.ALIGNMENT_BEGIN, "footprint row is left aligned")
	_expect((long_rows.get_child(2) as HBoxContainer).alignment == BoxContainer.ALIGNMENT_BEGIN, "storage row is left aligned")
	panel.queue_free()
	await process_frame
	if _failures > 0:
		quit(1)
		return
	print("INSPECTION_ALIGNMENT_SMOKE_OK")
	quit()


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("Inspection alignment smoke failed: %s" % message)
