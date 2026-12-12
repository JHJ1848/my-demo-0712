extends SceneTree

## Headless contract for the runtime HUD layout editor, using a private user://.
const MainScene := preload("res://src/main.tscn")
const LAYOUT_PATH := "user://ui_layout.json"
const VIEWPORT_SIZE := Vector2i(1280, 720)
const ROOT_COMPONENTS := [
	"TitlePlaque",
	"TopResourceBoard",
	"Minimap",
	"SettingsEntry",
	"MusicPlayer",
	"ShortcutMenuOverlay",
	"InspectionPanel",
	"HintPanel",
	"BottomPanel",
]

class ObservedLayoutEditor extends RuntimeUILayoutEditor:
	var drew_outline := false

	func _draw_selected_outline() -> bool:
		drew_outline = super()
		return drew_outline


var _failures := 0


func _initialize() -> void:
	root.size = VIEWPORT_SIZE
	root.content_scale_size = VIEWPORT_SIZE
	_run_checks()


## Redirect the editor's default layout, its sidecars and Main's saves before either enters the tree.
static func create_fixture_user_dir() -> String:
	var dir_name := "town-ui-smoke-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting("application/config/custom_user_dir_name", dir_name)
	var path := OS.get_user_data_dir()
	if path.get_file() != dir_name or DirAccess.make_dir_absolute(path) != OK:
		push_error("Could not create a private UI smoke directory: %s" % path)
		return ""
	return path


static func close_fixture(main: Node, path: String) -> bool:
	# Main flushes its scene save during _exit_tree. Remove only this run's files afterwards.
	main.free()
	for file_name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	if DirAccess.remove_absolute(path) != OK:
		push_error("Could not remove the private UI smoke directory: %s" % path)
		return false
	return true


func _run_checks() -> void:
	var fixture_dir := create_fixture_user_dir()
	if fixture_dir.is_empty():
		quit(1)
		return
	node_added.connect(preload("res://tools/smoke_game_save.gd").silence_fixture_music)
	node_added.connect(func(node: Node):
		if node.get_script() == preload("res://src/ui/ui_layout_editor.gd"):
			node.set_script(ObservedLayoutEditor))
	var main := MainScene.instantiate()
	main.save_path = "user://layout-smoke-town.json"
	root.add_child(main)
	var hud := main.get_node_or_null("HUD") as CanvasLayer
	_expect(hud != null, "main scene exposes HUD")
	if not hud:
		_finish(main, fixture_dir)
		return

	var editor: Control = null
	for _frame in 120:
		editor = hud.get_node_or_null("UiLayoutEditor") as Control
		if editor and _all_components_discoverable(hud):
			break
		await process_frame
	_expect(editor != null, "HUD layout editor is ready")
	for component_name in ROOT_COMPONENTS:
		_expect(_component_is_registered_or_discoverable(hud, editor, component_name), "%s is registered or discoverable" % component_name)
	if editor:
		await _test_editor_contract(editor, hud)
	_finish(main, fixture_dir)


func _all_components_discoverable(hud: CanvasLayer) -> bool:
	for component_name in ROOT_COMPONENTS:
		if not hud.find_child(component_name, true, false):
			return false
	return true


func _component_is_registered_or_discoverable(hud: CanvasLayer, editor: Control, component_name: String) -> bool:
	if editor and editor.has_method("get_registered_names"):
		var registered_names: Array = editor.call("get_registered_names")
		if registered_names.has(component_name):
			return true
	return hud.find_child(component_name, true, false) is Control


