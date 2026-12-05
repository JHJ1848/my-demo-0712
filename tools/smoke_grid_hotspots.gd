extends SceneTree

const Grid = preload("res://src/world/build_grid.gd")
const Options = preload("res://src/world/town_game_options.gd")
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var had_config := FileAccess.file_exists(Options.PATH)
	var original := FileAccess.get_file_as_bytes(Options.PATH) if had_config else PackedByteArray()
	Options.set_value("grid_radius", 10)
	Options.set_value("grid_fade_power", 1)
	var grid := Grid.new()
	var camera := Camera2D.new()
	root.add_child(camera)
	root.add_child(grid)
	grid.configure(camera)
	var cursor := Vector2i(-7, -8)
	var building := Rect2i(-16, -9, 8, 4)
	var tree := Rect2i(-7, 0, 4, 6)
	var id := grid.place(building.position, building.size)
	grid.place(Vector2i(-1, -10), Vector2i.ONE, {"kind": "road"})
	grid.place(Vector2i(42, 42), Vector2i(6, 6))
	var entries := [{"id": "tree", "origin": tree.position, "size": tree.size}]
	grid.set_resource_hotspots(entries)
	grid.set_placement_cursor(cursor)
	grid.set_preview(Vector2i(80, 80), Vector2i(2, 2), true)
	grid._refresh_overlay()
	var mesh := grid._overlay
	_expect(mesh.buildings == [building] and mesh.resources == [tree], "only nearby real buildings and resources contribute occupied footprints")
	_expect(grid.occupied_color != grid.resource_color and grid.occupied_color != grid.preview_invalid_color and grid.resource_color != grid.grid_color, "buildings, resources and invalid previews have distinct colors")
	_expect(grid.is_preview_valid() and grid._placement_cursor == cursor and grid.get_preview_origin() != cursor, "actual pointer is independent of a snapped or clamped preview")
	var centers := [Vector2(cursor) + Vector2(0.5, 0.5), Vector2(-12, -7), Vector2(-5, 3)]
	var seen := {}
	var valid_edges := true
	var found_negative_major := false
	for major: bool in [false, true]:
		var points := mesh.major_points if major else mesh.minor_points
		var colors := mesh.major_colors if major else mesh.minor_colors
		for i in colors.size():
			var a := _vertex(grid, points[2 * i])
			var b := _vertex(grid, points[2 * i + 1])
			var axis := a.x if a.x == b.x else a.y
			var key := Vector4i(a.x, a.y, b.x, b.y)
			var expected := (_strength(a, centers, 10) + _strength(b, centers, 10)) * 0.5 * grid.grid_color.a
			valid_edges = valid_edges and (axis % 10 == 0) == major and not seen.has(key) and is_equal_approx(colors[i].a, expected)
			seen[key] = true
			found_negative_major = found_negative_major or (major and axis == -10)
	_expect(valid_edges and found_negative_major, "every rendered edge is unique, on the global ten-cell lattice, and fades by nearest-center distance")
	_expect(seen.has(Vector4i(-5, 8, -4, 8)) and not seen.has(Vector4i(80, 80, 81, 80)), "resource-center halo extends past the cursor halo; distant preview origin has no grid")
	var local_edges := seen.size()
	for x in range(40, 140):
		for y in range(20, 120):
			entries.append({"id": Vector2i(x, y), "origin": Vector2i(x, y), "size": Vector2i.ONE})
	grid.set_resource_hotspots(entries)
	var start := Time.get_ticks_usec()
	grid._refresh_overlay()
	print("local mesh with 10,000 distant resources: %d edges, %d us" % [local_edges, Time.get_ticks_usec() - start])
	_expect(mesh.major_colors.size() + mesh.minor_colors.size() == local_edges and mesh.resources == [tree], "distant resource count does not increase local geometry")
	grid.set_preview(building.position, building.size, true)
	_expect(not grid.is_preview_valid(), "overlapping a building still rejects placement")
	grid.set_preview(building.position, building.size, true, id)
	grid._refresh_overlay()
	_expect(grid.is_preview_valid() and mesh.buildings.is_empty(), "moving a building accepts its own source footprint")
	grid.set_resource_hotspots([])
	grid._refresh_overlay()
	_expect(mesh.resources.is_empty(), "depleted or reloaded resource hotspots disappear")
	var old_edge_count := mesh.major_colors.size() + mesh.minor_colors.size()
	Options.set_value("grid_radius", 4)
	Options.set_value("grid_fade_power", 2)
	grid._refresh_overlay()
	_expect(mesh.major_colors.size() + mesh.minor_colors.size() < old_edge_count, "a stationary pointer picks up changed radius and fade settings")
	grid.set_placement_cursor(grid.MAX_CELL)
	grid._refresh_overlay()
	var inside := true
	for point in mesh.minor_points + mesh.major_points:
		var cell := _vertex(grid, point)
		inside = inside and cell.x <= grid.MAX_CELL.x + 1 and cell.y <= grid.MAX_CELL.y + 1
	_expect(inside and not mesh.minor_points.is_empty(), "edge-of-map geometry stays inside the last legal vertex")
	grid.set_preview(Vector2i.ZERO, Vector2i.ONE, false)
	_expect(not grid._preview_enabled, "leaving placement hides the mesh")
	if had_config:
		FileAccess.open(Options.PATH, FileAccess.WRITE).store_buffer(original)
	elif FileAccess.file_exists(Options.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
	print("smoke_grid_hotspots: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)


func _vertex(grid: Grid, point: Vector2) -> Vector2i:
	return grid.world_to_cell(point + Vector2(0, grid._half_height))


func _strength(vertex: Vector2i, centers: Array, radius: int) -> float:
	var nearest := float(radius)
	for center: Vector2 in centers:
		nearest = minf(nearest, Vector2(vertex).distance_to(center))
	return 1.0 - nearest / radius


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)
