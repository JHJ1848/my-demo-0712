extends PanelContainer

const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const TooltipPlacement = preload("res://src/ui/tooltip_placement.gd")

var _music: Node
var _track_title: Label
var _time_label: Label
var _progress: ProgressBar
var _duration := 0.0
var _previous: Button
var _playback: Button
var _next: Button
var _volume: VSlider


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	set_process(false)

	var content := HBoxContainer.new()
	content.name = "Content"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	add_child(content)

	var transport := VBoxContainer.new()
	transport.name = "Transport"
	transport.mouse_filter = Control.MOUSE_FILTER_IGNORE
	transport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	transport.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	transport.add_theme_constant_override("separation", TownUiTheme.GAP_SMALL)
	content.add_child(transport)
	var track_row := HBoxContainer.new()
	track_row.name = "TrackRow"
	track_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_row.add_theme_constant_override("separation", TownUiTheme.GAP_SMALL)
	transport.add_child(track_row)
	_track_title = Label.new()
	_track_title.name = "TrackTitle"
	_track_title.text = "暂无曲目"
	_track_title.clip_text = true
	_track_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_track_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TownUiTheme.apply_label(_track_title, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_TITLE)
	track_row.add_child(_track_title)
	_time_label = Label.new()
	_time_label.name = "PlaybackTime"
	_time_label.text = "— / —"
	_time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TownUiTheme.apply_label(_time_label, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_RIGHT)
	track_row.add_child(_time_label)

	_progress = ProgressBar.new()
	_progress.name = "PlaybackProgress"
	_progress.custom_minimum_size.y = 8.0
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.show_percentage = false
	_progress.step = 0.0
	_progress.accessibility_name = "背景音乐播放进度"
	var progress_track := TownUiTheme.inset_panel(3)
	progress_track.set_content_margin_all(0.0)
	_progress.add_theme_stylebox_override("background", progress_track)
	var progress_fill := StyleBoxFlat.new()
	progress_fill.bg_color = TownUiTheme.ACCENT_AMBER
	progress_fill.border_color = TownUiTheme.BORDER_BRASS
	progress_fill.set_border_width_all(1)
	progress_fill.set_corner_radius_all(3)
	_progress.add_theme_stylebox_override("fill", progress_fill)
	transport.add_child(_progress)

	var controls := HBoxContainer.new()
	controls.name = "Controls"
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_theme_constant_override("separation", TownUiTheme.GAP_MEDIUM)
	transport.add_child(controls)
	_previous = _add_transport_button(controls, "PreviousTrack", "上一首")
	_playback = _add_transport_button(controls, "PlaybackToggle", "播放")
	_next = _add_transport_button(controls, "NextTrack", "下一首")

	var volume_column := VBoxContainer.new()
	volume_column.name = "VolumeColumn"
	volume_column.custom_minimum_size.x = 42.0
	volume_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	volume_column.add_theme_constant_override("separation", 2)
	content.add_child(volume_column)
	var volume_label := Label.new()
	volume_label.name = "VolumeLabel"
	volume_label.text = "音量"
	volume_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TownUiTheme.apply_label(volume_label, TownUiTheme.FONT_SMALL, TownUiTheme.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_CENTER)
	volume_column.add_child(volume_label)
	_volume = VSlider.new()
	_volume.name = "Volume"
	_volume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_volume.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_volume.max_value = 1.0
	_volume.step = 0.01
	_volume.editable = false
	_volume.focus_mode = Control.FOCUS_ALL
	_volume.mouse_filter = Control.MOUSE_FILTER_STOP
	_volume.mouse_force_pass_scroll_events = false
	_volume.accessibility_name = "背景音乐音量"
	_volume.set_meta(TooltipPlacement.TEXT_META, "背景音乐音量")
	_apply_volume_theme()
	volume_column.add_child(_volume)


func _add_transport_button(parent: HBoxContainer, node_name: String, text: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(66.0, 26.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.disabled = true
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.mouse_force_pass_scroll_events = false
	button.set_meta(TooltipPlacement.TEXT_META, text)
	TownUiTheme.apply_button_theme(button)
	button.add_theme_stylebox_override("disabled", TownUiTheme.button_pressed())
	# Keep the title, playhead and buttons inside the 72px safe area.
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state)
		style.content_margin_top = 2.0
		style.content_margin_bottom = 2.0
	var focus := TownUiTheme.button_hover()
	focus.draw_center = false
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	parent.add_child(button)
	return button


func _apply_volume_theme() -> void:
	var track := TownUiTheme.inset_panel(3)
	track.content_margin_left = 3.0
	track.content_margin_right = 3.0
	_volume.add_theme_stylebox_override("slider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = TownUiTheme.ACCENT_AMBER
	fill.border_color = TownUiTheme.BORDER_BRASS
	fill.set_border_width_all(1)
	fill.set_corner_radius_all(3)
	_volume.add_theme_stylebox_override("grabber_area", fill)
	var focus := fill.duplicate() as StyleBoxFlat
	focus.bg_color = TownUiTheme.TEXT_TITLE
	_volume.add_theme_stylebox_override("grabber_area_highlight", focus)


## HUD binds after the main scene is ready. The audio node owns playback and state.
func bind_background_music(player: Node) -> void:
	if player == null or not player.has_signal(&"music_state_changed"):
		return
	_music = player
	_music.connect(&"music_state_changed", _refresh_music_state)
	_previous.pressed.connect(Callable(_music, &"previous_track"))
	_playback.pressed.connect(Callable(_music, &"toggle_playback"))
	_next.pressed.connect(Callable(_music, &"next_track"))
	_volume.value_changed.connect(_on_volume_changed)
	_refresh_music_state()


func _refresh_music_state() -> void:
	var state: Dictionary = _music.call(&"get_music_state")
	var has_track: bool = state["index"] >= 0
	var can_pause: bool = has_track and not state["paused"]
	_track_title.text = state["title"] if has_track else "暂无曲目"
	_previous.disabled = state["count"] < 2
	_next.disabled = _previous.disabled
	_playback.disabled = not has_track
	_playback.text = "暂停" if can_pause else "播放"
	_playback.set_meta(TooltipPlacement.TEXT_META, "暂停背景音乐" if can_pause else "播放背景音乐")
	_volume.editable = state["count"] > 0
	# 只显示后端线性音量，初始快照不会触发音量写回。
	_volume.set_value_no_signal(float(state["volume"]))
	_duration = float(state["duration"])
	_progress.max_value = _duration if _duration > 0.0 else 1.0
	_refresh_progress()
	set_process(can_pause and _duration > 0.0)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_refresh_progress()


func _refresh_progress() -> void:
	var elapsed := clampf(_music.call(&"get_playback_position"), 0.0, _duration)
	_progress.set_value_no_signal(elapsed)
	var time_text := "%s / %s" % [_format_time(elapsed), _format_time(_duration)] if _duration > 0.0 else "— / —"
	if _time_label.text != time_text:
		_time_label.text = time_text


func _format_time(seconds: float) -> String:
	var whole := int(seconds)
	return "%d:%02d" % [floori(whole / 60.0), whole % 60]


func _on_volume_changed(value: float) -> void:
	_music.call(&"set_music_volume", value)
