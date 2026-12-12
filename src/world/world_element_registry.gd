class_name WorldElementRegistry
extends RefCounted

## 版本化世界元素注册表。它只保存可序列化描述，不持有 Node、Sprite 或场景引用。
## 场景恢复顺序：load -> 按 scenario 筛选 -> BuildGrid 占格 -> Economy 登记 ->
## RoadNetwork 道路登记 -> 创建视觉节点；各运行时服务仍是各自状态的唯一权威。

const VERSION := 1
const Catalog := preload("res://src/world/save_catalog.gd")
const DEFAULT_PATH := "user://world-elements.json"
const ELEMENT_FIELDS := ["id", "scenario", "kind", "cell", "world_position", "footprint", "asset_id", "metadata", "transient"]

## 实时变更信号：小地图等消费者只读注册表，通过信号驱动重绘。载荷均为深拷贝。
signal element_registered(element: Dictionary)
signal element_updated(element: Dictionary)
signal element_removed(element: Dictionary)
signal registry_reloaded

static var _history_writer := Mutex.new()

var _elements: Dictionary = {} # id -> normalized JSON-safe element
# 每份规范化的持久元素只编码一次。更新替换字符串后，正在写盘的快照仍持有旧值。
var _encoded_elements := {}
var _dirty := false
var _revision := 0
var _pending_revision := -1
var _async_task_id: int = -1
var _pending_async_save_path: String = ""
var _async_write_result: Dictionary = {}
var _pending_async_document := {}
var _history_task_id := -1
var _traffic_arrays := {}
var _traffic_json := {}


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
		_encoded_elements[stored.id] = JSON.stringify(stored, "", false)
		_mark_dirty()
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
	var candidate: Dictionary = _elements[id].duplicate()
	candidate.merge(patch_or_element, true)
	var normalized := _normalize_element(candidate)
	if not normalized["ok"]:
		return normalized
	var stored: Dictionary = normalized["element"]
	if stored.get("transient", false) and _encoded_elements.erase(id):
		_mark_dirty()
	_elements[id] = stored
	if not stored.get("transient", false):
		_encoded_elements[stored.id] = JSON.stringify(stored, "", false)
		_mark_dirty()
	# 系统元数据更新不发射 element_updated 信号，避免小地图等只关心空间实体的视图被无端惊群与全量深拷贝
	if stored.get("kind", "") != "system":
		element_updated.emit(stored.duplicate(true))
	return {"ok": true, "element": stored.duplicate(true)}


## 场景提供独占的交通快照（计步整数和整型坐标对），无需再次逐坐标规范化。
## 其余经济/工人物资仍经过注册表的 JSON 校验。此系统槽不参与地图事件。
func store_game_state(id: String, scenario: String, metadata: Dictionary, traffic: Dictionary) -> Dictionary:
	var normalized := _normalize_json_value(metadata)
	if not normalized.ok:
		return normalized
	var fields: Dictionary = normalized.value
	# 交通可含上万对坐标；坐标表的不可变实例未变时，只重写步数。
	for key in ["candidates", "claimed"]:
		if not is_same(traffic[key], _traffic_arrays.get(key)):
			_traffic_arrays[key] = traffic[key]
			_traffic_json[key] = JSON.stringify(traffic[key], "", false)
	var traffic_text := '{"candidates":%s,"claimed":%s,"total_steps":%d}' % [_traffic_json.candidates, _traffic_json.claimed, traffic.total_steps]
	var parts := PackedStringArray(['"traffic":' + traffic_text])
	for key: String in fields:
		parts.append(JSON.stringify(key) + ":" + JSON.stringify(fields[key], "", false))
	fields["traffic"] = traffic
	_elements[id] = {"id": id, "scenario": scenario, "kind": "system", "metadata": fields}
	_encoded_elements[id] = '{"id":%s,"scenario":%s,"kind":"system","metadata":{%s}}' % [JSON.stringify(id), JSON.stringify(scenario), ",".join(parts)]
	_mark_dirty()
	return {"ok": true}