func _test_editor_contract(editor: Control, hud: CanvasLayer) -> void:
	_expect(editor.has_method("reset_to_defaults"), "layout editor exposes reset API")
	_expect(editor.has_method("save_layout") and editor.has_method("load_layout"), "layout editor exposes save/load APIs")
	_expect(editor.has_method("save_layout_to") and editor.has_method("get_save_feedback_text") and editor.has_method("is_save_feedback_visible"), "layout editor exposes save feedback contract")
	_expect(editor.has_method("get_layout_snapshot"), "layout editor exposes versioned snapshot API")
	_expect(editor.has_method("undo_layout") and editor.has_method("redo_layout"), "layout editor exposes undo/redo API")
	_expect(editor.has_method("get_undo_count") and editor.has_method("get_redo_count"), "layout editor exposes history counters")
	_expect(editor.has_method("is_editing_mode") and editor.has_method("set_editing_mode"), "layout editor exposes F10 state API")
	_expect(editor.has_method("get_visible_selection_outline_ids"), "layout editor exposes single selection overlay state")
	_expect(editor.has_method("move_root_to"), "layout editor exposes drag API")
	_expect(editor.has_method("resize_root_from_corner") and editor.has_method("hit_test_resize_handle"), "layout editor exposes corner-resize API")
	if not editor.has_method("reset_to_defaults") or not editor.has_method("save_layout") or not editor.has_method("load_layout") or not editor.has_method("resize_root_from_corner"):
		return

	editor.call("reset_to_defaults")
	await process_frame
	var minimap := hud.find_child("Minimap", true, false) as Control
	_expect(minimap != null, "Minimap is available for editor tests")
	if not minimap:
		return
	var default_position := minimap.global_position
	var default_scale := minimap.scale
	var default_visible := minimap.visible

	_test_f10_state(editor)
	_test_empty_canvas_click(editor)
	await _test_hierarchy_contract(editor, hud)
	_test_undo_redo_contract(editor, hud, hud.get_parent())
	_test_ctrl_s_input_isolation(editor, hud.get_parent())
	await _test_drag_and_handles(editor, minimap)
	_test_text_snap_and_reparent_contract(editor, hud)
	await _test_tree_parent_and_marquee_contract(editor, hud)
	await _test_texture_directory_and_container_detach(editor, hud)

	editor.call("reset_to_defaults")
	editor.call("move_root_to", "Minimap", Vector2(400.0, 180.0))
	var resize_target: Vector2 = editor.call("get_resize_handle_center", "Minimap", Vector2(-1, -1)) + Vector2(-minimap.size.x, -minimap.size.y)
	editor.call("resize_root_from_corner", "Minimap", Vector2(-1, -1), resize_target)
	await process_frame
	var saved_position := minimap.global_position
	var saved_scale := minimap.scale
	_expect(is_equal_approx(saved_scale.x, saved_scale.y), "saved resize keeps uniform scale")
	minimap.visible = not default_visible
	editor.call("save_layout")
	await process_frame
	_expect(editor.call("get_save_feedback_text") == "布局已保存\n%s" % ProjectSettings.globalize_path(LAYOUT_PATH), "save feedback names the persisted absolute path")
	_expect(editor.call("is_save_feedback_visible"), "save feedback is visible immediately")
	_expect(not bool(editor.get("_dirty")), "successful save clears the dirty state")
	editor.call("expire_save_feedback_for_testing")
	await process_frame
	_expect(not editor.call("is_save_feedback_visible"), "save feedback expires")
	_expect(not editor.call("save_layout_to", "user://ui_layout_missing_directory/save.json"), "save reports a write failure")
	_expect(editor.call("get_save_feedback_text").begins_with("布局保存失败"), "failed save feedback is explicit")

	var saved_layout := _read_layout_file()
	_expect(saved_layout.get("version", 0) == 3, "saved layout data uses version 3")
	var components: Dictionary = saved_layout.get("components", {})
	for component_name in ROOT_COMPONENTS:
		_expect(components.has(component_name), "saved layout includes %s" % component_name)
		if components.has(component_name):
			var component: Dictionary = components[component_name]
			_expect(component.has_all(["position", "scale", "visible", "children"]), "%s saves root transform and hierarchy children" % component_name)
	var viewport: Dictionary = saved_layout.get("viewport", {})
	_expect(viewport.has_all(["width", "height"]), "saved layout includes viewport reference")
	if editor.has_method("get_layout_snapshot"):
		var snapshot: Dictionary = editor.call("get_layout_snapshot")
		_expect(snapshot.get("version", 0) == 3, "layout snapshot uses version 3")

	minimap.global_position = default_position
	minimap.scale = default_scale
	minimap.visible = default_visible
	editor.call("load_layout")
	await process_frame
	_expect(_same_vector(minimap.global_position, saved_position), "load restores saved minimap position")
	_expect(_same_vector(minimap.scale, saved_scale), "load restores saved minimap scale")
	_expect(minimap.visible == (not default_visible), "load restores saved minimap visibility")

	editor.call("reset_to_defaults")
	await process_frame
	_expect(_same_vector(minimap.global_position, default_position), "reset restores authored minimap position")
	_expect(_same_vector(minimap.scale, default_scale), "reset restores authored minimap scale")
	_expect(minimap.visible == default_visible, "reset restores authored minimap visibility")
	_expect(bool(editor.get("_dirty")), "reset keeps a dirty in-memory state until the user saves")
	_test_interrupted_marquee(editor)
	await _test_rebuilt_card_save(editor, hud)


