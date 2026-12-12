extends SceneTree

## Regression smoke: a synchronous inspection refresh must not free the emitting action button.
const InspectionPanelScript := preload("res://src/ui/inspection_panel.gd")

var _failures := 0
var _action_count := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var panel: InspectionPanel = InspectionPanelScript.new()
	panel.name = "InspectionPanelSmoke"
	root.add_child(panel)
	await process_frame
	var snapshot := {
		"name": "厨房",
		"category": "建筑",
		"texture": null,
		"rows": [],
		"actions": [{"action": "升级", "label": "升级", "enabled": true}],
	}
	panel.show_inspection(snapshot)
	var actions := panel.get("_actions_row") as HBoxContainer
	var button := actions.get_node("Action_升级") as Button
	_expect(button != null, "upgrade action button exists")
	panel.action_requested.connect(func(_action: String) -> void:
		_action_count += 1
		panel.show_inspection(snapshot)
	)
	button.emit_signal("pressed")
	await process_frame
	_expect(_action_count == 1, "one pressed signal dispatches one action")
	_expect(not is_instance_valid(button), "emitting upgrade button is removed after refresh")
	panel.queue_free()
	if _failures == 0:
		print("smoke_upgrade_locked_free: PASS")
		quit(0)
	else:
		printerr("smoke_upgrade_locked_free: %d check(s) failed" % _failures)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
