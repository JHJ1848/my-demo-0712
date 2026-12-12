extends PanelContainer

const TownUiTheme = preload("res://src/ui/ui_theme.gd")

var backdrop := ColorRect.new()
var actions := GridContainer.new()
var _was_paused := false


func _init() -> void:
	name = "ShortcutMenuOverlay"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_meta("ui_layout_editor_locked", true)
	mouse_force_pass_scroll_events = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_theme_stylebox_override("panel", TownUiTheme.surface("parchment", 30, 26))
	hide()

	backdrop.name = "SettingsBackdrop"
	backdrop.process_mode = Node.PROCESS_MODE_ALWAYS
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.045, 0.027, 0.012, 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.mouse_force_pass_scroll_events = false
	backdrop.hide()
	# 绘制在 F10 工具栏之上，打开时再同步鼠标命中顺序。
	backdrop.z_index = 1600
	z_index = backdrop.z_index + 1
	# F10 旧档可能记录了 visible=true。载入布局不能自行开启弹窗。
	visibility_changed.connect(func() -> void:
		if visible and not backdrop.visible:
			hide()
	)

	var layout := VBoxContainer.new()
	layout.name = "Menu"
	layout.add_theme_constant_override("separation", TownUiTheme.GAP_LARGE)
	add_child(layout)
	layout.add_child(TownUiTheme.dialog_heading("游戏设置"))

	actions.name = "Actions"
	actions.columns = 3
	actions.add_theme_constant_override("h_separation", 2 * TownUiTheme.GAP_MEDIUM)
	actions.add_theme_constant_override("v_separation", 2 * TownUiTheme.GAP_MEDIUM)
	layout.add_child(actions)
	for item in [["Shop", "商店"], ["Technology", "科技"], ["Restart", "重新开始"], ["Slots", "存档"], ["GameOptions", "游戏选项"], ["Settings", "关闭"]]:
		var button := Button.new()
		button.name = item[0]
		button.text = item[1]
		button.custom_minimum_size = Vector2(140, 56)
		TownUiTheme.apply_button_theme(button, {&"GameOptions": "blue", &"Restart": "red"}.get(button.name, "wood"))
		button.add_theme_font_size_override("font_size", TownUiTheme.FONT_ICON)
		actions.add_child(button)
	# Tab 与方向键只在六个动作中循环，不转到遮罩下的建造栏。
	var count := actions.get_child_count()
	for index in count:
		var button := actions.get_child(index) as Button
		button.focus_next = button.get_path_to(actions.get_child((index + 1) % count))
		button.focus_previous = button.get_path_to(actions.get_child(index - 1))
		button.focus_neighbor_left = button.focus_previous
		button.focus_neighbor_right = button.focus_next
		button.focus_neighbor_top = button.get_path_to(actions.get_child((index + actions.columns) % count))
		button.focus_neighbor_bottom = button.focus_neighbor_top


## F10 旧布局可恢复右栏位置，弹窗始终按当前视口和物理像素重新居中。
func fit_to_viewport() -> void:
	var view := get_viewport().get_visible_rect()
	var pixel_scale := minf(1.0, get_viewport().get_final_transform().get_scale().x)
	reset_size()
	pivot_offset = size * 0.5
	var fit := (view.size - Vector2.ONE * 2 * TownUiTheme.SAFE_MARGIN / pixel_scale) / size
	scale = Vector2.ONE * minf(1.0 / pixel_scale, minf(fit.x, fit.y))
	position = view.get_center() - pivot_offset


func open() -> void:
	_was_paused = get_tree().paused
	get_tree().paused = true
	backdrop.move_to_front()
	move_to_front()
	backdrop.show()
	fit_to_viewport()
	show()
	actions.get_node("GameOptions").grab_focus(true)


## 内页只替换前景，保持同一层遮罩和暂停状态，关闭后回到来源按钮。
func on_child_visibility(window: Window, source: NodePath) -> void:
	if not backdrop.visible:
		return
	visible = not window.visible
	if visible:
		actions.get_node(source).grab_focus(true)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event is InputEventKey and event.keycode == KEY_F10:
		get_viewport().set_input_as_handled()


func close() -> void:
	hide()
	backdrop.hide()
	get_tree().paused = _was_paused


func _exit_tree() -> void:
	# 读档和重新开始会直接卸载旧 HUD，不经过关闭按钮。
	if backdrop.visible:
		get_tree().paused = _was_paused