func _test_f10_state(editor: Control) -> void:
	_expect(not editor.call("is_editing_mode"), "editor starts outside F10 mode")
	var f10 := InputEventKey.new()
	f10.keycode = KEY_F10
	f10.pressed = true
	editor.call("_input", f10)
	_expect(editor.call("is_editing_mode"), "F10 enables editor mode")
	editor.call("_input", f10)
	_expect(not editor.call("is_editing_mode"), "F10 disables editor mode")


func _test_empty_canvas_click(editor: Control) -> void:
	editor.call("set_editing_mode", true)
	editor.call("select_root", "Minimap")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = editor.get_viewport_rect().get_center()
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)
	_expect(editor.call("get_selected_child_id").is_empty(), "empty canvas click clears child selection without starting a drag")
	_expect(not editor.get("_moving"), "empty canvas click leaves the editor outside drag state")
	editor.call("set_editing_mode", false)


func _test_interrupted_marquee(editor: Control) -> void:
	# F10 may be closed before the player releases the mouse. The next edit must start clean.
	editor.call("set_editing_mode", true)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = editor.get_viewport_rect().get_center()
	root.push_input(click, true)
	_expect(bool(editor.get("_marquee_active")), "holding the mouse on empty canvas starts a marquee")
	var f10 := InputEventKey.new()
	f10.pressed = true
	f10.keycode = KEY_F10
	root.push_input(f10, true)
	_expect(not editor.call("is_editing_mode") and not editor.get("_marquee_active"), "closing F10 cancels an unfinished marquee")
	click.pressed = false
	root.push_input(click, true)


func _test_rebuilt_card_save(editor: Control, hud: CanvasLayer) -> void:
	# Switching real build tabs replaces the card nodes while keeping their stable layout IDs.
	var rail := hud.find_child("BuildTabRail", true, false)
	var old_id := hud.find_child("BuildCard_0", true, false).get_instance_id()
	for index in [1, 0]:
		(rail.get_child(index) as Button).pressed.emit()
		await process_frame
	var card := hud.find_child("BuildCard_0", true, false)
	_expect(card.get_instance_id() != old_id, "switching away and back rebuilds the residence card")
	var art := card.get_node("Artwork") as TextureRect
	editor.call("set_editing_mode", true)
	_expect(editor.call("save_layout"), "F10 saves the rebuilt construction tray")
	var key := str(art.get_meta("ui_layout_editor_id")).trim_prefix("BottomPanel/")
	var state: Dictionary = _read_layout_file()["components"]["BottomPanel"]["children"].get(key, {})
	_expect(state.has_all(["position", "scale", "visible"])
		and _same_vector(Vector2(state.position[0], state.position[1]), art.position)
		and is_equal_approx(state.scale, art.scale.x) and state.visible == art.visible,
		"saved layout contains the current rebuilt card artwork transform and visibility")


func _test_tree_parent_and_marquee_contract(editor: Control, hud: CanvasLayer) -> void:
	editor.call("set_editing_mode", true)
	_expect(editor.has_method("get_component_tree_item_count"), "editor exposes the component tree contract")
	_expect(editor.has_method("get_directory_texture_ids"), "editor exposes the texture-only directory contract")
	_expect(editor.call("get_component_tree_item_count") == (editor.call("get_directory_texture_ids") as Array).size(), "directory item count is texture-only")
	const artwork_id := "TopResourceBoard/Artwork"
	var artwork := hud.get_node(artwork_id) as Control
	var artwork_position := artwork.global_position if artwork else Vector2.ZERO
	_expect(editor.call("select_component_tree_item_for_testing", artwork_id), "tree click selects the same child as canvas selection")
	_expect(editor.call("get_selected_child_id") == artwork_id, "tree selection updates the active child")
	_expect(not artwork or _same_vector(artwork.global_position, artwork_position), "directory location does not move the selected texture")
	var presentation: Array = editor.call("get_selection_outline_presentation")
	_expect(presentation.size() == 2 and presentation[0].get("role") == "parent" and presentation[1].get("role") == "child", "single child selection draws its immediate parent guide and active child outline")
	if artwork:
		var parent := artwork.get_parent() as Control
		if parent and not (parent is Container):
			var before := artwork.global_position
			editor.call("finish_drag_for_testing", artwork_id, Vector2(-10000.0, -10000.0))
			_expect(parent.get_global_rect().encloses(artwork.get_global_rect()), "editable child stays inside its immediate parent bounds")
			artwork.global_position = before
	# Marquee bounds use HUD canvas coordinates, including under the headless display driver.
	var viewport_rect := editor.get_viewport_rect()
	editor.call("marquee_select_for_testing", viewport_rect)
	var selected_ids: Array = editor.call("get_selected_ids")
	_expect(selected_ids.size() > 1, "marquee selects only controls fully inside its bounds")
	_expect(await _draws_selection(editor), "multiple selection draws a single group outline")
	if selected_ids.size() > 1:
		var before_undo := int(editor.call("get_undo_count"))
		_expect(editor.call("move_selected_group_by_for_testing", Vector2(1.0, 1.0)), "group drag commits all moved members as one action")
		_expect(int(editor.call("get_undo_count")) == before_undo + 1, "group drag records one undo entry")
	editor.call("reset_to_defaults")
	editor.call("set_editing_mode", false)


