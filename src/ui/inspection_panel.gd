class_name InspectionPanel
extends Panel

const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const TooltipPlacement = preload("res://src/ui/tooltip_placement.gd")
const PanelAssets = preload("res://src/ui/panel_assets.gd")
const WorksiteSlots = preload("res://src/ui/worksite_slots.gd")

signal action_requested(action: String)
signal production_selected(production_id: String)
signal upgrade_hover_changed(cost: Dictionary)
signal release_worker_requested(worker_id: String)

## 左侧详情面板只投影 main 的只读快照，不回读世界或经济节点。
## 背板保持原生 382×442 像素；排版安全区取自素材清单。

const PANEL_SIZE := Vector2(382.0, 442.0)
const DETAIL_PANEL_ID := "ui.panel-kit-v2.detail"
const ACTION_PANEL_ID := "ui.panel-kit-v2.action"
const TOP_SAFE_HEIGHT := 72.0
const BOTTOM_SAFE_HEIGHT := 156.0
const LEFT_SAFE_MARGIN := 16.0
const DRAWER_HANDLE_WIDTH := 24.0
const SECTION_GAP := 8
const DETAIL_ROW_HEIGHT := 28.0
const DETAIL_NAME_FONT_SIZE := TownUiTheme.FONT_TITLE
const DETAIL_SUMMARY_FONT_SIZE := 16
const DETAIL_ROW_FONT_SIZE := TownUiTheme.FONT_BODY
const DETAIL_BUTTON_FONT_SIZE := TownUiTheme.FONT_BODY
const DETAIL_ICON_SIZE := 20.0
const DETAIL_INK := TownUiTheme.PAPER_INK
const DETAIL_SECONDARY_INK := TownUiTheme.PAPER_MUTED
const BUILDING_SUMMARY_KEYS := ["等级", "工人"]
const RESOURCE_SUMMARY_KEYS := ["资源", "存量", "位置"]
const SUMMARY_ICONS := {
	"等级": "res://assets/ui/processed/button_action_05.png",
	"工人": "res://assets/ui/processed/resource-icon-residents-sm.png",
}
const STATUS_KEYS := ["状态", "每秒消耗", "占地"]
const FACTORY_STATUS_KEYS := ["状态", "厂内原料", "待运成品", "每秒消耗", "占地"]
const TOWN_STOCK_FIELDS := {"wood": "全镇木材", "stone": "全镇石材", "plank": "全镇木板"}
const RESOURCE_NAMES := {
	"gold": "金币", "wood": "木材", "plank": "木板", "coal": "煤炭", "crop": "农作物",
	"food": "食物", "iron_ore": "铁矿", "copper_ore": "铜矿", "iron_ingot": "铁锭",
	"copper_ingot": "铜锭", "water": "水", "stone": "石材",
	"meat": "肉类", "wool": "羊毛", "leather": "皮革", "crafts": "手工品",
}
const MINE_RECIPE_NAMES := {"stone_mining": "石矿", "iron_mining": "铁矿", "coal_mining": "煤矿"}
const TOWN_ACTION_ICONS := {"升级": "upgrade", "移动": "move", "删除": "delete", "remove": "delete", "recruit_worker": "recruit"}
const ACTION_GATHER_TEXTURE := "res://assets/ui/processed/icon-gather.png"
const ACTION_SLOT_COUNT := 3
## 统一存储网格：宽固定 5 格，容量决定总格数并向下换行；每格最多一件物品。
const STORAGE_COLUMNS := 5
const STORAGE_CELL_SIZE := 20.0
const STORAGE_CELL_GAP := 2
const STORAGE_VISIBLE_ROWS := 4
const STORAGE_SECTION_WIDTH := 136.0
const THUMBNAIL_SIZE := 92.0
## 存储空格降低存在感，与已占格形成空/满对比。
const STORAGE_EMPTY_FILL := Color("#3c251440")
const STORAGE_EMPTY_BORDER := Color("#9f6d3233")

var _empty_label: Label
var _content: VBoxContainer
var _details: VBoxContainer
var _name_label: Label
var _category_badge: Label
var _summary_row: HBoxContainer
var _thumbnail_frame: PanelContainer
var _texture_rect: TextureRect
var _portrait_source: Sprite2D
var _worker_position_value: Label
var _worker_cell: Vector2i
var _portrait_region := AtlasTexture.new()
var _rows_box: HBoxContainer
var _worksite_slots: WorksiteSlots
var _staff_hint: Label
var _production_row: HBoxContainer
var _long_rows: VBoxContainer
var _status_frame: PanelContainer
var _storage_frame: PanelContainer
var _storage_box: VBoxContainer
var _storage_title_label: Label
var _storage_scroll: ScrollContainer
var _storage_grid: GridContainer
var _actions_box: VBoxContainer
var _actions_title: Label
var _upgrade_materials: HBoxContainer
var _actions_row: HBoxContainer
var _work_sound_row: HBoxContainer
var _work_sound_label: Label
var _work_sound_btn: Button
var _upgrade_button: Button
var _upgrade_hover_cost: Dictionary = {}
var _upgrade_hover_active := false
var _upgrade_hover_from_pointer := false
var _last_emitted_upgrade_cost: Dictionary = {}

var _toggle_button: Button
var _is_expanded: bool = false
var _drawer_dock_x := LEFT_SAFE_MARGIN
var _drawer_target_x: float
var _drawer_tween: Tween
var _layout_editing := false
var _snapshot: Dictionary = {}
var managed_visibility := false


