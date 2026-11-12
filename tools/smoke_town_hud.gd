extends SceneTree

## Run with an isolated APPDATA. Uses the real Main scene and real save-slot actions.
const MainScene := preload("res://src/main.tscn")
const WORKERS := "WorkerMonitor/Content/Monitor"
const RAIL := "Backdrop/BuildTabs/BuildTabRail"

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size = Vector2i(1980, 1080)
	root.size = root.content_scale_size
	var main := MainScene.instantiate()
	main.save_path = "user://town-hud-smoke.json"
	root.add_child(main)
	current_scene = main
	for _frame in 12:
		await process_frame
	var hud := main.get_node("HUD")
	var economy: Node = main.get("_economy")
	_check_progress(hud, economy)
	await _check_monitor(main, hud, economy)
	await _check_art_tiers(main, hud)
	await _check_save_slots(main, hud, economy)
	print("smoke_town_hud: %d failure(s)" % _failures)
	quit(1 if _failures else 0)


func _check_progress(hud: Node, economy: Node) -> void:
	var title := hud.get_node("TitlePlaque/Margin/Title") as Label
	var progress := hud.get_node("TownProgress") as Control
	var level := progress.find_child("Level", true, false) as Label
	var exp := progress.find_child("Experience", true, false) as Label
	var bar := progress.find_child("ExperienceBar", true, false) as ProgressBar
	economy.call("set_town_name", "河湾镇")
	economy.call("add_town_exp", 110)
	_expect(title.text == "河湾镇" and level.text.begins_with("等级 2"), "town signal updates title and level")
	_expect(exp.text == "10 / 240 经验" and bar.value == 10.0 and bar.max_value == 240.0, "experience projects the next threshold")
	economy.call("add_town_exp", 2000)
	_expect(exp.text == "已满级" and bar.value == bar.max_value, "max-level experience uses a full bar")


func _check_monitor(main: Node, hud: Node, economy: Node) -> void:
	var monitor := hud.get_node(WORKERS)
	var list := monitor.get_node("WorkersPage/Rows")
	var original := list.get_child(1)
	var workers: Array[Dictionary] = main.call("get_worker_monitor_rows")
	_expect(original.get_node("Name").text == workers[0]["display_name"]
		and original.get_node("Task").text == workers[0]["task"], "worker row reads real name and task")
	var many: Array[Dictionary] = []
	for index in 14:
		many.append(workers[index % workers.size()])
	monitor.call("refresh", main.call("get_town_automation_state"), many)
	await process_frame
	await process_frame
	var scroll := monitor.get_node("WorkersPage") as ScrollContainer
	var bar := scroll.get_v_scroll_bar()
	_expect(list.get_child(1) == original and list.get_child_count() >= 15 and bar.max_value > bar.page, "worker rows are reused and overflow scrolls")
	hud.call("refresh_town_monitor")
	_expect(not (list.get_child(14) as Control).visible, "unused worker rows are returned to the pool")

	var gather := hud.get_node("AutoGatherToggle") as Button
	var gather_status := gather.find_child("Status", true, false) as Label
	_expect(gather_status.text == "开" and gather.focus_mode != Control.FOCUS_NONE, "auto-gather defaults on and is keyboard reachable")
	gather.pressed.emit()
	_expect(gather_status.text == "关" and not main.call("get_town_automation_state")["auto_gather_enabled"], "auto-gather renders the committed off state")
	(monitor.get_node("Tabs/Todos") as Button).pressed.emit()
	var todo := monitor.get_node("TodosPage/Rows")
	var auto_build := todo.get_node("AutoBuild") as Button
	_expect(auto_build.text == "自动建造 · 关" and (todo.get_child(1) as Label).text == "暂无待办", "todo page shows its own off state and empty state")
	auto_build.button_pressed = true
	_expect(main.call("get_town_automation_state")["auto_build_enabled"] and auto_build.text.ends_with("开"), "auto-build renders the committed on state")
	auto_build.button_pressed = false
	var food: int = economy.call("get_snapshot")["food"]
	economy.call("charge", {"food": food})
	main.call("_refresh_town_automation")
	hud.call("refresh_town_monitor")
	var place := todo.find_child("Place", true, false) as Button
	_expect(place != null and not place.disabled, "food shortage exposes a kitchen placement suggestion")
	if place != null:
		place.pressed.emit()
		_expect(main.get("_preview_enabled") and main.get("_selected_index") == place.get_meta("definition_index"), "placement suggestion enters normal build preview")
	(monitor.get_node("Tabs/Workers") as Button).pressed.emit()
	_expect(scroll.visible and not monitor.get_node("TodosPage").visible, "switching away from todo preserves the worker entry")


