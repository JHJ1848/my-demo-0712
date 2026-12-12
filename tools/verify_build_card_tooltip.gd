extends SceneTree

## 实际指针移入、解锁前后卡片与落位。仅在可见窗口留图。
const MainScene := preload("res://src/main.tscn")
const Fixture := preload("res://tools/smoke_ui_layout.gd")
const OUTPUT := "res://artifacts/screenshots/save-1212/"
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var folder := Fixture.create_fixture_user_dir()
	if folder.is_empty():
		quit(1)
		return
	create_timer(40, true, false, true).timeout.connect(func(): quit(2))
	node_added.connect(preload("res://tools/smoke_game_save.gd").silence_fixture_music)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	root.notify_mouse_entered()
	var main := MainScene.instantiate()
	main.generation_seed = 712
	root.add_child(main)
	main._simulation_speed.select(0)
	for frame in 8:
		await process_frame
	var house: Button = main.item_bar.get_node("BuildCard_0")
	var kitchen: Button = main.item_bar.get_node("BuildCard_2")
	var tooltip: PanelContainer = main.hud.find_child("BuildCardTooltip", true, false)
	_expect(house.is_visible_in_tree() and not house.disabled and house.tooltip_text.is_empty(), "residence uses immediate custom tooltip")
	_check_art(house, 0, false)
	_check_art(kitchen, 2, true)
	_move(house.get_global_rect().get_center())
	await process_frame
	_check_tip(tooltip, house, main._building_definitions[0], "")
	await _capture("residence")
	_move(root.get_visible_rect().get_center())
	await process_frame
	_expect(not tooltip.visible, "tooltip hides on exit")
	_move(kitchen.get_global_rect().get_center())
	await process_frame
	_check_tip(tooltip, kitchen, main._building_definitions[2], "需先建成牧场")
	_click(kitchen.get_global_rect().get_center())
	_expect(not main._preview_enabled, "locked kitchen blocks placement")
	await _capture("kitchen-locked")
	# 预置建筑用真实工地及收料接口加速完工，不直接改动解锁标记。
	if _build_prerequisites(main):
		await process_frame
		_check_art(kitchen, 2, false)
		_move(house.get_global_rect().get_center())
		_move(kitchen.get_global_rect().get_center())
		await process_frame
		_check_tip(tooltip, kitchen, main._building_definitions[2], "")
		await _capture("kitchen-unlocked")
		_click(kitchen.get_global_rect().get_center())
		_expect(main._preview_enabled and main._selected_index == 2 and not tooltip.visible, "unlocked kitchen enters placement mode")
		var point: Vector2 = main.camera.world_to_screen(main.grid.cell_to_world_center(Vector2i(10, 0)))
		_move(point)
		await process_frame
		_click(point)
		await process_frame
		var site: Dictionary = main.grid.get_placement_at(Vector2i(10, 0))
		_expect(not site.is_empty() and site.metadata.definition_index == 2 and not main._preview_enabled, "real world click places kitchen")
	await create_timer(0.65).timeout
	_expect(Fixture.close_fixture(main, folder), "private fixture removed")
	await process_frame
	quit(1 if _failures else 0)


func _build_prerequisites(main: Node) -> bool:
	var sites := {0: Vector2i(-16, -16), 13: Vector2i(5, -16), 1: Vector2i(-16, 5), 17: Vector2i(5, 5)}
	for index in sites:
		var result: Dictionary = main._commit_building_placement(index, sites[index], false)
		if not _expect(result.ok, "open prerequisite worksite %s" % index):
			return false
		var id: int = result.placement_id
		var bill: Dictionary = main.get_construction_status(id).materials_needed
		main._economy.refund(bill)
		for resource in bill:
			var cargo: Dictionary = main.pickup_construction_material(id, 1000)
			main.deliver_construction_material(id, cargo)
		if not _expect(main.advance_building_construction(id, main._placed_buildings[id].work_seconds) and not main._economy.get_building_snapshot(id).is_constructing, "finish prerequisite %s" % index):
			return false
	return true


func _check_art(card: Button, index: int, locked: bool) -> void:
	var art: TextureRect = card.get_node("Artwork")
	var stem := "building-%02d-" % index
	_expect(art.texture.resource_path.get_file() in [stem + "compact.png", stem + "standard.png"], "correct thumbnail " + stem)
	var image := art.texture.get_image()
	_expect(image.get_pixel(0, 0).a == 0 and image.get_used_rect().has_area() and card.modulate == Color.WHITE
		and art.self_modulate == (Color.BLACK if locked else Color.WHITE) and card.disabled == locked, "silhouette uses original alpha and unlocked art is untinted")


func _check_tip(tip: PanelContainer, card: Button, definition: Dictionary, reason: String) -> void:
	_expect(tip.is_visible_in_tree() and tip.get_global_rect().end.y <= card.get_global_rect().position.y, "hover tooltip immediately above " + definition.name)
	var icons := tip.find_children("*", "TextureRect", true, false)
	var labels := tip.find_children("*", "Label", true, false)
	var cost: Dictionary = definition.cost
	var caption: String = definition.name if reason.is_empty() else definition.name + "\n" + reason
	_expect(labels.size() == 1 + cost.size() and labels[0].text == caption, "tooltip caption " + caption)
	if _expect(icons.size() == cost.size() and labels.size() == 1 + cost.size(), "one icon and amount per material"):
		for i in cost.size():
			_expect(icons[i].texture != null and labels[i + 1].text == str(cost.values()[i]), "material " + str(cost.keys()[i]))


func _move(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	root.push_input(event, true)


func _click(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event, true)


func _capture(key: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	_expect(root.get_texture().get_image().save_png(OUTPUT + key + ".png") == OK, "capture " + key)


func _expect(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: " + message)
	else:
		_failures += 1
		printerr("FAIL: " + message)
	return condition
