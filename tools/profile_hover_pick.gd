extends SceneTree

## hover 拾取与建造预览的性能基准（重构指导 阶段 0 基线）。
## 优化前后各跑一次对比：hover 单次耗时、预览单帧耗时、运行期 get_image 调用次数。
const MainScene := preload("res://src/main.tscn")
const SAVE_PATH := "user://profile-hover-pick.json"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_delete_save()
	var main = MainScene.instantiate()
	main.save_path = SAVE_PATH
	main.generation_seed = 9173
	root.add_child(main)
	await process_frame
	main.set_process(false)
	main._worker_manager.set_process(false)

	# 1) hover 拾取：屏幕中心及偏移点（镇中心广场一带实体密集），逐点重复测量。
	var pick_points: Array[Vector2] = [
		Vector2(990, 540), Vector2(800, 450), Vector2(1180, 450),
		Vector2(800, 650), Vector2(1180, 650), Vector2(200, 200),
	]
	var pick_times: Array[int] = []
	for point in pick_points:
		for _i in 40:
			var started := Time.get_ticks_usec()
			main._pick_item_at_screen(point)
			pick_times.append(Time.get_ticks_usec() - started)
	print("PROFILE hover_pick n=%d %s" % [pick_times.size(), _summary(pick_times)])

	# 2) 建造预览单帧：进入建造模式后手动驱动 _process。
	main._select_building(1)
	var preview_times: Array[int] = []
	for _i in 60:
		var started := Time.get_ticks_usec()
		main._process(0.016)
		preview_times.append(Time.get_ticks_usec() - started)
	print("PROFILE preview_frame n=%d %s" % [preview_times.size(), _summary(preview_times)])
	main._exit_build_mode()

	# 3) 运行期 get_image 调用计数（纹理缓存接入后为 0；未接入时报告 n/a）。
	var cache_script: GDScript = load("res://src/world/texture_metrics_cache.gd") as GDScript
	if cache_script != null and "get_image_calls" in cache_script:
		print("PROFILE get_image_calls=%d" % cache_script.get_image_calls)
	else:
		print("PROFILE get_image_calls=n/a (texture_metrics_cache not installed)")

	main.queue_free()
	await process_frame
	_delete_save()
	quit(0)


func _summary(values: Array[int]) -> String:
	values.sort()
	var total := 0
	for value in values:
		total += value
	return "avg=%dus p50=%dus max=%dus" % [total / values.size(), values[values.size() / 2], values.back()]


func _delete_save() -> void:
	for path in [SAVE_PATH, SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
