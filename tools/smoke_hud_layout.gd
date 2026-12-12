extends SceneTree

## Run in an isolated user profile so Main loads the default world and F10 layout.
const MainScene := preload("res://src/main.tscn")
const PanelAssets := preload("res://src/ui/panel_assets.gd")
const PANEL_PREFIX := "ui.panel-kit-v2."
const SCROLLER_PATH := "BottomPanel/Margin/Content/ItemBarScrollerWrapper/ItemBarScroller"

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	node_added.connect(preload("res://tools/smoke_game_save.gd").silence_fixture_music)
	for viewport_size in [Vector2i(1980, 1080), Vector2i(1000, 720)]:
		await _check_viewport(viewport_size)
	await _check_live_resize()
	print("smoke_hud_layout: %d failure(s)" % _failures)
	quit(1 if _failures else 0)


func _check_live_resize() -> void:
	root.content_scale_size = Vector2i(1980, 1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.size = Vector2i(1280, 720)
	var main := MainScene.instantiate()
	main.save_path = "user://hud-live-resize.json"
	root.add_child(main)
	for frame in 12:
		await process_frame
	var hud := main.get_node("HUD")
	var editor := hud.get_node("UiLayoutEditor")
	var board := hud.get_node("TopResourceBoard") as Control
	var map := hud.get("_minimap_surface") as Control
	var tray := hud.get_node("BottomPanel") as Control
	var drawer := hud.get_node("InspectionPanel") as InspectionPanel
	for pixels in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1440, 900), Vector2i(1920, 1080),
			Vector2i(2560, 1440), Vector2i(3440, 1440), Vector2i(1280, 720)]:
		root.size = pixels
		for frame in 4:
			await process_frame
		var canvas := root.get_visible_rect()
		_expect(root.get_oversampling() >= 1.0, "small canvas retains native glyph sampling")
		print("resize ", pixels, " canvas ", canvas.size, " board ", board.get_global_rect(), " map ", map.get_global_rect())
		for panel in [board, map]:
			_expect(absf(panel.get_global_rect().end.x - canvas.end.x + 24) < 1, "%s right dock at %s" % [panel.name, pixels])
		_expect(not tray.get_global_rect().intersects(hud.get_node("HintPanel").get_global_rect()), "log clears tray at %s" % pixels)
		_expect(absf(tray.get_global_rect().end.y - canvas.end.y + 24) < 1, "tray bottom dock at %s" % pixels)
		_expect(not drawer.is_expanded() and drawer.get_global_rect().end.x <= 1, "drawer stays folded")
		_check_messages(hud)
		_check_music(hud, canvas)
		_check_monitor(hud, canvas)
	drawer.set_expanded(true, false)
	editor.move_root_to("TopResourceBoard", Vector2(800, 80))
	editor.move_root_to("BottomPanel", Vector2(140, 750))
	var saved: Dictionary = editor.get_layout_snapshot().components
	_expect(saved.TopResourceBoard.custom_transform and not saved.Minimap.custom_transform, "save distinguishes manual and docked roots")
	root.size = Vector2i(3440, 1440)
	await process_frame
	_expect(board.global_position.is_equal_approx(Vector2(800, 80)) and tray.global_position.is_equal_approx(Vector2(140, 750)), "live F10 edits survive resize")
	_expect(drawer.is_expanded() and drawer.get_global_rect().position.x > 0, "open drawer stays open")
	editor.reset_to_defaults()
	_expect(absf(board.get_global_rect().end.x - 2556) < 1, "reset uses new canvas")
	# 旧版没有 custom_transform。模拟一份手调小地图的旧档，再回切并载入新版快照。
	saved.Minimap.erase("custom_transform")
	saved.Minimap.position = [600, 220]
	editor.set("_saved_components", saved)
	editor.call("_apply_saved_roots")
	root.size = Vector2i(1280, 720)
	await process_frame
	_expect(map.global_position.is_equal_approx(Vector2(600, 220)), "legacy manual transform survives return")
	_expect(board.global_position.is_equal_approx(Vector2(800, 80)), "saved manual transform survives return")
	main.queue_free()
	await process_frame


func _check_viewport(viewport_size: Vector2i) -> void:
	print("Checking HUD at %s" % viewport_size)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = viewport_size
	root.content_scale_size = viewport_size
	var main := MainScene.instantiate()
	main.save_path = "user://hud-layout-%d.json" % viewport_size.x
	root.add_child(main)
	for _frame in 12:
		await process_frame
	var hud := main.get_node("HUD")
	var viewport_rect := root.get_visible_rect()
	_expect(viewport_rect.size.is_equal_approx(Vector2(viewport_size)), "uses the requested logical viewport")
	_check_messages(hud)
	_check_resources(hud)
	_check_music(hud, viewport_rect)
	_check_tray(hud, viewport_rect)
	_check_monitor(hud, viewport_rect)
	_check_construction_overlay(hud)
	main.queue_free()
	await process_frame


