extends SceneTree

const Assets = preload("res://src/ui/panel_assets.gd")
const PanelScript = preload("res://src/ui/inspection_panel.gd")
const Plate = preload("res://src/world/worksite_status_plate.gd")

var _failures: Array[String] = []
var _requests: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var panel := PanelScript.new()
	root.add_child(panel)
	panel.action_requested.connect(func(action: String) -> void: _requests.append(action))
	for pair in [["升级", "upgrade"], ["移动", "move"], ["删除", "delete"], ["remove", "delete"], ["recruit_worker", "recruit"]]:
		var caption: String = {"recruit_worker": "招聘", "remove": "删除"}.get(pair[0], pair[0])
		var button := panel._make_action_button({"action": pair[0], "label": caption})
		panel.add_child(button)
		var skin := button.get_theme_stylebox("normal")
		var font := button.get_theme_font("font")
		var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
		_check(button.icon == Assets.townIcon(pair[1]) and button.icon.get_size() == Vector2(24, 24), "button texture %s" % pair[0])
		_check(button.custom_minimum_size == Vector2(96, 36) and skin.get_minimum_size().y + 24 <= 36 and
				text_width + skin.get_minimum_size().x + button.get_theme_constant("h_separation") + 24 <= 96, "button content fits")
		button.pressed.emit()
		_check(_requests.back() == pair[0], "original action intent %s" % pair[0])
		button.disabled = true
		var count := _requests.size()
		button.pressed.emit()
		_check(count == _requests.size(), "disabled action stays blocked")
		button.free()
	panel.free()

	var plate := Plate.new()
	_check(plate._recruit_icon == Assets.townIcon("recruit", "world") and plate._recruit_icon.get_size() == Vector2(48, 48), "world recruit")
	_check(plate._operating_icon == Assets.townIcon("operating", "world") and plate._stopped_icon == Assets.townIcon("stopped", "world"), "world state textures")
	for icon: Texture2D in [plate._operating_icon, plate._stopped_icon]:
		_check(icon.get_size() == Vector2(54, 54), "native gear size")
	plate._operational = true
	plate._process(0.1)
	var angle: float = plate._rotation
	_check(angle > 0.0, "operating gear turns")
	plate._needs_workers = true
	plate._process(0.1)
	_check(angle == plate._rotation, "vacancy takes priority")
	plate._needs_workers = false
	plate._selected = true
	plate._process(0.1)
	_check(angle == plate._rotation, "selected details take priority")
	plate._selected = false
	plate._operational = false
	plate._process(0.1)
	_check(angle == plate._rotation, "stopped gear stays still")
	plate.free()
	for failure in _failures:
		printerr(failure)
	if _failures.is_empty():
		print("TOWN_ICONS_SMOKE PASS")
	quit(0 if _failures.is_empty() else 1)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)
