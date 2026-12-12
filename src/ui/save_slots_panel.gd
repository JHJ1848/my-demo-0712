extends Window

const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const SaveCatalog = preload("res://src/world/save_catalog.gd")
const ROW_HEIGHT := 52
const ROW_STEP := ROW_HEIGHT + TownUiTheme.GAP_SMALL
const PREFERRED_SIZE := Vector2i(720, 640)
const MIN_CANVAS := Vector2i(600, 320)

var _main: Node
var _surface: Control
var _rows: Array[HBoxContainer] = []
var _history: VBoxContainer
var _historyLines := 0
var _emptyHistory: Label
var _manual: VBoxContainer
var _confirmation: ConfirmationDialog
var _pending_action := ""
var _pendingPayload := {}
var _source: Button


func _init(main: Node, surface: Control) -> void:
	_main = main
	_surface = surface


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	title = "游戏存档"
	borderless = true
	transparent_bg = true
	transparent = true
	# 确认框与槽位共用逻辑画布，缩放后按钮仍与鼠标位置一致。
	gui_embed_subwindows = true
	content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_parent().get_viewport().size_changed.connect(_fit_to_parent)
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
	var header := HBoxContainer.new()
	stack.add_child(header)
	var heading := TownUiTheme.dialog_heading(title)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	var close_button := Button.new()
	close_button.name = "Close"
	close_button.text = "关闭"
	close_button.custom_minimum_size = Vector2(82, 36)
	TownUiTheme.apply_button_theme(close_button)
	close_button.pressed.connect(hide)
	header.add_child(close_button)

	_history = _section(stack, "AutoSlots", "自动存档", "最新在前 · 仅可载入")
	_emptyHistory = Label.new()
	_emptyHistory.text = "暂无自动存档"
	TownUiTheme.apply_paper_label(_emptyHistory, TownUiTheme.FONT_BODY, TownUiTheme.PAPER_MUTED)
	_history.add_child(_emptyHistory)
	_manual = _section(stack, "ManualSlots", "固定存档", "长期保留 · 共 %d 格" % SaveCatalog.MANUAL_COUNT)
	for slot in range(1, SaveCatalog.MANUAL_COUNT + 1):
		_rows.append(_add_row(_manual, slot))

	_confirmation = ConfirmationDialog.new()
	_confirmation.name = "SlotConfirmation"
	_confirmation.min_size = Vector2i(420, 140)
	_confirmation.dialog_autowrap = true
	TownUiTheme.configure_confirmation(_confirmation)
	_confirmation.confirmed.connect(_confirm_pending)
	_confirmation.canceled.connect(_clear_pending)
	add_child(_confirmation)


func open() -> void:
	_refresh()
	_history.get_parent().scroll_vertical = 0
	_manual.get_parent().scroll_vertical = 0
	show()
	_fit_to_parent()
	_rows[0].get_node("Save").grab_focus()


## 小窗先缩短两个列表，保留可读字号。小于最小画布后再等比缩放整个弹窗。
func _fit_to_parent() -> void:
	if not visible:
		return
	var viewport := get_parent().get_viewport()
	var pixel_scale := minf(1.0, viewport.get_final_transform().get_scale().x) if is_embedded() else 1.0
	var available := viewport.get_visible_rect().size * pixel_scale - Vector2.ONE * 2 * TownUiTheme.SAFE_MARGIN
	var preferred := PREFERRED_SIZE
	# 历史最多直接展示三行，空历史收紧纸面，把空间留给固定档位。
	preferred.y -= (3 - _historyLines) * ROW_STEP
	if _historyLines == 0:
		preferred.y += 30
	content_scale_size = Vector2i(available).clamp(MIN_CANVAS, preferred)
	var fit := available / Vector2(content_scale_size)
	var factor := minf(1.0, minf(fit.x, fit.y)) / pixel_scale
	size = Vector2i((Vector2(content_scale_size) * factor).round())
	oversampling_override = maxf(1.0, factor)
	move_to_center()
	if _confirmation.visible:
		_confirmation.move_to_center()


## 标题固定在各自列表外，滚动历史时仍能看见并操作长期档。
func _section(stack: VBoxContainer, key: String, caption: String, hint: String) -> VBoxContainer:
	var heading := HBoxContainer.new()
	stack.add_child(heading)
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TownUiTheme.apply_paper_label(label, TownUiTheme.FONT_ICON, TownUiTheme.ACCENT_COBALT)
	heading.add_child(label)
	var note := Label.new()
	note.text = hint
	TownUiTheme.apply_paper_label(note, TownUiTheme.FONT_BODY, TownUiTheme.PAPER_MUTED)
	heading.add_child(note)
	var scroll := ScrollContainer.new()
	scroll.name = key + "Scroll"
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.custom_minimum_size.y = ROW_HEIGHT
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = SaveCatalog.MANUAL_COUNT
	TownUiTheme.apply_scroll_theme(scroll)
	var barWidth := int(scroll.get_v_scroll_bar().custom_minimum_size.x)
	scroll.add_theme_constant_override("scrollbar_h_separation", barWidth + TownUiTheme.GAP_SMALL)
	stack.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = key + "List"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", TownUiTheme.GAP_SMALL)
	scroll.add_child(list)
	return list