func _test_texture_directory_and_container_detach(editor: Control, hud: CanvasLayer) -> void:
	editor.call("set_editing_mode", true)
	var root_panel := hud.find_child("TopResourceBoard", true, false) as Control
	if not root_panel:
		return
	var container := HBoxContainer.new()
	container.name = "LayoutEditorTestContainer"
	container.custom_minimum_size = Vector2(180.0, 90.0)
	root_panel.add_child(container)
	var movable_texture := TextureRect.new()
	movable_texture.name = "MovableTexture"
	movable_texture.set_meta("ui_layout_editor_id", "TopResourceBoard/MovableTexture")
	movable_texture.custom_minimum_size = Vector2(32.0, 32.0)
	container.add_child(movable_texture)
	var locked_texture := TextureRect.new()
	locked_texture.name = "LockedTexture"
	locked_texture.set_meta("ui_layout_editor_id", "TopResourceBoard/LockedTexture")
	locked_texture.set_meta("ui_layout_editor_locked", true)
	container.add_child(locked_texture)
	var hidden_texture := TextureRect.new()
	hidden_texture.name = "HiddenTexture"
	hidden_texture.set_meta("ui_layout_editor_id", "TopResourceBoard/HiddenTexture")
	hidden_texture.visible = false
	container.add_child(hidden_texture)
	await process_frame
	editor.call("_scan_editable_children")
	editor.call("_refresh_component_tree")
	var directory_ids: Array = editor.call("get_directory_texture_ids")
	_expect(directory_ids.has("TopResourceBoard/MovableTexture"), "directory includes movable Container TextureRect")
	_expect(not directory_ids.has("TopResourceBoard/LockedTexture"), "directory excludes locked TextureRect")
	_expect(not directory_ids.has("TopResourceBoard/HiddenTexture"), "directory excludes hidden TextureRect")
	var panel_position: Vector2 = editor.call("move_component_tree_panel_to_for_testing", Vector2(-50.0, 10000.0))
	var panel := editor.get_node("UILayoutComponentTree") as Control
	var canvas := editor.get_viewport_rect()
	_expect(panel_position.is_equal_approx(Vector2(0, canvas.end.y - panel.size.y))
		and canvas.encloses(panel.get_global_rect()), "directory panel drag clamps the entire panel to the canvas")
	var logical_parent := container.get_global_rect()
	var requested_position := logical_parent.end + Vector2(100.0, 100.0)
	editor.call("clear_history_for_testing")
	editor.call("finish_drag_for_testing", "TopResourceBoard/MovableTexture", requested_position)
	_expect(movable_texture.get_parent() == editor, "Container TextureRect detaches from automatic layout when edited")
	_expect(logical_parent.encloses(movable_texture.get_global_rect()), "detached texture stays inside logical parent bounds")
	var outline: Array = editor.call("get_selection_outline_presentation")
	_expect(outline == [{"role": "parent", "id": str(container.get_path().get_concatenated_names())},
		{"role": "child", "id": "TopResourceBoard/MovableTexture"}], "detached texture keeps its logical parent guide")
	var moved_position := movable_texture.global_position
	editor.call("undo_layout")
	editor.call("redo_layout")
	_expect(_same_vector(movable_texture.global_position, moved_position), "Container TextureRect undo/redo preserves moved position")
	editor.call("save_layout")
	movable_texture.global_position = logical_parent.position
	editor.call("load_layout")
	_expect(_same_vector(movable_texture.global_position, moved_position), "Container TextureRect save/load preserves moved position")
	editor.call("reset_to_defaults")
	_expect(movable_texture.get_parent() == container, "reset restores Container-managed default hierarchy")
	container.queue_free()
	await process_frame
	editor.call("_scan_editable_children")
	editor.call("_refresh_component_tree")
	editor.call("set_editing_mode", false)


func _draws_selection(editor: Control) -> bool:
	# Observe the engine's own draw callback and the unmodified implementation's return value.
	editor.set("drew_outline", false)
	editor.queue_redraw()
	await process_frame
	await process_frame
	return bool(editor.get("drew_outline"))


