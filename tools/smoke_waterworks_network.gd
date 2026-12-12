extends SceneTree

const Grid := preload("res://src/world/build_grid.gd")
const River := preload("res://src/world/town_river.gd")
const Network := preload("res://src/world/waterworks_network.gd")
const PLAZA := Rect2i(13, -1, 3, 3)
const ROAD := {"kind": "road"}
var failures := 0


func _initialize() -> void:
	_bridges()
	_channel()
	_layouts()
	print("smoke_waterworks_network failures=", failures)
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)
	else:
		print("PASS ", label)


func _stripe(width: int) -> Grid:
	var grid := Grid.new()
	for x in width:
		for y in range(-16, 17):
			grid.water_cells[Vector2i(x, y)] = true
	return grid


func _record(plan: Dictionary, id: int, complete := false) -> Dictionary:
	var record := plan.duplicate(true)
	record.merge({"id": id, "complete": complete, "progress": 1.0 if complete else 0.25})
	return record


func _bridges() -> void:
	for width: int in [8, 9, 20, 21]:
		var stripe := _stripe(width)
		var wood := Network.plan(stripe, "wood_bridge", Vector2i.ZERO, Rect2i(), {})
		var stone := Network.plan(stripe, "stone_bridge", Vector2i.ZERO, Rect2i(), {})
		_check(wood.ok == (width <= 8) and stone.ok == (width <= 20), "木石桥跨度边界 %d" % width)
		stripe.free()
	var grid := _stripe(3)
	var wet := grid.water_cells.duplicate()
	var hover := Vector2i.RIGHT
	var bridge := _record(Network.plan(grid, "wood_bridge", hover, PLAZA, {}), 7)
	var a: Vector2i = bridge.entry
	var b: Vector2i = bridge.exit
	_check(a == Vector2i(3, 0) and b == Vector2i.LEFT and bridge.cells == [Vector2i(2, 0), hover, Vector2i.ZERO], "桥面从近镇岸按方向连接紧邻干岸")
	_check(not Network.plan(grid, "wood_bridge", hover, PLAZA, {b: true}).ok and not Network.validate(grid, bridge, PLAZA, {Vector2i.ZERO: true}), "桥头与桥面避让实体")
	for invalid: Vector2i in [a, b + Vector2i.LEFT, hover, Grid.MAX_CELL]:
		var bad := bridge.duplicate(true)
		bad.exit = invalid
		_check(not Network.validate(grid, bad, PLAZA, {}), "拒绝同岸、远岸、湿岸或断跨 %s" % invalid)
	_check(grid.place(a, Vector2i.ONE, ROAD) > 0 and grid.install_waterwork(bridge), "道路可接桥头")
	var before := grid.find_worker_path(a, b)
	_check(before.size() > 5 and not before.has(hover) and not grid.is_bridge_cell(hover), "施工期间只走陆地绕路")
	_check(not grid.install_waterwork(_record(Network.plan(grid, "wood_bridge", Vector2i.DOWN, PLAZA, {}), 7)) and not Network.validate(grid, bridge, PLAZA, {}), "拒绝重复 ID 和占格")
	var revision := grid.get_navigation_revision()
	grid.finish_waterwork(7)
	var direct := grid.find_worker_path(a, b)
	_check(grid.get_navigation_revision() > revision and direct.size() == 5 and direct.has(hover) and grid.is_bridge_cell(hover), "同一导航网完工即过桥")
	_check(not grid.is_bridge_cell(a) and grid.waterwork_at(b) == 7 and grid.place(b, Vector2i.ONE) < 0 and grid.place(b, Vector2i.ONE, ROAD) > 0, "干岸桥头保留步行与道路，禁止建筑")
	_check(grid.place(hover, Vector2i.ONE, ROAD) < 0 and not grid.can_place(hover, Vector2i.ONE, true) and grid.place(hover, Vector2i.ONE) < 0, "桥面禁止造房、踩路和铺路")
	revision = grid.get_navigation_revision()
	grid.remove_waterwork(7)
	_check(grid.get_navigation_revision() > revision and grid.find_worker_path(a, b).size() > 5 and grid.find_worker_path(hover, b).is_empty(), "拆桥立即封水并废弃旧路线")
	_check(grid.water_cells == wet and grid.waterwork_at(a) == -1 and grid.get_occupied_count() == 2, "拆桥保留河道和两岸道路")
	grid.free()
	grid = _stripe(3)
	_check(Network.validate(grid, bridge, PLAZA, {}) and grid.install_waterwork(bridge) and grid.find_worker_path(a, b).size() == 5, "先恢复成桥再首建导航网")
	grid.free()
	grid = Grid.new()
	for x in range(-2, 3):
		for y in range(-1, 2):
			grid.water_cells[Vector2i(x, y)] = true
	var shortest := Network.plan(grid, "wood_bridge", Vector2i.ZERO, PLAZA, {})
	var alternate := Network.plan(grid, "wood_bridge", Vector2i.ZERO, PLAZA, {shortest.exit: true})
	_check(shortest.axis == Vector2i.DOWN and alternate.axis == Vector2i.LEFT, "择短跨，受阻换轴")
	grid.water_cells[Grid.MIN_CELL] = true
	_check(not Network.plan(grid, "stone_bridge", Grid.MIN_CELL, PLAZA, {}).ok, "地图尽头不能借界外落桥")
	grid.free()


