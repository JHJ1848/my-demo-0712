extends RefCounted

const SPANS := {"wood_bridge": 8, "stone_bridge": 20}
const BANK_SEARCH := 20 # 仅吸附当前河段，避免沿河跳到远处泉口。
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]


static func plan(grid, kind: String, hover: Vector2i, plaza: Rect2i, blocked: Dictionary) -> Dictionary:
	if not grid.is_footprint_in_bounds(hover, Vector2i.ONE) or not grid.water_cells.has(hover):
		return {"ok": false, "reason": "请选择河道水面"}
	if blocked.has(hover) or grid.waterwork_at(hover) != -1:
		return {"ok": false, "reason": "这段水面已有设施或障碍"}
	if kind == "wheel":
		return _wheel(grid, hover, plaza, blocked)
	if not SPANS.has(kind):
		return {"ok": false, "reason": "未知水利设施"}
	var best: Dictionary = {}
	var limit: int = SPANS[kind]
	# 只认穿过鼠标的连续湿格，两侧第一格必须是可用干岸。等长时固定优先横跨。
	for axis: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
		var entry := _bank(grid, hover, -axis, limit)
		var end := _bank(grid, hover, axis, limit)
		var span := absi(end.x - entry.x) + absi(end.y - entry.y) - 1
		if span > limit or (not best.is_empty() and best.cells.size() <= span):
			continue
		# 让工人从靠近小镇的一端开工，避免先绕到河对岸。
		if plaza.has_area() and plaza.get_center().distance_squared_to(end) < plaza.get_center().distance_squared_to(entry):
			var swap := entry
			entry = end
			end = swap
			axis = -axis
		var cells: Array[Vector2i] = []
		for i in span:
			cells.append(entry + axis * (i + 1))
		var channel: Array[Vector2i] = []
		var candidate := _plan(kind, cells[0], axis, cells, channel, entry, end)
		if validate(grid, candidate, plaza, blocked):
			best = candidate
	if best.is_empty():
		return {"ok": false, "reason": "需要两端空旷的干岸，桥长最多 %d 个水格" % SPANS[kind]}
	return best


static func _plan(kind: String, anchor: Vector2i, axis: Vector2i, cells: Array[Vector2i], channel: Array[Vector2i], entry: Vector2i, end: Vector2i) -> Dictionary:
	return {"ok": true, "reason": "", "kind": kind, "anchor": anchor, "axis": axis,
		"cells": cells, "channel": channel, "entry": entry, "exit": end}


static func _dry(grid, cell: Vector2i, blocked: Dictionary) -> bool:
	return not blocked.has(cell) and grid.waterwork_at(cell) == -1 and grid.can_place(cell, Vector2i.ONE, true)


static func _bank(grid, hover: Vector2i, axis: Vector2i, limit: int) -> Vector2i:
	var cell := hover + axis
	for step in limit:
		if not grid.water_cells.has(cell):
			break
		cell += axis
	return cell


static func _wheel(grid, hover: Vector2i, plaza: Rect2i, blocked: Dictionary) -> Dictionary:
	if not grid.is_footprint_in_bounds(plaza.position, plaza.size):
		return {"ok": false, "reason": "需要可接入的广场"}
	var banks: Array[Dictionary] = []
	for axis: Vector2i in DIRECTIONS:
		var entry := _bank(grid, hover, axis, BANK_SEARCH)
		var anchor: Vector2i = entry - axis
		if blocked.has(anchor) or grid.waterwork_at(anchor) != -1 or plaza.has_point(entry) or not _dry(grid, entry, blocked):
			continue
		banks.append({"anchor": anchor, "entry": entry, "axis": axis})
	# 先吸附最近岸，等距优先广场侧。被封死时仍可尝试同一河段的另一岸。
	banks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da := hover.distance_squared_to(a.anchor)
		var db := hover.distance_squared_to(b.anchor)
		if da != db:
			return da < db
		return plaza.get_center().distance_squared_to(a.entry) < plaza.get_center().distance_squared_to(b.entry))
	for bank in banks:
		var channel := _route(grid.channel_map(), bank.entry, plaza, blocked)
		if not channel.is_empty():
			var cells: Array[Vector2i] = [bank.anchor]
			return _plan("wheel", bank.anchor, bank.axis, cells, channel, bank.entry, channel.back())
	return {"ok": false, "reason": "没有能引水至广场外缘的空岸"}


