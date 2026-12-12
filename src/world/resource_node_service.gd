class_name ResourceNodeService
extends RefCounted

## Incremental mine-resource index. Query snapshots contain only:
## id, resource_key, cell (Vector2i), footprint (Vector2i), remaining, crop_remaining, marked, automatic, display_kind.

const EconomyClass = preload("res://src/economy/economy.gd")

var _registry: Object
var _scenario_id := ""
var _nodes_by_id: Dictionary = {}
var _ids_by_resource_key: Dictionary = {}
# Counts automatic marks with stock remaining. Manual marks never block closer automatic work.
var _active_auto_mark_counts: Dictionary = {}


func configure(registry: Object, scenario_id: String) -> void:
	_disconnect_registry()
	_registry = registry
	_scenario_id = scenario_id
	_connect_registry()
	rebuild_index()


## Rebuild is reserved for initial setup and registry reload; normal mutations update one node.
func rebuild_index() -> void:
	_nodes_by_id.clear()
	_ids_by_resource_key.clear()
	_active_auto_mark_counts.clear()
	if _registry == null:
		return
	for element in _registry.snapshot():
		_index_element(element)


func has_active_auto_mark(resource_key: String) -> bool:
	return _active_auto_mark_counts.has(resource_key)


## 小、中、大点按边长容纳 1、2、4 人。未写占地的旧资源按单格处理。
static func gather_limit(node: Dictionary) -> int:
	var size = node.get("footprint", Vector2i.ONE)
	var side := mini(int(size[0]), int(size[1]))
	return 4 if side >= 4 else (2 if side >= 2 else 1)


func auto_marked_ids(resource_key: String) -> Array[String]:
	var ids: Array[String] = []
	for node_id in _ids_by_resource_key.get(resource_key, []):
		var node: Dictionary = _nodes_by_id[node_id]
		if node["marked"] and node["automatic"]:
			ids.append(node_id)
	ids.sort()
	return ids


func find_nearest_available(resource_key: String, anchor: Vector2i) -> Dictionary:
	var nearest := {}
	var nearest_distance := 1 << 30
	for node_id in _ids_by_resource_key.get(resource_key, []):
		var node: Dictionary = _nodes_by_id[node_id]
		if node["remaining"] <= 0:
			continue
		var distance := _manhattan_distance(node["cell"], anchor)
		if distance < nearest_distance or (distance == nearest_distance and (nearest.is_empty() or node_id < nearest["id"])):
			nearest = node
			nearest_distance = distance
	return nearest.duplicate()


## 仅当已有任务都派不出去时，从同类索引按距离尝试未标记的点。
func next_unmarked(keys: Dictionary, anchor: Vector2i, skipped: Dictionary, claimed_fruit: Dictionary, entry_for: Callable) -> Dictionary:
	var candidates: Array[Dictionary] = []
	for key in keys:
		for id in _ids_by_resource_key.get(key, []):
			var node: Dictionary = _nodes_by_id[id]
			if node.marked or node.remaining <= 0 or id == skipped.get(key):
				continue
			if claimed_fruit.has(id) and gather_limit(node) == 1:
				continue
			candidates.append({"id": id, "distance": _manhattan_distance(node.cell, anchor)})
	candidates.sort_custom(func(a, b): return a.distance < b.distance or (a.distance == b.distance and a.id < b.id))
	for candidate in candidates:
		var node: Dictionary = _nodes_by_id[candidate.id]
		if entry_for.call(node, anchor) != Vector2i.MAX:
			return node.duplicate()
	return {}


func find_nearest_marked(origin: Vector2i, excluded_ids: Dictionary = {}) -> Dictionary:
	var nearest := {}
	var nearest_distance := 1 << 30
	for node_id in _nodes_by_id:
		if excluded_ids.has(node_id):
			continue
		var node: Dictionary = _nodes_by_id[node_id]
		if not node["marked"] or node["remaining"] <= 0:
			continue
		var distance := _manhattan_distance(node["cell"], origin)
		if distance < nearest_distance or (distance == nearest_distance and (nearest.is_empty() or node_id < nearest["id"])):
			nearest = node
			nearest_distance = distance
	return nearest.duplicate()


func find_nearest_fruit_tree(origin: Vector2i, max_distance: int, excluded_ids: Dictionary = {}) -> Dictionary:
	var nearest := {}
	var nearest_distance := max_distance + 1
	for node_id in _ids_by_resource_key.get("wood", []):
		if excluded_ids.has(node_id):
			continue
		var node: Dictionary = _nodes_by_id[node_id]
		if node["display_kind"] != "tree" or node["crop_remaining"] <= 0:
			continue
		var distance := _manhattan_distance(node["cell"], origin)
		if distance > max_distance:
			continue
		if distance < nearest_distance or (distance == nearest_distance and (nearest.is_empty() or node_id < nearest["id"])):
			nearest = {"id": node_id, "cell": node["cell"], "remaining_crop": node["crop_remaining"]}
			nearest_distance = distance
	return nearest