func _check_messages(hud: Node) -> void:
	var panel := hud.get_node("HintPanel") as Control
	var header := panel.get_node("HintContent/HistoryHeader") as Control
	var history := panel.get_node("HintContent/LogScroll") as ScrollContainer
	var status := panel.get_node("HintContent/StatusLabel") as Label
	var safe_rect := _safe_rect(panel, "messages")
	_expect(panel.visible and panel.size.is_equal_approx(PanelAssets.size(PANEL_PREFIX + "messages")), "messages retain the native aspect ratio")
	_expect(not panel.get_node("Hint").visible, "legacy hint label is a text source")
	for region in [header, history, status]:
		_expect(region.size.y > 0.0 and _encloses(safe_rect, region.get_global_rect()), "%s fits the message safe area" % region.name)
	_expect(header.get_global_rect().end.y <= history.get_global_rect().position.y, "history starts below the header")
	_expect(history.get_global_rect().end.y <= status.get_global_rect().position.y, "status starts below the history")
	_expect(history.mouse_filter == Control.MOUSE_FILTER_STOP and not history.mouse_force_pass_scroll_events, "history owns scroll events")
	var inspection := hud.get_node("InspectionPanel") as InspectionPanel
	var message_rect := panel.get_global_rect()
	# The default drawer is folded. Measure its two edges in the expanded state.
	inspection.set_expanded(true, false)
	var expanded_rect := inspection.get_global_rect()
	_expect(is_equal_approx(message_rect.position.x, expanded_rect.position.x)
		and is_equal_approx(message_rect.end.x, expanded_rect.end.x), "messages align to both expanded detail edges (%s, %s)" % [message_rect, expanded_rect])
	_expect(not message_rect.intersects(expanded_rect), "messages and expanded detail do not overlap")
	inspection.set_expanded(false, false)
	var collapsed_rect := inspection.get_global_rect()
	var handle := inspection.get_node("DrawerToggle") as Control
	_expect(collapsed_rect.position.x < 0.0 and _encloses(root.get_visible_rect(), handle.get_global_rect()), "collapsed detail keeps its handle inside the viewport")
	_expect(message_rect.is_equal_approx(panel.get_global_rect()) and not message_rect.intersects(collapsed_rect), "folding detail leaves messages in place")


func _check_resources(hud: Node) -> void:
	var panel := hud.get_node("TopResourceBoard") as Control
	var grid := panel.get_node("Content/ResourceStrip") as GridContainer
	var safe_rect := _safe_rect(panel, "resources")
	_expect(panel.visible and grid.columns == 3 and grid.get_child_count() == 17, "resources use three columns and six rows")
	_expect(_encloses(safe_rect, grid.get_global_rect()), "resource grid fits the parchment safe area")
	for entry: Control in grid.get_children():
		var icon := entry.get_node("IconBox") as Control
		var amount := entry.get_node("Values/Amount") as Label
		var rate := entry.get_node("Values/Rate") as Label
		var card_rect := entry.get_global_rect()
		_expect(_encloses(safe_rect, card_rect) and _encloses(card_rect, icon.get_global_rect())
			and _encloses(card_rect, amount.get_global_rect()) and _encloses(card_rect, rate.get_global_rect()), "%s stays inside its slot" % entry.name)
		_expect(icon.get_global_rect().end.x <= amount.get_global_rect().position.x
			and amount.get_global_rect().end.y <= rate.get_global_rect().position.y, "%s keeps the icon beside amount over rate" % entry.name)


func _check_music(hud: Node, viewport_rect: Rect2) -> void:
	var music := hud.get_node("MusicPlayer") as Control
	var minimap := hud.get_node("Minimap") as Control
	var settings := hud.get_node("SettingsEntry") as Control
	var music_rect := music.get_global_rect()
	_expect(music.visible and music.size.is_equal_approx(PanelAssets.size(PANEL_PREFIX + "music")), "music uses its native visible footprint")
	_expect(_encloses(viewport_rect, music_rect) and music_rect.position.y >= minimap.get_global_rect().end.y, "music fits below the minimap")
	_expect(not music_rect.intersects(settings.get_global_rect()), "music and settings hit areas do not overlap")
	var safe_rect := _safe_rect(music, "music")
	for path in ["Content/Transport/TrackRow", "Content/Transport/PlaybackProgress", "Content/Transport/Controls", "Content/VolumeColumn"]:
		var control := music.get_node(path) as Control
		_expect(_encloses(safe_rect, control.get_global_rect()), "%s fits the music safe area" % path)
	var slider := music.get_node("Content/VolumeColumn/Volume") as VSlider
	_expect(slider.min_value == 0.0 and slider.max_value == 1.0, "volume spans 0 to 1")
	var player := hud.get_parent().get_node("BackgroundMusic")
	var state: Dictionary = player.call("get_music_state")
	_expect(absf(slider.value - float(state["volume"])) <= slider.step * 0.5, "slider reflects the backend volume")