func _ready() -> void:
	# 工人先更新世界精灵，再同步本次绘制所用的头像。
	process_priority = 1
	# panel_detail 的圆角区域为透明；清除 Panel 默认底色，避免它从透明边缘露出黑框。
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	# 以可用工作区中心作为锚点，固定原生尺寸避开顶部栏和底部建造栏。
	set_anchors_preset(Control.PRESET_CENTER_LEFT)
	offset_left = -PANEL_SIZE.x
	offset_right = 0.0
	offset_top = -PANEL_SIZE.y * 0.5 + (TOP_SAFE_HEIGHT - BOTTOM_SAFE_HEIGHT) * 0.5
	offset_bottom = PANEL_SIZE.y * 0.5 + (TOP_SAFE_HEIGHT - BOTTOM_SAFE_HEIGHT) * 0.5
	custom_minimum_size = PANEL_SIZE
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not managed_visibility:
		get_viewport().size_changed.connect(_refresh_safe_visibility)

	var backdrop := TextureRect.new()
	backdrop.name = "PanelBackdrop"
	backdrop.texture = null
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var frame := TownUiTheme.wood_panel()
	backdrop.draw.connect(func() -> void:
		backdrop.draw_style_box(frame, Rect2(Vector2.ZERO, backdrop.size))
	)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.name = "ContentInsets"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	var insets := PanelAssets.insets(DETAIL_PANEL_ID)
	margin.add_theme_constant_override("margin_left", insets.x)
	margin.add_theme_constant_override("margin_top", insets.y)
	margin.add_theme_constant_override("margin_right", insets.z)
	margin.add_theme_constant_override("margin_bottom", insets.w)
	add_child(margin)
	_content = VBoxContainer.new()
	margin.add_child(_content)

	_empty_label = _make_label("点击地图上的建筑、角色或装饰查看详情", TownUiTheme.FONT_SMALL, DETAIL_SECONDARY_INK, HORIZONTAL_ALIGNMENT_CENTER)
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_content.add_child(_empty_label)

	_details = VBoxContainer.new()
	_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# 给多行库存留出高度，放大正文后四种五位数原料仍能同时看到。
	_details.add_theme_constant_override("separation", TownUiTheme.GAP_SMALL)
	_content.add_child(_details)
	# 标题行：名称独占左侧，类别做成右上角小徽章，建立"大字=名称、小标签=类别"层级。
	var title_row := HBoxContainer.new()
	title_row.name = "TitleRow"
	title_row.custom_minimum_size.y = 30.0
	title_row.add_theme_constant_override("separation", 6)
	_details.add_child(title_row)
	_name_label = _make_label("", DETAIL_NAME_FONT_SIZE, DETAIL_INK)
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	title_row.add_child(_name_label)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", _badge_style())
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(badge)
	var badge_margin := MarginContainer.new()
	badge_margin.add_theme_constant_override("margin_left", 6)
	badge_margin.add_theme_constant_override("margin_top", 2)
	badge_margin.add_theme_constant_override("margin_right", 6)
	badge_margin.add_theme_constant_override("margin_bottom", 2)
	badge_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(badge_margin)
	_category_badge = _make_label("", TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_CARD, HORIZONTAL_ALIGNMENT_CENTER)
	badge_margin.add_child(_category_badge)

	_summary_row = HBoxContainer.new()
	_summary_row.name = "SummaryRow"
	_summary_row.add_theme_constant_override("separation", SECTION_GAP)
	_details.add_child(_summary_row)
	_thumbnail_frame = PanelContainer.new()
	_thumbnail_frame.custom_minimum_size = Vector2(THUMBNAIL_SIZE, THUMBNAIL_SIZE)
	_thumbnail_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_thumbnail_frame.add_theme_stylebox_override("panel", _frame_style())
	_summary_row.add_child(_thumbnail_frame)
	var image_margin := MarginContainer.new()
	image_margin.add_theme_constant_override("margin_left", 4)
	image_margin.add_theme_constant_override("margin_top", 4)
	image_margin.add_theme_constant_override("margin_right", 4)
	image_margin.add_theme_constant_override("margin_bottom", 4)
	_thumbnail_frame.add_child(image_margin)
	_texture_rect = TextureRect.new()
	_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image_margin.add_child(_texture_rect)

	# 在缩略图右侧的 230×92 摘要区容纳四个岗位，不挤占配方与库存区。
	var summary := VBoxContainer.new()
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	summary.add_theme_constant_override("separation", 2)
	_summary_row.add_child(summary)
	_rows_box = HBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", SECTION_GAP)
	summary.add_child(_rows_box)
	_worksite_slots = WorksiteSlots.new()
	_worksite_slots.release_requested.connect(release_worker_requested.emit)
	summary.add_child(_worksite_slots)
	_staff_hint = _make_label("拖入驻厂 · 双击建筑呼叫空闲兼职", TownUiTheme.FONT_SMALL, DETAIL_SECONDARY_INK)
	summary.add_child(_staff_hint)

	_production_row = HBoxContainer.new()
	_production_row.name = "ProductionRow"
	_production_row.custom_minimum_size.y = 26.0
	_details.add_child(_production_row)
	# 状态与库存各有固定栏位，内容增减时不移动操作区。
	var lower_row := HBoxContainer.new()
	lower_row.name = "StatusAndStorage"
	lower_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lower_row.add_theme_constant_override("separation", SECTION_GAP)
	_details.add_child(lower_row)
	_status_frame = _make_paper_section("StatusSection")
	_status_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lower_row.add_child(_status_frame)
	_long_rows = VBoxContainer.new()
	_long_rows.name = "StatusRows"
	_long_rows.add_theme_constant_override("separation", 3)
	# 市场可能同时存放许多货种，超出固定状态区时只纵向浏览。
	var status_scroll := ScrollContainer.new()
	status_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_status_frame.add_child(status_scroll)
	_long_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_scroll.add_child(_long_rows)
	_storage_frame = _make_paper_section("StorageSection")
	_storage_frame.custom_minimum_size.x = STORAGE_SECTION_WIDTH
	lower_row.add_child(_storage_frame)
	_storage_box = VBoxContainer.new()
	_storage_box.add_theme_constant_override("separation", 2)
	_storage_frame.add_child(_storage_box)

	# 工作音效紧凑行：挂在 _details 内、_actions_box 之前，默认隐藏
	_work_sound_row = HBoxContainer.new()
	_work_sound_row.name = "WorkSoundRow"
	_work_sound_row.custom_minimum_size.y = 24.0
	_work_sound_row.add_theme_constant_override("separation", SECTION_GAP)
	_work_sound_row.visible = false
	_details.add_child(_work_sound_row)

	_work_sound_label = _make_label("", DETAIL_ROW_FONT_SIZE, DETAIL_INK)
	_work_sound_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_work_sound_label.clip_text = true
	_work_sound_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_work_sound_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_work_sound_row.add_child(_work_sound_label)

	_work_sound_btn = Button.new()
	_work_sound_btn.name = "WorkSoundPreviewButton"
	_work_sound_btn.text = "试听"
	_work_sound_btn.custom_minimum_size = Vector2(50.0, 24.0)
	_work_sound_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_work_sound_btn.focus_mode = Control.FOCUS_ALL
	TownUiTheme.apply_button_theme(_work_sound_btn, "wood")
	_work_sound_btn.add_theme_font_size_override("font_size", 12)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := _work_sound_btn.get_theme_stylebox(state)
		if sb:
			sb.set_content_margin_all(2)
	_bind_custom_tooltip(_work_sound_btn, "试听建筑工作音效")
	_work_sound_btn.pressed.connect(func() -> void:
		if not _work_sound_btn.disabled:
			action_requested.emit("preview_sound")
	)
	_work_sound_row.add_child(_work_sound_btn)

	_actions_box = VBoxContainer.new()
	_actions_box.name = "ActionsSection"
	_actions_box.custom_minimum_size.y = 56.0
	_actions_box.add_theme_constant_override("separation", TownUiTheme.GAP_SMALL)
	_details.add_child(_actions_box)

	var action_info := HBoxContainer.new()
	action_info.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	_actions_box.add_child(action_info)
	_actions_title = _make_label("操作", TownUiTheme.FONT_SMALL, DETAIL_SECONDARY_INK)
	action_info.add_child(_actions_title)
	_upgrade_materials = HBoxContainer.new()
	_upgrade_materials.name = "UpgradeMaterials"
	_upgrade_materials.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	action_info.add_child(_upgrade_materials)

	_actions_row = HBoxContainer.new()
	_actions_row.name = "ActionsRow"
	_actions_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_actions_row.add_theme_constant_override("separation", SECTION_GAP)
	_actions_box.add_child(_actions_row)

	# 右侧抽屉收放拉手按钮
	_toggle_button = Button.new()
	_toggle_button.name = "DrawerToggle"
	_toggle_button.text = "▶"
	_bind_custom_tooltip(_toggle_button, "收起/展开 详情面板")
	_toggle_button.custom_minimum_size = Vector2(DRAWER_HANDLE_WIDTH, 50.0)
	_toggle_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_toggle_button.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_toggle_button.offset_left = 0.0
	_toggle_button.offset_top = -30.0
	_toggle_button.offset_right = DRAWER_HANDLE_WIDTH
	_toggle_button.offset_bottom = 30.0
	_apply_toggle_style(_toggle_button)
	_toggle_button.pressed.connect(_toggle_drawer)
	add_child(_toggle_button)

	if not managed_visibility:
		_refresh_safe_visibility()
	_drawer_target_x = get_global_rect().position.x
	clear_inspection()


