class_name AutoGatherCoordinator
extends RefCounted

## Translates stock hysteresis into resource-node mark commands.
## Node lookup and every world mutation remain owned by ResourceNodeService and Main.

signal commands_ready(commands: Array)

var _resource_nodes
var _anchor_provider: Callable
var _resource_keys: Array[String] = []
var _low_stock := 0
var _high_stock := 0
var _enabled := true
var _active_keys: Dictionary = {}
var _required_stock: Dictionary = {}
var _pending_resource_keys: Dictionary = {}
var _latest_snapshot: Dictionary = {}
var _has_snapshot := false
var _force_full_evaluation := false


func configure(resource_nodes, anchor_provider: Callable, resource_keys: Array, low_stock: int, high_stock: int) -> void:
	_resource_nodes = resource_nodes
	_anchor_provider = anchor_provider
	_resource_keys.clear()
	for key in resource_keys:
		_resource_keys.append(str(key))
	_low_stock = low_stock
	_high_stock = high_stock


func set_enabled(enabled: bool) -> void:
	if _enabled == enabled:
		return
	_enabled = enabled
	if not _enabled:
		_emit_auto_unmarks(_resource_keys)
		_active_keys.clear()
		return
	if _has_snapshot:
		_force_full_evaluation = true
		apply_snapshot(_latest_snapshot)


func is_enabled() -> bool:
	return _enabled


## Planning can raise the activation and completion thresholds for existing resource keys.
func set_required_stock(goals: Dictionary) -> void:
	var required_stock := {}
	for key in _resource_keys:
		var amount := int(goals.get(key, 0))
		if amount > 0:
			required_stock[key] = amount
	if _required_stock == required_stock:
		return
	_required_stock = required_stock
	if _has_snapshot:
		_force_full_evaluation = true
		apply_snapshot(_latest_snapshot)


func get_stock_target(resource_key: String) -> int:
	return maxi(_high_stock, int(_required_stock.get(resource_key, 0)))


func apply_snapshot(snapshot: Dictionary) -> void:
	var previous_snapshot := _latest_snapshot
	var is_first_snapshot := not _has_snapshot
	_latest_snapshot = snapshot.duplicate()
	_has_snapshot = true
	if not _enabled:
		# A disabled save may load its registry after the setting was applied.
		if is_first_snapshot:
			_emit_auto_unmarks(_resource_keys)
		return
	var resource_keys_to_evaluate: Array[String] = []
	if is_first_snapshot or _force_full_evaluation:
		resource_keys_to_evaluate.append_array(_resource_keys)
		_force_full_evaluation = false
		if is_first_snapshot:
			# Restored marks already entered the hysteresis band in the previous session.
			for resource_key in _resource_keys:
				if not _resource_nodes.auto_marked_ids(resource_key).is_empty():
					_active_keys[resource_key] = true
	else:
		# Resource updates are frequent, so only stock changes can cross a hysteresis boundary.
		for resource_key in _resource_keys:
			if int(previous_snapshot.get(resource_key, 0)) != int(snapshot.get(resource_key, 0)):
				resource_keys_to_evaluate.append(resource_key)
	for resource_key in _pending_resource_keys:
		if not resource_keys_to_evaluate.has(resource_key):
			resource_keys_to_evaluate.append(resource_key)
	for resource_key in resource_keys_to_evaluate:
		_pending_resource_keys.erase(resource_key)
		_evaluate_resource_key(resource_key, snapshot)


func _evaluate_resource_key(resource_key: String, snapshot: Dictionary) -> void:
	var stock := int(snapshot.get(resource_key, 0))
	if _active_keys.has(resource_key):
		if stock >= get_stock_target(resource_key):
			_active_keys.erase(resource_key)
			_emit_auto_unmarks([resource_key])
		else:
			_ensure_active_mark(resource_key)
	elif stock < maxi(_low_stock, int(_required_stock.get(resource_key, 0))):
		_active_keys[resource_key] = true
		_ensure_active_mark(resource_key)


## A depleted automatic node asks for its replacement immediately, without waiting for a tick.
func queue_resource(resource_key: String) -> void:
	if not _resource_keys.has(resource_key):
		return
	_pending_resource_keys[resource_key] = true
	if _enabled and _active_keys.has(resource_key) and _has_snapshot:
		_pending_resource_keys.erase(resource_key)
		_evaluate_resource_key(resource_key, _latest_snapshot)


func _ensure_active_mark(resource_key: String) -> void:
	if _resource_nodes.has_active_auto_mark(resource_key):
		return
	var node: Dictionary = _resource_nodes.find_nearest_available(resource_key, _anchor_provider.call())
	if node.is_empty() or node["marked"]:
		return
	var node_id := str(node["id"])
	commands_ready.emit([{"op": "mark", "id": node_id, "key": resource_key}])


func _emit_auto_unmarks(resource_keys: Array) -> void:
	var commands: Array = []
	for resource_key in resource_keys:
		for node_id in _resource_nodes.auto_marked_ids(str(resource_key)):
			commands.append({"op": "unmark", "id": str(node_id), "key": str(resource_key)})
	if not commands.is_empty():
		commands_ready.emit(commands)
