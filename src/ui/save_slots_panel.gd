extends Window

const TownUiTheme = preload("res://src/ui/ui_theme.gd")

var _main: Node
var _surface: Control
var _rows: Array[HBoxContainer] = []
var _slots: Array[Dictionary] = []
var _confirmation: ConfirmationDialog
var _pending_action := ""
var _pending_slot := 0


func _init(main: Node, surface: Control) -> void:
	_main = main
	_surface = surface


func _ready() -> void:
	title = "读取存档"
	transient = true
	exclusive = true
	unresizable = true
	close_requested.connect(hide)
	window_input.connect(_on_window_input)
	add_child(_surface)
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	_surface.get_node("Content").add_child(stack)
	var heading := Label.new()
	heading.text = title
	TownUiTheme.apply_label(heading, TownUiTheme.FONT_TITLE, TownUiTheme.TEXT_TITLE)
	stack.add_child(heading)
	for slot in range(1, 4):
		_rows.append(_add_row(stack, slot))
	var close_button := Button.new()
	close_button.text = "关闭"
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	TownUiTheme.apply_button_theme(close_button)
	close_button.pressed.connect(hide)
	stack.add_child(close_button)

	_confirmation = ConfirmationDialog.new()
	_confirmation.name = "SlotConfirmation"
	TownUiTheme.configure_confirmation(_confirmation)
	_confirmation.confirmed.connect(_confirm_pending)
	_confirmation.canceled.connect(_clear_pending)
	add_child(_confirmation)


func open() -> void:
	_refresh()
	popup_centered(Vector2i(_surface.custom_minimum_size))
	_rows[0].get_node("Save").grab_focus()


func _add_row(stack: VBoxContainer, slot: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Slot%d" % slot
	row.custom_minimum_size.y = 54.0
	row.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	stack.add_child(row)
	var labels := VBoxContainer.new()
	labels.name = "Labels"
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labels.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(labels)
	for label_name in ["SlotName", "Timestamp"]:
		var label := Label.new()
		label.name = label_name
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		TownUiTheme.apply_paper_label(label, TownUiTheme.FONT_BODY if label_name == "SlotName" else TownUiTheme.FONT_SMALL)
		labels.add_child(label)
	for action in ["Load", "Save"]:
		var button := Button.new()
		button.name = action
		button.text = "载入" if action == "Load" else "保存"
		button.custom_minimum_size = Vector2(76, 36)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		TownUiTheme.apply_button_theme(button)
		button.pressed.connect(_request.bind("load_slot" if action == "Load" else "save_slot", slot))
		row.add_child(button)
	return row


func _refresh() -> void:
	_slots = _main.call("get_save_slots")
	for index in _rows.size():
		var slot := _slots[index]
		var row := _rows[index]
		var description := "空位"
		if slot["exists"]:
			description = slot["town_name"] if slot["valid"] else "存档损坏"
		row.get_node("Labels/SlotName").text = "存档位 %d · %s" % [slot["slot"], description]
		var timestamp := row.get_node("Labels/Timestamp") as Label
		timestamp.visible = slot["exists"]
		if slot["exists"]:
			var local_time := int(slot["modified_at"]) + int(Time.get_time_zone_from_system()["bias"]) * 60
			timestamp.text = Time.get_datetime_string_from_unix_time(local_time, true)
		row.get_node("Load").disabled = not slot["valid"]


func _request(action: String, slot: int) -> void:
	var data := _slots[slot - 1]
	var loading := action == "load_slot"
	if loading and not data["valid"]:
		return
	if not loading and not data["exists"]:
		_dispatch(action, slot)
		return
	_pending_action = action
	_pending_slot = slot
	_confirmation.title = "载入存档" if loading else "覆盖存档"
	_confirmation.ok_button_text = "载入" if loading else "覆盖"
	if loading:
		_confirmation.dialog_text = "载入存档位 %d「%s」？当前小镇将切换为该存档。" % [slot, data["town_name"]]
	else:
		_confirmation.dialog_text = "覆盖存档位 %d 的现有内容？" % slot
	_confirmation.popup_centered(Vector2i(380, 140))
	_confirmation.get_cancel_button().grab_focus()


func _confirm_pending() -> void:
	var action := _pending_action
	var slot := _pending_slot
	_clear_pending()
	_dispatch(action, slot)


func _clear_pending() -> void:
	_pending_action = ""
	_pending_slot = 0


func _dispatch(action: String, slot: int) -> void:
	_main.call("handle_ui_action", action, {"slot": slot})
	if action == "save_slot":
		_refresh()


func _on_window_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _confirmation.visible:
		set_input_as_handled()
		hide()
