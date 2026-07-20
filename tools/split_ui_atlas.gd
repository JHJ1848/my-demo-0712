extends Node

# Deterministic UI atlas cutter. It recognizes the vivid green chroma field,
# finds 8-connected foreground regions, and writes transparent item PNGs.
const SOURCE_PATH := "res://assets/ui/ui-atlas-source-v1.png"
const OUTPUT_DIR := "res://assets/ui/processed"
const MANIFEST_PATH := "res://assets/ui/ui-manifest.json"
const ALGORITHM_VERSION := "ui-chroma-components-v1.0.0"
const PADDING := 3
const MIN_COMPONENT_PIXELS := 40

var _image: Image
var _width := 0
var _height := 0
var _foreground: PackedByteArray
var _visited: PackedByteArray


func _ready() -> void:
	_image = Image.load_from_file(SOURCE_PATH)
	if _image.is_empty():
		push_error("Unable to load UI atlas: %s" % SOURCE_PATH)
		get_tree().quit(1)
		return

	_width = _image.get_width()
	_height = _image.get_height()
	_foreground.resize(_width * _height)
	_visited.resize(_width * _height)
	_build_foreground_mask()
	var components := _find_components()
	components.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ay: int = a["bbox"]["y"]
		var by: int = b["bbox"]["y"]
		return ay < by if ay != by else a["bbox"]["x"] < b["bbox"]["x"]
	)
	_write_components(components)
	get_tree().quit()


func _build_foreground_mask() -> void:
	for y in _height:
		for x in _width:
			var color := _image.get_pixel(x, y)
			_foreground[y * _width + x] = 0 if _is_chroma_background(color) else 1


func _is_chroma_background(color: Color) -> bool:
	# The source uses a near #00ff00 field with small generative color variance.
	# Bright green UI buttons are darker and are intentionally preserved.
	return color.g >= 0.70 and color.g - maxf(color.r, color.b) >= 0.52


func _find_components() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for start in _foreground.size():
		if _foreground[start] == 0 or _visited[start] != 0:
			continue
		var queue := PackedInt32Array([start])
		var head := 0
		var count := 0
		var min_x := _width
		var min_y := _height
		var max_x := 0
		var max_y := 0
		_visited[start] = 1
		while head < queue.size():
			var index: int = queue[head]
			head += 1
			count += 1
			var x := index % _width
			var y := index / _width
			min_x = mini(min_x, x)
			min_y = mini(min_y, y)
			max_x = maxi(max_x, x)
			max_y = maxi(max_y, y)
			for offset_y in range(-1, 2):
				for offset_x in range(-1, 2):
					if offset_x == 0 and offset_y == 0:
						continue
					var neighbor_x := x + offset_x
					var neighbor_y := y + offset_y
					if neighbor_x < 0 or neighbor_y < 0 or neighbor_x >= _width or neighbor_y >= _height:
						continue
					var neighbor := neighbor_y * _width + neighbor_x
					if _foreground[neighbor] == 1 and _visited[neighbor] == 0:
						_visited[neighbor] = 1
						queue.append(neighbor)
		if count >= MIN_COMPONENT_PIXELS:
			result.append({
				"bbox": {"x": min_x, "y": min_y, "width": max_x - min_x + 1, "height": max_y - min_y + 1},
				"source_pixels": count,
			})
	return result


