extends SceneTree


func _init() -> void:
	var source := FileAccess.get_file_as_string("res://src/main.gd")
	if not source.contains('var resource_name: String = str(EconomyClass.RESOURCE_NAMES.get(resource_key, "无"))'):
		push_error("Main type smoke failed: resource detail name must be an explicit String")
		quit(1)
		return
	var worker_source := FileAccess.get_file_as_string("res://src/world/worker_manager.gd")
	if not worker_source.contains("\t\tassigned += 1\n\treturn assigned\n\n\nfunc _process"):
		push_error("Main type smoke failed: marked-resource assignment must have a typed function return path")
		quit(1)
		return
	print("MAIN_TYPE_SAFETY_SMOKE_OK")
	quit()
