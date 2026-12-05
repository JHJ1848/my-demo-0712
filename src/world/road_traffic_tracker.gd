extends RefCounted

const WINDOW_SECONDS := 60.0
const TARGET_TRAFFIC := 10

var _worker_cells: Dictionary = {}
var _arrivals: Dictionary = {}
var _candidate_cells: Array[Vector2i] = []
var _claimed_cells: Dictionary = {}
var _total_steps := 0
var _saved_candidates := []
var _saved_claimed := []


func _init() -> void:
	_saved_candidates.make_read_only()
	_saved_claimed.make_read_only()


## Spawn and restore establish position without counting as a footstep.
func register_worker(worker_id: String, cell: Vector2i, _elapsed: float) -> void:
	_worker_cells[worker_id] = cell


func record_arrival(worker_id: String, cell: Vector2i, elapsed: float, is_empty: bool) -> int:
	_worker_cells[worker_id] = cell
	_total_steps += 1
	if not is_empty:
		return 0
	_record_arrival(cell, elapsed)
	if not _candidate_cells.has(cell):
		_candidate_cells.append(cell)
	return get_traffic_in_window(cell, elapsed)


## Dragging repositions a worker without turning the manual drop into road traffic.
func set_worker_cell(worker_id: String, cell: Vector2i) -> void:
	_worker_cells[worker_id] = cell


func get_traffic_cells() -> Array:
	return _arrivals.keys()


func clear_cell_traffic(cell: Vector2i) -> void:
	_arrivals.erase(cell)


func get_snapshot() -> Dictionary:
	var traffic := {}
	for cell in _arrivals:
		traffic["%d,%d" % [cell.x, cell.y]] = _arrivals[cell].size()
	return {"active_workers": _worker_cells.size(), "total_steps": _total_steps, "candidate_count": _candidate_cells.size(), "claimed_candidate_count": _claimed_cells.size(), "window_seconds": WINDOW_SECONDS, "cell_traffic": traffic}


## 存档导出：只保留候选/认领格；60 秒滚动窗口内的抵达样本不落盘。
func export_state() -> Dictionary:
	# 候选格在两次读档之间只追加。旧快照保留原数组，步数变化不重建整张坐标表。
	if _saved_candidates.size() != _candidate_cells.size():
		var updated := _saved_candidates.duplicate()
		for index in range(updated.size(), _candidate_cells.size()):
			updated.append(_saved_pair(_candidate_cells[index]))
		updated.make_read_only()
		_saved_candidates = updated
	return {"candidates": _saved_candidates, "claimed": _saved_claimed, "total_steps": _total_steps}


func _saved_pair(cell: Vector2i) -> Array:
	var pair := [cell.x, cell.y]
	pair.make_read_only()
	return pair


func import_state(state: Dictionary) -> void:
	_candidate_cells.clear()
	_claimed_cells.clear()
	_saved_candidates = []
	_saved_candidates.make_read_only()
	_saved_claimed = []
	_total_steps = int(state.get("total_steps", 0))
	for pair in state.get("candidates", []):
		_candidate_cells.append(Vector2i(int(pair[0]), int(pair[1])))
	for pair in state.get("claimed", []):
		_claimed_cells[Vector2i(int(pair[0]), int(pair[1]))] = true
	for cell in _claimed_cells:
		_saved_claimed.append(_saved_pair(cell))
	_saved_claimed.make_read_only()


func _record_arrival(cell: Vector2i, elapsed: float) -> void:
	var samples: Array = _arrivals.get(cell, [])
	samples.append(elapsed)
	_arrivals[cell] = samples


## Retain arrivals exactly 60 seconds old, as in the original rolling window.
func get_traffic_in_window(cell: Vector2i, elapsed: float) -> int:
	var samples: Array = _arrivals.get(cell, [])
	while not samples.is_empty() and float(samples.front()) < elapsed - WINDOW_SECONDS:
		samples.pop_front()
	if samples.is_empty():
		clear_cell_traffic(cell)
	return samples.size()