func remove(id: String) -> Dictionary:
	if not _elements.has(id):
		return _failure("not_found")
	var removed: Dictionary = _elements[id]
	_elements.erase(id)
	_encoded_elements.erase(id)
	if not removed.get("transient", false):
		_mark_dirty()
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


## 免深拷贝只读遍历接口，返回元素字典内部引用，仅限只读消费者（如小地图、状态面板）查询，严禁就地修改内容。
func elements_by_kind_readonly(kind: String, scenario: String = "") -> Array:
	var result: Array = []
	for id in _elements:
		var element: Dictionary = _elements[id]
		if element["kind"] != kind:
			continue
		if not scenario.is_empty() and element["scenario"] != scenario:
			continue
		result.append(element)
	return result


func clear() -> void:
	flush_async_saves()
	_elements.clear()
	_encoded_elements.clear()
	_mark_dirty()
	registry_reloaded.emit()


func is_dirty() -> bool:
	return _dirty


func _mark_dirty() -> void:
	_revision += 1
	_dirty = true


func _finish_async_save() -> void:
	WorkerThreadPool.wait_for_task_completion(_async_task_id)
	_async_task_id = -1
	if not _async_write_result["ok"]:
		_dirty = true


func flush_async_saves(replacing_path := "") -> void:
	if replacing_path.is_empty():
		_finish_history()
	if _async_task_id != -1:
		_finish_async_save()
	if not _pending_async_save_path.is_empty():
		var next_path := _pending_async_save_path
		_pending_async_save_path = ""
		# 同路径的同步事务会立即写最新状态，另一条路径只能提交其排队时的快照。
		if next_path != replacing_path:
			var written := _write_document(_pending_async_document, next_path)
			if written.ok and _pending_revision == _revision and replacing_path.is_empty():
				_dirty = false
			elif not written.ok:
				_dirty = true
				push_error("WorldElementRegistry pending save: %s" % written.reason)
		_pending_async_document = {}


## 只发布已编码字符串和镇名，工作线程不接触活动注册表或场景。
func _snapshot_document() -> Dictionary:
	var meta: Dictionary = _elements.get(Catalog.STATE_ID, {}).get("metadata", {})
	return {"elements": PackedStringArray(_encoded_elements.values()), "town_name": meta.get("town_name")}


func _finish_history() -> void:
	if _history_task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_history_task_id)
		_history_task_id = -1


## 每五分钟独立发布，不清热档脏标记，也不能被高频热档合并掉。
func save_history_async(base_path: String) -> void:
	_finish_history()
	_history_task_id = WorkerThreadPool.add_task(_write_history.bind(_snapshot_document(), base_path))


func _write_history(document: Dictionary, base_path: String) -> void:
	# 切场前后的注册表可能指向同一根，分配文件名、发布和清理必须串行。
	_history_writer.lock()
	var target := Catalog.new_history(base_path)
	if target.is_empty():
		push_warning("无法创建自动历史目录或文件")
	else:
		var result := _write_document(document, target.path, target.owner)
		if result.ok:
			Catalog.prune_history(base_path, target.path)
		else:
			push_warning("自动历史保存失败：%s" % result.reason)
	_history_writer.unlock()


func save_async_if_dirty(path: String = DEFAULT_PATH) -> Dictionary:
	if not _pending_async_save_path.is_empty() and _pending_async_save_path != path:
		flush_async_saves()
	if _async_task_id != -1 and WorkerThreadPool.is_task_completed(_async_task_id):
		_finish_async_save()
	if not _dirty:
		return {"ok": true, "saved": false, "reason": "clean"}
	if _async_task_id != -1:
		_pending_revision = _revision
		_pending_async_document = _snapshot_document()
		_pending_async_save_path = path
		return {"ok": true, "saved": false, "reason": "pending_async_in_progress"}
	var persisted := _snapshot_document()
	_dirty = false
	_pending_async_save_path = ""
	_pending_async_document = {}
	_async_task_id = WorkerThreadPool.add_task(Callable(self, "_write_document_to_disk_task").bind(persisted, path))
	return {"ok": true, "saved": true, "async": true, "count": persisted.elements.size()}


