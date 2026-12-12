class_name AutoGatherCoordinator
extends RefCounted

## 每种天然原料先标一处。已有目标满员且仍有闲工时，才按需增标。
signal commands_ready(commands: Array)

var _resource_nodes
var _anchor_provider: Callable
var _resource_keys: Array
var _navigation_revision := -1
var _select_source: Callable
var _entry_for: Callable
var _skipped := {}
var enabled := true


func configure(resource_nodes, anchor_provider: Callable, resource_keys: Array, select_source: Callable = Callable()) -> void:
	_resource_nodes = resource_nodes
	_anchor_provider = anchor_provider
	_resource_keys = resource_keys.duplicate()
	_select_source = select_source


## 复用工人已有的可达入口查询，额外标记同样要能从广场往返。
func set_entry_provider(entry_for: Callable) -> void:
	_entry_for = entry_for


## 切回自动模式也要重新选点，即使这期间地图完全没有变化。
func set_enabled(value: bool) -> void:
	enabled = value
	_navigation_revision = -1
	_skipped.clear()
	if enabled:
		return
	var commands := []
	for id in _resource_nodes.marked_ids():
		if _resource_nodes.get_node(id).get("automatic", false):
			commands.append({"op": "unmark", "id": id})
	if not commands.is_empty():
		commands_ready.emit(commands)


## 只扩展本轮已有的自动任务。登记成功后才允许本轮下一位工人认领。
func expand_for_idle(jobs: Array, claimed_fruit: Dictionary) -> Dictionary:
	if not enabled or _navigation_revision < 0:
		return {}
	var keys := {}
	for job: Dictionary in jobs:
		if job.has("resource_node") and job.resource_node.get("automatic", false):
			keys[job.output_resource] = true
	if keys.is_empty():
		return {}
	var node: Dictionary = _resource_nodes.next_unmarked(keys, _anchor_provider.call(), _skipped, claimed_fruit, _entry_for)
	if node.is_empty():
		return {}
	commands_ready.emit([{"op": "mark", "id": node.id, "key": node.resource_key}])
	var marked: Dictionary = _resource_nodes.get_node(node.id)
	return marked if marked.get("marked", false) else {}


func apply_snapshot(_snapshot: Dictionary, navigation_revision := 0) -> void:
	if not enabled or _navigation_revision == navigation_revision:
		return
	_navigation_revision = navigation_revision
	for resource: String in _resource_keys:
		queue_resource(resource, "", true)


## 资源耗尽、清场或取消标记后再选点；平时收发库存不会触发地图扫描。
func queue_resource(resource: String, skip_id := "", check_route := false) -> void:
	if not enabled or _navigation_revision < 0:
		return
	if not skip_id.is_empty():
		_skipped[resource] = skip_id
	var active: bool = _resource_nodes.has_active_auto_mark(resource)
	if active and (not check_route or not _select_source.is_valid()):
		return
	var anchor: Vector2i = _anchor_provider.call()
	var nearest: Dictionary = _resource_nodes.find_nearest_available(resource, anchor)
	var node: Dictionary = _select_source.call(resource, nearest, anchor, skip_id) if _select_source.is_valid() else nearest
	var commands := []
	if active:
		for id in _resource_nodes.auto_marked_ids(resource):
			if id == node.get("id", ""):
				continue
			# 地图刷新时保留其它仍然可达的目标，避免中断在途工人。
			if not node.is_empty() and _entry_for.is_valid() and _entry_for.call(_resource_nodes.get_node(id), anchor) != Vector2i.MAX:
				continue
			commands.append({"op": "unmark", "id": id, "key": resource})
	if not node.is_empty() and not node["marked"]:
		commands.append({"op": "mark", "id": node["id"], "key": resource})
	if not commands.is_empty():
		commands_ready.emit(commands)
