class_name WorkerRecruitmentDialog
extends Control

const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const WorkerNamePool = preload("res://src/economy/worker_name_pool.gd")

signal recruitment_requested(candidate_data: Dictionary)
signal closed

const DIALOG_SIZE := Vector2(460.0, 520.0)
const ROW_HEIGHT := 64.0

var _candidates: Array[Dictionary] = []
var _gold_amount: int = 0
var _current_workers: int = 0
var _max_workers: int = 0

var _info_label: Label
var _filter_option: OptionButton
var _scroll_container: ScrollContainer
var _list_container: VBoxContainer
var _close_button: Button
var _refresh_button: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = DIALOG_SIZE
	size = DIALOG_SIZE
	offset_left = -DIALOG_SIZE.x * 0.5
	offset_top = -DIALOG_SIZE.y * 0.5
	offset_right = DIALOG_SIZE.x * 0.5
	offset_bottom = DIALOG_SIZE.y * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP

	# 暗色半透明背景遮罩
	var mask := ColorRect.new()
	mask.color = Color(0, 0, 0, 0.45)
	mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mask)

	# 主面板背景框
	var backdrop := PanelContainer.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_theme_stylebox_override("panel", TownUiTheme.wood_panel())
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 16)
	backdrop.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", TownUiTheme.GAP_LARGE)
	margin.add_child(content)

	# 标题栏
	var header := HBoxContainer.new()
	content.add_child(header)

	var title_label := Label.new()
	title_label.text = "招聘中心 (工人招聘)"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TownUiTheme.apply_label(title_label, TownUiTheme.FONT_TITLE, TownUiTheme.TEXT_TITLE)
	header.add_child(title_label)

	_refresh_button = Button.new()
	_refresh_button.text = "刷新人选"
	_refresh_button.custom_minimum_size = Vector2(80, 28)
	TownUiTheme.apply_button_theme(_refresh_button)
	_refresh_button.pressed.connect(_on_refresh_pressed)
	header.add_child(_refresh_button)

	_close_button = Button.new()
	_close_button.text = " ✕ "
	_close_button.custom_minimum_size = Vector2(32, 28)
	TownUiTheme.apply_button_theme(_close_button)
	_close_button.pressed.connect(close_dialog)
	header.add_child(_close_button)

	# 状态汇总栏 (工人上限 & 持有金币)
	_info_label = Label.new()
	TownUiTheme.apply_label(_info_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
	content.add_child(_info_label)

	# 筛选控制栏 (下拉框筛选类别)
	var filter_box := HBoxContainer.new()
	filter_box.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	content.add_child(filter_box)

	var filter_label := Label.new()
	filter_label.text = "候选人分类筛选:"
	TownUiTheme.apply_label(filter_label, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_CARD)
	filter_box.add_child(filter_label)

	_filter_option = OptionButton.new()
	_filter_option.custom_minimum_size = Vector2(160, 28)
	TownUiTheme.apply_button_theme(_filter_option)
	_filter_option.add_item("全部候选人", 0)
	_filter_option.add_item("普通工人", 1)
	_filter_option.add_item("特种工匠", 2)
	_filter_option.item_selected.connect(_on_filter_selected)
	filter_box.add_child(_filter_option)

	# 候选人滑动列表
	_scroll_container = ScrollContainer.new()
	_scroll_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll_container.custom_minimum_size = Vector2(0, 300)
	TownUiTheme.apply_scroll_theme(_scroll_container)
	content.add_child(_scroll_container)

	_list_container = VBoxContainer.new()
	_list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_container.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	_scroll_container.add_child(_list_container)


func open_dialog(gold: int, current_workers: int, max_workers: int, used_names: Array = []) -> void:
	_gold_amount = gold
	_current_workers = current_workers
	_max_workers = max_workers
	if _candidates.is_empty():
		_candidates = WorkerNamePool.generate_candidates(5, used_names)
	visible = true
	_update_ui()


func close_dialog() -> void:
	visible = false
	closed.emit()


func update_data(gold: int, current_workers: int, max_workers: int) -> void:
	_gold_amount = gold
	_current_workers = current_workers
	_max_workers = max_workers
	_update_ui()


func _update_ui() -> void:
	# 更新顶部数据
	var status_text := "当前工人: %d / %d  |  持有金币: %d" % [_current_workers, _max_workers, _gold_amount]
	if _current_workers >= _max_workers:
		status_text += " [已达上限]"
	_info_label.text = status_text

	# 清空并重建列表
	for child in _list_container.get_children():
		child.queue_free()

	var selected_idx: int = _filter_option.selected if _filter_option != null else 0
	var filter_category := ""
	if selected_idx == 1:
		filter_category = "普通工人"
	elif selected_idx == 2:
		filter_category = "特种工匠"

	for candidate in _candidates:
		if not filter_category.is_empty() and candidate.get("category", "") != filter_category:
			continue
		var row := _build_candidate_row(candidate)
		_list_container.add_child(row)


func _build_candidate_row(candidate: Dictionary) -> PanelContainer:
	var row_panel := PanelContainer.new()
	row_panel.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	row_panel.add_theme_stylebox_override("panel", TownUiTheme.card_panel())

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 8)
	row_panel.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", TownUiTheme.GAP_LARGE)
	margin.add_child(hbox)

	# 头像图标
	var avatar := TextureRect.new()
	avatar.texture = load("res://assets/processed/ui/components/icon_worker.png") if ResourceLoader.exists("res://assets/processed/ui/components/icon_worker.png") else load("res://assets/ui/processed/icon_resource.png") as Texture2D
	avatar.custom_minimum_size = Vector2(36, 36)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hbox.add_child(avatar)

	# 名字与称号
	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(text_box)

	var name_label := Label.new()
	name_label.text = candidate.get("name", "工人")
	TownUiTheme.apply_label(name_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_TITLE)
	text_box.add_child(name_label)

	var title_label := Label.new()
	title_label.text = candidate.get("title", "普通工人")
	TownUiTheme.apply_label(title_label, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_ACCENT)
	text_box.add_child(title_label)

	# 费用与招聘按钮
	var cost_val: int = int(candidate.get("cost", 50))
	var action_box := HBoxContainer.new()
	action_box.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	hbox.add_child(action_box)

	var cost_label := Label.new()
	cost_label.text = "%d 金币" % cost_val
	TownUiTheme.apply_label(cost_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
	action_box.add_child(cost_label)

	var recruit_btn := Button.new()
	recruit_btn.text = "招聘"
	recruit_btn.custom_minimum_size = Vector2(72, 32)
	TownUiTheme.apply_button_theme(recruit_btn)

	var can_afford: bool = _gold_amount >= cost_val
	var can_add: bool = _current_workers < _max_workers
	recruit_btn.disabled = not (can_afford and can_add)

	if not can_add:
		recruit_btn.tooltip_text = "已达工人上限 (%d/%d)" % [_current_workers, _max_workers]
	elif not can_afford:
		recruit_btn.tooltip_text = "金币不足 (%d/50)" % _gold_amount
	else:
		recruit_btn.tooltip_text = "花费 50 金币招聘 [%s]" % candidate.get("name", "")

	recruit_btn.pressed.connect(func():
		_on_recruit_candidate(candidate)
	)
	action_box.add_child(recruit_btn)

	return row_panel


func _on_recruit_candidate(candidate: Dictionary) -> void:
	recruitment_requested.emit(candidate)
	# 招聘后在候选列表中移除该候选人
	_candidates.erase(candidate)
	_update_ui()


func _on_refresh_pressed() -> void:
	_candidates = WorkerNamePool.generate_candidates(5)
	_update_ui()


func _on_filter_selected(_index: int) -> void:
	_update_ui()
