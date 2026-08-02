extends Node

const OUTPUT_PATH := "res://artifacts/screenshots/warehouse.png"

func _ready() -> void:
	var main_scene := get_node("Main")
	var hint := main_scene.get_node("HUD/HintPanel/Hint") as Label
	for _frame in range(300):
		if hint.text != "正在载入新 item 资源……":
			break
		await get_tree().process_frame

	# Open the warehouse
	if main_scene.has_method("handle_ui_action"):
		main_scene.handle_ui_action("inventory")
	
	for i in range(10):
		await get_tree().process_frame

	await RenderingServer.frame_post_draw

	var image := get_viewport().get_texture().get_image()
	image.linear_to_srgb()
	var error := image.save_png(ProjectSettings.globalize_path(OUTPUT_PATH))
	print("screenshot: path=%s size=%s error=%s" % [OUTPUT_PATH, image.get_size(), error])
	get_tree().quit(0 if error == OK else 1)