## 中心只作寻路目标，第一处贴广场的干格即为渠尾。临时阻挡不污染下次预览。
static func _route(map: AStarGrid2D, entry: Vector2i, plaza: Rect2i, blocked: Dictionary) -> Array[Vector2i]:
	var opened: Array[Vector2i] = []
	var closed: Array[Vector2i] = []
	for y in range(plaza.position.y, plaza.end.y):
		for x in range(plaza.position.x, plaza.end.x):
			var cell := Vector2i(x, y)
			if map.is_point_solid(cell):
				opened.append(cell)
				map.set_point_solid(cell, false)
	for cell: Vector2i in blocked:
		if map.is_in_boundsv(cell) and not plaza.has_point(cell) and not map.is_point_solid(cell):
			closed.append(cell)
			map.set_point_solid(cell)
	var path := map.get_id_path(entry, plaza.get_center())
	for cell in opened:
		map.set_point_solid(cell)
	for cell in closed:
		map.set_point_solid(cell, false)
	for i in path.size():
		if _at_plaza(path[i], plaza):
			path.resize(i + 1)
			return path
	return []


static func _at_plaza(cell: Vector2i, plaza: Rect2i) -> bool:
	for axis: Vector2i in DIRECTIONS:
		if plaza.has_point(cell + axis):
			return true
	return false


## 按保存的路径校验，城镇变化后不强求重算出相同最短路。
static func validate(grid, record: Dictionary, plaza: Rect2i, blocked: Dictionary) -> bool:
	if not fits_grid(grid, record, blocked):
		return false
	if record.kind != "wheel":
		return not plaza.has_point(record.entry) and not plaza.has_point(record.exit)
	if not grid.is_footprint_in_bounds(plaza.position, plaza.size) or not _at_plaza(record.exit, plaza):
		return false
	for cell: Vector2i in record.channel:
		if plaza.has_point(cell):
			return false
	return true


## 安装和恢复共用地形约束；资源快照和广场位置由恢复方传给 validate。
static func fits_grid(grid, record: Dictionary, blocked: Dictionary) -> bool:
	if not record.has_all(["kind", "anchor", "axis", "cells", "channel", "entry", "exit"]):
		return false
	if not record.kind is String or not record.anchor is Vector2i or not record.entry is Vector2i or not record.exit is Vector2i \
			or not record.axis is Vector2i or not DIRECTIONS.has(record.axis):
		return false
	if not record.cells is Array or not record.channel is Array or record.cells.is_empty():
		return false
	for cell in record.cells:
		if not cell is Vector2i or not grid.is_footprint_in_bounds(cell, Vector2i.ONE) or not grid.water_cells.has(cell) \
				or blocked.has(cell) or grid.waterwork_at(cell) != -1:
			return false
	if record.kind != "wheel":
		if not SPANS.has(record.kind) or record.cells.size() > SPANS[record.kind] or not record.channel.is_empty():
			return false
		if not record.cells.has(record.anchor) or not _dry(grid, record.entry, blocked) or not _dry(grid, record.exit, blocked):
			return false
		var cursor: Vector2i = record.entry
		for cell: Vector2i in record.cells:
			cursor += record.axis
			if cell != cursor:
				return false
		return cursor + record.axis == record.exit
	if record.cells.size() != 1 or record.anchor != record.cells[0] or record.anchor + record.axis != record.entry:
		return false
	if record.channel.is_empty() or record.channel.front() != record.entry or record.channel.back() != record.exit:
		return false
	var seen := {}
	var previous: Vector2i = record.anchor
	for cell in record.channel:
		if not cell is Vector2i or not DIRECTIONS.has(cell - previous) or seen.has(cell) or not _dry(grid, cell, blocked):
			return false
		seen[cell] = true
		previous = cell
	return true