func _add_row(stack: VBoxContainer, slot: int) -> HBoxContainer:
	var manual := stack == _manual
	var row := HBoxContainer.new()
	row.name = ("Slot%d" if manual else "AutoSlot%d") % slot
	row.custom_minimum_size.y = ROW_HEIGHT
	row.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	stack.add_child(row)
	var labels := VBoxContainer.new()
	labels.name = "Labels"
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labels.alignment = BoxContainer.ALIGNMENT_CENTER
	labels.add_theme_constant_override("separation", 0)
	row.add_child(labels)
	for label_name in ["SlotName", "Timestamp"]:
		var label := Label.new()
		label.name = label_name
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if label_name == "SlotName":
			TownUiTheme.apply_paper_label(label, 16)
		else:
			TownUiTheme.apply_paper_label(label, TownUiTheme.FONT_BODY, TownUiTheme.PAPER_MUTED)
		labels.add_child(label)
	for action in (["Load", "Save"] if manual else ["Load"]):
		var button := Button.new()
		button.name = action
		button.text = "载入" if action == "Load" else "保存"
		button.custom_minimum_size = Vector2(72, 36)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		TownUiTheme.apply_button_theme(button, "blue" if action == "Load" else "wood")
		button.pressed.connect(_request.bind(button))
		row.add_child(button)
	return row


## 只消费目录摘要，列表复用已有节点。新历史插入首行时同步替换按钮对应的快照。
func _refresh() -> void:
	var history: Array[Dictionary] = _main.get_auto_save_slots()
	var slots: Array[Dictionary] = _main.get_save_slots()
	var offset := int(Time.get_time_zone_from_system().bias) * 60
	_historyLines = mini(3, history.size())
	_emptyHistory.visible = history.is_empty()
	var scroll := _history.get_parent() as ScrollContainer
	scroll.size_flags_stretch_ratio = _historyLines
	scroll.custom_minimum_size.y = 30 if history.is_empty() else ROW_HEIGHT
	for i in range(_history.get_child_count() - 1, history.size()):
		_add_row(_history, i + 1)
	for index in range(1, _history.get_child_count()):
		var row := _history.get_child(index) as HBoxContainer
		row.visible = index <= history.size()
		if row.visible:
			_showSlot(row, history[index - 1], offset)
	for slot in slots:
		_showSlot(_rows[slot.slot - 1], slot, offset)


func _showSlot(row: HBoxContainer, data: Dictionary, offset: int) -> void:
	row.set_meta("slot_data", data)
	var label := row.get_node("Labels/SlotName") as Label
	var description := "空位"
	if data.exists:
		description = data.town_name if data.valid else "存档损坏"
	label.text = "存档位 %d · %s" % [data.slot, description] if data.has("slot") else description
	label.add_theme_color_override("font_color", TownUiTheme.PAPER_LOSS if data.exists and not data.valid else TownUiTheme.PAPER_INK)
	var timestamp := row.get_node("Labels/Timestamp") as Label
	timestamp.visible = data.exists
	if data.exists:
		timestamp.text = "创建 %s    上次保存 %s" % [_localTime(data.created_at, offset), _localTime(data.modified_at, offset)]
	row.get_node("Load").disabled = not data.valid


func _localTime(seconds: int, offset: int) -> String:
	return Time.get_datetime_string_from_unix_time(seconds + offset, true) if seconds > 0 else "未知"


func _request(button: Button) -> void:
	var data: Dictionary = button.get_parent().get_meta("slot_data")
	var loading := button.name == &"Load"
	if loading and not data.valid:
		return
	var manual := data.has("slot")
	var action := "load_slot" if loading else "save_slot"
	var payload := {"slot": data.slot} if manual else {"path": data.path}
	if not loading and not data.exists:
		_dispatch(action, payload)
		return
	# 自动历史会轮换，确认时只使用发起请求时的路径，不能再按行号查找。
	_pending_action = action if manual else "load_auto_slot"
	_pendingPayload = payload
	_source = button
	_confirmation.title = "载入存档" if loading else "覆盖存档"
	_confirmation.ok_button_text = "载入" if loading else "覆盖"
	if loading:
		var target := "存档位 %d" % data.slot if manual else "自动存档"
		if not manual:
			target += "（%s）" % _localTime(data.modified_at, int(Time.get_time_zone_from_system().bias) * 60)
		_confirmation.dialog_text = "载入%s「%s」？当前小镇将切换为该存档。" % [target, data.town_name]
	else:
		_confirmation.dialog_text = "覆盖存档位 %d 的现有内容？" % data.slot
	_confirmation.popup_centered()
	_confirmation.get_cancel_button().grab_focus()


func _confirm_pending() -> void:
	var action := _pending_action
	var payload := _pendingPayload
	_clear_pending()
	_dispatch(action, payload)


func _clear_pending() -> void:
	_pending_action = ""
	_pendingPayload = {}
	_source.grab_focus()
	_source = null


func _dispatch(action: String, payload: Dictionary) -> void:
	_main.handle_ui_action(action, payload)
	if action == "save_slot":
		_refresh()


func _on_window_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _confirmation.visible:
		set_input_as_handled()
		hide()