func _visible_child_ids(hud: CanvasLayer) -> Array[String]:
	var ids: Array[String] = []
	for root_name in ROOT_COMPONENTS:
		var component := hud.find_child(root_name, true, false) as Control
		var pending := component.get_children()
		while not pending.is_empty():
			var child := pending.pop_back() as Control
			if not child or not child.is_visible_in_tree():
				continue
			pending.append_array(child.get_children())
			if not child is Container:
				ids.append(str(child.get_meta("ui_layout_editor_id", root_name + "/" + str(component.get_path_to(child)))))
	ids.sort()
	return ids


func _test_hierarchy_contract(editor: Control, hud: CanvasLayer) -> void:
	editor.call("set_editing_mode", true)
	_expect(editor.has_method("get_scanned_child_ids"), "editor exposes hierarchy scan API")
	var child_ids: Array = editor.call("get_scanned_child_ids") if editor.has_method("get_scanned_child_ids") else []
	var visible_ids := _visible_child_ids(hud)
	child_ids.sort()
	_expect(child_ids == visible_ids, "F10 scans exactly the visible non-Container descendants (%d scanned, %d visible)" % [child_ids.size(), visible_ids.size()])
	var title := hud.find_child("Title", true, false) as Label
	_expect(title != null, "title label is available for hierarchy editing")
	if not title:
		editor.call("set_editing_mode", false)
		return
	var default_position := title.position
	var default_scale := title.scale
	var default_font_size := title.get_theme_font_size("font_size")
	var title_root := hud.find_child("TitlePlaque", true, false) as Control
	_expect(title_root != null, "title root is available for transform isolation")
	if not title_root:
		editor.call("set_editing_mode", false)
		return
	var root_position := title_root.global_position
	var root_scale := title_root.scale
	# The authored title is underneath the F10 toolbar. Click an unobstructed title in the canvas.
	editor.call("move_root_to", "TitlePlaque", editor.get_viewport_rect().get_center())
	editor.call("select_root", "TitlePlaque")
	_expect(editor.call("get_visible_selection_outline_ids") == ["TitlePlaque"], "parent selection draws exactly one parent outline")
	_expect(await _draws_selection(editor), "F10 parent selection reaches the outline draw path")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = title.get_global_rect().get_center()
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)
	_expect(editor.call("get_selected_child_id") == "TitlePlaque/Margin/Title", "click selects the deepest matching hierarchy child")
	await process_frame
	_expect(editor.call("get_visible_selection_outline_ids") == [str(title.get_parent().get_path().get_concatenated_names()), "TitlePlaque/Margin/Title"], "child click shows only its parent guide and selected outline")
	_expect(await _draws_selection(editor), "actual F10 child click queues and reaches the outline draw path")
	editor.call("select_scanned_child", "TopResourceBoard/Artwork")
	_expect(editor.call("get_visible_selection_outline_ids") == ["TopResourceBoard", "TopResourceBoard/Artwork"], "switching children keeps only the new parent guide and selected outline")
	editor.call("move_root_to", "TitlePlaque", root_position)
	editor.call("select_scanned_child", "TitlePlaque/Margin/Title")
	var font_up := InputEventKey.new()
	font_up.keycode = KEY_BRACKETRIGHT
	font_up.pressed = true
	editor.call("_input", font_up)
	_expect(title.get_theme_font_size("font_size") == default_font_size + 1, "] grows the selected Label font")
	title.scale = Vector2.ONE * 1.15
	# Load clamps children to their parent's bounds. Save a distinct position inside those bounds.
	var edited_position := (title.get_parent_control().size - title.size * title.scale) * 0.5
	title.position = edited_position
	_expect(not edited_position.is_equal_approx(default_position) and title.get_parent_control().get_global_rect().encloses(title.get_global_rect()), "edited title position is distinct and fits its parent")
	_expect(_same_vector(title_root.global_position, root_position), "child local position edit leaves root global position unchanged")
	_expect(_same_vector(title_root.scale, root_scale), "child local scale edit leaves root scale unchanged")
	var child_bounds_before_root_scale := title.get_global_rect().size
	title_root.scale = root_scale * 1.2
	var child_bounds_after_root_scale := title.get_global_rect().size
	_expect(is_equal_approx(child_bounds_after_root_scale.x / child_bounds_before_root_scale.x, 1.2) and is_equal_approx(child_bounds_after_root_scale.y / child_bounds_before_root_scale.y, 1.2), "root uniform scale propagates to child global bounds")
	title_root.scale = root_scale
	title_root.global_position = root_position
	editor.call("save_layout")
	title.position = default_position
	title.scale = default_scale
	title.add_theme_font_size_override("font_size", default_font_size)
	editor.call("load_layout")
	_expect(_same_vector(title.position, edited_position), "v2 restores child local position")
	_expect(_same_vector(title.scale, Vector2.ONE * 1.15), "v2 restores child uniform scale")
	_expect(title.get_theme_font_size("font_size") == default_font_size + 1, "v2 restores Label font sizing")
	_test_texture_rect_sizing(editor, hud)
	_test_v1_load(editor, hud)
	editor.call("reset_to_defaults")
	_expect(_same_vector(title.position, default_position), "reset restores child local position")
	_expect(_same_vector(title.scale, default_scale), "reset restores child scale")
	_expect(title.get_theme_font_size("font_size") == default_font_size, "reset restores Label font size")
	editor.call("set_editing_mode", false)


