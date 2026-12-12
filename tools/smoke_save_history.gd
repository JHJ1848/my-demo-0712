extends SceneTree

## 在专属 user:// 通过正式计时器、写入队列、存档菜单与换场验证历史。
const Catalog := preload("res://src/world/save_catalog.gd")
const Fixture := preload("res://tools/smoke_ui_layout.gd")
const TitleSmoke := preload("res://tools/smoke_title_loading.gd")
const HOT := Catalog.DEFAULT_PATH
const LARGE := "user://large.json"
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := Fixture.create_fixture_user_dir()
	if folder.is_empty():
		quit(1)
		return
	create_timer(60, true, false, true).timeout.connect(func(): quit(2))
	var errors := TitleSmoke.SceneErrors.new()
	OS.add_logger(errors)
	node_added.connect(preload("res://tools/smoke_game_save.gd").silence_fixture_music)
	root.gui_embed_subwindows = true
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1000, 720)
	paused = true
	var main := preload("res://src/main.tscn").instantiate()
	main.generation_seed = 712
	root.add_child(main)
	current_scene = main
	await _settle()
	_check(await _test(main) == true, "history test reached restored scene")
	if current_scene:
		unload_current_scene()
	await create_timer(0.25).timeout
	for base in [HOT, LARGE]:
		var dir := ProjectSettings.globalize_path(Catalog.history_dir(base))
		if DirAccess.dir_exists_absolute(dir):
			for file in DirAccess.get_files_at(dir):
				DirAccess.remove_absolute(dir.path_join(file))
			_check(DirAccess.remove_absolute(dir) == OK, "remove isolated history " + base)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	_check(DirAccess.remove_absolute(folder) == OK, "remove private saves")
	OS.remove_logger(errors)
	_check(not errors.failed, "no engine or script errors")
	print("smoke_save_history: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _test(main: Node) -> bool:
	var timer: Timer = main._save_timer
	_check(timer.wait_time == 300 and not timer.one_shot and not timer.is_stopped(), "repeating five-minute timer started")
	_check(main.get_auto_save_slots().is_empty(), "fresh town has no history")
	main._economy.set_town_name("长期镇")
	_check(main.save_game_slot(5).ok, "save slot five")
	var saved: Dictionary = main.get_save_slots()[4]
	await create_timer(1.05).timeout
	main._economy.set_town_name("长期新镇")
	_check(main.save_game_slot(5).ok, "overwrite slot five")
	var manual: Dictionary = main.get_save_slots()[4]
	_check(saved.created_at > 0 and manual.created_at == saved.created_at and manual.modified_at > saved.modified_at
		and manual.town_name == "长期新镇", "overwrite preserves creation time and advances last save")
	var manual_hash := FileAccess.get_sha256(manual.path)
	# 保留完整地物、工人和状态，仅去掉新格式的首行摘要以复现旧档。
	var raw := FileAccess.get_file_as_string(manual.path)
	var old := Catalog.manual_path(Catalog.LEGACY_PATH, 3)
	_write(old, Catalog.PREFIX + raw.substr(raw.find("\n") + 1))
	var legacy: Dictionary = main.get_save_slots()[2]
	_check(legacy.valid and legacy.town_name == manual.town_name and legacy.created_at == 0
		and legacy.modified_at > 0, "legacy slot shows unknown creation and file modification time")
	var first := ""
	var sentinel := Catalog.history_dir(HOT).path_join("auto-0000000000000000001.json")
	for i in range(1, 12):
		main._economy.set_town_name("河谷镇%d" % i)
		timer.timeout.emit()
		main._registry.flush_async_saves()
		var rows: Array[Dictionary] = main.get_auto_save_slots()
		if not _check(rows.size() == mini(i, 10) and rows[0].town_name == "河谷镇%d" % i
			and rows[0].modified_at >= rows[0].created_at and rows[0].created_at > 0, "periodic snapshot %d" % i):
			return false
		if i == 1:
			first = rows[0].path
			_write(sentinel, raw)
	var history: Array[Dictionary] = main.get_auto_save_slots()
	for i in history.size():
		_check(history[i].valid and history[i].town_name == "河谷镇%d" % (11 - i), "newest first, row %d" % i)
	_check(not FileAccess.file_exists(first) and FileAccess.get_sha256(sentinel) == manual_hash, "prune only owned history")
	var hot_hash := FileAccess.get_sha256(HOT)
	_check(Catalog.probe(HOT).town_name == "河谷镇11", "periodic save also updates active town")
	for path in [manual.path, first, sentinel, Catalog.history_dir(HOT).path_join("../" + HOT.get_file())]:
		_check(not main.load_auto_slot(path).ok, "reject stale or non-history path " + path)
	# 同长度损坏不能依赖摘要判断，加载时必须完整校验。
	var broken: String = history[4].path
	var text := FileAccess.get_file_as_string(broken)
	_write(broken, text.left(-1) + "!")
	_check(not main.load_auto_slot(broken).ok and FileAccess.get_sha256(HOT) == hot_hash, "invalid body cannot replace active town")
	_write(broken, text)
	_check_large_saves(main)
	main.hud.get_node("SettingsEntry").pressed.emit()
	main.hud.get_node("ShortcutMenuOverlay").actions.get_node("Slots").pressed.emit()
	await _settle()
	var panel: Window = main.hud.get_node("SaveSlotsPanel")
	var newest := panel.find_child("AutoSlot1", true, false)
	var oldest := panel.find_child("AutoSlot10", true, false)
	var fifth := panel.find_child("Slot5", true, false)
	var upper: ScrollContainer = newest.get_parent().get_parent()
	var lower: ScrollContainer = fifth.get_parent().get_parent()
	_check(panel.visible and upper.get_global_rect().end.y <= lower.get_global_rect().position.y
		and fifth.get_parent().get_child_count() == 5, "history above five fixed slots")
	_check_row(newest, history[0])
	_check_row(fifth, manual)
	_check(not oldest.has_node("Save") and fifth.has_node("Save"), "only permanent slots can be overwritten")
	upper.ensure_control_visible(oldest)
	lower.ensure_control_visible(fifth)
	await _settle()
	_check(upper.scroll_vertical > 0 and upper.get_global_rect().encloses(oldest.get_node("Load").get_global_rect())
		and lower.get_global_rect().encloses(fifth.get_node("Save").get_global_rect()), "both last rows reachable independently")
	oldest.get_node("Load").pressed.emit()
	_check(panel._confirmation.visible and panel._confirmation.dialog_text.contains("河谷镇2"), "confirm selected history by name")
	panel._confirmation.confirmed.emit()
	await scene_changed
	await _settle()
	_check(current_scene._economy.get_town_snapshot().town_name == "河谷镇2" and Catalog.probe(HOT).town_name == "河谷镇2",
		"history restored through menu and installed as hot save")
	_check(FileAccess.get_sha256(manual.path) == manual_hash and current_scene.get_auto_save_slots().size() == 10,
		"restoring preserves permanent save and history")
	return true


func _check_large_saves(main: Node) -> void:
	# 以独立注册表扩大真实档的元数据，不改变待验证的主场景及其历史。
	var registry := preload("res://src/world/world_element_registry.gd").new()
	_check(registry.load(HOT).ok, "read town for byte-budget test")
	var meta: Dictionary = registry.get_element(Catalog.STATE_ID).metadata
	meta["notes"] = "x".repeat(8 * 1024 * 1024)
	_check(registry.update(Catalog.STATE_ID, {"metadata": meta}).ok, "large state encoded")
	for i in 9:
		registry.save_history_async(LARGE)
	registry.flush_async_saves()
	var rows := Catalog.auto_slots(LARGE)
	_check(rows.size() == 7 and main.get_auto_save_slots().size() == 10, "64 MiB budget retains seven 8+ MiB saves only in their own town")


func _check_row(row: Node, data: Dictionary) -> void:
	var bias := int(Time.get_time_zone_from_system().bias) * 60
	var label: String = row.get_node("Labels/Timestamp").text
	_check(row.get_node("Labels/SlotName").text.contains(data.town_name)
		and label.contains("创建 " + Time.get_datetime_string_from_unix_time(data.created_at + bias, true))
		and label.contains("上次保存 " + Time.get_datetime_string_from_unix_time(data.modified_at + bias, true)), "local dates and name " + data.town_name)


func _write(path: String, body: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(body)


func _settle() -> void:
	for frame in 6:
		await process_frame


func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + message)
	return ok