func _bind_custom_tooltip(control: Control, text: String) -> void:
	control.set_meta(TooltipPlacement.TEXT_META, text)

func _apply_toggle_style(btn: Button) -> void:
	TownUiTheme.apply_button_theme(btn)
	btn.add_theme_font_size_override("font_size", 12)
	for state in ["normal", "hover", "pressed", "disabled"]:
		btn.get_theme_stylebox(state).set_content_margin_all(2)


func _toggle_drawer() -> void:
	set_expanded(not _is_expanded, true)


## HUD 设置缩放和中心轴后登记可见左缘，再注册 F10 布局。
func set_drawer_dock_x(expanded_x: float) -> void:
	_drawer_dock_x = expanded_x
	_drawer_target_x = get_global_rect().position.x
	set_expanded(true, false)


func is_expanded() -> bool:
	return _is_expanded


## 保存停靠点，避免把收起动画中的负坐标写进 F10 布局。
func layout_position() -> Vector2:
	if _layout_editing or (_is_expanded and not (_drawer_tween and _drawer_tween.is_running())):
		return global_position
	return global_position + Vector2(_drawer_dock_x - get_global_rect().position.x, 0)


func set_expanded(expand: bool, animate: bool = true) -> void:
	_is_expanded = expand
	_toggle_button.text = "◀" if expand else "▶"
	if not expand:
		_set_upgrade_hover_active(false)
	if not _layout_editing:
		_position_drawer(expand, animate)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_set_upgrade_hover_active(false)


func set_layout_editing(editing: bool) -> void:
	if _layout_editing == editing:
		return
	_layout_editing = editing
	# F10 edits the docked rectangle. Keep the player's fold preference for gameplay.
	_position_drawer(editing or _is_expanded, false)


func set_compact_hidden(hidden: bool) -> void:
	visible = not hidden
	if not _layout_editing:
		# The editor clamps registered roots on resize. That temporary X is not a dock edit.
		_position_drawer(_is_expanded, false, false)


func _position_drawer(expand: bool, animate: bool, track_external_dock: bool = true) -> void:
	var rect := get_global_rect()
	var moving := _drawer_tween != null and _drawer_tween.is_running()
	if track_external_dock and not moving and not is_equal_approx(rect.position.x, _drawer_target_x):
		# F10 在抽屉动画之外移动根控件时，新的可见左缘就是展开位置。
		_drawer_dock_x = rect.position.x

	# 纸板整个滑出可视区，只有挂在右缘外的拉手留在屏幕内。
	var next_x := _drawer_dock_x if expand else get_viewport_rect().position.x - rect.size.x
	if moving:
		if animate and is_equal_approx(next_x, _drawer_target_x):
			return
		_drawer_tween.kill()
	_drawer_target_x = next_x
	# 只移动画布 X 轴，保留 HUD 的纵向位置、缩放和中心轴。
	var target_x := global_position.x + _drawer_target_x - rect.position.x
	if animate and is_visible_in_tree() and not is_equal_approx(target_x, global_position.x):
		_drawer_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_drawer_tween.tween_property(self, "global_position:x", target_x, 0.22)
	else:
		global_position.x = target_x


