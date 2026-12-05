class_name AutoGatherCoordinator
extends RefCounted

## 每种天然原料保持一个可采目标。稀缺度改变工人选择它的概率，库存数量不会停采。
signal commands_ready(commands: Array)

var _resource_nodes
var _anchor_provider: Callable
var _resource_keys: Array
var _navigation_revision := -1
var _select_source: Callable


func configure(resource_nodes, anchor_provider: Callable, resource_keys: Array, select_source: Callable = Callable()) -> void:
	_resource_nodes = resource_nodes
	_anchor_provider = anchor_provider
	_resource_keys = resource_keys.duplicate()
	_select_source = select_source


func apply_snapshot(_snapshot: Dictionary, navigation_revision := 0) -> void:
	if _navigation_revision == navigation_revision:
		return
	_navigation_revision = navigation_revision
	for resource: String in _resource_keys:
		queue_resource(resource, "", true)


## 资源耗尽、清场或取消标记后再选点；平时收发库存不会触发地图扫描。
func queue_resource(resource: String, skip_id := "", check_route := false) -> void:
	if _navigation_revision < 0:
		return
	var active: bool = _resource_nodes.has_active_auto_mark(resource)
	if active and (not check_route or not _select_source.is_valid()):
		return
	var anchor: Vector2i = _anchor_provider.call()
	var nearest: Dictionary = _resource_nodes.find_nearest_available(resource, anchor)
	var node: Dictionary = _select_source.call(resource, nearest, anchor, skip_id) if _select_source.is_valid() else nearest
	var commands := []
	if active:
		for id in _resource_nodes.auto_marked_ids(resource):
			if id != node.get("id", ""):
				commands.append({"op": "unmark", "id": id, "key": resource})
	if not node.is_empty() and not node["marked"]:
		commands.append({"op": "mark", "id": node["id"], "key": resource})
	if not commands.is_empty():
		commands_ready.emit(commands)
