class_name WorldElementRegistry
extends RefCounted

## 版本化世界元素注册表。它只保存可序列化描述，不持有 Node、Sprite 或场景引用。
## 场景恢复顺序：load -> 按 scenario 筛选 -> BuildGrid 占格 -> Economy 登记 ->
## RoadNetwork 道路登记 -> 创建视觉节点；各运行时服务仍是各自状态的唯一权威。

const VERSION := 1
const DEFAULT_PATH := "user://world-elements.json"
const ELEMENT_FIELDS := ["id", "scenario", "kind", "cell", "world_position", "footprint", "asset_id", "metadata", "transient"]

## 实时变更信号：小地图等消费者只读注册表，通过信号驱动重绘。载荷均为深拷贝。
signal element_registered(element: Dictionary)
signal element_updated(element: Dictionary)
signal element_removed(element: Dictionary)
signal registry_reloaded

var _elements: Dictionary = {} # id -> normalized JSON-safe element
var _dirty := false


func register(element: Dictionary) -> Dictionary:
	var normalized := _normalize_element(element)
	if not normalized["ok"]:
		return normalized
	var stored: Dictionary = normalized["element"]
	if _elements.has(stored["id"]):
		return _failure("duplicate_id")
	_elements[stored["id"]] = stored
	# transient 元素是纯运行时实体：注册/变更不得触发持久化脏标记。
	if not stored.get("transient", false):
		_dirty = true
	element_registered.emit(stored.duplicate(true))
	return {"ok": true, "element": stored.duplicate(true)}


func update(id: String, patch_or_element: Dictionary) -> Dictionary:
	if not _elements.has(id):
		return _failure("not_found")
	for key in patch_or_element:
		if typeof(key) != TYPE_STRING or not ELEMENT_FIELDS.has(key):
			return _failure("unknown_field")
	if patch_or_element.has("id") and patch_or_element["id"] != id:
		return _failure("id_mismatch")
	var candidate: Dictionary = _elements[id].duplicate(true)
	candidate.merge(patch_or_element, true)
	var normalized := _normalize_element(candidate)
	if not normalized["ok"]:
		return normalized
	var stored: Dictionary = normalized["element"]
	_elements[id] = stored
	if not stored.get("transient", false):
		_dirty = true
	element_updated.emit(stored.duplicate(true))
	return {"ok": true, "element": stored.duplicate(true)}


func remove(id: String) -> Dictionary:
	if not _elements.has(id):
		return _failure("not_found")
	var removed: Dictionary = _elements[id]
	_elements.erase(id)
	if not removed.get("transient", false):
		_dirty = true
	element_removed.emit(removed.duplicate(true))
	return {"ok": true, "element": removed.duplicate(true)}


func snapshot(include_transient := true) -> Array:
	var result: Array = []
	for id in _elements:
		if not include_transient and _elements[id].get("transient", false):
			continue
		result.append(_elements[id].duplicate(true))
	return result


func get_element(id: String) -> Dictionary:
	if not _elements.has(id):
		return {}
	return _elements[id].duplicate(true)


func has_element(id: String) -> bool:
	return _elements.has(id)


func elements_by_kind(kind: String, scenario: String = "") -> Array:
	var result: Array = []
	for id in _elements:
		var element: Dictionary = _elements[id]
		if element["kind"] != kind:
			continue
		if not scenario.is_empty() and element["scenario"] != scenario:
			continue
		result.append(element.duplicate(true))
	return result


func clear() -> void:
	_elements.clear()
	_dirty = true
	registry_reloaded.emit()


func is_dirty() -> bool:
	return _dirty


func save_if_dirty(path: String = DEFAULT_PATH) -> Dictionary:
	if not _dirty:
		return {"ok": true, "saved": false, "reason": "clean"}
	return save(path)


func save(path: String = DEFAULT_PATH) -> Dictionary:
	# 存档文档只写非 transient 元素：运行时实体永不落盘，VERSION 保持 1。
	var persisted: Array = snapshot(false)
	var document := {"version": VERSION, "elements": persisted}
	var temporary_path := path + ".tmp"
	var temporary_absolute := ProjectSettings.globalize_path(temporary_path)
	var target_absolute := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(temporary_path):
		DirAccess.remove_absolute(temporary_absolute)
	var file := FileAccess.open(temporary_path, FileAccess.WRITE)
	if file == null:
		return _failure("open_temp_failed")
	file.store_string(JSON.stringify(document))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		return _failure("write_temp_failed")
	var rename_error := DirAccess.rename_absolute(temporary_absolute, target_absolute)
	if rename_error != OK:
		return _failure("replace_failed")
	_dirty = false
	return {"ok": true, "saved": true, "count": persisted.size()}