## 按字段将快照投影到摘要、状态、库存和操作区。
func show_inspection(snapshot: Dictionary, reveal: bool = true) -> void:
	if reveal:
		set_expanded(true)
	if not reveal and snapshot == _snapshot:
		return
	var production_options: Array = snapshot.get("production_options", [])
	var selected_id := str(snapshot.get("selected_production_id", ""))
	var is_mine := MINE_RECIPE_NAMES.has(selected_id)
	# 产出库存会持续刷新，配方未变时保留矿种控件及已展开的菜单。
	var keep_mine_selector: bool = is_mine \
			and snapshot.get("id") == _snapshot.get("id") \
			and selected_id == _snapshot.get("selected_production_id") \
			and production_options == _snapshot.get("production_options")
	_snapshot = snapshot.duplicate(true)
	_empty_label.visible = false
	_details.visible = true
	_name_label.text = str(snapshot.get("name", "—"))
	_bind_custom_tooltip(_name_label, _name_label.text)
	_category_badge.text = str(snapshot.get("category", "—"))
	_portrait_source = snapshot.get("portrait_source")
	_worker_position_value = null
	set_process(is_instance_valid(_portrait_source))
	_texture_rect.flip_h = snapshot.get("flip_h", false)
	_texture_rect.flip_v = false
	_texture_rect.texture = snapshot.get("texture", null)
	if is_instance_valid(_portrait_source):
		_sync_portrait()
	_thumbnail_frame.self_modulate = Color.WHITE if _texture_rect.texture != null else Color.TRANSPARENT
	_clear_section(_rows_box)
	_clear_section(_long_rows)
	if not keep_mine_selector:
		_clear_section(_production_row)
	# 先记录悬停状态再清空动作区，防止旧按钮脱离树时的 mouse_exited 误清高亮。
	var was_hovering_upgrade := _upgrade_hover_active
	_upgrade_button = null
	_upgrade_hover_cost = {}
	_clear_section(_actions_row)
	_clear_section(_upgrade_materials)
	var fields := {}
	for row: Array in snapshot["rows"]:
		var key := str(row[0])
		match key:
			"运行状态": key = "状态"
			"存储": key = "存量"
		fields[key] = str(row[1])
	if snapshot.get("upgrade_pending", false):
		# 送达进度集中在升级材料行，完整缺料清单仍可从按钮悬停查看。
		fields["状态"] = "等待升级材料送达"

	var summary_keys := ["位置"]
	match _category_badge.text:
		"建筑", "建造中": summary_keys = BUILDING_SUMMARY_KEYS
		"资源点": summary_keys = RESOURCE_SUMMARY_KEYS
	for column_index in 2:
		var column := _make_row_column()
		_rows_box.add_child(column)
		for index in range(column_index, summary_keys.size(), 2):
			_add_field_slot(column, summary_keys[index], fields, DETAIL_SUMMARY_FONT_SIZE)
	_worksite_slots.refresh(snapshot.get("worker_capacity", 0), snapshot.get("worker_slots", []))
	_staff_hint.visible = _worksite_slots.visible

	var inputs: Dictionary = snapshot.get("upkeep_per_second", {})
	var outputs: Dictionary = snapshot.get("output_per_second", {})
	if _category_badge.text == "建造中":
		_add_field_slot(_production_row, "建造消耗", fields, DETAIL_ROW_FONT_SIZE)
	elif fields.has("全镇木板"):
		_production_row.add_child(_make_town_stock_row(fields))
	elif production_options.size() > 1:
		if not keep_mine_selector:
			if is_mine:
				_production_row.add_child(_make_label("开采矿种", DETAIL_ROW_FONT_SIZE, DETAIL_SECONDARY_INK))
			_production_row.add_child(_make_production_selector(production_options, selected_id, is_mine))
	elif snapshot.get("building_type") == "market":
		# 成交记录与交易条件使用整行，避免货仓挤掉成交金额。
		var trade := VBoxContainer.new()
		trade.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		trade.add_theme_constant_override("separation", 0)
		var rule := _make_label("出售余货 · 最多 %d 件/秒" % snapshot.level, TownUiTheme.FONT_SMALL, DETAIL_INK)
		rule.mouse_filter = Control.MOUSE_FILTER_PASS
		_bind_custom_tooltip(rule, fields["交易规则"])
		trade.add_child(rule)
		var sale: Dictionary = snapshot.get("last_sale", {})
		if sale.is_empty():
			var last := _make_label(fields.get("最近成交", "尚未成交"), DETAIL_ROW_FONT_SIZE, DETAIL_SECONDARY_INK)
			last.name = "Field_最近成交"
			trade.add_child(last)
		else:
			var deal := _make_recipe(sale.goods, {"gold": sale.gold}, "最近成交")
			deal.name = "Field_最近成交"
			trade.add_child(deal)
		_production_row.add_child(trade)
		fields.erase("每秒消耗")
	elif not outputs.is_empty():
		_production_row.add_child(_make_recipe(inputs, outputs))
		fields.erase("每秒消耗")
	else:
		_add_field_slot(_production_row, "每秒产出", fields, DETAIL_ROW_FONT_SIZE)

	# 资源点在未标记时也保留状态槽，避免新增一行推移库存和操作。
	var has_status := false
	var has_factory_stock := fields.has("厂内原料")
	var status_keys: Array = FACTORY_STATUS_KEYS if has_factory_stock else STATUS_KEYS
	for key: String in status_keys:
		if has_factory_stock and not fields.has(key):
			continue
		var height := DETAIL_ICON_SIZE if has_factory_stock else DETAIL_ROW_HEIGHT
		has_status = _add_field_slot(_long_rows, key, fields, DETAIL_ROW_FONT_SIZE, height) or has_status
	_status_frame.self_modulate = Color.WHITE if has_status else Color.TRANSPARENT
	_update_storage(snapshot.get("storage", {}), "独立货仓" if has_factory_stock else "存储")

	var actions: Array = snapshot.get("actions", [])
	_actions_title.text = "操作"
	_actions_title.add_theme_color_override("font_color", DETAIL_SECONDARY_INK)
	for action_info: Dictionary in actions:
		var button := _make_action_button(action_info)
		if action_info.get("action") == "升级":
			_show_upgrade(snapshot, button)
		_actions_row.add_child(button)
	# 空槽只参与排版，保证单个采集或删除按钮仍然占一格。
	for slot_index in range(actions.size(), ACTION_SLOT_COUNT):
		var slot := Control.new()
		slot.name = "EmptySlot%d" % slot_index
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.custom_minimum_size = PanelAssets.size(ACTION_PANEL_ID)
		_actions_row.add_child(slot)
	_actions_title.get_parent().visible = not actions.is_empty()
	_actions_row.visible = not actions.is_empty()

	# 建筑工作音效行展示控制：显示时收紧区块间距，避免高密度建筑在 382×442 安全区内溢出底边。
	var work_sound := str(snapshot.get("work_sound_label", "")).strip_edges()
	var has_work_sound := not work_sound.is_empty()
	_work_sound_row.visible = has_work_sound
	_details.add_theme_constant_override("separation", 2 if has_work_sound else TownUiTheme.GAP_SMALL)
	if has_work_sound:
		var sound_text := "工作音效：%s" % work_sound
		_work_sound_label.text = sound_text
		_bind_custom_tooltip(_work_sound_label, sound_text)
	else:
		_work_sound_label.text = ""
		_bind_custom_tooltip(_work_sound_label, "")

	# 刷新重建动作按钮后无缝保活升级悬停高亮，无升级成本时立即清零。
	if _upgrade_button == null or _upgrade_hover_cost.is_empty():
		_set_upgrade_hover_active(false)
	else:
		if was_hovering_upgrade:
			_emit_upgrade_hover(_upgrade_hover_cost)
		call_deferred("_sync_upgrade_hover_state")


