extends SceneTree

const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const BuildCardScript = preload("res://src/ui/build_card.gd")
const DynamicProgressBarScript = preload("res://src/ui/dynamic_progress_bar.gd")
const IconButtonScript = preload("res://src/ui/icon_button.gd")
const MinimapControlScript = preload("res://src/ui/minimap_control.gd")
const ResourceValueBarScript = preload("res://src/ui/resource_value_bar.gd")
const InspectionPanelScript = preload("res://src/ui/inspection_panel.gd")
const WorksiteStatusPlateScript = preload("res://src/world/worksite_status_plate.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_expect(TownUiTheme.OUTLINE_SIZE == 1, "theme exposes a 1px outline")
	_expect(TownUiTheme.BORDER_WIDTH == 1, "theme exposes a 1px generic border")
	_expect(TownUiTheme.OUTLINE_COLOR == Color("17212b"), "theme exposes the shared outline color")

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
	_expect_text_contract((controls[3].get_node("ZoomButton") as Button), "minimap zoom button")
	_expect_text_contract((controls[4].get("_label") as Label), "resource value")
	_expect_text_contract((controls[5].get("_empty_label") as Label), "inspection empty label")
	controls[6].call("_add_text", "ThemeLabel", "1/1", Vector2.ZERO, TownUiTheme.TEXT_PRIMARY)
	_expect_text_contract((controls[6].get_node("ThemeLabel") as Label), "worksite status label")

	for style in [TownUiTheme.wood_panel(), TownUiTheme.card_panel(), TownUiTheme.bottom_panel(), TownUiTheme.button_normal(), TownUiTheme.button_hover(), TownUiTheme.button_pressed()]:
		_expect(style.border_width_left <= TownUiTheme.BORDER_WIDTH, "theme style border is within the shared width")
	var zoom_style := (controls[3].get_node("ZoomButton") as Button).get_theme_stylebox("normal") as StyleBoxFlat
	_expect(zoom_style.border_width_left <= TownUiTheme.BORDER_WIDTH, "minimap border is within the shared width")
	_expect((controls[5].call("_frame_style") as StyleBoxFlat).border_width_left <= TownUiTheme.BORDER_WIDTH, "inspection frame border is within the shared width")
	var main_scenario_source := FileAccess.get_file_as_string("res://src/scenarios/main/main_scenario.gd")
	_expect(main_scenario_source.contains("TownUiTheme.apply_button_theme(button)"), "main scenario build buttons use the shared theme")
	_expect(not main_scenario_source.contains("outline_size\", 2"), "main scenario has no 2px text outline")

	for control in controls:
		control.queue_free()
	await process_frame
	print("UI_THEME_SMOKE_OK")
	quit()


func _expect_text_contract(control: Control, description: String) -> void:
	_expect(control.get_theme_color("font_outline_color") == TownUiTheme.OUTLINE_COLOR, "%s uses the shared outline color" % description)
	_expect(control.get_theme_constant("outline_size") == TownUiTheme.OUTLINE_SIZE, "%s uses the shared outline width" % description)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		push_error("UI theme smoke failed: %s" % message)
		quit(1)
