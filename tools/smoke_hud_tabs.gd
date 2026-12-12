extends SceneTree

## HUD tab action names must stay aligned with the receiver bridge.
const MainScene := preload("res://src/main.tscn")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var fixture := preload("res://tools/smoke_ui_layout.gd")
	var folder := fixture.create_fixture_user_dir()
	if folder.is_empty():
		quit(1)
		return
	node_added.connect(preload("res://tools/smoke_game_save.gd").silence_fixture_music)
	root.size = Vector2i(1280, 720)
	var main := MainScene.instantiate()
	root.add_child(main)
	for _frame in 8:
		await process_frame
	var expected_tabs := {"base": "基础", "storage": "存储", "trade": "贸易", "production": "生产"}
	var expected_cards := {"base": [0, 2], "storage": [5], "trade": [15], "production": [1, 10, 13, 14, 16, 17]}
	var hud := main.get_node("HUD") as CanvasLayer
	var rail := hud.get_node("Backdrop/BuildTabs/BuildTabRail")
	for action: String in expected_tabs:
		(rail.get_node("BuildTab_" + action) as Button).pressed.emit()
		await process_frame
		await process_frame
		var selected := hud.get("_selected_build_tab") as Button
		var label := selected.get_node("Label") as Label
		_expect(main.get("_active_build_category") == expected_tabs[action] and label.text == expected_tabs[action], "%s action selects the matching visible tab" % action)
		var seen := []
		for card: Button in main.get("_card_buttons"):
			var art := card.get_node("Artwork") as TextureRect
			var window := card.get_parent().get_parent() as ScrollContainer
			seen.append(card.get_meta("definition_index"))
			_expect(art.texture != null and window.get_global_rect().grow(0.1).encloses(card.get_global_rect()), "%s has visible art and fits the tray" % card.name)
			var labels := card.find_children("*", "Label", true, false)
			var caption: String = main._building_definitions[seen.back()].name
			_expect(labels.size() == 1 and labels[0].text == caption and labels[0].is_visible_in_tree()
				and art.get_global_rect().end.y <= labels[0].get_global_rect().position.y + 0.1, caption + " has only its name below the art")
			_expect(card.modulate == Color.WHITE and art.self_modulate == (Color.BLACK if card.disabled else Color.WHITE),
				caption + " tints only locked artwork")
		seen.sort()
		_expect(seen == expected_cards[action], "%s exposes the current catalog" % action)
	var production_cards: Array = main.get("_card_buttons").duplicate()
	main.handle_ui_action("decoration")
	await process_frame
	_expect(not rail.has_node("BuildTab_decoration") and main.get("_active_build_category") == "生产"
		and main.get("_card_buttons") == production_cards, "decoration has no clickable tab and keeps the production cards")
	_expect(fixture.close_fixture(main, folder), "private tray fixture removed")
	await process_frame
	_finish()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
		return
	_failures += 1
	printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_hud_tabs: PASS")
		quit(0)
	else:
		printerr("smoke_hud_tabs: %d check(s) failed" % _failures)
		quit(1)