## 费用直接读当前等级的材料清单，运输中仍显示本次用料；绑定悬停高亮（禁用态同样可查看缺料）。
func _show_upgrade(snapshot: Dictionary, button: Button) -> void:
	var level := int(snapshot.get("level", 1))
	if snapshot.has("max_level") and level >= int(snapshot["max_level"]):
		button.text = "已满级"
		button.disabled = true
		_actions_title.text = "当前 %d 级" % level
		_bind_custom_tooltip(button, "已达到建筑最高等级")
	elif not snapshot.get("upgrade_cost", {}).is_empty():
		var upgrade_pending := bool(snapshot.get("upgrade_pending", false))
		_actions_title.text = "%d → %d 级" % [level, level + 1]
		if upgrade_pending:
			button.text = "配送中"
			button.disabled = true
		elif button.disabled:
			button.text = "未解锁"
			if int(snapshot.get("upgrade_unlock_level", 0)) > 0:
				_actions_title.text += " · 小镇 %d 级解锁" % snapshot.upgrade_unlock_level
			_actions_title.add_theme_color_override("font_color", TownUiTheme.PAPER_LOSS)
		var delivered: Dictionary = snapshot.get("materials", {})
		var hover_cost: Dictionary = snapshot["upgrade_cost"]
		if upgrade_pending:
			hover_cost = snapshot.get("upgrade_remaining", {})
		for key: String in snapshot["upgrade_cost"]:
			var need := int(snapshot["upgrade_cost"][key])
			var paid := int(delivered.get(key, 0)) if upgrade_pending else 0
			var amount := "%d/%d" % [paid, need] if upgrade_pending else str(need)
			var pair := _make_resource_amount(key, amount, TownUiTheme.FONT_SMALL)
			pair.add_theme_constant_override("separation", 2)
			_upgrade_materials.add_child(pair)
			if upgrade_pending:
				if not snapshot.has("upgrade_remaining") and paid < need:
					hover_cost[key] = need - paid
				var ink := TownUiTheme.PAPER_LOSS if paid < need else TownUiTheme.PAPER_GAIN
				pair.get_child(-1).add_theme_color_override("font_color", ink)
				_bind_custom_tooltip(pair, "%s · 已送达 %d，还需 %d" % [RESOURCE_NAMES[key], paid, maxi(need - paid, 0)])
		if not hover_cost.is_empty():
			_upgrade_button = button
			_upgrade_hover_cost = hover_cost
			button.mouse_entered.connect(_on_upgrade_button_mouse_entered.bind(button))
			button.mouse_exited.connect(_on_upgrade_button_mouse_exited.bind(button))


func _on_upgrade_button_mouse_entered(button: Button) -> void:
	if button != _upgrade_button or _upgrade_hover_cost.is_empty():
		return
	_upgrade_hover_from_pointer = is_visible_in_tree() and button.get_global_rect().has_point(button.get_viewport().get_mouse_position())
	_set_upgrade_hover_active(true)


func _on_upgrade_button_mouse_exited(button: Button) -> void:
	if button != _upgrade_button:
		return
	_set_upgrade_hover_active(false)


## 按钮重建后延迟复核指针位置，避免高频快照刷新导致悬停高亮闪烁。
func _sync_upgrade_hover_state() -> void:
	if not is_visible_in_tree() or not _is_expanded or _upgrade_button == null or not is_instance_valid(_upgrade_button) or _upgrade_hover_cost.is_empty():
		_set_upgrade_hover_active(false)
		return
	var pointer_inside := _upgrade_button.get_global_rect().has_point(_upgrade_button.get_viewport().get_mouse_position())
	if pointer_inside:
		_upgrade_hover_from_pointer = true
		_set_upgrade_hover_active(true)
	elif _upgrade_hover_from_pointer:
		_set_upgrade_hover_active(false)
	elif _upgrade_hover_active:
		_emit_upgrade_hover(_upgrade_hover_cost)


