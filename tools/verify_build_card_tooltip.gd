extends SceneTree

## 建造卡悬浮提示验证：hover 即显、位于卡片上方、含资源 ICON 成本行、卡片无置灰。
const MainScene := preload("res://src/main.tscn")
const OUTPUT_PATH := "res://artifacts/screenshots/build-card-tooltip.png"
const LAYOUT_PATH := "user://ui_layout.json"

var _failures := 0
var _layout_file_existed := false
var _original_layout_file := PackedByteArray()


func _init() -> void:
	call_deferred("_run")


func _initialize() -> void:
	_layout_file_existed = FileAccess.file_exists(LAYOUT_PATH)
	if _layout_file_existed:
		_original_layout_file = FileAccess.get_file_as_bytes(LAYOUT_PATH)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LAYOUT_PATH))


func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	var main := MainScene.instantiate()
	root.add_child(main)
	for _frame in 8:
		await process_frame
	var hud := main.get_node("HUD") as CanvasLayer
	var editor := hud.find_child("UiLayoutEditor", true, false)
	if editor:
		editor.call("reset_to_defaults")
		await process_frame

	var item_bar := main.get_node("HUD/BottomPanel/Margin/Content/ItemBarScroller/ItemBar") as HBoxContainer
	var card := item_bar.get_child(0) as Button
	_expect(card != null, "active category has at least one construction card")
	_expect(card.tooltip_text.is_empty(), "construction card no longer uses the delayed native tooltip")

	# 触发 hover 路径（与真实鼠标移入相同信号）。
	card.mouse_entered.emit()
	await process_frame
	var tooltip := hud.find_child("BuildCardTooltip", true, false) as PanelContainer
	_expect(tooltip != null and tooltip.visible, "tooltip shows immediately on hover without delay")
	var card_rect := card.get_global_rect()
	_expect(tooltip.position.y + tooltip.size.y <= card_rect.position.y, "tooltip sits above the card so the cursor never covers it")

	var icons := tooltip.find_children("*", "TextureRect", true, false)
	var labels := tooltip.find_children("*", "Label", true, false)
	var definition_index: int = int(card.get_meta("definition_index", -1))
	var definition: Dictionary = main.get("_building_definitions")[definition_index]
	var cost: Dictionary = definition["cost"]
	_expect(labels.size() >= 1 and (labels[0] as Label).text == str(definition["name"]), "tooltip title is the building name")
	_expect(icons.size() == cost.size(), "tooltip renders one resource icon per cost entry, got %d want %d" % [icons.size(), cost.size()])
	_expect(labels.size() == 1 + cost.size(), "tooltip renders one amount label per cost entry")

	for other in item_bar.get_children():
		if other is Button:
			_expect(other.modulate == Color.WHITE, "construction card keeps full tint (graying removed)")

	card.mouse_exited.emit()
	await process_frame
	_expect(not tooltip.visible, "tooltip hides when the hover ends")

	card.mouse_entered.emit()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.linear_to_srgb()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://artifacts/screenshots"))
	var error := image.save_png(ProjectSettings.globalize_path(OUTPUT_PATH))
	print("build-card tooltip screenshot: path=%s error=%s" % [OUTPUT_PATH, error])

	_finish()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		push_error("FAIL: %s" % message)


func _finish() -> void:
	if _layout_file_existed:
		var file := FileAccess.open(LAYOUT_PATH, FileAccess.WRITE)
		file.store_buffer(_original_layout_file)
		file.close()
	quit(1 if _failures > 0 else 0)
