extends SceneTree

const MusicPlayer := preload("res://src/audio/background_music.gd")
const MusicPlayerPanel := preload("res://src/ui/music_player_panel.gd")
const PanelAssets := preload("res://src/ui/panel_assets.gd")

var _failures := 0
var _signaled_state: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var panel := MusicPlayerPanel.new()
	const PANEL_ID := "ui.panel-kit-v2.music"
	var spacing := StyleBoxEmpty.new()
	var edges := PanelAssets.insets(PANEL_ID)
	spacing.content_margin_left = edges.x
	spacing.content_margin_top = edges.y
	spacing.content_margin_right = edges.z
	spacing.content_margin_bottom = edges.w
	panel.add_theme_stylebox_override("panel", spacing)
	panel.custom_minimum_size = PanelAssets.size(PANEL_ID)
	panel.size = panel.custom_minimum_size
	root.add_child(panel)
	var title := panel.find_child("TrackTitle", true, false) as Label
	var clock_label := panel.find_child("PlaybackTime", true, false) as Label
	var progress := panel.find_child("PlaybackProgress", true, false) as ProgressBar
	var volume := panel.find_child("Volume", true, false) as VSlider
	var playback_button := panel.find_child("PlaybackToggle", true, false) as Button
	var next_button := panel.find_child("NextTrack", true, false) as Button
	_expect(title.text == "暂无曲目" and clock_label.text == "— / —" and playback_button.disabled and not volume.editable,
		"unbound panel has a clear empty state")

	var music := MusicPlayer.new()
	music.volume_db = -16.0 # Match the authored BackgroundMusic node.
	var audio_ids: Array[int] = []
	music.music_state_changed.connect(func() -> void:
		var state := music.get_music_state()
		if state["index"] != _signaled_state.get("index", -1) and music.has_stream_playback():
			audio_ids.append(music.get_stream_playback().get_instance_id())
			audio_ids.append(music.stream.get_instance_id())
		_signaled_state = state
	)
	root.add_child(music)
	panel.bind_background_music(music)
	await process_frame
	await process_frame
	var safe := Rect2(Vector2(edges.x, edges.y), panel.size - Vector2(edges.x + edges.z, edges.y + edges.w))
	_expect(panel.get_combined_minimum_size() == Vector2(326, 104) and panel.size == panel.get_combined_minimum_size(), "music keeps its native minimum size")
	for control in [title, clock_label, progress, volume, playback_button, next_button, panel.find_child("PreviousTrack", true, false)]:
		_expect(safe.encloses(control.get_global_rect()), "%s fits the music panel safe insets" % control.name)
	_expect(volume.size.y > volume.size.x and not volume.mouse_force_pass_scroll_events and progress.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"vertical volume is isolated from the world and playback progress is read-only")
	var initial := music.get_music_state()
	var count: int = initial["count"]
	var start_index: int = initial["index"]
	_expect(count == 4 and start_index >= 0 and start_index < count and not initial["title"].is_empty(),
		"startup publishes a named track from the four-song playlist")
	_expect(is_equal_approx(initial["volume"], db_to_linear(-16.0)) and not initial["paused"] and _signaled_state == initial,
		"startup signals the authored volume and playing state")

	_expect(progress.max_value == initial["duration"] and progress.max_value > 0.0 and clock_label.text.begins_with("0:00 / "),
		"music panel displays the loaded stream duration")
	await _check_pause(music, progress, playback_button)

	music.toggle_playback()
	var wraps_with_pause := true
	for offset in range(1, count + 1):
		next_button.pressed.emit()
		var matches_next: bool = _signaled_state.get("index") == (start_index + offset) % count
		_expect(progress.value < 0.03 and clock_label.text.begins_with("0:00 / "), "next track resets the paused progress within one audio buffer (%.4f)" % progress.value)
		wraps_with_pause = wraps_with_pause and matches_next and _signaled_state.get("paused") == true
	for offset in range(1, count + 1):
		music.previous_track()
		var matches_previous: bool = _signaled_state.get("index") == posmod(start_index - offset, count)
		wraps_with_pause = wraps_with_pause and matches_previous and _signaled_state.get("paused") == true
	_expect(wraps_with_pause, "next and previous wrap in playlist order and keep the replacement stream paused")
	music.toggle_playback()
	# Dispatch the end signal without waiting for a complete song.
	music.finished.emit()
	_expect(_signaled_state.get("index") != start_index and _signaled_state == music.get_music_state() and not _signaled_state.get("paused", true),
		"the finish handler selects a different playing track and publishes its state")

	var bus_volumes := _bus_volumes()
	volume.value = 0.42
	_expect(is_equal_approx(music.volume_linear, 0.42), "the vertical slider writes the player's local volume")
	_drag_volume_up(volume)
	_expect(music.volume_linear > 0.7 and is_equal_approx(music.volume_linear, volume.value), "dragging up raises the local volume")
	music.set_music_volume(-1.0)
	_expect(is_zero_approx(_signaled_state.get("volume", -1.0)) and is_zero_approx(music.volume_linear),
		"volume clamps to zero and reports mute")
	music.set_music_volume(2.0)
	_expect(is_equal_approx(_signaled_state.get("volume", -1.0), 1.0) and is_equal_approx(music.volume_linear, 1.0) and bus_volumes == _bus_volumes(),
		"volume clamps to one and leaves shared audio bus gains intact")

	music.stop()
	panel.free()
	music.free()
	# Stop schedules removal on the audio mixer. Keep processing until it releases the streams.
	var cleanup_deadline := Time.get_ticks_msec() + 1000
	var audio_released := true
	for audio_id in audio_ids:
		while is_instance_id_valid(audio_id) and Time.get_ticks_msec() < cleanup_deadline:
			await process_frame
		audio_released = audio_released and not is_instance_id_valid(audio_id)
	_expect(audio_released, "audio mixer releases the test playbacks and streams before quit")
	if _failures == 0:
		print("smoke_music_playback: PASS")
	else:
		printerr("smoke_music_playback: %d check(s) failed" % _failures)
	quit(0 if _failures == 0 else 1)