func _set_upgrade_hover_active(active: bool) -> void:
	var next_active := active and not _upgrade_hover_cost.is_empty()
	_upgrade_hover_active = next_active
	if not next_active:
		_upgrade_hover_from_pointer = false
	_emit_upgrade_hover(_upgrade_hover_cost if next_active else {})


func _emit_upgrade_hover(cost: Dictionary) -> void:
	if cost == _last_emitted_upgrade_cost:
		return
	_last_emitted_upgrade_cost = cost.duplicate()
	upgrade_hover_changed.emit(_last_emitted_upgrade_cost.duplicate())


func _make_recipe(inputs: Dictionary, outputs: Dictionary, title := "") -> HFlowContainer:
	if title.is_empty():
		title = "每秒产出" if inputs.is_empty() else "每秒配方"
	var recipe := _make_goods_flow(title)
	for resource: String in inputs:
		recipe.add_child(_make_resource_amount(resource, str(inputs[resource])))
	if not inputs.is_empty():
		recipe.add_child(_make_label("→", DETAIL_ROW_FONT_SIZE, DETAIL_SECONDARY_INK))
	for resource: String in outputs:
		recipe.add_child(_make_resource_amount(resource, str(outputs[resource])))
	return recipe


func _clear_section(section: Container) -> void:
	for child in section.get_children():
		# 信号回调可能同步刷新详情，节点延迟释放，排版立即移除旧控件。
		section.remove_child(child)
		child.queue_free()


## 头像逐帧跟随选中精灵的绘制数据；原地更新的 AtlasTexture 可直接共享。
func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if is_instance_valid(_portrait_source):
		_sync_portrait()
		if _worker_position_value:
			_sync_worker_position()
	else:
		clear_inspection()


## 只在抵达新格时改原标签、提示和快照，保留工人详情中的货格与头像。
func _sync_worker_position() -> void:
	var cell: Vector2i = _snapshot["read_worker_cell"].call()
	if cell == _worker_cell:
		return
	_worker_cell = cell
	var value := "%d, %d" % [cell.x, cell.y]
	_worker_position_value.text = value
	_bind_custom_tooltip(_worker_position_value.get_parent(), "位置 · " + value)
	for row: Array in _snapshot["rows"]:
		if row[0] == "位置":
			row[1] = value
			break


func _sync_portrait() -> void:
	var source := _portrait_source
	var texture := source.texture
	if texture != null and (source.hframes > 1 or source.vframes > 1 or source.region_enabled):
		var region := source.region_rect if source.region_enabled else Rect2(Vector2.ZERO, texture.get_size())
		var size := region.size / Vector2(source.hframes, source.vframes)
		var frame := Rect2(region.position + Vector2(source.frame_coords) * size, size)
		if _portrait_region.atlas != texture:
			_portrait_region.atlas = texture
		if _portrait_region.region != frame:
			_portrait_region.region = frame
		texture = _portrait_region
	_texture_rect.texture = texture
	_texture_rect.flip_h = source.flip_h
	_texture_rect.flip_v = source.flip_v


func clear_inspection() -> void:
	_portrait_source = null
	_worker_position_value = null
	set_process(false)
	_snapshot.clear()
	_empty_label.visible = true
	_details.visible = false
	_texture_rect.texture = null
	_work_sound_row.visible = false
	_work_sound_label.text = ""
	_bind_custom_tooltip(_work_sound_label, "")
	_details.add_theme_constant_override("separation", TownUiTheme.GAP_SMALL)
	_upgrade_button = null
	_upgrade_hover_cost = {}
	_set_upgrade_hover_active(false)
	set_expanded(false, true)



func _refresh_safe_visibility() -> void:
	# 当纵向安全区无法容纳原生素材时隐藏，而不是缩放或让它越过底栏。
	visible = get_viewport_rect().size.y >= TOP_SAFE_HEIGHT + BOTTOM_SAFE_HEIGHT + PANEL_SIZE.y


