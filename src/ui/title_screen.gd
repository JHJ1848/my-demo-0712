class_name TitleScreen
extends Control

## 开拓者小镇游戏首页：矿山深木锻铁与羊皮纸主题、存档探测、新建小镇命名、手动读档与无缝进入加载转场。
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const BackgroundMusicScript = preload("res://src/audio/background_music.gd")
const GameOptionsPanelScript = preload("res://src/ui/game_options_panel.gd")
const LoadingScreenScript = preload("res://src/ui/loading_screen.gd")
const MousePointerManagerClass = preload("res://src/ui/mouse_pointer_manager.gd")
const RegistryClass = preload("res://src/world/world_element_registry.gd")

const TITLE_TEXT := "开拓者小镇"
const DEFAULT_TOWN_NAME := "开拓者小镇"
const TITLE_BG_PATH := "res://assets/ui/processed/title-screen-bg.png"
const TARGET_MAIN_SCENE := "res://src/main.tscn"
const DEFAULT_AUTO_SAVE_PATH := "user://foundation-town.json"
const SaveCatalog := preload("res://src/world/save_catalog.gd")
const TitleGallery := preload("res://src/ui/title_gallery.gd")

# 只异步读取打开过的弹窗海报。快速取消再打开时复用在途请求，离开首页仍取回并释放结果。
class DialogPosters extends RefCounted:
	var images: Dictionary[String, Texture2D] = {}

	func show_for(dialog: Window, poster: TextureRect, theme_id: String) -> void:
		if images.has(theme_id):
			poster.texture = images[theme_id]
			return
		var path := "res://assets/ui/processed/loading-%s-still.png" % theme_id
		if ResourceLoader.load_threaded_request(path, "Texture2D") != OK:
			return
		var cache := self
		var tree := dialog.get_tree()
		cache.images[theme_id] = null
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
		var image := ResourceLoader.load_threaded_get(path) as Texture2D
		cache.images[theme_id] = image
		if is_instance_valid(dialog) and dialog.visible:
			poster.texture = image

@export var auto_save_path := DEFAULT_AUTO_SAVE_PATH

var _gallery: TitleGallery
var _has_auto_save := false
var _auto_save_exists := false
var _auto_save_town_name := ""
var _manual_slots: Array[Dictionary] = []
var _auto_slots: Array[Dictionary] = []
var _slots_dirty := true
var _valid_manual_slot_count := 0
var _button_materials: Dictionary = {}
var _pre_mute_volume := 0.16

var _bg_rect: TextureRect
var _poster: TextureRect
var _posters := DialogPosters.new()
var _title_label: Label
var _status_label: Label
var _continue_button: Button
var _new_game_button: Button
var _load_slot_button: Button
var _settings_button: Button
var _quit_button: Button
var _mute_button: Button
var _volume_slider: HSlider
var _bgm: BackgroundMusicScript
var _options_panel: GameOptionsPanelScript
var _new_town_dialog: Window
var _town_name_input: LineEdit
var _new_town_warning_label: Label
var _slots_dialog: Window
var _auto_scroll: ScrollContainer
var _manual_scroll: ScrollContainer
var _close_slots: Button
var _slots_feedback_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	MousePointerManagerClass.setup_custom_cursors()
	_build_ui()
	_build_popups()
	_attach_bgm()
	refresh_save_state()
	if not LoadingScreenScript.startup_error.is_empty():
		_status_label.text = LoadingScreenScript.startup_error
		LoadingScreenScript.startup_error = ""
	get_viewport().size_changed.connect(_fit_poster_dialog)


func _process(delta: float) -> void:
	_gallery.advance(delta)


func _sync_gallery_pause() -> void:
	var paused := _poster.visible or _options_panel.visible
	set_process(not paused)
	_gallery.set_paused(paused)


func _input(event: InputEvent) -> void:
	MousePointerManagerClass.handle_mouse_button_event(event)


## 目录只读取摘要，选档时再执行完整的世界校验。
func refresh_save_state() -> void:
	var current := SaveCatalog.probe(auto_save_path)
	_auto_save_exists = current.exists
	_has_auto_save = current.valid
	_auto_save_town_name = current.town_name if current.valid else ""
	var manual := SaveCatalog.manual_slots(auto_save_path)
	var history := SaveCatalog.auto_slots(auto_save_path)
	_slots_dirty = _slots_dirty or manual != _manual_slots or history != _auto_slots
	_manual_slots = manual
	_auto_slots = history
	_valid_manual_slot_count = _manual_slots.filter(func(item: Dictionary) -> bool: return item.valid).size()
	_apply_menu_button_states()
	if _slots_dialog.visible:
		_populate_slots()


