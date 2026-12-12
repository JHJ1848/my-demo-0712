extends SceneTree

const Main := preload("res://src/main.tscn")
const River := preload("res://src/world/town_river.gd")
const SaveFixture := preload("res://tools/smoke_game_save.gd")
var _path := "user://river-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _failed := 0


func _initialize() -> void:
	call_deferred("_test")


func _open() -> Node:
	var town := Main.instantiate()
	town.save_path = _path
	town.generation_seed = 712
	root.add_child(town)
	return town


func _test() -> void:
	paused = true
	node_added.connect(SaveFixture.silence_fixture_music)
	var town := _open()
	var grid: BuildGrid = town.grid
	var wet := grid.water_cells.duplicate()
	var bend := grid.world_to_cell(Vector2(-618, -73))
	_check(town.has_node("World/WestRiver/Current") and wet.has(bend), "新镇在西侧河弯生成水域")
	var spring := grid.world_to_cell(Vector2(-800, -343))
	var bank := town.get_node("World/WestRiver/RiverBank") as MultiMeshInstance2D
	_check(bank.multimesh.instance_count > 0 and bank.texture.get_size() == Vector2(768, 672), "岸边精灵批次及帧表尺寸")
	var connected := {spring: true}
	var queue := [spring]
	for c: Vector2i in queue:
		for step: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			if wet.has(c + step) and not connected.has(c + step):
				queue.append(c + step)
				connected[c + step] = true
	_check(connected.size() == wet.size() and wet.has(spring) and queue.any(func(c): return c.y == grid.MAX_CELL.y), "泉眼连通主流并到达地图边界")
	_check(queue.all(func(c): return grid.is_footprint_in_bounds(c, Vector2i.ONE)), "可见出口以外不占格")
	_check(grid.get_occupied_count() == 1 and not grid.can_place(bend, Vector2i(2, 2), true), "覆盖道路模式不能占水，水面不计入建筑数")
	_check(not town._road_network.place_road(bend) and not town._worker_manager.is_walkable_cell(bend), "水面禁止道路和站位")
	var path := grid.find_worker_path(grid.world_to_cell(Vector2(-800, -73)), grid.world_to_cell(Vector2(-400, -73)))
	_check(not path.is_empty() and path.all(func(cell): return not wet.has(cell)), "隔河两点仍有干地通路")
	var overlap := false
	for element in town.get_decoration_snapshot():
		var size: Vector2i = town._decoration_footprint(element)
		var origin := Vector2i(element.cell[0], element.cell[1])
		for y in size.y:
			for x in size.x:
				overlap = overlap or wet.has(origin + Vector2i(x, y))
	_check(not overlap and town.get_decoration_count() == town.get_decoration_target_count(), "所有自然物完整落在陆地上")
	town.free()
	town = _open()
	_check(town.grid.water_cells == wet and town.has_node("World/WestRiver"), "重载后水域完全一致")
	_check_layouts(wet, bend)

	# 在同一个隔离测试文件中构造历史记录，确保旧路不会被新地形覆盖。
	var registry: WorldElementRegistry = town._registry
	town.free()
	var meta := registry.get_element("main.system.game_state").metadata as Dictionary
	meta.erase("west_river")
	meta.erase("west_river_version")
	registry.update("main.system.game_state", {"metadata": meta})
	registry.register({"id": "main.road.test", "scenario": "main", "kind": "road", "cell": [bend.x, bend.y]})
	registry.save(_path)
	town = _open()
	_check(town.grid.water_cells.is_empty() and not town.has_node("World/WestRiver") and town._road_network.has_road(bend), "旧镇恢复原路和地形")
	town.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	print("smoke_town_river: %d water cells, %d steps, %d failures" % [wet.size(), path.size(), _failed])
	quit(1 if _failed else 0)


## 老档和新档一度共用布尔标志。复现老农场与支流重叠，并分别用道路和资源独立判别。
func _check_layouts(wet: Dictionary, bend: Vector2i) -> void:
	var old_grid := BuildGrid.new()
	old_grid.world_origin = Vector2.ZERO
	var legacy := River.new()
	legacy.build(old_grid, River.SINGLE)
	var farm := Vector2i(-44, 6)
	var covered := 0
	for x in 5:
		for y in 5:
			if wet.has(farm + Vector2i(x, y)):
				covered += 1
	_check(covered == 25 and old_grid.water_cells.size() == 794 and not legacy.has_node("Tributary")
		and old_grid.can_place(farm, Vector2i(5, 5)), "单河原形保留 794 格，农场 41 原址全部可用")
	var registry := WorldElementRegistry.new()
	var unversioned := {"west_river": true}
	_check(River.resolve_layout(registry, unversioned) == River.CURRENT, "无冲突的布尔档延续双泉")
	for kind in ["building", "road", "decoration"]:
		var size := Vector2i(5, 5) if kind == "building" else Vector2i.ONE
		registry.register({"id": "fixture", "scenario": "main", "kind": kind, "cell": farm, "footprint": size})
		_check(River.resolve_layout(registry, unversioned) == River.SINGLE, "单河档按原地形保留 " + kind)
		registry.remove("fixture")
	# 这个 2×2 资源仅右下角 (-45, 3) 落在支流，检查原点无法发现冲突。
	registry.register({"id": "edge", "scenario": "main", "kind": "decoration", "cell": [-46, 2], "footprint": [2, 2]})
	_check(not wet.has(Vector2i(-46, 2)) and wet.has(Vector2i(-45, 3))
		and River.resolve_layout(registry, unversioned) == River.SINGLE, "资源边角压水也会阻止切换河形")
	_check(River.resolve_layout(registry, {"west_river": true, "west_river_version": 2}) == River.INVALID,
		"明确版本与占地冲突时拒绝安装，不替换河形")
	registry.register({"id": "road", "scenario": "main", "kind": "road", "cell": bend})
	_check(River.resolve_layout(registry, unversioned) == River.INVALID and River.resolve_layout(registry, {}) == River.DRY,
		"两版均冲突的水网档拒绝安装，无河档保留原路")
	registry.clear()
	_check(River.resolve_layout(registry, {"west_river": true, "west_river_version": 1.0}) == River.SINGLE,
		"移走冲突地物后仍按存档中的单河版本恢复")
	_check(River.resolve_layout(registry, {"west_river": "true"}) == River.INVALID
		and River.resolve_layout(registry, {"west_river": true, "west_river_version": 3}) == River.INVALID,
		"无效河道标记和未知版本不参与迁移")
	legacy.free()
	old_grid.free()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed += 1
		printerr("FAIL ", label)
	else:
		print("PASS ", label)