func _write_document_to_disk_task(document: Dictionary, path: String) -> void:
	_async_write_result = _write_document(document, path)
	if not _async_write_result["ok"]:
		push_error("WorldElementRegistry async save: %s" % _async_write_result["reason"])


func save_if_dirty(path: String = DEFAULT_PATH) -> Dictionary:
	if not _dirty and _async_task_id == -1:
		return {"ok": true, "saved": false, "reason": "clean"}
	flush_async_saves(path)
	if not _dirty:
		return {"ok": true, "saved": false, "reason": "clean"}
	return save(path)


func save(path: String = DEFAULT_PATH) -> Dictionary:
	flush_async_saves(path)
	var result := save_snapshot(path)
	if result["ok"]:
		_dirty = false
	return result


## 将当前快照写到另一份存档，保留活动注册表的脏标记。
func save_snapshot(path: String) -> Dictionary:
	var persisted := _snapshot_document()
	var result := _write_document(persisted, path)
	if result["ok"]:
		return {"ok": true, "saved": true, "count": persisted.elements.size()}
	return result


## Windows 覆盖重命名会先删除目标。先向不存在的提交文件重命名，
## 再归并到常规路径，保证归并中断时加载仍能读取已经提交的完整快照。
func _write_document(document: Dictionary, path: String, history := "") -> Dictionary:
	var commit_path := path + ".commit"
	var commit_absolute := ProjectSettings.globalize_path(commit_path)
	var target_absolute := ProjectSettings.globalize_path(path)
	if DirAccess.dir_exists_absolute(target_absolute):
		return _failure("target_is_directory")
	if FileAccess.file_exists(commit_path) and DirAccess.rename_absolute(commit_absolute, target_absolute) != OK:
		return _failure("finish_previous_commit_failed")
	var temporary_path := path + ".tmp"
	var file := FileAccess.open(temporary_path, FileAccess.WRITE)
	if file == null:
		return _failure("open_temp_failed")
	var body := (",".join(document.elements) + "]}").to_utf8_buffer()
	var prefix := Catalog.PREFIX
	if document.town_name is String:
		var now := int(Time.get_unix_time_from_system())
		var created := now
		if history.is_empty() and FileAccess.file_exists(path):
			var previous := Catalog.probe(path)
			created = previous.created_at if previous.created_at > 0 else previous.modified_at
		prefix = Catalog.header(document.town_name, created, now, body.size(), history)
	var written := file.store_string(prefix) and file.store_buffer(body)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if not written or write_error != OK:
		return _failure("write_temp_failed")
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary_path), commit_absolute) != OK:
		return _failure("commit_failed")
	# 提交文件从这一刻起就是有效存档，归并失败时留待下一次写入。
	DirAccess.rename_absolute(commit_absolute, target_absolute)
	return {"ok": true}


static func committed_save_path(path: String) -> String:
	return Catalog.committed_path(path)


func load(path: String = DEFAULT_PATH) -> Dictionary:
	flush_async_saves()
	path = committed_save_path(path)
	if not FileAccess.file_exists(path):
		_elements.clear()
		_encoded_elements.clear()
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
		# 摘要属于该文件，不把原槽的创建时间和历史归属带进新镇或另一格。
		if stored.id == Catalog.HEADER_ID and stored.kind == "system":
			continue
		if loaded.has(stored["id"]):
			return _failure("duplicate_id")
		loaded[stored["id"]] = stored
	_elements = loaded
	_encoded_elements.clear()
	for element: Dictionary in loaded.values():
		if not element.get("transient", false):
			_encoded_elements[element.id] = JSON.stringify(element, "", false)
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