func _test_texture_rect_sizing(editor: Control, hud: CanvasLayer) -> void:
	var child_id := "TopResourceBoard/Artwork"
	var artwork := hud.get_node(child_id) as TextureRect
	_expect(artwork != null, "TextureRect is available for local sizing")
	if not artwork:
		return
	_expect(editor.call("get_scanned_child_ids").has(child_id), "hierarchy scan includes TextureRect child")
	if not editor.call("get_scanned_child_ids").has(child_id):
		return
	var default_display_size := artwork.get_global_rect().size
	var default_scale := artwork.scale
	editor.call("select_scanned_child", child_id)
	editor.call("clear_history_for_testing")
	var handle := InputEventMouseButton.new()
	handle.button_index = MOUSE_BUTTON_LEFT
	handle.pressed = true
	handle.position = artwork.get_global_rect().end
	root.push_input(handle, true)
	var drag := InputEventMouseMotion.new()
	drag.position = artwork.get_global_rect().end + Vector2(24.0, 18.0)
	root.push_input(drag, true)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = drag.position
	root.push_input(release, true)
	_expect(editor.call("get_undo_count") == 1, "corner drag commits one history snapshot on mouse release")
	var scaled_display_size := artwork.get_global_rect().size
	_expect(artwork.scale.x > default_scale.x and is_equal_approx(artwork.scale.x, artwork.scale.y), "TextureRect corner drag uses local uniform scale")
	_expect(is_equal_approx(scaled_display_size.x / scaled_display_size.y, default_display_size.x / default_display_size.y), "TextureRect corner drag preserves image aspect ratio")
	var saved_display_size := scaled_display_size
	editor.call("save_layout")
	artwork.scale = default_scale
	editor.call("load_layout")
	_expect(_same_vector(artwork.get_global_rect().size, saved_display_size), "v2 restores TextureRect scaled image size")


func _test_v1_load(editor: Control, hud: CanvasLayer) -> void:
	var minimap := hud.find_child("Minimap", true, false) as Control
	if not minimap:
		return
	var v1_position := Vector2(360.0, 160.0)
	var file := FileAccess.open(LAYOUT_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"version": 1,
		"components": {"Minimap": {"position": [v1_position.x, v1_position.y], "scale": 0.9, "visible": true}},
	}))
	file.close()
	editor.call("load_layout")
	_expect(_same_vector(minimap.global_position, v1_position), "v1 layout loads root global position")
	_expect(_same_vector(minimap.scale, Vector2.ONE * 0.9), "v1 layout loads root uniform scale")


func _test_ctrl_s_input_isolation(editor: Control, main: Node) -> void:
	editor.call("set_editing_mode", true)
	var save := InputEventKey.new()
	save.keycode = KEY_S
	save.ctrl_pressed = true
	save.pressed = true
	editor.call("_input", save)
	_expect(editor.call("get_save_feedback_text").begins_with("布局已保存"), "Ctrl+S saves in editing mode")
	_expect(root.is_input_handled(), "editor consumes Ctrl+S before gameplay shortcuts")
	var selected_before: Variant = main.get("_selected_index")
	main.call("_unhandled_input", save)
	_expect(root.is_input_handled(), "main consumes Ctrl+S outside editor mode")
	_expect(main.get("_selected_index") == selected_before, "Ctrl+S does not change gameplay selection")
	editor.call("set_editing_mode", false)