func load(path: String = DEFAULT_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		_elements.clear()
		_dirty = false
		registry_reloaded.emit()
		return {"ok": true, "loaded": false, "reason": "not_found", "count": 0}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _failure("open_failed")
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		return _failure("invalid_json")
	var document = json.data
	if typeof(document) != TYPE_DICTIONARY or document.size() != 2 \
		or not document.has("version") or not document.has("elements"):
		return _failure("invalid_document")
	if document["version"] != VERSION:
		return _failure("unsupported_version")
	if typeof(document["elements"]) != TYPE_ARRAY:
		return _failure("invalid_elements")
	var loaded: Dictionary = {}
	for element in document["elements"]:
		if typeof(element) != TYPE_DICTIONARY:
			return _failure("invalid_element")
		var normalized := _normalize_element(element)
		if not normalized["ok"]:
			return normalized
		var stored: Dictionary = normalized["element"]
		if loaded.has(stored["id"]):
			return _failure("duplicate_id")
		loaded[stored["id"]] = stored
	_elements = loaded
	_dirty = false
	registry_reloaded.emit()
	return {"ok": true, "loaded": true, "count": _elements.size()}


func _normalize_element(element: Dictionary) -> Dictionary:
	for key in element:
		if typeof(key) != TYPE_STRING or not ELEMENT_FIELDS.has(key):
			return _failure("unknown_field")
	for required in ["id", "scenario", "kind"]:
		if not element.has(required) or typeof(element[required]) != TYPE_STRING or element[required].strip_edges().is_empty():
			return _failure("missing_%s" % required)
	var normalized := {
		"id": element["id"].strip_edges(),
		"scenario": element["scenario"].strip_edges(),
		"kind": element["kind"].strip_edges(),
	}
	if element.has("cell"):
		var cell := _normalize_integer_pair(element["cell"])
		if not cell["ok"]:
			return cell
		normalized["cell"] = cell["value"]
	if element.has("world_position"):
		var position := _normalize_number_pair(element["world_position"])
		if not position["ok"]:
			return position
		normalized["world_position"] = position["value"]
	if element.has("footprint"):
		var footprint := _normalize_integer_pair(element["footprint"])
		if not footprint["ok"] or footprint["value"][0] <= 0 or footprint["value"][1] <= 0:
			return _failure("invalid_footprint")
		normalized["footprint"] = footprint["value"]
	if element.has("asset_id"):
		if typeof(element["asset_id"]) != TYPE_STRING or element["asset_id"].strip_edges().is_empty():
			return _failure("invalid_asset_id")
		normalized["asset_id"] = element["asset_id"].strip_edges()
	if element.has("metadata"):
		if typeof(element["metadata"]) != TYPE_DICTIONARY:
			return _failure("invalid_metadata")
		var metadata := _normalize_json_value(element["metadata"])
		if not metadata["ok"]:
			return metadata
		normalized["metadata"] = metadata["value"]
	if element.has("transient"):
		if typeof(element["transient"]) != TYPE_BOOL:
			return _failure("invalid_transient")
		# transient=false 等价于不存该字段：不写入 normalized，保持既有存档格式不变。
		if element["transient"]:
			normalized["transient"] = true
	return {"ok": true, "element": normalized}


func _normalize_integer_pair(value) -> Dictionary:
	if value is Vector2i:
		return {"ok": true, "value": [value.x, value.y]}
	if typeof(value) != TYPE_ARRAY or value.size() != 2:
		return _failure("invalid_integer_pair")
	var result: Array = []
	for item in value:
		if typeof(item) == TYPE_INT:
			result.append(item)
		elif typeof(item) == TYPE_FLOAT and is_finite(item) and floor(item) == item:
			# JSON.parse reads numeric literals as floats, including serialized grid coordinates.
			result.append(int(item))
		else:
			return _failure("invalid_integer_pair")
	return {"ok": true, "value": result}


func _normalize_number_pair(value) -> Dictionary:
	if value is Vector2:
		return {"ok": true, "value": [value.x, value.y]}
	if typeof(value) != TYPE_ARRAY or value.size() != 2:
		return _failure("invalid_number_pair")
	var result: Array = []
	for item in value:
		if typeof(item) != TYPE_INT and typeof(item) != TYPE_FLOAT:
			return _failure("invalid_number_pair")
		if typeof(item) == TYPE_FLOAT and not is_finite(item):
			return _failure("invalid_number_pair")
		result.append(item)
	return {"ok": true, "value": result}


func _normalize_json_value(value) -> Dictionary:
	if value is Vector2i:
		return {"ok": true, "value": [value.x, value.y]}
	if value is Vector2:
		return {"ok": true, "value": [value.x, value.y]}
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return {"ok": true, "value": value}
		TYPE_FLOAT:
			return {"ok": true, "value": value} if is_finite(value) else _failure("invalid_number")
		TYPE_ARRAY:
			var result: Array = []
			for item in value:
				var nested := _normalize_json_value(item)
				if not nested["ok"]:
					return nested
				result.append(nested["value"])
			return {"ok": true, "value": result}
		TYPE_DICTIONARY:
			var result := {}
			for key in value:
				if typeof(key) != TYPE_STRING:
					return _failure("invalid_metadata_key")
				var nested := _normalize_json_value(value[key])
				if not nested["ok"]:
					return nested
				result[key] = nested["value"]
			return {"ok": true, "value": result}
		_:
			return _failure("non_serializable_value")


func _failure(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