func _channel() -> void:
	var grid := _stripe(3)
	grid.place(PLAZA.position, PLAZA.size)
	var entry := Vector2i(3, 0)
	grid.place(entry, Vector2i.ONE, ROAD)
	var hover := Vector2i.RIGHT
	var first := Network.plan(grid, "wheel", hover, PLAZA, {})
	_check(first.ok and first.anchor == Vector2i(2, 0) and first.entry == entry and first.channel.size() == 10, "河中吸附邻岸，经道路到广场外缘")
	var obstacle := Vector2i(6, 0)
	var resource := Vector2i(9, 0)
	grid.place(obstacle, Vector2i.ONE)
	var wheel := _record(Network.plan(grid, "wheel", hover, PLAZA, {resource: true}), 8)
	_check(not wheel.channel.has(resource) and not wheel.channel.has(obstacle) and Network.validate(grid, wheel, PLAZA, {resource: true}), "渠线绕开建筑与资源")
	grid.remove_at(obstacle)
	_check(Network.plan(grid, "wheel", hover, PLAZA, {}).channel == first.channel and Network.validate(grid, wheel, PLAZA, {}), "解除阻挡可重算短路，原绕行存档仍有效")
	var bad := wheel.duplicate(true)
	bad.channel.remove_at(1)
	_check(not Network.validate(grid, bad, PLAZA, {}) and not Network.validate(grid, wheel, PLAZA, {wheel.exit: true}), "拒绝断渠或渠尾被占")
	bad = wheel.duplicate(true)
	bad.channel.insert(2, entry)
	bad.channel.insert(3, wheel.channel[1])
	_check(not Network.validate(grid, bad, PLAZA, {}), "拒绝绕圈重叠")
	var sealed := {}
	for y in range(-2, 3):
		for x in range(12, 17):
			sealed[Vector2i(x, y)] = true
	_check(not Network.plan(grid, "wheel", hover, PLAZA, sealed).ok, "广场被封闭时拒绝断流方案")
	_check(grid.install_waterwork(wheel) and grid.waterwork_at(wheel.anchor) == 8 and not grid.is_bridge_cell(wheel.anchor), "水车不把河道变通路")
	var cover: Vector2i = wheel.channel[1]
	grid.set_preview(cover, Vector2i.ONE, true)
	_check(not grid.is_preview_valid() and grid.place(cover, Vector2i.ONE) < 0 and not grid.can_place(cover, Vector2i(2, 2), true), "渠格拒绝大小建筑与移动预览")
	_check(grid.place(cover, Vector2i.ONE, ROAD) > 0 and grid.find_worker_path(entry, cover).size() == 2, "道路盖板与通行共存")
	grid.remove_at(cover)
	_check(grid.waterwork_at(cover) == 8 and grid.can_place(cover, Vector2i.ONE) and not Network.validate(grid, first, PLAZA, {}), "拆路保渠，拒绝重复占位")
	grid.remove_waterwork(8)
	_check(grid.is_preview_valid() and grid.waterwork_at(cover) == -1 and not grid.get_placement_at(entry).is_empty() and Network.plan(grid, "wheel", hover, PLAZA, {}).channel == first.channel, "拆渠保路并释放渠网")
	grid.free()


func _layouts() -> void:
	var plaza := Rect2i(-5, -5, 10, 10)
	var grid := Grid.new()
	_check(not Network.plan(grid, "wheel", Vector2i.ZERO, plaza, {}).ok and not Network.plan(grid, "wood_bridge", Vector2i.ZERO, plaza, {}).ok, "无河镇拒绝水利设施")
	grid.free()
	for layout: int in [River.SINGLE, River.CURRENT]:
		grid = Grid.new()
		var river := River.new()
		river.build(grid, layout)
		grid.place(plaza.position, plaza.size)
		var narrow := 0
		var wide := 0
		var wheels := 0
		var samples := 0
		var crossing := {}
		var wheel_us := 0
		var started := Time.get_ticks_usec()
		for cell: Vector2i in grid.water_cells:
			var wood := Network.plan(grid, "wood_bridge", cell, plaza, {})
			var stone := Network.plan(grid, "stone_bridge", cell, plaza, {})
			if wood.ok:
				narrow += 1
			elif stone.ok:
				wide += 1
				if crossing.is_empty():
					crossing = stone
			if samples % 100 == 0:
				var tick := Time.get_ticks_usec()
				var wheel := Network.plan(grid, "wheel", cell, plaza, {})
				wheel_us += Time.get_ticks_usec() - tick
				if wheel.ok and Network.validate(grid, wheel, plaza, {}):
					wheels += 1
			samples += 1
		print("layout=%d water=%d bridge_probes=%d wood=%d stone_only=%d wheel=%d wheel_us=%d elapsed_us=%d" % [layout, samples, samples * 2, narrow, wide, wheels, wheel_us, Time.get_ticks_usec() - started])
		_check(narrow > 0 and (layout == River.SINGLE or wide > 0) and wheels > 0, "真实河道可建桥与水车 %d" % layout)
		if not crossing.is_empty():
			var a: Vector2i = crossing.entry
			var b: Vector2i = crossing.exit
			var old := grid.find_worker_path(a, b)
			grid.install_waterwork(_record(crossing, 98))
			grid.finish_waterwork(98)
			var direct := grid.find_worker_path(a, b)
			grid.remove_waterwork(98)
			var after := grid.find_worker_path(a, b)
			print("real crossing ", a, " -> ", b, " path sizes ", [old.size(), direct.size(), after.size()])
			_check(not old.has(crossing.anchor) and direct == [a] + crossing.cells + [b] and after == old, "实际河段开通及拆桥 %d" % layout)
		river.free()
		grid.free()
