extends Node

const OUTPUT_PATH := "res://artifacts/main-scene-mcp.png"


func _ready() -> void:
	# Wait until the authored scene reports that its runtime item library is ready.
	var main_scene := get_node("Main")
	var hint := main_scene.get_node("HUD/HintPanel/Hint") as Label
	for _frame in range(300):
		if hint.text != "正在载入新 item 资源……":
			break
		await get_tree().process_frame

	# Capture only after the renderer has presented the completed frame.
	await RenderingServer.frame_post_draw

	var image := get_viewport().get_texture().get_image()
	# Viewport readback is linear; PNG viewers expect sRGB-encoded color values.
	image.linear_to_srgb()
	var error := image.save_png(ProjectSettings.globalize_path(OUTPUT_PATH))
	print("mcp screenshot: path=%s size=%s error=%s" % [OUTPUT_PATH, image.get_size(), error])
	get_tree().quit(0 if error == OK else 1)
