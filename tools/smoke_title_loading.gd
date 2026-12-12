extends SceneTree

## Drive the real title → loading → Main routes without preloading the target scene.
const TITLE := "res://src/ui/title_screen.tscn"
const LOADING := "res://src/ui/loading_screen.tscn"
const MAIN := "res://src/main.tscn"
const AUTO := "user://foundation-town.json"
const BAD_SLOT := "user://foundation-town.slot-2.json"
const LEGACY_SLOT := "user://main-scenario-world.slot-3.json"
const BROKEN := "{\"town_name\":\"invalid\"}"
const TOWN := "验收木工镇"
const OPENING := "res://assets/ui/processed/title-screen-bg.png"
const Catalog := preload("res://src/world/save_catalog.gd")
const VIEW_SIZES := [Vector2i(1980, 1080), Vector2i(1000, 720), Vector2i(1365, 769), Vector2i(1280, 720)]
var checks := 0
var failures := 0


# Errors in deferred HUD setup don't interrupt the test coroutine.
class SceneErrors extends Logger:
	var failed := false

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_notify: bool, error_type: int, _traces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			set_deferred("failed", true)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	# Set up user:// before any scene probes a save, including old main-scenario-world slots.
	var folder := "town-val-title-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting("application/config/custom_user_dir_name", folder)
	var path := OS.get_user_data_dir()
	if path.get_file() != folder or DirAccess.make_dir_absolute(path) != OK:
		printerr("FAIL: could not create private title fixture")
		quit(1)
		return
	root.gui_embed_subwindows = true
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	var errors := SceneErrors.new()
	OS.add_logger(errors)
	create_timer(45.0, true, false, true).timeout.connect(func():
		printerr("FAIL: title transition timed out")
		quit(1)
	)
	_expect(ProjectSettings.get_setting("application/run/main_scene") == TITLE, "project starts at title")
	_expect(await _check_media(), "loading media checks completed")
	var completed = await _check_routes()
	_expect(completed == true, "all title routes completed")
	if current_scene:
		current_scene.get_node("BackgroundMusic").stop()
		unload_current_scene()
	await create_timer(0.15, true, false, true).timeout
	OS.remove_logger(errors)
	_expect(not errors.failed, "no script or engine errors during scene changes")
	var history := ProjectSettings.globalize_path(Catalog.history_dir(AUTO))
	if DirAccess.dir_exists_absolute(history):
		for file in DirAccess.get_files_at(history):
			DirAccess.remove_absolute(history.path_join(file))
		_expect(DirAccess.remove_absolute(history) == OK, "private title history cleaned up")
	for file_name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	_expect(DirAccess.remove_absolute(path) == OK, "private saves cleaned up")
	print("smoke_title_loading: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_media() -> bool:
	var page = load(LOADING).instantiate()
	page.auto_load_target = false
	root.add_child(page)
	page.set_process(false)
	var video: VideoStreamPlayer = page.find_child("LoadingVideoPlayer", true, false)
	var still: TextureRect = page.find_child("StillRect", true, false)
	var seal: TextureRect = page.find_child("TownSeal", true, false)
	var state: Dictionary = page.get_loading_state()
	_expect(state.theme_id == "carpenter" and state.has_video and state.phase == "video", "prefer available carpenter video")
	_expect(video.is_playing() and video.stream.resource_path.ends_with("loading-carpenter.ogv") and video.volume_db <= -80.0, "real muted video playback")
	_expect(still.texture != null and still.texture.resource_path.ends_with("loading-carpenter-still.png") and not still.visible, "matching still waits behind video")
	_expect(seal.texture != null and seal.texture.resource_path == "res://assets/ui/processed/town-seal.png"
		and seal.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS,
		"carpenter uses the imported town seal with mipmap filtering")
	var tray: Control = page.find_child("ProgressTray", true, false)
	for size in VIEW_SIZES + [Vector2i(1920, 1080), Vector2i(1280, 800), Vector2i(1200, 800),
			Vector2i(1024, 768), Vector2i(960, 720), Vector2i(800, 600), Vector2i(1121, 720),
			Vector2i(1920, 841), Vector2i(2560, 1080), Vector2i(3840, 1080), Vector2i(3440, 1440)]:
		root.size = size
		await process_frame
		await process_frame # Let the centered progress tray finish its container layout.
		var area := video.get_global_rect()
		var view := root.get_visible_rect()
		_expect(area.is_equal_approx(still.get_global_rect()) and area.grow(0.01).encloses(view)
			and is_equal_approx(area.size.aspect(), 16.0 / 9.0), "video and still share cover at %s" % size)
		var ratio := area.size.x / 1920.0
		var center := area.position + Vector2(1740, 900) * ratio
		var badge := seal.get_global_rect()
		_expect(seal.is_visible_in_tree() and seal.modulate.a == 1.0
			and seal.mouse_filter == Control.MOUSE_FILTER_IGNORE and view.encloses(badge)
			and badge.position.x > view.size.x * 0.7 and badge.position.y > view.size.y * 0.6
			and not badge.intersects(tray.get_global_rect())
			and seal.size.is_equal_approx(Vector2.ONE * 136.0 * ratio), "full unobstructed seal at %s" % size)
		# Include the star's moving tips and the blur kernel, not just the source center.
		var star := Rect2(center, Vector2.ZERO).grow(54.0 * ratio)
		_expect(not view.intersects(star) or badge.get_center().distance_to(center) < 1.0,
			"star fully cropped or under opaque seal center at %s" % size)
		if size.aspect() >= 1.6 and size.aspect() <= 2.0:
			_expect(area.get_center().distance_to(view.get_center()) < 0.5 and badge.get_center().distance_to(center) < 1.0,
				"normal framing unchanged at %s" % size)
		_expect(view.has_point(area.position + Vector2(768, 200) * ratio), "carpenter's face visible at %s" % size)
	var last_cover := video.get_global_rect()
	var last_badge := seal.get_global_rect()
	page.advance_transition(7.5)
	_skip(false)
	_expect(page.get_loading_state().phase == "video" and not page.get_loading_state().skip_hint_visible, "unready target blocks early skip")
	page.advance_transition(0.5)
	_expect(page.get_loading_state().phase == "blur_crossfade", "begin dissolve around eight seconds")
	page.advance_transition(0.35)
	state = page.get_loading_state()
	_expect(video.is_visible_in_tree() and still.is_visible_in_tree() and state.still_alpha > 0 and state.still_alpha < 1, "both media visible during dissolve")
	_expect(video.material.shader and still.material.shader and video.material.get_shader_parameter("blur_radius") > 0 and still.material.get_shader_parameter("blur_radius") > 0, "blur applied to both materials")
	_expect(is_equal_approx(video.material.get_shader_parameter("fade_alpha"), 1.0 - state.still_alpha), "video fades over still")
	_expect(seal.is_visible_in_tree() and seal.modulate.a == 1.0 and seal.get_global_rect() == last_badge
		and video.get_global_rect() == last_cover and still.get_global_rect() == last_cover,
		"seal and framing stay fixed during dissolve")
	page.advance_transition(0.65)
	state = page.get_loading_state()
	_expect(state.phase == "still" and state.still_alpha == 1 and state.still_blur == 0 and not video.is_visible_in_tree(), "sharp still replaces video")
	_expect(still.get_global_rect() == last_cover, "no reframing on first clean still")
	page.advance_transition(4.5)
	_expect(still.scale.x > 1 and still.scale.x <= 1.035 and still.scale.x == still.scale.y, "gentle uniform still zoom")
	_expect(not seal.is_visible_in_tree(), "seal disappears on the clean carpenter still")
	page.configure_request(MAIN, {"theme_id": "miner", "auto_load_target": false})
	state = page.get_loading_state()
	_expect(state.theme_id == "miner" and not state.has_video and state.phase == "still", "miner without video goes straight to still")
	_expect(still.is_visible_in_tree() and still.texture != null and still.texture.resource_path.ends_with("loading-miner-still.png") and not video.is_playing(), "miner fallback replaces carpenter")
	_expect(not seal.is_visible_in_tree(), "miner still stays free of the carpenter seal")
	page.get_node("BackgroundMusic").stop()
	page.free()
	return true


func _covers_view(rect: TextureRect) -> bool:
	var view := root.get_visible_rect()
	var bounds := rect.get_global_transform() * Rect2(Vector2.ZERO, rect.size)
	return rect.is_visible_in_tree() and rect.texture != null \
		and rect.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED \
		and bounds.encloses(view) and bounds.get_center().distance_to(view.get_center()) < 0.5


func _check_gallery(title) -> void:
	var paths: Array[String] = [OPENING]
	for number in range(1, 11):
		paths.append("res://assets/ui/processed/town-gallery/town-%02d.png" % number)
	var missing := paths.filter(func(path): return not ResourceLoader.exists(path, "Texture2D"))
	_expect(missing.is_empty(), "all ten imported posters and opening available, missing %s" % [missing])
	if not missing.is_empty():
		return
	var clip := title.get_node("BackgroundClip") as Control
	var bg := clip.get_node("BackgroundRect") as TextureRect
	var incoming := clip.get_node("GalleryIncoming") as TextureRect
	var menu := title.find_child("MenuButtons", true, false) as Control
	_expect(title.is_processing() and bg.texture.resource_path == OPENING, "gallery starts on original art")
	await process_frame
	for size in VIEW_SIZES:
		root.size = size
		await process_frame
		_expect(root.get_visible_rect().size == Vector2(size) and _covers_view(bg)
			and clip.get_global_rect().encloses(root.get_visible_rect()), "full centered background at %s" % size)
	var menu_rect := menu.get_global_rect()
	var paused_mid_fade := false
	# Advance the production clock. Yield for threaded I/O and keep only paths, never texture references.
	for index in paths.size():
		var next_path := paths[(index + 1) % paths.size()]
		var alpha := 0.0
		var zoom := 1.0
		var stable := true
		var deadline := Time.get_ticks_msec() + 2500
		while bg.texture.resource_path == paths[index] and Time.get_ticks_msec() < deadline:
			title._process(0.1)
			if bg.texture.resource_path != paths[index]:
				break
			var scale_now: float = bg.material.get_shader_parameter("zoom")
			stable = stable and _covers_view(bg) and bg.modulate.a == 1.0 and bg.self_modulate.a == 1.0 \
				and menu.get_global_rect() == menu_rect and scale_now >= zoom and scale_now <= 1.02
			zoom = scale_now
			if incoming.visible:
				stable = stable and _covers_view(incoming) and incoming.texture.resource_path == next_path \
					and incoming.modulate.a >= alpha
				if index == 0 and alpha < 0.5 and incoming.modulate.a >= 0.5:
					var frozen := incoming.modulate.a
					_press("SettingsButton")
					var options := title.get_node("GameOptionsPanel") as Window
					for frame in 4:
						await process_frame
					paused_mid_fade = options.visible and not title.is_processing() and incoming.modulate.a == frozen \
						and bg.material.get_shader_parameter("zoom") == zoom
					options.close_requested.emit()
					_expect(not options.visible and title.is_processing(), "settings resumes the same transition")
				alpha = incoming.modulate.a
			elif not incoming.texture:
				await process_frame
		_expect(stable and zoom > 1.01 and alpha > 0.95, "steady centered push, fixed menu and full fade to " + next_path)
		_expect(bg.texture.resource_path == next_path and _covers_view(bg)
			and not incoming.visible and incoming.texture == null, "automatic swap and release for " + next_path)
		if bg.texture.resource_path != next_path:
			return
		await process_frame
		var cached := paths.filter(func(path): return ResourceLoader.has_cached(path))
		_expect(cached == [next_path], "only current poster cached after transition, found %s" % [cached])
	_expect(paused_mid_fade, "settings freezes an active crossfade")


func _check_paused_poster(theme: String) -> void:
	var bg := current_scene.get_node("BackgroundClip/BackgroundRect") as TextureRect
	var poster := current_scene.get_node("DialogPoster") as TextureRect
	var art := bg.texture.resource_path
	var zoom = bg.material.get_shader_parameter("zoom")
	for frame in 4:
		await process_frame
	# 弹窗先显示，海报由后台读取。等待实际纹理，仍核对主题与覆盖范围。
	var deadline := Time.get_ticks_msec() + 3000
	while poster.texture == null and Time.get_ticks_msec() < deadline:
		await process_frame
	_expect(not current_scene.is_processing() and bg.texture.resource_path == art
		and bg.material.get_shader_parameter("zoom") == zoom, theme + " freezes gallery")
	_expect(poster.texture != null and _covers_view(poster) and poster.texture.resource_path.ends_with("loading-%s-still.png" % theme),
		theme + " dialog has a centered full-size poster")


func _check_resumed() -> void:
	var poster := current_scene.get_node("DialogPoster") as TextureRect
	_expect(current_scene.is_processing() and not poster.visible and poster.texture == null,
		"closing dialog releases poster and resumes gallery")


func _check_routes() -> bool:
	if change_scene_to_file(TITLE) != OK:
		return false
	await scene_changed
	var title = current_scene
	var state: Dictionary = title.get_title_state()
	_expect(state.title_text == "开拓者小镇" and state.buttons.size() == 5, "title and five actions")
	var plaque: Control = title.find_child("TitlePlaque", true, false)
	_expect(plaque.find_children("*", "Label", true, false).size() == 1, "title plaque has no subtitle")
	_expect(state.buttons["continue"].visible and state.buttons.load_slot.visible, "continue and load stay visible without saves")
	_expect(not state.has_auto_save and state.buttons["continue"].disabled and state.buttons.new_game.material == "gold", "new town is primary without save")
	_expect(state.manual_slot_count == 0 and state.buttons.load_slot.disabled, "no manual saves")
	await _check_gallery(title)
	for file in [AUTO, BAD_SLOT]:
		var handle := FileAccess.open(file, FileAccess.WRITE)
		handle.store_string(BROKEN)
		handle.close()
	title.refresh_save_state()
	state = title.get_title_state()
	_expect(not state.has_auto_save and state.buttons["continue"].disabled and state.buttons.load_slot.disabled, "reject structurally invalid saves")
	_press("NewGameButton")
	await process_frame
	var dialog: Window = title.get_node("NewTownDialog")
	var field: LineEdit = dialog.find_child("TownNameInput", true, false)
	_expect(dialog.visible and field.is_visible_in_tree() and field.editable, "new game opens name entry")
	_expect(title._new_town_warning_label.visible and title._new_town_warning_label.text.contains("五个固定存档位"),
		"new game warns about current progress and protects all five permanent saves")
	await _check_paused_poster("carpenter")
	_press("CancelNewTown")
	_check_resumed()
	_expect(not dialog.visible and FileAccess.get_file_as_string(AUTO) == BROKEN, "probe and cancel preserve broken save")
	_press("NewGameButton")
	field.text = "  " + TOWN + "  "
	if not await _enter_town("ConfirmNewTown"):
		return false
	_expect(current_scene.save_game_slot(1).ok, "write a real manual save")
	# A different auto-save name makes a wrong manual-slot route observable.
	current_scene._economy.set_town_name("自动档小镇")
	if change_scene_to_file(TITLE) != OK:
		return false
	await scene_changed
	title = current_scene
	state = title.get_title_state()
	_expect(state.has_auto_save and state.auto_save_town_name == "自动档小镇" and state.buttons["continue"].material == "gold" and not state.buttons["continue"].disabled, "recognize valid auto-save and promote continue")
	await process_frame
	for name in ["ContinueButton", "LoadSlotButton"]:
		var entry := title.find_child(name, true, false) as Button
		_expect(entry.is_visible_in_tree() and entry.get_global_rect().has_area()
			and root.get_visible_rect().encloses(entry.get_global_rect()), name + " fits inside the title viewport")
	_expect(state.manual_slot_count == 1 and not state.buttons.load_slot.disabled, "only one valid manual slot")
	if not await _enter_town("ContinueButton"):
		return false
	# 历史取自另一座镇，误载当前热档、固定档或旧槽都会被镇名断言识别。
	for i in 6:
		current_scene._registry.save_history_async(AUTO)
	current_scene._registry.flush_async_saves()
	if change_scene_to_file(TITLE) != OK:
		return false
	await scene_changed
	_press("LoadSlotButton")
	await process_frame
	var slots := current_scene.get_node("ManualSlotsDialog") as Window
	_expect(slots.visible and not slots.find_child("LoadSlot_1", true, false).disabled, "valid manual slot available")
	_expect(slots.find_child("LoadSlot_2", true, false).disabled and slots.find_child("LoadSlot_3", true, false).disabled, "invalid and empty slots disabled")
	_expect(slots.find_child("LoadSlot_4", true, false).disabled and slots.find_child("LoadSlot_5", true, false).disabled,
		"fourth and fifth slots are visible but unavailable when empty")
	await _check_paused_poster("miner")
	var auto_list: ScrollContainer = slots.find_child("AutoSlotsScroll", true, false)
	var manual_list: ScrollContainer = slots.find_child("ManualSlotsScroll", true, false)
	_expect(auto_list.get_global_rect().end.y <= manual_list.get_global_rect().position.y
		and manual_list.get_child(0).get_child_count() == 5, "history above five permanent slots")
	var history := Catalog.auto_slots(AUTO)
	_expect(history.size() == 6 and history[0].town_name == "自动档小镇", "history records the continued town")
	if history.size() != 6:
		return false
	_check_row(slots, "AutoSlot_1", history[0])
	_check_row(slots, "ManualSlot_1", Catalog.manual_slots(AUTO)[0])
	var last: Button = slots.find_child("LoadAutoSlot_6", true, false)
	var fixed: Button = slots.find_child("LoadSlot_1", true, false)
	auto_list.ensure_control_visible(last)
	await process_frame
	_expect(auto_list.scroll_vertical > 0 and auto_list.get_global_rect().encloses(last.get_global_rect())
		and manual_list.scroll_vertical == 0, "last history reachable without scrolling permanent saves")
	_expect(is_equal_approx(last.get_global_rect().end.x, fixed.get_global_rect().end.x)
		and last.get_global_rect().end.x < auto_list.get_v_scroll_bar().get_global_rect().position.x,
		"load buttons share a column clear of the history scrollbar")
	slots.hide()
	_check_resumed()
	var source := ProjectSettings.globalize_path("user://foundation-town.slot-1.json")
	_expect(DirAccess.copy_absolute(source, ProjectSettings.globalize_path(LEGACY_SLOT)) == OK, "seed old slot path with real manual save")
	var legacy_hash := FileAccess.get_sha256(LEGACY_SLOT)
	_press("LoadSlotButton")
	await process_frame
	_expect(current_scene.get_title_state().manual_slot_count == 2, "title discovers current and legacy slot names together")
	if not await _enter_town("LoadSlot_3"):
		return false
	_expect(FileAccess.get_sha256(LEGACY_SLOT) == legacy_hash, "loading legacy slot keeps original intact")
	_expect(FileAccess.get_file_as_string(BAD_SLOT) == BROKEN, "unselected bad slot unchanged")
	if change_scene_to_file(TITLE) != OK:
		return false
	await scene_changed
	_press("LoadSlotButton")
	await process_frame
	if not await _enter_town("LoadAutoSlot_1"):
		return false
	_expect(FileAccess.get_sha256(LEGACY_SLOT) == legacy_hash, "loading history does not overwrite a manual save")
	return true


func _check_row(slots: Window, row_name: String, info: Dictionary) -> void:
	var row := slots.find_child(row_name, true, false)
	var dates := row.get_node("Details/Dates") as Label
	var bias := int(Time.get_time_zone_from_system().bias) * 60
	var created := Time.get_datetime_string_from_unix_time(info.created_at + bias, true)
	var modified := Time.get_datetime_string_from_unix_time(info.modified_at + bias, true)
	_expect(row.get_node("Details/Town").text.contains(info.town_name) and info.created_at > 0
		and dates.text.contains("创建 " + created) and dates.text.contains("上次保存 " + modified),
		row_name + " shows town and both local timestamps")


func _enter_town(action: String) -> bool:
	var music = current_scene.get_node("BackgroundMusic")
	music.set_music_volume(0.31)
	music.seek(4.0)
	await create_timer(0.1).timeout
	var track: Dictionary = music.get_music_state()
	_expect(music.playing and music.get_playback_position() >= 3.9, action + " starts with live music")
	if action == "ContinueButton":
		# Leave during the first threaded poster request, without waiting for it to finish.
		for step in 21:
			current_scene._process(0.1)
	_press(action)
	await scene_changed
	var page = current_scene
	if page.scene_file_path != LOADING:
		return false
	page.set_process(false)
	_expect(page._load_requested, action + " requested threaded load")
	_check_music(track, action + " loading")
	# Delay polling, not the resource loader. Time on screen must not count as time ready.
	page.auto_load_target = false
	page.advance_transition(0.75)
	page.auto_load_target = true
	while not page.get_loading_state().target_ready:
		page.advance_transition(0.0)
		if page.get_loading_state().load_failed:
			return false
		await process_frame
	if action == "ConfirmNewTown":
		_expect(FileAccess.get_file_as_string(AUTO) == BROKEN, "defer replacing old save until scene commit")
		page.advance_transition(2.99 - page.get_loading_state().elapsed)
		_expect(page.get_loading_state().phase != "finishing", "no automatic exit before three seconds")
		page.advance_transition(0.02)
	else:
		var mouse := action == "LoadSlot_3"
		page.advance_transition(0.49)
		_expect(not page.get_loading_state().skip_hint_visible, action + " waits half a second after readiness")
		_skip(mouse)
		_expect(page.get_loading_state().phase != "finishing", action + " ignores early input")
		page.advance_transition(0.02)
		_expect(page.get_loading_state().skip_hint_visible, action + " offers skip after readiness")
		_skip(mouse)
	_expect(page.get_loading_state().phase == "finishing", action + " starts exit fade")
	page.advance_transition(0.4)
	if page.get_loading_state().load_failed:
		return false
	await scene_changed
	if current_scene.scene_file_path != MAIN:
		return false
	# Let Main complete its deferred HUD and layout registration before switching away.
	for frame in 4:
		await process_frame
	if action == "ContinueButton":
		_expect(not ResourceLoader.has_cached(OPENING) and not ResourceLoader.has_cached(
			"res://assets/ui/processed/town-gallery/town-01.png"), "leaving title releases in-flight posters")
	_check_music(track, action + " Main")
	var expected := "自动档小镇" if action in ["ContinueButton", "LoadAutoSlot_1"] else TOWN
	_expect(current_scene._economy.get_town_snapshot().town_name == expected and current_scene.save_path == AUTO, action + " reaches Main with correct town")
	return true


func _check_music(track: Dictionary, stage: String) -> void:
	var music = current_scene.get_node("BackgroundMusic")
	var state: Dictionary = music.get_music_state()
	_expect(music.playing and state.index == track.index and is_equal_approx(state.volume, 0.31) and music.get_playback_position() >= 3.9, stage + " keeps track, gain and playhead")


func _press(button_name: String) -> void:
	var button := current_scene.find_child(button_name, true, false) as Button
	_expect(button.is_visible_in_tree() and not button.disabled, button_name + " available")
	button.pressed.emit()


func _skip(mouse: bool) -> void:
	var event = InputEventMouseButton.new() if mouse else InputEventKey.new()
	if mouse:
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = Vector2(240, 260)
	else:
		event.keycode = KEY_SPACE
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)