## 无头测试与外部验收查询接口。
func get_title_state() -> Dictionary:
	return {
		"title_text": _title_label.text if _title_label else TITLE_TEXT,
		"has_auto_save": _has_auto_save,
		"auto_save_town_name": _auto_save_town_name,
		"manual_slot_count": _valid_manual_slot_count,
		"auto_slot_count": _auto_slots.size(),
		"buttons": {
			"continue": _button_snapshot(_continue_button, "continue"),
			"new_game": _button_snapshot(_new_game_button, "new_game"),
			"load_slot": _button_snapshot(_load_slot_button, "load_slot"),
			"settings": _button_snapshot(_settings_button, "settings"),
			"quit": _button_snapshot(_quit_button, "quit"),
		},
	}


func _button_snapshot(btn: Button, key: String) -> Dictionary:
	if btn == null:
		return {}
	return {
		"text": btn.text,
		"disabled": btn.disabled,
		"visible": btn.visible,
		"material": str(_button_materials.get(key, "")),
	}


func _build_ui() -> void:
	var fallback := Control.new()
	fallback.name = "FallbackBackdrop"
	fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fallback.draw.connect(func() -> void:
		_draw_fallback_backdrop(fallback)
	)
	add_child(fallback)

	var bg_clip := Control.new()
	bg_clip.name = "BackgroundClip"
	bg_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_clip.clip_contents = true
	bg_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_clip)

	_bg_rect = TextureRect.new()
	_bg_rect.name = "BackgroundRect"
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(TITLE_BG_PATH):
		_bg_rect.texture = load(TITLE_BG_PATH) as Texture2D
	bg_clip.add_child(_bg_rect)
	_gallery = TitleGallery.new(_bg_rect)

	# 左侧柔和暖暗角渐变，保障左中黄金区标题牌与菜单按钮高对比度。
	var scrim := Control.new()
	scrim.name = "LeftScrim"
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.draw.connect(func() -> void:
		_draw_left_scrim(scrim)
	)
	add_child(scrim)

	# 左中黄金区布局容器。
	var left_anchor := MarginContainer.new()
	left_anchor.name = "LeftGoldenZone"
	left_anchor.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	left_anchor.offset_left = 88.0
	left_anchor.offset_right = 472.0
	left_anchor.offset_top = -310.0
	left_anchor.offset_bottom = 310.0
	left_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left_anchor)

	var hero_stack := VBoxContainer.new()
	hero_stack.name = "HeroStack"
	hero_stack.alignment = BoxContainer.ALIGNMENT_CENTER
	hero_stack.add_theme_constant_override("separation", 22)
	hero_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_anchor.add_child(hero_stack)

	# 精雕锻铁木纹标题牌。
	var title_plaque := PanelContainer.new()
	title_plaque.name = "TitlePlaque"
	title_plaque.custom_minimum_size = Vector2(376.0, 128.0)
	title_plaque.add_theme_stylebox_override("panel", TownUiTheme.surface("dark-wood", 28, 20))
	hero_stack.add_child(title_plaque)

	var title_box := VBoxContainer.new()
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 8)
	title_plaque.add_child(title_box)

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 12)
	title_row.add_child(TownUiTheme.ornament("guild-crest", Vector2(60, 60)))
	title_box.add_child(title_row)

	_title_label = Label.new()
	_title_label.name = "GameTitleLabel"
	_title_label.text = TITLE_TEXT
	TownUiTheme.apply_label(_title_label, 42, TownUiTheme.TEXT_TITLE, HORIZONTAL_ALIGNMENT_CENTER)
	_title_label.add_theme_constant_override("outline_size", 3)
	title_row.add_child(_title_label)
	title_box.add_child(TownUiTheme.ornament("guild-divider", Vector2(210, 18)))

	# 主菜单木板羊皮纸面板。
	var menu_panel := PanelContainer.new()
	menu_panel.name = "MenuPanel"
	menu_panel.custom_minimum_size = Vector2(376.0, 0.0)
	menu_panel.add_theme_stylebox_override("panel", TownUiTheme.wood_panel())
	hero_stack.add_child(menu_panel)

	var menu_stack := VBoxContainer.new()
	menu_stack.name = "MenuButtons"
	menu_stack.add_theme_constant_override("separation", 12)
	menu_panel.add_child(menu_stack)

	_status_label = Label.new()
	_status_label.name = "SaveStatusLabel"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	TownUiTheme.apply_paper_label(_status_label, TownUiTheme.FONT_BODY, TownUiTheme.PAPER_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	menu_stack.add_child(_status_label)

	_continue_button = _make_menu_button("ContinueButton", "继续游戏", _on_continue_pressed)
	menu_stack.add_child(_continue_button)

	_new_game_button = _make_menu_button("NewGameButton", "开始新游戏", _on_new_game_pressed)
	menu_stack.add_child(_new_game_button)

	_load_slot_button = _make_menu_button("LoadSlotButton", "载入存档", _on_load_slot_pressed)
	menu_stack.add_child(_load_slot_button)

	_settings_button = _make_menu_button("SettingsButton", "游戏设置", _on_settings_pressed)
	menu_stack.add_child(_settings_button)

	_quit_button = _make_menu_button("QuitButton", "退出游戏", _on_quit_pressed)
	menu_stack.add_child(_quit_button)

	# 右下角 BGM 音量与静音条。
	var audio_tray := PanelContainer.new()
	audio_tray.name = "AudioControlTray"
	audio_tray.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	audio_tray.offset_left = -280.0
	audio_tray.offset_top = -76.0
	audio_tray.offset_right = -28.0
	audio_tray.offset_bottom = -24.0
	audio_tray.add_theme_stylebox_override("panel", TownUiTheme.surface("dark-wood", 14, 8, Color(1.0, 1.0, 1.0, 0.92)))
	add_child(audio_tray)

	var audio_row := HBoxContainer.new()
	audio_row.add_theme_constant_override("separation", 10)
	audio_tray.add_child(audio_row)

	_mute_button = Button.new()
	_mute_button.name = "MuteButton"
	_mute_button.text = "音乐开"
	_mute_button.custom_minimum_size = Vector2(74.0, 32.0)
	TownUiTheme.apply_button_theme(_mute_button, "wood")
	_mute_button.add_theme_font_size_override("font_size", TownUiTheme.FONT_SMALL)
	_mute_button.pressed.connect(_on_mute_toggled)
	audio_row.add_child(_mute_button)

	_volume_slider = HSlider.new()
	_volume_slider.name = "VolumeSlider"
	_volume_slider.min_value = 0.0
	_volume_slider.max_value = 1.0
	_volume_slider.step = 0.02
	_volume_slider.value = _pre_mute_volume
	_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_volume_slider.value_changed.connect(_on_volume_slider_changed)
	TownUiTheme.apply_slider_theme(_volume_slider)
	audio_row.add_child(_volume_slider)


func _make_menu_button(node_name: String, caption: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.text = caption
	btn.custom_minimum_size = Vector2(288.0, 48.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_ALL
	TownUiTheme.apply_button_theme(btn, "wood")
	btn.add_theme_font_size_override("font_size", TownUiTheme.FONT_ICON)
	btn.pressed.connect(callback)
	return btn


func _set_menu_button_material(btn: Button, key: String, material: String) -> void:
	if _button_materials.get(key) == material:
		return
	_button_materials[key] = material
	TownUiTheme.apply_button_theme(btn, material)
	btn.add_theme_font_size_override("font_size", TownUiTheme.FONT_ICON)


func _apply_menu_button_states() -> void:
	if _has_auto_save:
		_continue_button.disabled = false
		_continue_button.text = "继续游戏"
		_set_menu_button_material(_continue_button, "continue", "gold")
		_set_menu_button_material(_new_game_button, "new_game", "blue")
		_status_label.text = "当前城镇：%s" % _auto_save_town_name
	else:
		_continue_button.disabled = true
		_continue_button.text = "继续游戏（暂无存档）"
		_set_menu_button_material(_continue_button, "continue", "wood")
		_set_menu_button_material(_new_game_button, "new_game", "gold")
		_status_label.text = "当前进度损坏，请选择其他存档" if _auto_save_exists else "暂无当前进度，可开始新游戏"

	var available := _valid_manual_slot_count + _auto_slots.filter(func(item: Dictionary) -> bool: return item.valid).size()
	if available > 0:
		_load_slot_button.disabled = false
		_load_slot_button.text = "载入存档（%d）" % available
	else:
		_load_slot_button.disabled = true
		_load_slot_button.text = "载入存档（暂无存档）"
	_set_menu_button_material(_load_slot_button, "load_slot", "wood")
	_set_menu_button_material(_settings_button, "settings", "wood")
	_set_menu_button_material(_quit_button, "quit", "red")


func _attach_bgm() -> void:
	_bgm = BackgroundMusicScript.new()
	_bgm.name = "BackgroundMusic"
	_bgm.volume_db = -16.0
	add_child(_bgm)
	if _bgm.has_signal("music_state_changed"):
		_bgm.music_state_changed.connect(_sync_audio_controls)
	_sync_audio_controls()


func _sync_audio_controls() -> void:
	if _bgm == null or _volume_slider == null or _mute_button == null:
		return
	var state: Dictionary = _bgm.call("get_music_state")
	var vol := clampf(float(state.get("volume", 0.16)), 0.0, 1.0)
	var paused := bool(state.get("paused", false))
	var muted := paused or vol <= 0.001
	if vol > 0.01:
		_pre_mute_volume = vol
	_volume_slider.set_value_no_signal(0.0 if muted else vol)
	_mute_button.text = "已静音" if muted else "音乐开"


func _on_mute_toggled() -> void:
	if _bgm == null:
		return
	var state: Dictionary = _bgm.call("get_music_state")
	var muted := bool(state.get("paused", false)) or float(state.get("volume", 0.0)) <= 0.001
	if muted:
		if bool(state.get("paused", false)):
			_bgm.call("toggle_playback")
		_bgm.call("set_music_volume", maxf(0.16, _pre_mute_volume))
	else:
		_pre_mute_volume = maxf(0.16, float(state.get("volume", 0.16)))
		_bgm.call("set_music_volume", 0.0)
	_sync_audio_controls()


func _on_volume_slider_changed(value: float) -> void:
	if _bgm == null:
		return
	var state: Dictionary = _bgm.call("get_music_state")
	if value > 0.001 and bool(state.get("paused", false)):
		_bgm.call("toggle_playback")
	_bgm.call("set_music_volume", value)
	_sync_audio_controls()


func _build_popups() -> void:
	# 弹窗立即打开。海报就绪前保留静止的首页背景，取消时恢复轮播。
	_poster = TextureRect.new()
	_poster.name = "DialogPoster"
	_poster.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_poster.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_poster.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_poster.self_modulate = Color(0.78, 0.76, 0.73)
	_poster.hide()
	add_child(_poster)
	var shade := ColorRect.new()
	shade.name = "OptionsBackdrop"
	shade.color = Color(0.045, 0.027, 0.012, 0.58)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.hide()
	add_child(shade)
	_options_panel = GameOptionsPanelScript.new()
	_options_panel.name = "GameOptionsPanel"
	_options_panel.hide()
	add_child(_options_panel)
	_options_panel.visibility_changed.connect(func() -> void:
		shade.visible = _options_panel.visible
		_sync_gallery_pause()
	)

	_build_new_town_dialog()
	_build_manual_slots_dialog()


func _poster_dialog(dialog: Window, theme_id: String) -> PanelContainer:
	dialog.transient = true
	dialog.exclusive = true
	dialog.unresizable = true
	dialog.borderless = true
	dialog.transparent = true
	dialog.transparent_bg = true
	dialog.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	dialog.hide()
	dialog.close_requested.connect(dialog.hide)
	dialog.window_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel"):
			dialog.set_input_as_handled()
			dialog.hide()
	)
	dialog.visibility_changed.connect(func() -> void:
		_poster.visible = dialog.visible
		_sync_gallery_pause()
		if dialog.visible:
			_posters.show_for(dialog, _poster, theme_id)
		else:
			_poster.texture = null
	)
	add_child(dialog)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	panel.add_theme_stylebox_override("panel", TownUiTheme.wood_panel())
	dialog.add_child(panel)
	return panel


func _build_new_town_dialog() -> void:
	_new_town_dialog = Window.new()
	_new_town_dialog.name = "NewTownDialog"
	_new_town_dialog.title = "新建小镇"
	var panel := _poster_dialog(_new_town_dialog, "carpenter")

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	panel.add_child(stack)

	stack.add_child(TownUiTheme.dialog_heading("新建小镇"))

	var hint := Label.new()
	hint.text = "请输入新矿山小镇的名称："
	TownUiTheme.apply_paper_label(hint, TownUiTheme.FONT_BODY, TownUiTheme.PAPER_MUTED)
	stack.add_child(hint)

	_town_name_input = LineEdit.new()
	_town_name_input.name = "TownNameInput"
	_town_name_input.text = DEFAULT_TOWN_NAME
	_town_name_input.max_length = 16
	_town_name_input.custom_minimum_size = Vector2(0.0, 38.0)
	_town_name_input.select_all_on_focus = true
	TownUiTheme.apply_text_style(_town_name_input, TownUiTheme.FONT_ICON, TownUiTheme.TEXT_PRIMARY)
	_town_name_input.add_theme_stylebox_override("normal", TownUiTheme.inset_panel())
	_town_name_input.add_theme_stylebox_override("focus", TownUiTheme.focus_border())
	_town_name_input.text_submitted.connect(func(_text: String) -> void: _confirm_new_game())
	stack.add_child(_town_name_input)

	_new_town_warning_label = Label.new()
	_new_town_warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	TownUiTheme.apply_paper_label(_new_town_warning_label, TownUiTheme.FONT_SMALL, TownUiTheme.PAPER_LOSS)
	stack.add_child(_new_town_warning_label)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 10)
	stack.add_child(footer)

	var cancel_btn := Button.new()
	cancel_btn.name = "CancelNewTown"
	cancel_btn.text = "取消"
	cancel_btn.custom_minimum_size = Vector2(88.0, 36.0)
	TownUiTheme.apply_button_theme(cancel_btn, "wood")
	cancel_btn.pressed.connect(_new_town_dialog.hide)
	footer.add_child(cancel_btn)

	var confirm_btn := Button.new()
	confirm_btn.name = "ConfirmNewTown"
	confirm_btn.text = "开始建设"
	confirm_btn.custom_minimum_size = Vector2(108.0, 36.0)
	TownUiTheme.apply_button_theme(confirm_btn, "gold")
	confirm_btn.pressed.connect(_confirm_new_game)
	footer.add_child(confirm_btn)


func _build_manual_slots_dialog() -> void:
	_slots_dialog = Window.new()
	_slots_dialog.name = "ManualSlotsDialog"
	_slots_dialog.title = "载入存档"
	var panel := _poster_dialog(_slots_dialog, "miner")
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	panel.add_child(stack)
	stack.add_child(TownUiTheme.dialog_heading("载入存档"))
	_auto_scroll = _slot_group(stack, "自动存档", "AutoSlots")
	_manual_scroll = _slot_group(stack, "固定存档", "ManualSlots")
	_manual_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var footer := HBoxContainer.new()
	stack.add_child(footer)
	_slots_feedback_label = Label.new()
	_slots_feedback_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TownUiTheme.apply_paper_label(_slots_feedback_label, TownUiTheme.FONT_BODY, TownUiTheme.PAPER_LOSS)
	footer.add_child(_slots_feedback_label)

	_close_slots = Button.new()
	_close_slots.name = "CloseSlots"
	_close_slots.text = "关闭"
	_close_slots.custom_minimum_size = Vector2(88.0, 36.0)
	TownUiTheme.apply_button_theme(_close_slots, "wood")
	_close_slots.pressed.connect(_slots_dialog.hide)
	footer.add_child(_close_slots)


func _slot_group(stack: VBoxContainer, caption: String, prefix: String) -> ScrollContainer:
	var heading := Label.new()
	heading.text = caption
	TownUiTheme.apply_paper_label(heading, TownUiTheme.FONT_ICON, TownUiTheme.ACCENT_COBALT)
	stack.add_child(heading)
	var scroll := ScrollContainer.new()
	scroll.name = prefix + "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.follow_focus = true
	TownUiTheme.apply_scroll_theme(scroll)
	# 与镇内档位共用留缝规则，滚动条显隐时两组载入按钮仍在同一列。
	var bar_width := int(scroll.get_v_scroll_bar().custom_minimum_size.x)
	scroll.add_theme_constant_override("scrollbar_h_separation", bar_width + TownUiTheme.GAP_SMALL)
	stack.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = prefix + "List"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	return scroll


func _make_slot_row(list: VBoxContainer, automatic: bool, index: int) -> void:
	var row := HBoxContainer.new()
	row.name = ("AutoSlot_%d" if automatic else "ManualSlot_%d") % (index + 1)
	row.custom_minimum_size.y = 48
	row.add_theme_constant_override("separation", 10)
	list.add_child(row)
	var labels := VBoxContainer.new()
	labels.name = "Details"
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labels.alignment = BoxContainer.ALIGNMENT_CENTER
	labels.add_theme_constant_override("separation", 1)
	row.add_child(labels)
	var town := Label.new()
	town.name = "Town"
	town.clip_text = true
	town.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	TownUiTheme.apply_paper_label(town, 16, TownUiTheme.PAPER_INK)
	labels.add_child(town)
	var dates := Label.new()
	dates.name = "Dates"
	TownUiTheme.apply_paper_label(dates, TownUiTheme.FONT_BODY, TownUiTheme.PAPER_MUTED)
	labels.add_child(dates)

	var button := Button.new()
	button.name = ("LoadAutoSlot_%d" if automatic else "LoadSlot_%d") % (index + 1)
	button.text = "载入"
	button.custom_minimum_size = Vector2(80, 36)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TownUiTheme.apply_button_theme(button, "blue")
	# 信号只绑定位置。目录轮换或改名后，必须从本次展示的记录读取路径。
	button.pressed.connect(_load_slot.bind(automatic, index))
	row.add_child(button)


func _slot_date(timestamp: int, bias: int) -> String:
	return Time.get_datetime_string_from_unix_time(timestamp + bias, true) if timestamp > 0 else "未知"


func _update_slot_rows(scroll: ScrollContainer, slots: Array[Dictionary], bias: int) -> void:
	var list := scroll.get_child(0) as VBoxContainer
	var automatic := scroll == _auto_scroll
	# 只补新增行。自动历史轮换时原地更新，关闭窗口不销毁控件。
	var count := maxi(1, slots.size())
	while list.get_child_count() < count:
		_make_slot_row(list, automatic, list.get_child_count())
	for index in list.get_child_count():
		var row := list.get_child(index) as HBoxContainer
		row.visible = index < count
		if not row.visible:
			continue
		var town := row.get_node("Details/Town") as Label
		var dates := row.get_node("Details/Dates") as Label
		var button := row.get_child(1) as Button
		button.visible = not slots.is_empty()
		if slots.is_empty():
			town.text = "暂无自动存档"
			dates.hide()
			continue
		var item := slots[index]
		var desc := str(item.town_name) if item.valid else ("存档损坏" if item.exists else "空位")
		town.text = ("%02d  ·  " % (index + 1) if automatic else "存档位 %d  ·  " % item.slot) + desc
		dates.visible = item.exists
		if item.exists:
			dates.text = "创建 %s      上次保存 %s" % [_slot_date(item.created_at, bias), _slot_date(item.modified_at, bias)]
		button.disabled = not item.valid


func _populate_slots() -> void:
	if not _slots_dirty:
		return
	_slots_dirty = false
	var bias := int(Time.get_time_zone_from_system().bias) * 60
	_update_slot_rows(_auto_scroll, _auto_slots, bias)
	_update_slot_rows(_manual_scroll, _manual_slots, bias)
	_auto_scroll.custom_minimum_size.y = 52 * clampi(_auto_slots.size(), 1, 3) - 4


func _on_continue_pressed() -> void:
	refresh_save_state()
	if _has_auto_save:
		_enter_loading_screen({"continue_game": true})


func _on_new_game_pressed() -> void:
	_auto_save_exists = FileAccess.file_exists(RegistryClass.committed_save_path(auto_save_path))
	_town_name_input.text = DEFAULT_TOWN_NAME
	_new_town_warning_label.visible = _auto_save_exists
	_new_town_warning_label.text = "开始新游戏将替换当前进度，五个固定存档位不受影响。" if _auto_save_exists else ""
	_new_town_dialog.show()
	_fit_poster_dialog()
	_town_name_input.grab_focus()
	_town_name_input.select_all()


func _confirm_new_game() -> void:
	var town_name := _town_name_input.text.strip_edges()
	if town_name.is_empty():
		town_name = DEFAULT_TOWN_NAME
	_new_town_dialog.hide()
	# 让嵌入 Window 分发完本次输入再切场景，避免仍在处理松键的视口提前离树。
	_enter_loading_screen.call_deferred({"pending_town_name": town_name})


func _on_load_slot_pressed() -> void:
	refresh_save_state()
	_slots_feedback_label.text = ""
	_populate_slots()
	_auto_scroll.scroll_vertical = 0
	_manual_scroll.scroll_vertical = 0
	_slots_dialog.show()
	_fit_poster_dialog()
	for scroll: ScrollContainer in [_auto_scroll, _manual_scroll]:
		for row in scroll.get_child(0).get_children():
			var button := row.get_child(1) as Button
			if button.is_visible_in_tree() and not button.disabled:
				button.grab_focus()
				return
	_close_slots.grab_focus()


func _load_slot(automatic: bool, index: int) -> void:
	var slots := _auto_slots if automatic else _manual_slots
	if index >= slots.size() or not slots[index].valid:
		return
	var path: String = slots[index].path
	if automatic and not SaveCatalog.auto_slots(auto_save_path).any(func(item: Dictionary) -> bool: return item.path == path):
		_slots_feedback_label.text = "这份自动存档已失效，请重新选择。"
		refresh_save_state()
		return
	# 点击时重读并严格校验，列表打开后文件可能已变化。只交接校验过的快照。
	var candidate := RegistryClass.new()
	if not LoadingScreenScript.read_world(candidate, path)["ok"]:
		_slots_feedback_label.text = "存档已损坏或已移除，无法载入。"
		return
	_slots_dialog.hide()
	_enter_loading_screen.call_deferred({"manual_snapshot": candidate})


func _on_settings_pressed() -> void:
	_options_panel.open()


func _on_quit_pressed() -> void:
	var tree := get_tree()
	if tree != null:
		tree.quit()


func _enter_loading_screen(options: Dictionary) -> void:
	options["save_path"] = auto_save_path
	_bgm.capture_handoff()
	if LoadingScreenScript.launch_to_scene(get_tree(), TARGET_MAIN_SCENE, options) != OK:
		_bgm.consume_handoff()
		_status_label.text = "加载页打开失败，存档未改动。"


## 低分辨率下补偿主画布的缩小比例，极窄窗口整张等比缩放，保留两侧安全区。
func _fit_poster_dialog() -> void:
	if not _poster.visible:
		return
	var dialog := _new_town_dialog if _new_town_dialog.visible else _slots_dialog
	var available := get_viewport_rect().size - Vector2(20, 20)
	var ratio := maxf(1.0, 1.0 / get_viewport().get_final_transform().get_scale().x)
	var logical := Vector2i(460, 274 if _auto_save_exists else 232)
	if dialog == _slots_dialog:
		# 矮窗先缩短列表，保留两组标题和底栏，再按可用宽度整体等比适配。
		var height := 460 + int(_auto_scroll.custom_minimum_size.y)
		logical = Vector2i(612, clampi(floori(available.y / ratio), 416, height))
	var fit := minf(available.x / logical.x, available.y / logical.y)
	# 与游戏选项保持相同顺序。嵌入窗口默认继承主视口的缩小倍率，
	# 先确定窗口尺寸，再同步内容和采样，避免绘制区域被二次缩小。
	dialog.size = Vector2i((Vector2(logical) * minf(fit, ratio)).round())
	dialog.content_scale_size = logical
	dialog.oversampling_override = ratio
	dialog.move_to_center()


func _draw_fallback_backdrop(canvas: Control) -> void:
	var sz := canvas.size
	var steps := 18
	for i in steps:
		var t := float(i) / float(steps)
		var y := sz.y * t
		var h := sz.y / float(steps) + 1.0
		var col := Color("331e10").lerp(Color("190e08"), t)
		canvas.draw_rect(Rect2(0.0, y, sz.x, h), col, true)
	canvas.draw_circle(Vector2(sz.x * 0.68, sz.y * 0.34), sz.x * 0.28, Color(0.95, 0.74, 0.32, 0.08))


func _draw_left_scrim(canvas: Control) -> void:
	# 单个插值四边形没有半透明矩形重叠造成的纵向暗线。
	var end := canvas.size * Vector2(0.52, 1)
	var dark := Color(0.09, 0.05, 0.02, 0.58)
	var clear := Color(0.09, 0.05, 0.02, 0)
	canvas.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(end.x, 0), end, Vector2(0, end.y)]),
			PackedColorArray([dark, clear, clear, dark]))