func _check_pause(music: MusicPlayer, progress: ProgressBar, playback_button: Button) -> void:
	await create_timer(0.3).timeout
	if not music.has_stream_playback():
		_expect(false, "autoplay starts a stream")
		return
	var playback := music.get_stream_playback()
	_expect(progress.value > 0.0 and absf(progress.value - music.get_playback_position()) < 0.1, "live progress follows the real playhead")
	playback_button.pressed.emit()
	var paused_progress := progress.value
	await create_timer(0.15).timeout # Let the audio mix settle before sampling the paused playhead.
	var paused_position := playback.get_playback_position()
	await create_timer(0.2).timeout
	_expect(_signaled_state.get("paused") == true and paused_position > 0.0 and is_equal_approx(playback.get_playback_position(), paused_position),
		"pause freezes the active playhead and publishes the paused state")
	_expect(playback_button.text == "播放" and paused_progress > 0.0 and is_equal_approx(progress.value, paused_progress), "paused panel freezes its displayed playhead")
	playback_button.pressed.emit()
	await create_timer(0.25).timeout
	_expect(_signaled_state.get("paused") == false and music.get_stream_playback() == playback and playback.get_playback_position() > paused_position,
		"resume advances the same playhead and publishes the playing state")
	_expect(playback_button.text == "暂停" and progress.value > paused_progress, "resuming advances the displayed playhead")


func _bus_volumes() -> Array[float]:
	var volumes: Array[float] = []
	for index in AudioServer.bus_count:
		volumes.append(AudioServer.get_bus_volume_db(index))
	return volumes


func _drag_volume_up(volume: VSlider) -> void:
	var rect := volume.get_global_rect()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = rect.get_center()
	click.pressed = true
	root.push_input(click, true)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = Vector2(click.position.x, rect.position.y + 3.0)
	root.push_input(motion, true)
	click.position = motion.position
	click.pressed = false
	root.push_input(click, true)


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
