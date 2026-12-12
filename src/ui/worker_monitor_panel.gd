extends VBoxContainer

const PanelAssets = preload("res://src/ui/panel_assets.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const TooltipPlacement = preload("res://src/ui/tooltip_placement.gd")
const PORTRAIT_SIZE := Vector2(32, 32)

var _main: Node
var _pages: Array[ScrollContainer] = []
var _worker_list: VBoxContainer
var _suggestion_list: VBoxContainer
var _worker_empty: Label
var _suggestion_empty: Label
var _auto_build: Button
var _worker_rows: Array[HBoxContainer] = []
var _suggestion_rows: Array[HBoxContainer] = []
var _pressed_worker_id := ""
var _press_position: Vector2


func _init(main: Node) -> void:
	_main = main


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	var header := HBoxContainer.new()
	header.name = "Tabs"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header)
	var group := ButtonGroup.new()
	for index in 2:
		var tab := Button.new()
		tab.name = "Workers" if index == 0 else "Todos"
		tab.text = "工人" if index == 0 else "待办"
		tab.button_group = group
		tab.toggle_mode = true
		tab.button_pressed = index == 0
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_apply_monitor_tab_style(tab, index == 0)
		tab.toggled.connect(func(pressed: bool) -> void:
			_apply_monitor_tab_style(tab, pressed)
		)
		tab.pressed.connect(_show_page.bind(index))
		header.add_child(tab)

	_worker_list = _add_page("WorkersPage")
	_worker_empty = _paper_label("暂无工人", TownUiTheme.PAPER_MUTED)
	_worker_list.add_child(_worker_empty)
	_suggestion_list = _add_page("TodosPage")
	_auto_build = Button.new()
	_auto_build.name = "AutoBuild"
	_auto_build.toggle_mode = true
	_auto_build.toggled.connect(_toggle_auto_build)
	TownUiTheme.apply_button_theme(_auto_build)
	_suggestion_list.add_child(_auto_build)
	_suggestion_empty = _paper_label("暂无待办", TownUiTheme.PAPER_MUTED)
	_suggestion_list.add_child(_suggestion_empty)
	_show_page(0)


func _apply_monitor_tab_style(tab: Button, is_selected: bool) -> void:
	TownUiTheme.apply_button_theme(tab, "blue" if is_selected else "wood")


func _add_page(page_name: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = page_name
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_force_pass_scroll_events = false
	TownUiTheme.apply_scroll_theme(scroll)
	add_child(scroll)
	_pages.append(scroll)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 3)
	scroll.add_child(rows)
	return rows


func _show_page(index: int) -> void:
	_pressed_worker_id = ""
	for page_index in _pages.size():
		_pages[page_index].visible = page_index == index


func _on_worker_input(event: InputEvent, row: HBoxContainer) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# 列表定时复用行，拖出时只交接按下瞬间的工号。
		_pressed_worker_id = row.get_meta("worker_id") if event.pressed and not event.is_canceled() else ""
		_press_position = event.global_position
	elif event is InputEventMouseMotion and not _pressed_worker_id.is_empty():
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			_pressed_worker_id = ""
		elif event.global_position.distance_to(_press_position) > _main.DRAG_MOVE_THRESHOLD_PIXELS:
			var worker_id := _pressed_worker_id
			_pressed_worker_id = ""
			_main.begin_monitor_worker_drag(worker_id)


func refresh(automation: Dictionary, workers: Array[Dictionary]) -> void:
	var enabled: bool = automation["auto_build_enabled"]
	_auto_build.set_pressed_no_signal(enabled)
	_auto_build.text = "自动建造 · 开" if enabled else "自动建造 · 关"
	_refresh_workers(workers)
	_refresh_suggestions(automation["suggestions"])


func _refresh_workers(workers: Array[Dictionary]) -> void:
	_worker_empty.visible = workers.is_empty()
	for index in workers.size():
		var data := workers[index]
		if index == _worker_rows.size():
			_worker_rows.append(_add_worker_row())
		var row := _worker_rows[index]
		var display_name: String = data["display_name"]
		var task: String = data["task"]
		if data.get("fixed", false):
			task = "驻厂 · " + task
		row.set_meta("worker_id", data["id"])
		row.show()
		row.get_node("Name").text = display_name
		row.get_node("Task").text = task
		row.set_meta(TooltipPlacement.TEXT_META, "%s · %s\n拖动此行提起工人" % [display_name, task])
		if row.get_meta("avatar_index", -1) != data["avatar_index"]:
			_set_portrait(row, data["avatar_index"])
	for index in range(workers.size(), _worker_rows.size()):
		_worker_rows[index].hide()


func _add_worker_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_force_pass_scroll_events = true
	row.mouse_default_cursor_shape = Control.CURSOR_DRAG
	row.gui_input.connect(_on_worker_input.bind(row))
	row.custom_minimum_size.y = 34.0
	row.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	_worker_list.add_child(row)
	var avatar := TextureRect.new()
	avatar.name = "Portrait"
	avatar.custom_minimum_size = PORTRAIT_SIZE
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(avatar)
	var name_label := _paper_label("")
	name_label.name = "Name"
	name_label.custom_minimum_size.x = 118.0
	row.add_child(name_label)
	var task := _paper_label("", TownUiTheme.PAPER_MUTED)
	task.name = "Task"
	task.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(task)
	return row


func _set_portrait(row: HBoxContainer, avatar_index: int) -> void:
	row.set_meta("avatar_index", avatar_index)
	var portrait := row.get_node("Portrait") as TextureRect
	portrait.texture = PanelAssets.workerPortrait(avatar_index)


func _refresh_suggestions(suggestions: Array) -> void:
	_suggestion_empty.visible = suggestions.is_empty()
	for index in suggestions.size():
		var data: Dictionary = suggestions[index]
		if index == _suggestion_rows.size():
			_suggestion_rows.append(_add_suggestion_row())
		var row := _suggestion_rows[index]
		row.show()
		row.get_node("Details/Title").text = data["title"]
		row.get_node("Details/Reason").text = "%s · %s" % [data["reason"], data["status"]]
		var place := row.get_node("Place") as Button
		place.set_meta("definition_index", data["definition_index"])
		place.disabled = data["status"] == "已有工地"
	for index in range(suggestions.size(), _suggestion_rows.size()):
		_suggestion_rows[index].hide()


func _add_suggestion_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	_suggestion_list.add_child(row)
	var details := VBoxContainer.new()
	details.name = "Details"
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(details)
	var title := _paper_label("")
	title.name = "Title"
	details.add_child(title)
	var reason := _paper_label("", TownUiTheme.PAPER_MUTED)
	reason.name = "Reason"
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(reason)
	var place := Button.new()
	place.name = "Place"
	place.text = "放置"
	place.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TownUiTheme.apply_button_theme(place, "blue")
	place.pressed.connect(func() -> void:
		_main.call("handle_ui_action", "build_suggestion", {"definition_index": place.get_meta("definition_index")})
	)
	row.add_child(place)
	return row


func _toggle_auto_build(enabled: bool) -> void:
	_main.call("handle_ui_action", "toggle_auto_build", {"enabled": enabled})
	var state: Dictionary = _main.call("get_town_automation_state")
	refresh(state, _main.call("get_worker_monitor_rows"))


func _paper_label(value: String, color: Color = TownUiTheme.PAPER_INK) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	TownUiTheme.apply_paper_label(label, TownUiTheme.FONT_BODY, color)
	TownUiTheme.fit_body_text(label, TownUiTheme.FONT_BODY, 20)
	return label