func _write_components(components: Array[Dictionary]) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var manifest_components: Array[Dictionary] = []
	var name_counts: Dictionary = {}
	for index in components.size():
		var component := components[index]
		var bbox: Dictionary = component["bbox"]
		var name := _unique_name(_guess_component_name(bbox), name_counts)
		var crop_rect := Rect2i(
			maxi(0, bbox["x"] - PADDING),
			maxi(0, bbox["y"] - PADDING),
			mini(_width - 1, bbox["x"] + bbox["width"] - 1 + PADDING) - maxi(0, bbox["x"] - PADDING) + 1,
			mini(_height - 1, bbox["y"] + bbox["height"] - 1 + PADDING) - maxi(0, bbox["y"] - PADDING) + 1
		)
		var item := _make_transparent_crop(crop_rect)
		var file_name := "%s.png" % name
		var save_path := ProjectSettings.globalize_path("%s/%s" % [OUTPUT_DIR, file_name])
		var save_result := item.save_png(save_path)
		if save_result != OK:
			push_error("Failed to save %s" % save_path)
			continue
		manifest_components.append({
			"id": name,
			"file": "processed/%s" % file_name,
			"bbox": bbox,
			"crop": {"x": crop_rect.position.x, "y": crop_rect.position.y, "width": crop_rect.size.x, "height": crop_rect.size.y},
			"size": {"width": item.get_width(), "height": item.get_height()},
			"source_component_pixels": component["source_pixels"],
			"transparent_corners": _transparent_corners(item),
		})
	var manifest := {
		"schema_version": 1,
		"source": "ui-atlas-source-v1.png",
		"source_sha256": FileAccess.get_sha256(SOURCE_PATH),
		"algorithm": {
			"name": ALGORITHM_VERSION,
			"runner": "Godot Image API",
			"background_key": "bright green: g >= 0.70 and g - max(r,b) >= 0.52",
			"connectivity": 8,
			"padding": PADDING,
			"minimum_component_pixels": MIN_COMPONENT_PIXELS,
		},
		"source_size": {"width": _width, "height": _height},
		"component_count": manifest_components.size(),
		"components": manifest_components,
		"validation": {
			"empty_images": 0,
			"transparent_corner_failures": manifest_components.filter(func(entry: Dictionary) -> bool: return not entry["transparent_corners"]).size(),
		},
	}
	var manifest_file := FileAccess.open(MANIFEST_PATH, FileAccess.WRITE)
	manifest_file.store_string(JSON.stringify(manifest, "\t") + "\n")
	manifest_file.close()
	print("UI atlas split: %d components -> %s" % [manifest_components.size(), OUTPUT_DIR])


func _make_transparent_crop(crop_rect: Rect2i) -> Image:
	var crop := Image.create(crop_rect.size.x, crop_rect.size.y, false, Image.FORMAT_RGBA8)
	for y in crop_rect.size.y:
		for x in crop_rect.size.x:
			var source_x := crop_rect.position.x + x
			var source_y := crop_rect.position.y + y
			var color := _image.get_pixel(source_x, source_y)
			if _is_chroma_background(color):
				crop.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
			else:
				crop.set_pixel(x, y, Color(color.r, color.g, color.b, 1.0))
	return crop


func _transparent_corners(image: Image) -> bool:
	var last_x := image.get_width() - 1
	var last_y := image.get_height() - 1
	return image.get_pixel(0, 0).a == 0.0 and image.get_pixel(last_x, 0).a == 0.0 and image.get_pixel(0, last_y).a == 0.0 and image.get_pixel(last_x, last_y).a == 0.0


func _guess_component_name(bbox: Dictionary) -> String:
	var x: int = bbox["x"]
	var y: int = bbox["y"]
	var width: int = bbox["width"]
	var height: int = bbox["height"]
	if y < 160:
		if x < 220:
			return "frame_avatar"
		if width > 400:
			return "panel_top_resource_bar"
		return "icon_resource"
	if x < 320 and y < 650:
		return "panel_task"
	if x > 1040 and y < 650 and width > 250:
		return "panel_detail"
	if x > 930 and x < 1110 and y < 650:
		return "button_shortcut"
	if x > 780 and x < 940 and y < 650:
		return "panel_side_rail"
	if y > 620 and x < 1000 and width > 500:
		return "panel_build_catalog"
	if y > 620 and x > 1000 and width > 300:
		return "panel_detail_footer"
	if y > 800 and width > 200:
		return "panel_status"
	if y > 800:
		return "button_action"
	if width > 250:
		return "panel_task_card"
	return "ui_component"


func _unique_name(base: String, counts: Dictionary) -> String:
	var count: int = counts.get(base, 0) + 1
	counts[base] = count
	return base if count == 1 else "%s_%02d" % [base, count]