func _test_undo_redo_contract(editor: Control, hud: CanvasLayer, main: Node) -> void:
	var minimap := hud.find_child("Minimap", true, false) as Control
	var title := hud.find_child("Title", true, false) as Label
	if not minimap or not title:
		return
	editor.call("set_editing_mode", true)
	editor.call("reset_to_defaults")
	editor.call("clear_history_for_testing")
	var default_position := minimap.global_position
	var moved_position := Vector2(405.0, 195.0)
	editor.call("move_root_to", "Minimap", moved_position)
	_expect(editor.call("get_undo_count") == 1, "one completed root move records one undo snapshot")
	_expect(editor.call("undo_layout"), "root move can be undone")
	_expect(_same_vector(minimap.global_position, default_position), "undo restores root position")
	_expect(editor.call("redo_layout"), "root move can be redone")
	_expect(_same_vector(minimap.global_position, moved_position), "redo restores root position")
	editor.call("move_root_to", "Minimap", Vector2(430.0, 210.0))
	_expect(editor.call("get_redo_count") == 0, "new edit clears redo history")

	editor.call("reset_to_defaults")
	editor.call("clear_history_for_testing")
	editor.call("move_root_to", "Minimap", Vector2(360.0, 180.0))
	editor.call("save_layout")
	editor.call("move_root_to", "Minimap", Vector2(460.0, 230.0))
	editor.call("clear_history_for_testing")
	editor.call("load_layout")
	_expect(editor.call("get_undo_count") == 1, "manual load records one undo snapshot")
	editor.call("undo_layout")
	_expect(_same_vector(minimap.global_position, Vector2(460.0, 230.0)), "undo restores state before manual load")

	editor.call("clear_history_for_testing")
	for index in 257:
		editor.call("move_root_to", "Minimap", Vector2(300.0 + float(index % 127), 180.0 + float(index / 127)))
	_expect(editor.call("get_undo_count") == 256, "undo history keeps at most 256 snapshots")

	editor.call("reset_to_defaults")
	editor.call("clear_history_for_testing")
	editor.call("move_root_to", "Minimap", moved_position)
	var undo_key := InputEventKey.new()
	undo_key.keycode = KEY_Z
	undo_key.ctrl_pressed = true
	undo_key.pressed = true
	var selected_before: Variant = main.get("_selected_index")
	editor.call("_input", undo_key)
	_expect(root.is_input_handled(), "Ctrl+Z is consumed before gameplay shortcuts")
	_expect(_same_vector(minimap.global_position, default_position), "Ctrl+Z applies undo in edit mode")
	_expect(main.get("_selected_index") == selected_before, "Ctrl+Z does not leak to gameplay input")
	var redo_key := InputEventKey.new()
	redo_key.keycode = KEY_Z
	redo_key.ctrl_pressed = true
	redo_key.shift_pressed = true
	redo_key.pressed = true
	editor.call("_input", redo_key)
	_expect(_same_vector(minimap.global_position, moved_position), "Ctrl+Shift+Z applies redo in edit mode")

	editor.call("clear_history_for_testing")
	editor.call("move_root_to", "Minimap", Vector2(440.0, 220.0))
	editor.call("reset_to_defaults")
	editor.call("undo_layout")
	_expect(_same_vector(minimap.global_position, Vector2(440.0, 220.0)), "Reset can be undone")

	editor.call("clear_history_for_testing")
	editor.call("select_scanned_child", "TitlePlaque/Margin/Title")
	var default_font_size := title.get_theme_font_size("font_size")
	var font_up := InputEventKey.new()
	font_up.keycode = KEY_BRACKETRIGHT
	font_up.pressed = true
	editor.call("_input", font_up)
	editor.call("undo_layout")
	_expect(title.get_theme_font_size("font_size") == default_font_size, "undo restores Label font size")
	editor.call("redo_layout")
	_expect(title.get_theme_font_size("font_size") == default_font_size + 1, "redo restores Label font size")
	editor.call("reset_to_defaults")
	editor.call("set_editing_mode", false)


