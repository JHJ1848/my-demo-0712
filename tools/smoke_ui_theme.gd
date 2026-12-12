extends SceneTree

const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const BuildCardScript = preload("res://src/ui/build_card.gd")
const DynamicProgressBarScript = preload("res://src/ui/dynamic_progress_bar.gd")
const IconButtonScript = preload("res://src/ui/icon_button.gd")
const MinimapControlScript = preload("res://src/ui/minimap_control.gd")
const ResourceValueBarScript = preload("res://src/ui/resource_value_bar.gd")
const InspectionPanelScript = preload("res://src/ui/inspection_panel.gd")
const WorksiteStatusPlateScript = preload("res://src/world/worksite_status_plate.gd")
const SkinStyle = preload("res://src/ui/town_skin.gd")
const PanelAssets = preload("res://src/ui/panel_assets.gd")
const GUILD_PANELS := ["paper", "slate", "wood", "teal", "gold", "red", "iron", "coffee"]
const GUILD_DETAILS := ["crest", "knob", "close", "gear", "divider", "cart"]
var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_expect(TownUiTheme.OUTLINE_SIZE == 1, "theme exposes a 1px outline")
	_expect(TownUiTheme.BORDER_WIDTH == 1, "theme exposes a 1px generic border")
	_expect(TownUiTheme.OUTLINE_COLOR.get_luminance() < 0.1, "wood text uses a dark outline")

	var label := Label.new()
	TownUiTheme.apply_text_style(label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_PRIMARY)
	_expect_text_contract(label, "shared text helper")

	var controls := [
		BuildCardScript.new(),
		DynamicProgressBarScript.new(),
		IconButtonScript.new(),
		MinimapControlScript.new(),
		ResourceValueBarScript.new(),
		InspectionPanelScript.new(),
		WorksiteStatusPlateScript.new(),
	]
	for control in controls:
		root.add_child(control)

	_expect_text_contract((controls[0].get("_title") as Label), "build card title")
	_expect_text_contract((controls[0].get("_button") as Button), "build card button")
	_expect_text_contract((controls[1].get("_value_label") as Label), "progress value")
	_expect_text_contract(controls[2] as Button, "icon button")
	_expect_text_contract((controls[3].find_child("ZoomToggle", true, false) as Button), "minimap zoom button")
	for paper_label: Label in [controls[4].get("_label"), controls[5].get("_empty_label")]:
		_expect(paper_label.get_theme_constant("outline_size") == 0 and paper_label.get_theme_color("font_color").srgb_to_linear().get_luminance() < 0.2, "paper uses dark ink without outline")
	controls[6].call("_add_text", "ThemeLabel", "1/1", Vector2.ZERO, TownUiTheme.TEXT_PRIMARY)
	_expect_text_contract((controls[6].get_node("ThemeLabel") as Label), "worksite status label")

	_check_layers()
	_check_guild_assets()
	_expect(controls[3].find_child("ZoomToggle", true, false).get_theme_stylebox("normal") is SkinStyle, "map uses material button")
	_expect(controls[5].call("_frame_style") is SkinStyle, "inspection uses inset material")
	var main_scenario_source := FileAccess.get_file_as_string("res://src/scenarios/main/main_scenario.gd")
	_expect(main_scenario_source.contains("TownUiTheme.apply_button_theme(button)"), "main scenario build buttons use the shared theme")
	_expect(not main_scenario_source.contains("outline_size\", 2"), "main scenario has no 2px text outline")

	for control in controls:
		control.queue_free()
	label.free()
	await process_frame
	print("UI theme failures: ", _failures)
	quit(1 if _failures else 0)


func _check_layers() -> void:
	var item := RenderingServer.canvas_item_create()
	for key in ["board", "paper", "dark-wood", "warm-paper", "slot", "wood", "blue", "red", "gold",
			"corner", "corner-tr", "corner-bl", "corner-br", "crest", "divider", "rivet"]:
		var record := PanelAssets.skinLayer(key)
		var texture := SkinStyle.layer(key)
		_expect(texture.get_size() == Vector2(record.display_px[0], record.display_px[1]) * 2, key + " has 2x source pixels")
		_expect(texture.get_image().has_mipmaps(), key + " imports mipmaps")
	var painter := SkinStyle.new()
	for width in [24.5, 96.0, 358.0, 1430.25]:
		var spans := painter._spans(3.25, width, 384, 20, 10)
		var edge := 3.25
		for span in spans:
			_expect(is_equal_approx(span.x, edge) and span.y > 0, "adjacent texture regions share a destination edge")
			edge = span.x + span.y
		_expect(is_equal_approx(edge, width + 3.25), "region sequence covers the full width")
	for key in ["title", "parchment", "timber", "slot", "wood", "blue", "red", "gold", "warm-paper"]:
		var style := TownUiTheme.surface(key, 5, 3)
		_expect(style.get_minimum_size() == Vector2(10, 6), "material and layout margins are independent")
		for size in [Vector2(32, 30), Vector2(96, 36), Vector2(339, 350), Vector2(1430, 152)]:
			style.draw(item, Rect2(Vector2(3, 7), size))
	RenderingServer.free_rid(item)


func _check_guild_assets() -> void:
	var paths := {}
	for part in GUILD_PANELS + GUILD_DETAILS:
		var key := "guild-" + str(part)
		var record := PanelAssets.skinLayer(key)
		var path := "res://" + str(record.get("runtime_path", ""))
		var exists: bool = record.get("logical_id") == "ui.town-skin." + key and ResourceLoader.exists(path, "Texture2D")
		_expect(exists, key + " has a registered, imported texture")
		if not exists:
			continue
		var texture := SkinStyle.layer(key)
		_expect(texture != null and texture.resource_path == path and not paths.has(path), key + " resolves to its own texture")
		paths[path] = true
		if texture == null:
			continue
		var image := texture.get_image()
		_expect(image.has_mipmaps() and image.get_used_rect().has_area(), key + " has visible pixels and mipmaps")
		if part in GUILD_PANELS:
			# slice_px is measured in the source image, including on the smallest buttons.
			var edge := float(record.get("slice_px", 0))
			_expect(edge > 0 and edge * 2 < minf(image.get_width(), image.get_height()), key + " leaves a nonempty nine-patch center")
			_expect(image.get_pixel(0, 0).a < 0.1 and image.get_pixel(image.get_width() / 2, image.get_height() / 2).a > 0.5, key + " has a rounded transparent corner and a solid face")


func _expect_text_contract(control: Control, description: String) -> void:
	_expect(control.get_theme_color("font_outline_color") == TownUiTheme.OUTLINE_COLOR, "%s uses the shared outline color" % description)
	_expect(control.get_theme_constant("outline_size") == TownUiTheme.OUTLINE_SIZE, "%s uses the shared outline width" % description)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		push_error("UI theme smoke failed: %s" % message)
		_failures += 1
