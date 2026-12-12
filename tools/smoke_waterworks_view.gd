extends SceneTree

const Grid := preload("res://src/world/build_grid.gd")
const View := preload("res://src/world/waterworks_view.gd")
const Network := preload("res://src/world/waterworks_network.gd")
const ID := 1000000000

var grid := Grid.new()
var view := View.new()
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)


func _run() -> void:
	root.add_child(grid)
	grid.configure(null)
	grid.world_origin = Vector2(37.5, -20.0)
	root.add_child(view)
	view.configure(grid)
	_expect(not view.is_processing() and view.get_child_count() == 0, "empty town stays idle")
	await _bridges()
	await _wheel()
	_corners()
	await _preview()
	view.sync({})
	_expect(not view.is_processing() and view.get_child_count() == 0, "all layers released")
	view.free()
	grid.free()
	print("smoke_waterworks_view: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _bridges() -> void:
	for kind: String in ["wood_bridge", "stone_bridge"]:
		for axis: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var start := Vector2i(-18, -10)
			var length := 8 if kind == "wood_bridge" else 20
			var cells: Array[Vector2i] = []
			for i in length:
				cells.append(start + axis * (i + 1))
			var end: Vector2i = cells.back() + axis
			var record := {"kind": kind, "id": ID, "entry": start, "exit": end, "axis": axis, "cells": cells,
				"anchor": cells[0], "channel": [], "progress": 1.0, "complete": true}
			var plan := record.duplicate()
			plan.ok = true
			plan.hover = cells[0]
			view.preview(plan)
			_expect(view.get_node("Preview").get_child_count() == length + 3, "preview includes both banks and contour")
			plan.ok = false
			view.preview(plan)
			await process_frame
			var rejected := view.get_node("Preview") as Node2D
			_expect(rejected.modulate.r > rejected.modulate.g and rejected.modulate.a < 1.0, "red unaffordable span")
			view.preview({})
			view.sync({ID: record})
			var site := view.get_node("Waterwork%d" % ID)
			_expect(site.contact.visible and site.contact.z_index > -15 and site.contact.z_index < -10,
				"bridge has a continuous contact shadow below road depth")
			await process_frame
			var ends := 0
			var decks := 0
			var y := -INF
			var suffix := "-x.png" if axis.x else "-y.png"
			for child in site.get_children():
				if child is not Sprite2D:
					continue
				var part := child as Sprite2D
				var cell := grid.world_to_cell(part.position)
				var bank := cell == start or cell == end
				var segment := "-end" if bank else "-bridge"
				var path := kind.get_slice("_", 0) + segment + suffix
				_expect(part.texture.resource_path.get_file() == path and part.texture.get_size() == Vector2(96, 128), path)
				_expect(part.position.is_equal_approx(grid.cell_to_world_center(cell)) and part.scale == Vector2(0.5, 0.5)
					and part.offset == Vector2.ZERO and part.rotation == 0 and part.z_index > -10 and part.z_index < -3
					and part.position.y > y, "projected bridge depth and anchor")
				y = part.position.y
				if bank:
					ends += 1
				else:
					decks += 1
			_expect(ends == 2 and decks == length and not view.is_processing(), "two dry ends and one deck per wet cell")
	view.sync({})


func _wheel() -> void:
	var anchor := Vector2i(-11, 4)
	grid.water_cells[anchor] = true
	var record := Network.plan(grid, "wheel", anchor, Rect2i(-2, -2, 4, 4), {})
	_expect(record.ok and record.channel.size() > 2, "real route to plaza")
	record.merge({"id": ID, "progress": 0.0, "complete": false})
	_expect(grid.install_waterwork(record), "install wheel")
	view.sync(grid.waterworks)
	var site = view.get_node("Waterwork%d" % ID)
	var mesh: ArrayMesh = site.trough.mesh
	_expect(site.wheel.z_index == 4 * (300 + anchor.x + anchor.y) and site.trough.z_index < -3
		and site.plates.z_index > site.trough.z_index and site.meter.z_index > site.wheel.z_index,
		"worker-depth wheel, grounded crossing and raised meter")
	var strip := mesh.surface_get_arrays(0)
	var points: PackedVector2Array = strip[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = strip[Mesh.ARRAY_TEX_UV]
	_expect(points.size() == (record.channel.size() + 2) * 2, "one shared pair per corner plus ends")
	for i: int in record.channel.size():
		var n := 2 * (i + 1)
		_expect(points[n].lerp(points[n + 1], 0.5).distance_to(grid.cell_to_world_center(record.channel[i])) < 0.001
			and uv[n].x > uv[n - 2].x and uv[n] == Vector2(i, -1) and uv[n + 1] == Vector2(i, 1), "continuous directed strip")
	_expect(site.outline.visible and site.meter.visible and site.trough.material.get_shader_parameter("dry"), "construction contour and dry bed")
	_expect(not site.contact.visible, "no wake while under construction")
	record.progress = 0.625
	view.sync(grid.waterworks)
	await process_frame
	_expect(site.record.progress == 0.625 and site.trough.mesh == mesh, "in-place progress retains geometry")
	view._process(0.2)
	_expect(site.wheel.frame == 0, "unfinished wheel motionless")
	grid.finish_waterwork(ID)
	view.sync(grid.waterworks)
	_expect(not site.outline.visible and not site.meter.visible and site.trough.mesh == mesh, "commission in place")
	_expect(site.contact.visible and site.contact.z_index < site.trough.z_index
		and site.contact.material.get_shader_parameter("wheel_contact"), "water-facing wake behind channel")
	view.set_rate(1.0)
	view._process(0.21)
	_expect(site.wheel.frame == 2 and is_equal_approx(site.trough.material.get_shader_parameter("seconds"), 0.21), "10 fps and flow")
	view.set_rate(0.0)
	view._process(4.0)
	_expect(site.wheel.frame == 2 and is_equal_approx(site.trough.material.get_shader_parameter("seconds"), 0.21), "pause")
	_expect(is_equal_approx(site.contact.material.get_shader_parameter("seconds"), 0.21), "pause freezes local ripples")
	var crossing: Vector2i = record.channel[1]
	_expect(grid.place(crossing, Vector2i.ONE, {"kind":"road"}) > 0, "road built over channel")
	view._process(0.1)
	await process_frame
	_expect(site.crossings.has(crossing) and site.trough.mesh == mesh and site.wheel.frame == 2, "plate added without rebuilding or advancing")
	grid.remove_at(crossing)
	view._process(0.1)
	_expect(site.crossings.is_empty(), "plate removed")
	view.set_rate(3.0)
	view._process(0.5)
	_expect(site.wheel.frame == 1 and is_equal_approx(site.trough.material.get_shader_parameter("seconds"), 1.71), "triple speed wraps atlas")
	_expect(is_equal_approx(site.contact.material.get_shader_parameter("seconds"), 1.71), "wake follows triple speed")
	view.sync(grid.waterworks)
	_expect(site == view.get_node("Waterwork%d" % ID) and site.wheel.frame == 1, "unchanged sync")
	grid.remove_waterwork(ID)
	view.sync(grid.waterworks)
	_expect(not is_instance_valid(site) and not view.is_processing(), "removed wheel releases geometry")
	grid.water_cells.clear()


func _corners() -> void:
	# 连续拐弯时左右渠沿均应有正向长度，三角带不能翻折，出口要到最后一格的边缘。
	var route := {"entry": Vector2i.RIGHT, "axis": Vector2i.RIGHT, "exit": Vector2i(2, 0),
		"channel": [Vector2i.RIGHT, Vector2i(1, 1), Vector2i(2, 1), Vector2i(2, 0)]}
	var strip := view._channel_mesh(route).surface_get_arrays(0)
	var points: PackedVector2Array = strip[Mesh.ARRAY_VERTEX]
	var origin := grid.cell_to_world_center(Vector2i.ZERO)
	var width := points[0].distance_to(points[1]) / origin.distance_to(grid.cell_to_world_center(Vector2i.DOWN))
	_expect(width >= 0.9 and width < 0.96, "masonry stays within the road cover")
	var inlet := origin.lerp(grid.cell_to_world_center(route.entry), 0.5)
	var outlet := grid.cell_to_world_center(route.exit).lerp(grid.cell_to_world_center(Vector2i(2, -1)), 0.5)
	_expect(points[0].lerp(points[1], 0.5).distance_to(inlet) < 0.001
		and points[-2].lerp(points[-1], 0.5).distance_to(outlet) < 0.001, "corner channel reaches both tile edges")
	for i in range(2, points.size()):
		var area := (points[i - 1] - points[i - 2]).cross(points[i] - points[i - 2])
		_expect(area < 0.0 if i % 2 == 0 else area > 0.0, "corner strip has consistent winding")


func _preview() -> void:
	var directions := {Vector2i.RIGHT: "xp", Vector2i.LEFT: "xm", Vector2i.DOWN: "yp", Vector2i.UP: "ym"}
	for axis in directions:
		var anchor := Vector2i(4, -7)
		var entry: Vector2i = anchor + axis
		var plan := {"ok": true, "kind": "wheel", "anchor": anchor, "axis": axis, "cells": [anchor],
			"channel": [entry], "entry": entry, "exit": entry}
		view.preview(plan)
		await process_frame
		var ghost := view.get_node("Preview") as Node2D
		_expect(not ghost.has_node("WaterContact"), "preview does not cast contact or wake")
		var wheel := ghost.get_node("Wheel") as Sprite2D
		_expect(wheel.texture.resource_path.ends_with("wheel-%s.png" % directions[axis])
			and wheel.texture.get_size() == Vector2(1024, 1024) and wheel.hframes == 4 and wheel.vframes == 4,
			"wheel atlas " + directions[axis])
		_expect(wheel.position == grid.cell_to_world_center(anchor) and wheel.scale == Vector2(0.5, 0.5)
			and wheel.offset == Vector2(0, -48) and ghost.modulate.a < 1.0, "waterline anchor and transparency")
		view.preview(plan)
		_expect(view.get_node("Preview") == ghost, "identical hover reuses preview")
	view.preview({"ok": false, "hover": Vector2i.ZERO, "reason": "dry"})
	await process_frame
	_expect(view.get_node("Preview").get_child_count() == 1 and not view.is_processing(), "invalid hover only shows rejection mark")
	view.preview({})
	_expect(not view.has_node("Preview"), "preview cleared")
