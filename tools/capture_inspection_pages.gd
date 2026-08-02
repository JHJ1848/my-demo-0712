extends SceneTree

## 视觉确认：依次渲染资源点/角色/建筑三种详情快照并截图，供人工核对版面。
const MainScene := preload("res://src/main.tscn")
const InspectionPanelScript = preload("res://src/ui/inspection_panel.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var main := MainScene.instantiate()
	root.add_child(main)
	for frame in 30:
		await process_frame
		if frame % 10 == 9:
			var building_count: int = main.call("get_building_count") if main.has_method("get_building_count") else -1
			print("capture: main ready frame=%d buildings=%d" % [frame, building_count])
	var hud := main.get_node("HUD") as CanvasLayer
	var panel := hud.get("_inspection_panel") as InspectionPanel
	print("capture: panel=%s" % panel)
	var wood_icon := load("res://assets/ui/processed/icon_resource_02.png") as Texture2D

	panel.show_inspection({
		"name": "木材树", "category": "资源点", "texture": wood_icon,
		"rows": [["资源", "木材"], ["存量", "20"], ["位置", "25, -13"]],
		"actions": [{"label": "采集", "action": "采集", "enabled": true, "tooltip": "空闲工人自动采集"}],
	})
	await _capture("res://artifacts/screenshots/inspection-resource-node.png")

	panel.show_inspection({
		"name": "工人 1", "category": "角色", "texture": wood_icon,
		"rows": [["位置", "9, -3"]],
		"storage": {"capacity": 20, "items": ["wood", "wood", "wood"]},
	})
	await _capture("res://artifacts/screenshots/inspection-worker.png")

	panel.show_inspection({
		"name": "任务广场", "category": "建筑", "texture": wood_icon,
		"rows": [["等级", "1"], ["工人", "不需要"], ["运行状态", "运行中"], ["占地", "10×10m"]],
		"storage": {"capacity": 20, "items": []},
		"actions": [
			{"label": "升级", "action": "升级", "enabled": false, "tooltip": "主广场不可升级"},
			{"label": "移动", "action": "移动", "enabled": false, "tooltip": "主广场不可移动"},
			{"label": "删除", "action": "删除", "enabled": false, "tooltip": "主广场不可删除"},
		],
	})
	await _capture("res://artifacts/screenshots/inspection-town-square.png")
	quit(0)


func _capture(path: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_root().get_texture().get_image()
	image.linear_to_srgb()
	var error := image.save_png(ProjectSettings.globalize_path(path))
	print("capture: path=%s error=%s" % [path, error])
	await process_frame