func marked_ids() -> Array[String]:
	var ids: Array[String] = []
	for node_id in _nodes_by_id:
		if _nodes_by_id[node_id]["marked"]:
			ids.append(node_id)
	ids.sort()
	return ids


func get_node(node_id: String) -> Dictionary:
	return _nodes_by_id.get(node_id, {}).duplicate()


func _connect_registry() -> void:
	if _registry == null:
		return
	_registry.connect("element_registered", Callable(self, "_on_element_registered"))
	_registry.connect("element_updated", Callable(self, "_on_element_updated"))
	_registry.connect("element_removed", Callable(self, "_on_element_removed"))
	_registry.connect("registry_reloaded", Callable(self, "rebuild_index"))


func _disconnect_registry() -> void:
	if _registry == null:
		return
	for connection in [
		["element_registered", Callable(self, "_on_element_registered")],
		["element_updated", Callable(self, "_on_element_updated")],
		["element_removed", Callable(self, "_on_element_removed")],
		["registry_reloaded", Callable(self, "rebuild_index")],
	]:
		if _registry.is_connected(connection[0], connection[1]):
			_registry.disconnect(connection[0], connection[1])


func _on_element_registered(element: Dictionary) -> void:
	_index_element(element)


func _on_element_updated(element: Dictionary) -> void:
	_index_element(element)


func _on_element_removed(element: Dictionary) -> void:
	_remove_node(str(element.get("id", "")))


func _index_element(element: Dictionary) -> void:
	var node := _node_from_element(element)
	var node_id := str(element.get("id", ""))
	_remove_node(node_id)
	if node.is_empty():
		return
	_nodes_by_id[node_id] = node
	var ids: Array = _ids_by_resource_key.get(node["resource_key"], [])
	ids.append(node_id)
	_ids_by_resource_key[node["resource_key"]] = ids
	if _is_active_auto_mark(node):
		var key: String = node["resource_key"]
		_active_auto_mark_counts[key] = int(_active_auto_mark_counts.get(key, 0)) + 1


func _remove_node(node_id: String) -> void:
	if not _nodes_by_id.has(node_id):
		return
	var node: Dictionary = _nodes_by_id[node_id]
	var key: String = node["resource_key"]
	if _is_active_auto_mark(node):
		var remaining_marks := int(_active_auto_mark_counts[key]) - 1
		if remaining_marks == 0:
			_active_auto_mark_counts.erase(key)
		else:
			_active_auto_mark_counts[key] = remaining_marks
	var ids: Array = _ids_by_resource_key[key]
	ids.erase(node_id)
	if ids.is_empty():
		_ids_by_resource_key.erase(key)
	else:
		_ids_by_resource_key[key] = ids
	_nodes_by_id.erase(node_id)


func _is_active_auto_mark(node: Dictionary) -> bool:
	return node["marked"] and node["automatic"] and node["remaining"] > 0


func _node_from_element(element: Dictionary) -> Dictionary:
	if str(element.get("scenario", "")) != _scenario_id or str(element.get("kind", "")) != "decoration":
		return {}
	var metadata: Dictionary = element.get("metadata", {})
	var resource_key := str(metadata.get("resource_key", ""))
	if not EconomyClass.RESOURCE_NAMES.has(resource_key):
		return {}
	var raw_cell: Array = element.get("cell", [])
	if raw_cell.size() != 2:
		return {}
	# 占格尺寸默认 1x1，兼容旧档；新档顶层包含正整数对 [w, h]
	var footprint := Vector2i.ONE
	var raw_footprint = element.get("footprint", null)
	if raw_footprint is Array and raw_footprint.size() == 2:
		var fw := int(raw_footprint[0])
		var fh := int(raw_footprint[1])
		if fw > 0 and fh > 0:
			footprint = Vector2i(fw, fh)
	return {
		"id": str(element["id"]),
		"resource_key": resource_key,
		"cell": Vector2i(int(raw_cell[0]), int(raw_cell[1])),
		"footprint": footprint,
		"remaining": int(metadata.get("resource_remaining", 0)),
		# Crop stock is separate from generic resource stock and supports fruit dispatch queries.
		"crop_remaining": int(metadata.get("crop_remaining", 0)),
		"marked": bool(metadata.get("gather_marked", false)),
		"automatic": bool(metadata.get("gather_mark_auto", false)),
		"display_kind": str(metadata.get("display_kind", "")),
	}


func _manhattan_distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)