func _check_art_tiers(main: Node, hud: Node) -> void:
	var rail := hud.get_node(RAIL)
	var portrait := hud.get_node(WORKERS + "/WorkersPage/Rows").get_child(1).get_node("Portrait") as TextureRect
	for physical_width in [1980, 1000, 1980]:
		root.size = Vector2i(physical_width, 1080 if physical_width == 1980 else 720)
		for _frame in 4:
			await process_frame
		var compact: bool = physical_width == 1000
		var icon := rail.get_node("BuildTab_base/Icon") as TextureRect
		_expect(icon.texture.get_size().x == (14.0 if compact else 24.0) and icon.size == Vector2(24, 24), "category art tier follows physical window %d" % physical_width)
		_expect(portrait.texture.get_size().x == (18.0 if compact else 32.0) and portrait.size.x == 32.0, "portrait art tier follows physical window %d" % physical_width)
		for tab_name in ["BuildTab_base", "BuildTab_production", "BuildTab_base"]:
			(rail.get_node(tab_name) as Button).pressed.emit()
			await process_frame
			var cards: Array = main.get("_card_buttons")
			var card := cards[0] as Button
			var art := card.get_node("Artwork") as TextureRect
			_expect(art.texture.get_size() == (Vector2(64, 58) if compact else Vector2(120, 108))
				and card.size == Vector2(120, 108) and card.modulate == Color.WHITE, "rebuilt %s card keeps its hot zone and full-color tier" % tab_name)
	var active_card: Button = main.get("_card_buttons")[0]
	var tooltip := hud.get_node("TooltipOverlay/BuildCardTooltip") as Control
	active_card.mouse_entered.emit()
	_expect(active_card.button_pressed and tooltip.visible, "active card retains its selection and immediate custom tooltip")
	active_card.mouse_exited.emit()
	_expect(not tooltip.visible, "leaving the card hides the custom tooltip")


func _check_save_slots(main: Node, hud: Node, economy: Node) -> void:
	var settings := hud.get_node("SettingsEntry") as Button
	var slots := hud.get_node("SaveSlotsPanel") as Window
	var confirm := slots.get_node("SlotConfirmation") as ConfirmationDialog
	var removal := hud.get_node("BuildingRemovalDialog") as ConfirmationDialog
	_expect(removal.title == "删除建筑" and removal.ok_button_text == "确认删除" and not removal.visible, "delete uses the shared confirmation vocabulary")
	var save_entry := hud.get_node("ShortcutMenuOverlay").find_child("Slots", true, false) as Button
	settings.pressed.emit()
	save_entry.pressed.emit()
	await process_frame
	var first := slots.find_child("Slot1", true, false)
	var third := slots.find_child("Slot3", true, false)
	var first_label := first.get_node("Labels/SlotName") as Label
	var save := first.get_node("Save") as Button
	var load_button := first.get_node("Load") as Button
	_expect(slots.visible and slots.exclusive and load_button.disabled and first_label.text.ends_with("空位"), "empty slot exposes save and disables load")
	save.pressed.emit()
	_expect(not confirm.visible and not load_button.disabled and first_label.text.contains("河湾镇")
		and not (first.get_node("Labels/Timestamp") as Label).text.is_empty(), "empty save refreshes title and timestamp without confirmation")

	economy.call("set_town_name", "覆盖后")
	save.pressed.emit()
	await process_frame
	_expect(confirm.visible and confirm.exclusive and confirm.gui_get_focus_owner() == confirm.get_cancel_button(), "overwrite is modal and focuses cancel")
	confirm.get_cancel_button().pressed.emit()
	await process_frame
	_expect(first_label.text.contains("河湾镇"), "cancel preserves the previous slot")
	save.pressed.emit()
	confirm.get_ok_button().pressed.emit()
	await process_frame
	_expect(first_label.text.contains("覆盖后"), "confirmed overwrite refreshes existing row")

	var damaged := FileAccess.open(main.call("_save_slot_path", 3), FileAccess.WRITE)
	damaged.store_string("{")
	damaged.close()
	slots.hide()
	slots.call("open")
	_expect(first == slots.find_child("Slot1", true, false)
		and (third.get_node("Load") as Button).disabled
		and (third.get_node("Labels/SlotName") as Label).text.ends_with("存档损坏"), "reopening reuses rows and labels a damaged slot")

	economy.call("set_town_name", "待切换")
	load_button.pressed.emit()
	await process_frame
	_expect(confirm.visible and confirm.title == "载入存档", "valid slot asks before loading")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	await process_frame
	_expect(not confirm.visible and slots.visible and current_scene == main
		and economy.call("get_town_snapshot")["town_name"] == "待切换", "Esc cancels only the active load confirmation")
	root.push_input(escape)
	await process_frame
	_expect(not slots.visible and main.get("_preview_enabled"), "Esc closes the list and does not cancel the build preview")
	slots.call("open")
	load_button.pressed.emit()
	await process_frame
	var previous_id := main.get_instance_id()
	confirm.get_ok_button().pressed.emit()
	await scene_changed
	for _frame in 8:
		await process_frame
	var restored := current_scene
	var title := restored.get_node("HUD/TitlePlaque/Margin/Title") as Label
	var gather := restored.get_node("HUD/AutoGatherToggle") as Button
	_expect(restored.get_instance_id() != previous_id and title.text == "覆盖后", "confirmed load replaces the scene and restores the saved HUD snapshot")
	_expect((gather.find_child("Status", true, false) as Label).text == "关", "loading syncs the saved auto-gather state immediately")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: %s" % message)