func _make_label(text_value: String, size_value: int, color: Color, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = text_value
	TownUiTheme.apply_paper_label(label, size_value, color, alignment)
	if size_value <= DETAIL_ROW_FONT_SIZE:
		TownUiTheme.fit_body_text(label, size_value, size_value + 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_row_column() -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", TownUiTheme.GAP_SMALL)
	return column


func _add_field_slot(parent: Container, key: String, fields: Dictionary, font_size: int, height := DETAIL_ROW_HEIGHT) -> bool:
	var value: String = fields.get(key, "")
	var slot := Control.new() if value.is_empty() else _make_detail_row(key, value, font_size)
	if value.is_empty():
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.name = "Field_%s" % key
	slot.custom_minimum_size.y = height
	parent.add_child(slot)
	return not value.is_empty()


func _make_production_selector(options: Array, selected_id: String, is_mine: bool) -> OptionButton:
	var selector := OptionButton.new()
	selector.name = "ProductionSelector"
	selector.custom_minimum_size.y = DETAIL_ROW_HEIGHT
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector.fit_to_longest_item = false
	selector.clip_text = true
	selector.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	TownUiTheme.apply_button_theme(selector, "blue")
	var tooltip_title := "开采矿种" if is_mine else "选择生产对象"
	if is_mine:
		selector.add_theme_constant_override("icon_max_width", int(DETAIL_ICON_SIZE))
		var popup := selector.get_popup()
		popup.add_theme_constant_override("icon_max_width", int(DETAIL_ICON_SIZE))
	for option: Dictionary in options:
		var amounts: Dictionary = option.get("output_per_second", {})
		var option_name := str(option.get("name", "生产"))
		var option_id := str(option["id"])
		if is_mine:
			var resource := str(amounts.keys()[0])
			var icon := PanelAssets.resourceIcon(resource)
			selector.add_icon_item(icon, "%s · %s/s" % [MINE_RECIPE_NAMES[option_id], amounts[resource]])
		else:
			var output := _format_output(amounts)
			selector.add_item(option_name if output.is_empty() else "%s · %s" % [option_name, output])
		selector.set_item_metadata(selector.item_count - 1, option_id)
		if option_id == selected_id:
			selector.select(selector.item_count - 1)
	_bind_custom_tooltip(selector, "%s · %s" % [tooltip_title, selector.get_item_text(selector.selected)])
	selector.item_selected.connect(func(index: int) -> void:
		_bind_custom_tooltip(selector, "%s · %s" % [tooltip_title, selector.get_item_text(index)])
		production_selected.emit(str(selector.get_item_metadata(index)))
	)
	return selector


func _format_output(amounts: Dictionary) -> String:
	var labels: Array[String] = []
	for resource in amounts:
		var res_name = RESOURCE_NAMES.get(resource, resource)
		labels.append("%s %s/s" % [res_name, str(amounts[resource])])
	return " · ".join(labels)


func _make_town_stock_row(fields: Dictionary) -> HBoxContainer:
	var row := _make_amount_row("全镇库存")
	for resource: String in TOWN_STOCK_FIELDS:
		row.add_child(_make_resource_amount(resource, fields[TOWN_STOCK_FIELDS[resource]]))
	return row


func _make_amount_row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = title
	row.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	row.add_child(_make_label(title, DETAIL_ROW_FONT_SIZE, DETAIL_SECONDARY_INK))
	return row


func _make_resource_amount(resource: String, amount: String, font_size := DETAIL_ROW_FONT_SIZE) -> HBoxContainer:
	var pair := HBoxContainer.new()
	pair.name = resource
	pair.mouse_filter = Control.MOUSE_FILTER_PASS
	var resource_name: String = RESOURCE_NAMES[resource]
	_bind_custom_tooltip(pair, "%s %s" % [resource_name, amount])
	var texture := PanelAssets.resourceIcon(resource)
	if texture == null:
		pair.add_child(_make_label(resource_name, TownUiTheme.FONT_SMALL, DETAIL_SECONDARY_INK))
	else:
		var icon := TextureRect.new()
		icon.texture = texture
		icon.custom_minimum_size = Vector2(DETAIL_ICON_SIZE, DETAIL_ICON_SIZE)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_child(icon)
	pair.add_child(_make_label(amount, font_size, DETAIL_INK))
	return pair


func _make_detail_row(key: String, value: String, font_size: int) -> Container:
	if key in ["厂内原料", "待运成品"]:
		return _make_factory_stock(key, value)
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	_bind_custom_tooltip(row, "%s · %s" % [key, value])
	if SUMMARY_ICONS.has(key):
		var icon := TextureRect.new()
		icon.texture = load(SUMMARY_ICONS[key]) as Texture2D
		icon.custom_minimum_size = Vector2(DETAIL_ICON_SIZE, DETAIL_ICON_SIZE)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
	else:
		row.add_child(_make_label(_compact_key(key), TownUiTheme.FONT_BODY, DETAIL_SECONDARY_INK))

	# 经济快照可能含多种资源，整串保留，溢出时由悬浮提示补全；羊皮纸浅底停产预警使用深铁锈红（PAPER_LOSS）保证高对比度。
	var is_alert := key == "状态" and ("独立货仓空间不足" in value or "仓库空间不足" in value or "缺少独立仓库" in value or "已停产" in value)
	var value_color := TownUiTheme.PAPER_LOSS if is_alert else DETAIL_INK
	var value_label := _make_label(value, font_size, value_color)
	if key == "位置" and _snapshot.has("read_worker_cell"):
		_worker_position_value = value_label
		_worker_cell = _snapshot["read_worker_cell"].call()
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	value_label.clip_text = true
	row.add_child(value_label)
	return row


## 标签和每组图标、数量各占一个换行单元，下一行可以利用整列宽度。
func _make_goods_flow(title: String) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("h_separation", 4)
	row.add_theme_constant_override("v_separation", 1)
	row.add_child(_make_label(title, DETAIL_ROW_FONT_SIZE, DETAIL_SECONDARY_INK))
	return row


func _make_factory_stock(key: String, value: String) -> HFlowContainer:
	var amounts := _make_goods_flow(key)
	var factory_stock: Dictionary = _snapshot.get("factory_stock", {})
	if factory_stock.has(key):
		var inventory: Dictionary = factory_stock[key]
		if inventory.is_empty():
			amounts.add_child(_make_label(value, DETAIL_ROW_FONT_SIZE, DETAIL_INK))
		for resource: String in inventory:
			_add_factory_stock_amount(amounts, resource, str(inventory[resource]))
		return amounts

	# 旧快照只提供 rows，继续按原样显示其中的图标、数量和文本。
	_bind_custom_tooltip(amounts, "%s · %s" % [key, value])
	for item in value.split("、"):
		var resource = RESOURCE_NAMES.find_key(item.get_slice(" ", 0))
		if resource == null:
			amounts.add_child(_make_label(item, DETAIL_ROW_FONT_SIZE, DETAIL_INK))
		else:
			_add_factory_stock_amount(amounts, resource, item.get_slice(" ", 1))
	return amounts


func _add_factory_stock_amount(row: HFlowContainer, resource: String, amount: String) -> void:
	var pair := _make_resource_amount(resource, amount, TownUiTheme.FONT_SMALL)
	pair.add_theme_constant_override("separation", 2)
	row.add_child(pair)


## 统一存储网格：采用节点池复用，杜绝频繁清空与重建 200 个槽位节点引发的性能卡顿。
func _update_storage(storage: Dictionary, title: String = "存储") -> void:
	var capacity := int(storage.get("capacity", 0))
	_storage_box.visible = capacity > 0
	_storage_frame.self_modulate = Color.WHITE if _storage_box.visible else Color.TRANSPARENT
	if not _storage_box.visible:
		return
	var items: Array = storage.get("items", [])

	# 初始化或懒加载基础容器结构
	if _storage_title_label == null:
		_storage_title_label = _make_label("", DETAIL_SUMMARY_FONT_SIZE, DETAIL_INK, HORIZONTAL_ALIGNMENT_CENTER)
		_storage_box.add_child(_storage_title_label)
	_storage_title_label.text = "%s %d/%d" % [title, items.size(), capacity]

	if _storage_scroll == null:
		_storage_scroll = ScrollContainer.new()
		_storage_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_storage_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
		_storage_scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_storage_scroll.mouse_force_pass_scroll_events = false
		TownUiTheme.apply_scroll_theme(_storage_scroll)
		_storage_grid = GridContainer.new()
		_storage_grid.name = "StorageGrid"
		_storage_grid.columns = STORAGE_COLUMNS
		_storage_grid.add_theme_constant_override("h_separation", STORAGE_CELL_GAP)
		_storage_grid.add_theme_constant_override("v_separation", STORAGE_CELL_GAP)
		_storage_scroll.add_child(_storage_grid)
		_storage_box.add_child(_storage_scroll)

	var row_count := ceili(capacity / float(STORAGE_COLUMNS))
	var visible_rows := mini(row_count, STORAGE_VISIBLE_ROWS)
	_storage_scroll.custom_minimum_size = Vector2(
		STORAGE_COLUMNS * STORAGE_CELL_SIZE + (STORAGE_COLUMNS - 1) * STORAGE_CELL_GAP + _storage_scroll.get_v_scroll_bar().get_combined_minimum_size().x,
		visible_rows * STORAGE_CELL_SIZE + (visible_rows - 1) * STORAGE_CELL_GAP)

	# 节点池复用逻辑：按需增补，多余隐藏，已有 cell 就地更新状态
	var current_cells: Array[Node] = _storage_grid.get_children()
	var current_count: int = current_cells.size()
	if current_count < capacity:
		for slot_index in range(current_count, capacity):
			var new_cell := _make_storage_cell()
			_storage_grid.add_child(new_cell)
			current_cells.append(new_cell)

	for slot_index in range(current_cells.size()):
		var cell := current_cells[slot_index] as Control
		if slot_index < capacity:
			cell.visible = true
			var res_id: String = str(items[slot_index]) if slot_index < items.size() else ""
			_sync_storage_cell_state(cell, res_id)
		else:
			cell.visible = false


func _sync_storage_cell_state(cell: Control, resource_id: String) -> void:
	var empty: bool = resource_id.is_empty()
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE if empty else Control.MOUSE_FILTER_PASS
	_bind_custom_tooltip(cell, RESOURCE_NAMES.get(resource_id, ""))
	cell.add_theme_stylebox_override("panel", _storage_cell_style(empty))
	var icon: TextureRect = cell.get_node_or_null("Icon") as TextureRect
	if empty:
		if icon:
			icon.visible = false
	else:
		if icon == null:
			icon = TextureRect.new()
			icon.name = "Icon"
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.set_anchors_preset(Control.PRESET_FULL_RECT)
			icon.offset_left = 1
			icon.offset_top = 1
			icon.offset_right = -1
			icon.offset_bottom = -1
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(icon)
		var tex_path := "res://assets/ui/processed/resource-icon-%s-sm.png" % resource_id.replace("_", "-")
		if icon.texture == null or icon.texture.resource_path != tex_path:
			icon.texture = PanelAssets.resourceIcon(resource_id)
		icon.visible = icon.texture != null


func _make_storage_cell() -> Panel:
	var cell := Panel.new()
	cell.custom_minimum_size = Vector2(STORAGE_CELL_SIZE, STORAGE_CELL_SIZE)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return cell


static var _filled_slot := TownUiTheme.surface("slot")
static var _empty_slot := TownUiTheme.surface("slot", 0, 0, Color("c6b8a8"))


func _storage_cell_style(empty: bool) -> StyleBox:
	return _empty_slot if empty else _filled_slot


func _compact_key(key: String) -> String:
	match key:
		"建造消耗":
			return "建耗"
		"每秒消耗":
			return "消耗"
		"每秒产出":
			return "产出"
		"运行状态":
			return "状态"
	return key


func _make_action_button(action_info: Dictionary) -> Button:
	var button := Button.new()
	var action := str(action_info.get("action", ""))
	button.name = "Action_%s" % action
	button.text = str(action_info.get("label", ""))
	_bind_custom_tooltip(button, str(action_info.get("tooltip", button.text)))
	button.disabled = bool(action_info.get("disabled", false)) or not bool(action_info.get("enabled", true))
	button.custom_minimum_size = PanelAssets.size(ACTION_PANEL_ID)
	button.custom_maximum_size = button.custom_minimum_size
	TownUiTheme.apply_button_theme(button, {"升级": "gold", "移动": "blue", "删除": "red", "remove": "red", "recruit_worker": "blue"}.get(action, "wood"))

	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if TOWN_ACTION_ICONS.has(action):
		button.icon = PanelAssets.townIcon(TOWN_ACTION_ICONS[action])
	elif action in ["采集", "取消采集"]:
		button.icon = preload(ACTION_GATHER_TEXTURE)
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", button.icon.get_width() if TOWN_ACTION_ICONS.has(action) else 16)
	button.add_theme_constant_override("h_separation", TownUiTheme.GAP_SMALL)

	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(func() -> void:
		if not button.disabled:
			action_requested.emit(action)
	)
	return button


func _frame_style() -> StyleBox:
	return TownUiTheme.inset_panel()


func _badge_style() -> StyleBox:
	return TownUiTheme.surface("blue", 3, 2)


func _make_paper_section(section_name: String) -> PanelContainer:
	var section := PanelContainer.new()
	section.name = section_name
	section.mouse_filter = Control.MOUSE_FILTER_IGNORE
	section.add_theme_stylebox_override("panel", TownUiTheme.subcard_panel(4))
	return section