func _test_text_snap_and_reparent_contract(editor: Control, hud: CanvasLayer) -> void:
	var title := hud.find_child("Title", true, false) as Label
	const artwork_id := "TopResourceBoard/Artwork"
	var artwork := hud.get_node(artwork_id) as TextureRect
	if not title or not artwork:
		return
	const title_id := "TitlePlaque/Margin/Title"
	editor.call("set_editing_mode", true)
	editor.call("reset_to_defaults")
	editor.call("clear_history_for_testing")
	_expect(editor.has_method("begin_label_text_edit") and editor.has_method("is_label_text_editing"), "editor exposes Label text edit API")
	_expect(editor.call("begin_label_text_edit", title_id), "Label begins text edit from selected child")
	_expect(editor.call("is_label_text_editing"), "Label edit opens a focused overlay field")
	var typing := InputEventKey.new()
	typing.keycode = KEY_A
	typing.unicode = "a".unicode_at(0)
	typing.pressed = true
	root.push_input(typing, true)
	var field := editor.get_node("UILayoutTextEditor") as LineEdit
	_expect(field.has_focus() and field.text == "a", "text editing delivers the typed character to the focused LineEdit")
	editor.call("confirm_label_text_edit_for_testing", "中文小镇")
	_expect(title.text == "中文小镇", "Label confirms Chinese text")
	editor.call("undo_layout")
	_expect(title.text != "中文小镇", "undo restores Label text")
	editor.call("redo_layout")
	_expect(title.text == "中文小镇", "redo restores Label text")
	editor.call("save_layout")
	title.text = "临时文字"
	editor.call("load_layout")
	_expect(title.text == "中文小镇", "v2 save/load persists Label text")

	var title_bounds := title.get_global_rect()
	var artwork_bounds := artwork.get_global_rect()
	var near_left := artwork.global_position + Vector2(title_bounds.position.x - artwork_bounds.position.x + 4.0, 0.0)
	var snapped: Vector2 = editor.call("get_snapped_drag_position_for_testing", artwork_id, near_left)
	var snapped_left := artwork_bounds.position.x + snapped.x - artwork.global_position.x
	_expect(is_equal_approx(snapped_left, title_bounds.position.x), "drag snapping aligns editable component edges within threshold")

	var original_parent := artwork.get_parent()
	var target_position := title_bounds.get_center() - artwork_bounds.size * 0.5
	_expect(not editor.call("finish_drag_for_testing", artwork_id, target_position), "default drag never opens a reparent dialog")
	_expect(not editor.call("has_pending_reparent"), "runtime reparenting is disabled by default")
	_expect(artwork.get_parent() == original_parent, "overlap leaves the authored parent unchanged")
	var clipping_parent := artwork.get_parent() as Control
	if clipping_parent and clipping_parent.clip_contents:
		editor.call("finish_drag_for_testing", artwork_id, Vector2(-10000.0, -10000.0))
		_expect(
			clipping_parent.get_global_rect().encloses(artwork.get_global_rect()),
			"a clipped child is clamped inside its nearest visible ancestor"
		)
	editor.call("set_editing_mode", false)


func _test_drag_and_handles(editor: Control, minimap: Control) -> void:
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		editor.call("reset_to_defaults")
		editor.call("move_root_to", "Minimap", Vector2(400.0, 180.0))
		await process_frame
		var dragged_position := minimap.global_position
		_expect(_same_vector(dragged_position, Vector2(400.0, 180.0)), "drag API moves minimap inside the grab boundary")
		var handle: Vector2 = editor.call("get_resize_handle_center", "Minimap", corner)
		var hit_corner: Vector2 = editor.call("hit_test_resize_handle", "Minimap", handle)
		_expect(_same_vector(hit_corner, corner), "corner handle hit wins for %s" % corner)
		var opposite_before := _opposite_corner(minimap.get_global_rect(), corner)
		var target := opposite_before + Vector2(corner.x * minimap.size.x * 1.2, corner.y * minimap.size.y * 1.2)
		editor.call("resize_root_from_corner", "Minimap", corner, target)
		await process_frame
		var opposite_after := _opposite_corner(minimap.get_global_rect(), corner)
		_expect(is_equal_approx(minimap.scale.x, minimap.scale.y), "corner %s keeps uniform scale" % corner)
		_expect(opposite_before.distance_to(opposite_after) <= 0.1, "corner %s keeps its opposite anchor stable" % corner)


func _opposite_corner(bounds: Rect2, corner: Vector2) -> Vector2:
	return Vector2(bounds.end.x if corner.x < 0.0 else bounds.position.x, bounds.end.y if corner.y < 0.0 else bounds.position.y)


func _read_layout_file() -> Dictionary:
	if not FileAccess.file_exists(LAYOUT_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	return parsed if parsed is Dictionary else {}


func _same_vector(left: Vector2, right: Vector2) -> bool:
	return is_equal_approx(left.x, right.x) and is_equal_approx(left.y, right.y)


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
		return
	_failures += 1
	push_error("ui layout smoke: %s" % message)


func _finish(main: Node, fixture_dir: String) -> void:
	if not close_fixture(main, fixture_dir):
		_failures += 1
	if _failures == 0:
		print("ui layout smoke: PASS")
		quit(0)
	else:
		push_error("ui layout smoke: %d check(s) failed" % _failures)
		quit(1)
