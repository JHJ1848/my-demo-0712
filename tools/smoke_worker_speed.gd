extends SceneTree

const WorkerManager := preload("res://src/world/worker_manager.gd")
const RoadNetwork := preload("res://src/world/road_network.gd")
const RoadTrafficTracker := preload("res://src/world/road_traffic_tracker.gd")
const Economy := preload("res://src/economy/economy.gd")
const WALK_FRAMES := [
	preload("res://assets/processed/main/role_anim/front/001.png"),
	preload("res://assets/processed/main/role_anim/front/002.png"),
	preload("res://assets/processed/main/role_anim/front/003.png"),
	preload("res://assets/processed/main/role_anim/front/004.png"),
]
const WORKER_ID := "smoke-worker"

## 当前成路在生产网络中固定返回 1；独立验证“已建路”与速度加成为零的组合。
class NetworkWithZeroBonusCell extends RoadNetwork:
	var zero_bonus_cell := Vector2i.MAX

	func get_road_maturity(cell: Vector2i) -> float:
		return 0.0 if cell == zero_bonus_cell else super.get_road_maturity(cell)


var _grid := BuildGrid.new()
var _road_layer := Node2D.new()
var _network := NetworkWithZeroBonusCell.new(_road_layer, _grid)
var _traffic := RoadTrafficTracker.new()
var _economy := Economy.new()
var _manager := WorkerManager.new()
var _sprite := Sprite2D.new()
var _built_cells: Array[Vector2i] = []
var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_grid.configure(null, 100.0)
	_manager.configure(_grid, _economy, _traffic, _network, self)
	_manager.road_built.connect(func(cell: Vector2i) -> void: _built_cells.append(cell))
	_sprite.set_meta("walk_frames_front", WALK_FRAMES)
	var run_frame := AtlasTexture.new()
	run_frame.atlas = preload("res://assets/processed/main/role_anim/male-worker-run-8way.png")
	_sprite.set_meta("run_frame", run_frame)
	_manager.register_worker(WORKER_ID, _sprite, Vector2i.ZERO)
	_expect(_traffic.get_traffic_cells().is_empty(), "spawn registers position without traffic")
	_manager.begin_drag(WORKER_ID)
	var drop: Dictionary = _manager.end_drag(WORKER_ID, Vector2i.RIGHT)
	_expect(drop["ok"] and _traffic.get_traffic_cells().is_empty() and _traffic.get_snapshot()["total_steps"] == 0, "drag does not add traffic or steps")

	_expect_movement(Vector2i.ZERO, 80.0, false)
	var road_cell := Vector2i(2, 0)
	for _step in 5:
		_arrive_at(road_cell)
	var overlay: Sprite2D = _network._overlay_cells[road_cell]["sprite"]
	var mud_color := overlay.modulate
	_expect(is_equal_approx(_network.get_road_maturity(road_cell), 0.5) and is_equal_approx(mud_color.a, 0.5) and _grid.can_place(road_cell, Vector2i.ONE), "five real arrivals yield 50% opacity and no occupancy")
	_expect_movement(road_cell, 120.0, true)
	for step in range(6, 10):
		_arrive_at(road_cell)
		_expect(is_equal_approx(overlay.modulate.a, step / 10.0) and overlay.modulate.r > mud_color.r, "arrival %d increases opacity and blends toward stone" % step)
	_arrive_at(road_cell)
	_arrive_at(road_cell)
	_expect(_built_cells == [road_cell] and _network.has_road(road_cell) and not _grid.can_place(road_cell, Vector2i.ONE) and overlay.is_queued_for_deletion(), "tenth arrival forms one occupied road and removes its overlay")
	_expect_movement(road_cell, 160.0, true)

	_verify_expiration(road_cell)
	_verify_building_cover()
	_network.zero_bonus_cell = road_cell
	_expect_movement(road_cell, 80.0, false)
	_sprite.free()
	_manager.free()
	_economy.free()
	_road_layer.free()
	_grid.free()
	print("smoke_worker_speed: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _verify_expiration(formed_cell: Vector2i) -> void:
	var partial_cell := Vector2i(4, 0)
	_manager._elapsed = 10.0
	_manager._record_road_step(WORKER_ID, partial_cell)
	_manager._elapsed = 20.0
	_manager._record_road_step(WORKER_ID, partial_cell)
	var overlay: Sprite2D = _network._overlay_cells[partial_cell]["sprite"]
	_set_leg(Vector2i.ZERO, Vector2i.ZERO)
	_manager._elapsed = 69.5
	_manager._process(0.5)
	_expect(is_equal_approx(_network.get_road_maturity(partial_cell), 0.2), "a 60-second-old sample still belongs to the rolling window")
	_manager._process(0.5)
	_expect(is_equal_approx(_network.get_road_maturity(partial_cell), 0.1) and is_equal_approx(overlay.modulate.a, 0.1), "expiry without an arrival reduces maturity and opacity together")
	_expect_movement(partial_cell, 88.0, false)
	_set_leg(Vector2i.ZERO, Vector2i.ZERO)
	_manager._elapsed = 80.0
	_manager._process(0.5)
	_expect(overlay.is_queued_for_deletion() and _traffic.get_traffic_cells().is_empty() and is_zero_approx(_network.get_road_maturity(partial_cell)), "last expired arrival clears the overlay and its traffic")
	_expect_movement(partial_cell, 80.0, false)
	_expect(_network.has_road(formed_cell) and not _grid.can_place(formed_cell, Vector2i.ONE), "formed road remains occupied after traffic expires")


func _verify_building_cover() -> void:
	var cell := Vector2i(6, 0)
	_arrive_at(cell)
	var overlay: Sprite2D = _network._overlay_cells[cell]["sprite"]
	_expect(_grid.place(cell, Vector2i.ONE, {"kind": "building"}) > 0, "a building can cover a partial road")
	_expect(is_zero_approx(_network.get_road_maturity(cell)), "building occupancy immediately cancels the bonus")
	_set_leg(Vector2i.ZERO, Vector2i.ZERO)
	_manager._process(0.5)
	_grid.remove_at(cell)
	_expect(overlay.is_queued_for_deletion() and is_zero_approx(_network.get_road_maturity(cell)) and _traffic.get_traffic_cells().is_empty(), "covered overlay and traffic are cleared before the next use")


func _set_leg(start: Vector2i, end: Vector2i) -> void:
	var worker: Dictionary = _manager._workers[WORKER_ID]
	worker["cell"] = start
	worker["route"] = [start] if start == end else [start, end]
	worker["route_index"] = 1
	worker["walk_animation_time"] = 0.0
	worker["run_animation_time"] = 0.0
	_sprite.position = _grid.cell_to_world_center(start)


func _arrive_at(cell: Vector2i) -> void:
	_set_leg(cell + Vector2i.LEFT, cell)
	var target := _grid.cell_to_world_center(cell)
	_sprite.position = target.move_toward(_sprite.position, 1.0)
	_manager._process(0.02)


func _expect_movement(cell: Vector2i, speed: float, running: bool) -> void:
	_set_leg(cell, cell + Vector2i.RIGHT)
	_manager._set_standing_frame(_manager._workers[WORKER_ID])
	if running:
		# 先在第一格内迈步，再从相同出发格的边缘走进第二个成熟格，保持原有测速条件。
		var next := cell + Vector2i.RIGHT
		_network.update_road_overlay(next, 5)
		var boundary := _sprite.position.lerp(_grid.cell_to_world_center(next), 0.5)
		_sprite.position = boundary.move_toward(_sprite.position, 1.0)
		_manager._process(0.001)
		_expect(_sprite.texture == WALK_FRAMES.front(), "the first mature cell still walks at %.0f px/s" % speed)
	var before := _sprite.position
	_manager._process(0.2)
	_expect(is_equal_approx(_sprite.position.distance_to(before), speed * 0.2), "departure cell speed is %.0f px/s" % speed)
	if running:
		var column := int(speed * 0.2 * 105.0 / 160.0) % 38
		var frame := _sprite.texture as AtlasTexture
		_expect(frame != null and int(frame.region.position.x / 72) == column, "run stride follows actual distance at %.0f px/s" % speed)
		_network.remove_road_overlay(cell + Vector2i.RIGHT)
	else:
		var column := int(speed * 0.2 * 14.0 / 80.0) % WALK_FRAMES.size()
		_expect(_sprite.texture == WALK_FRAMES[column], "walk stride follows actual distance at %.0f px/s" % speed)


## 测速世界没有标记资源。真实派工时钟仍可刷新脚印的六十秒窗口。
func marked_ids() -> Array:
	return []


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
