extends SceneTree

const Scene := preload("res://src/main.tscn")
const Fixture := preload("res://tools/smoke_game_save.gd")
const Facing := preload("res://src/world/building_facing.gd")
var main
var manager
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	node_added.connect(Fixture.silence_fixture_music)
	root.size = Vector2i(1980, 1080)
	root.content_scale_size = root.size
	for args in [[0, 0, false, 24], [13, 1, false, 36], [0, 3, true, 24], [13, 2, true, 36], [10, 1, true, 4]]:
		_site.callv(args)
		await process_frame
	print("smoke_construction_workers checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _tick(delta: float) -> void:
	# 固定本例的两名接单人。移动、进入门内、工时和竣工均走正式处理。
	manager._dispatch_timer = 0.0
	manager._idle_wander_timer = 0.0
	manager._process(delta)


func _send(id: String, site: int, outside: Vector2i, door: Vector2i) -> Dictionary:
	_check(manager.begin_drag(id) and manager.end_drag(id, outside).ok, "reach outside")
	var job: Dictionary = manager._observe_job_candidate(id, {"id": "build_%d" % site, "kind": "build", "site": site, "output_resource": ""})
	_check(job.get("entry") == door, "candidate uses oriented door")
	if not job.is_empty():
		manager._start_job(id, job)
	var worker: Dictionary = manager._workers[id]
	_check(worker.route == [outside, door], "route crosses threshold")
	return worker


func _shift(sprite: Sprite2D) -> Vector2:
	return sprite.offset - Vector2(sprite.get_meta("prerender_offset"))


func _pair(a: Dictionary, b: Dictionary, site: int, door: Vector2i, normal: Vector2i) -> void:
	var center: Vector2 = main.grid.cell_to_world_center(door)
	var tangent: Vector2 = main.grid.cell_to_world_center(door + Vector2i(-normal.y, normal.x)) - center
	var delta := _shift(a.sprite) * Vector2(a.sprite.scale)
	_check(delta.is_equal_approx(-_shift(b.sprite) * Vector2(b.sprite.scale)) and absf(delta.x) >= 11, "separate two visible bodies")
	_check(is_zero_approx(delta.normalized().cross(tangent.normalized())), "pair follows facade")
	for worker: Dictionary in [a, b]:
		var sprite: Sprite2D = worker.sprite
		_check(worker.task_state == "constructing_building" and manager._at_work_door(worker, site, door) and sprite.position == center, "exact logical door")
		_check(sprite.z_index > main._placed_buildings[site].z_index, "in front of assembly")
		var shift := _shift(sprite)
		var chest := sprite.to_global(shift + Vector2(0, -32))
		_check(main._sprite_hit_at(sprite, chest) and main._pick_item_at_screen(main.camera.world_to_screen(chest)) == sprite, "own opaque hit")
		_check(not main._sprite_hit_at(sprite, sprite.to_global(shift + Vector2(-35, -70))), "transparent margin")
		_check(not main._sprite_hit_at(sprite, sprite.to_global(Vector2(0, -32))), "no hit on old chest")
		main._set_hovered_world_item(sprite)
		var glow: Sprite2D = sprite.get_node("MapItemHoverGlow")
		_check(glow.visible and glow.offset == sprite.offset, "hover follows displaced worker")
		var marker = sprite.get_node("WorkerOcclusion")
		marker._process(0.0)
		_check(marker.position == shift, "occlusion samples from displaced foot")


func _place(index: int, cell: Vector2i, turns := 0, mirror := false) -> int:
	var placement: Dictionary = main._commit_building_placement(index, cell, false, turns, mirror)
	_check(placement.ok, "place %d %s" % [index, placement])
	if not placement.ok:
		return -1
	var site: int = placement.placement_id
	while true:
		var cargo: Dictionary = main.pickup_construction_material(site, 20)
		if cargo.is_empty():
			break
		main.deliver_construction_material(site, cargo)
	return site


func _site(index: int, turns: int, mirror: bool, seconds: int) -> void:
	main = Scene.instantiate()
	main.save_path = "user://builder-%d.json" % Time.get_ticks_usec()
	main.generation_seed = 9173
	root.add_child(main)
	main.set_process(false)
	manager = main._worker_manager
	manager.set_process(false)
	main._economy._timer.stop()
	main._economy.refund({"wood": 150, "stone": 100, "plank": 40})
	if index != 0:
		main.advance_building_construction(_place(0, Vector2i(14, 11)), 24.0)
	if index == 10:
		main.advance_building_construction(_place(13, Vector2i(-17, -13)), 36.0)
	var site := _place(index, Vector2i(15, -12), turns, mirror)
	if site < 0:
		main.free()
		return
	var view = main._placed_buildings[site]
	var normal := Facing.direction(index, turns, mirror)
	var door: Vector2i = manager._construction_door(site)
	var outside := door + normal
	var a := _send("worker-1", site, outside, door)
	_tick(0.25)
	_tick(0.0)
	_check(_shift(a.sprite).is_zero_approx() and view.progress == 0, "one centered, no travel time charged")
	var b := _send("worker-2", site, outside, door)
	_tick(0.1)
	_check(_shift(a.sprite).is_zero_approx() and not manager._at_work_door(b, site, door), "in transit does not reserve visual slot")
	_tick(0.15)
	_check(is_equal_approx(view.progress * seconds, 0.25), "one builder contributes exact work")
	if index != 10:
		_pair(a, b, site, door, normal)
		manager.begin_drag("worker-2")
		_check(_shift(a.sprite).is_zero_approx() and _shift(b.sprite).is_zero_approx() and b.drag_ghost.offset == b.sprite.offset, "drag clears pair and ghost")
		_check(b.sprite.get_node("MapItemHoverGlow").offset == b.sprite.offset, "hover clears with pair")
		_tick(0.25)
		_check(is_equal_approx(view.progress * seconds, 0.5), "held worker contributes nothing")
		manager.cancel_drag("worker-2")
		_tick(0.0)
		_pair(a, b, site, door, normal)
		manager._finish_construction_task("worker-2")
		_check(_shift(a.sprite).is_zero_approx() and _shift(b.sprite).is_zero_approx(), "leave clears pair immediately")
		b = _send("worker-3", site, outside, door)
		_tick(0.25)
		_pair(a, b, site, door, normal)
	else:
		_check(_shift(a.sprite).is_zero_approx() and _shift(b.sprite).is_zero_approx(), "legacy mine unchanged")
	var initial: float = view.progress * seconds
	_tick(0.25)
	_check(is_equal_approx(view.progress * seconds, initial + 0.5), "two builders contribute exact work")
	for step in floori((seconds - initial - 0.5) * 2):
		_tick(0.25)
	_check(main._placed_buildings[site] == view and is_equal_approx(view.progress * seconds, seconds - 0.25), "still assembling at last quarter")
	_tick(0.125)
	_check(main._placed_buildings[site] != view and _shift(a.sprite).is_zero_approx() and _shift(b.sprite).is_zero_approx(), "finish clears both slots at exact work cost")
	print("site=%d turns=%d mirrored=%s work=%s" % [index, turns, mirror, view.progress * seconds])
	var path: String = main.save_path
	main.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