func _check_tray(hud: Node, viewport_rect: Rect2) -> void:
	var tray := hud.get_node("BottomPanel") as Control
	var rail := hud.get_node("Backdrop/BuildTabs/BuildTabRail") as Control
	var scroller := hud.get_node(SCROLLER_PATH) as ScrollContainer
	var item_bar := scroller.get_node("ItemBar") as HBoxContainer
	var safe_rect := _safe_rect(tray, "build-tray")
	_expect(tray.visible and _encloses(viewport_rect, tray.get_global_rect()), "construction tray fits the viewport")
	# 适配 4 页签建造栏（基础/生产/存储/贸易），同步校验四个类别在纵轨内居中。
	var base_rect := (rail.get_node("BuildTab_base") as Button).get_global_rect()
	var production_rect := (rail.get_node("BuildTab_production") as Button).get_global_rect()
	var storage_rect := (rail.get_node("BuildTab_storage") as Button).get_global_rect()
	var trade_rect := (rail.get_node("BuildTab_trade") as Button).get_global_rect()
	var tabs_rect := base_rect.merge(production_rect).merge(storage_rect).merge(trade_rect)
	_expect(rail.get_child_count() == 4 and _encloses(safe_rect, rail.get_global_rect())
		and absf(tabs_rect.get_center().y - rail.get_global_rect().get_center().y) <= 1.0, "the four categories fit in the center of the tray rail")
	for tab: Button in rail.get_children():
		var icon := tab.get_node("Icon") as TextureRect
		var label := tab.get_node("Label") as Label
		_expect(icon.texture != null and icon.size == Vector2(24.0, 24.0)
			and icon.get_global_rect().end.x <= label.get_global_rect().position.x, "%s has an undistorted icon beside its label" % tab.name)
	_expect(_encloses(safe_rect, scroller.get_global_rect())
		and not scroller.get_global_rect().intersects(rail.get_global_rect()), "card scroll window fits beside the categories")
	var first_card := item_bar.get_child(0) as Button if item_bar.get_child_count() > 0 else null
	_expect(first_card != null and first_card.is_visible_in_tree()
		and _encloses(scroller.get_global_rect(), first_card.get_global_rect()), "first build card is visible inside its scroll window")


func _check_monitor(hud: Node, viewport_rect: Rect2) -> void:
	var monitor := hud.get_node("WorkerMonitor") as Control
	var monitor_rect := monitor.get_global_rect()
	_expect(monitor.visible and _encloses(viewport_rect, monitor_rect), "worker monitor fits the right rail")
	_expect(_encloses(_safe_rect(monitor, "dialog"), (monitor.get_node("Content/Monitor") as Control).get_global_rect()), "worker monitor fits its paper safe area")
	for region in ["TopResourceBoard", "Minimap", "MusicPlayer", "SettingsEntry", "BottomPanel", "HintPanel"]:
		_expect(not monitor_rect.intersects((hud.get_node(region) as Control).get_global_rect()), "worker monitor leaves %s clear" % region)
	_expect(not hud.has_node("AutoGatherToggle"), "right rail has no automatic gathering switch")


func _check_construction_overlay(hud: Node) -> void:
	var main := hud.get_parent()
	var base_tab := hud.get_node("Backdrop/BuildTabs/BuildTabRail/BuildTab_base") as Button
	var settings := hud.get_node("SettingsEntry") as Button
	var menu := hud.get_node("ShortcutMenuOverlay") as Control
	var slots := hud.get_node("SaveSlotsPanel") as Window
	var save_entry := menu.find_child("Slots", true, false) as Button
	var close_menu := menu.find_child("Settings", true, false) as Button
	var info := hud.get_node("ConstructionInfo") as Control
	base_tab.pressed.emit()
	var selected_index: int = main.get("_selected_index")
	_expect(selected_index >= 0 and main.get("_preview_enabled"), "base tab activates a construction preview")
	if selected_index < 0:
		return
	main.call("_refresh_preview_construction_info")
	_expect(info.visible, "active preview shows construction info before opening a dialog")

	settings.pressed.emit()
	main.call("_refresh_preview_construction_info")
	_expect(menu.visible and not info.visible, "settings covers construction info even after a preview refresh")
	close_menu.pressed.emit()
	_expect(not menu.visible and info.visible, "closing settings restores active construction info")

	settings.pressed.emit()
	save_entry.pressed.emit()
	main.call("_refresh_preview_construction_info")
	_expect(slots.visible and not menu.visible and not info.visible, "construction info stays hidden when settings hands off to save slots")
	slots.hide()
	_expect(menu.visible and paused and not info.visible, "closing save slots returns to paused settings over construction info")
	close_menu.pressed.emit()
	_expect(not menu.visible and info.visible and main.get("_preview_enabled") and main.get("_selected_index") == selected_index, "closing settings after save slots restores info and preserves the preview selection")

	slots.call("open")
	main.call("_exit_build_mode")
	slots.hide()
	_expect(not info.visible, "closing save slots after canceling construction does not restore stale info")


func _safe_rect(panel: Control, panel_name: String) -> Rect2:
	var insets := PanelAssets.insets(PANEL_PREFIX + panel_name)
	var rect := panel.get_global_rect()
	return rect.grow_individual(-insets.x * panel.scale.x, -insets.y * panel.scale.y,
		-insets.z * panel.scale.x, -insets.w * panel.scale.y)


func _encloses(outer: Rect2, inner: Rect2) -> bool:
	return outer.grow(0.1).encloses(inner)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: %s" % message)
