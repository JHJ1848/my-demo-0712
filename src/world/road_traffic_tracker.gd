extends RefCounted

const WINDOW_SECONDS := 20.0
const MINIMUM_TRAFFIC := 3

var _worker_cells: Dictionary = {}
var _arrivals: Dictionary = {}
var _candidate_cells: Array[Vector2i] = []
var _claimed_cells: Dictionary = {}
var _total_steps := 0


func register_worker(worker_id: String, cell: Vector2i, elapsed: float) -> void:
	_worker_cells[worker_id] = cell
	_record_arrival(cell, elapsed)


func record_arrival(worker_id: String, cell: Vector2i, elapsed: float, is_empty: bool) -> void:
	_worker_cells[worker_id] = cell
	_total_steps += 1
	_record_arrival(cell, elapsed)
	if is_empty and not _candidate_cells.has(cell):
		_candidate_cells.append(cell)


## Dragging repositions a worker without turning the manual drop into road traffic.
func set_worker_cell(worker_id: String, cell: Vector2i) -> void:
	_worker_cells[worker_id] = cell


func get_ready_candidate(elapsed: float) -> Dictionary:
	for cell in _candidate_cells:
		if _traffic_in_window(cell, elapsed) >= MINIMUM_TRAFFIC:
			return {"ready": true, "cell": cell}
	return {"ready": false}


func claim_candidate(cell: Vector2i) -> void:
	_candidate_cells.erase(cell)
	_claimed_cells[cell] = true


func release_candidate(cell: Vector2i) -> void:
	if not _claimed_cells.erase(cell):
		return
	if not _candidate_cells.has(cell):
		_candidate_cells.append(cell)


func discard_candidate(cell: Vector2i) -> void:
	_candidate_cells.erase(cell)
	_claimed_cells.erase(cell)


func get_snapshot() -> Dictionary:
	var traffic := {}
	for cell in _arrivals:
		traffic["%d,%d" % [cell.x, cell.y]] = _arrivals[cell].size()
	return {"active_workers": _worker_cells.size(), "total_steps": _total_steps, "candidate_count": _candidate_cells.size(), "claimed_candidate_count": _claimed_cells.size(), "window_seconds": WINDOW_SECONDS, "cell_traffic": traffic}


## 存档导出：只保留候选/认领格；20 秒窗口内的抵达样本跨会话无意义，不落盘。
func export_state() -> Dictionary:
	var candidates: Array = []
	for cell in _candidate_cells:
		candidates.append([cell.x, cell.y])
	var claimed: Array = []
	for cell in _claimed_cells:
		claimed.append([cell.x, cell.y])
	return {"candidates": candidates, "claimed": claimed, "total_steps": _total_steps}


func import_state(state: Dictionary) -> void:
	_candidate_cells.clear()
	_claimed_cells.clear()
	_total_steps = int(state.get("total_steps", 0))
	for pair in state.get("candidates", []):
		_candidate_cells.append(Vector2i(int(pair[0]), int(pair[1])))
	for pair in state.get("claimed", []):
		_claimed_cells[Vector2i(int(pair[0]), int(pair[1]))] = true


func _record_arrival(cell: Vector2i, elapsed: float) -> void:
	var samples: Array = _arrivals.get(cell, [])
	samples.append(elapsed)
	_arrivals[cell] = samples


func _traffic_in_window(cell: Vector2i, elapsed: float) -> int:
	var samples: Array = _arrivals.get(cell, [])
	while not samples.is_empty() and float(samples.front()) < elapsed - WINDOW_SECONDS:
		samples.pop_front()
	_arrivals[cell] = samples
	return samples.size()
