extends "res://tools/smoke_foundation_haul.gd"

const Options := preload("res://src/world/town_game_options.gd")


func _run() -> void:
	Options.reset_defaults()
	var scheduler := TaskScheduler.new()
	var jobs := []
	for kind in ["gather", "process", "build", "haul"]:
		jobs.append({"id": kind, "kind": kind, "output_resource": "wood"})
	var counts := {"gather": 0, "process": 0, "build": 0, "haul": 0}
	scheduler.set_dispatch_seed(63891)
	for i in 12000:
		var chosen: Dictionary = scheduler.choose_candidate(jobs)
		counts[chosen.id] += 1
	for kind in counts:
		var actual := float(counts[kind]) / 12000.0
		var expected := Options.get_value("priority_" + kind) / 8.5
		_expect(absf(actual - expected) < 0.016, "sample share for %s matches its positive weight (%s)" % [kind, counts[kind]])
	scheduler.set_dispatch_seed(714)
	var sequence := []
	for i in 24:
		sequence.append(scheduler.choose_candidate(jobs).id)
	scheduler.set_dispatch_seed(714)
	var replay := []
	for i in sequence.size():
		replay.append(scheduler.choose_candidate(jobs).id)
	_expect(replay == sequence, "replaying the same seed reproduces every dispatch")
	var job: Dictionary = jobs[0].duplicate()
	job.distance = 12
	_expect(is_equal_approx(exp(scheduler.candidate_log_weight(job, "")), 0.5), "12 traversable steps halve distance weight")
	job.crowding = 1
	job.waiting = 30
	job.pressure = 0.725
	Options.set_value("resource_priority_wood", 2.0)
	var weight := exp(scheduler.candidate_log_weight(job, "gather"))
	_expect(is_equal_approx(weight, 0.5 * 1.6 * 2.0 * (1.0 + 3.0 * 0.725) * 1.5 / 2.0), "continuation, live preference, fractional pressure, age and reservations combine proportionally")
	job.pressure = 0.72
	_expect(exp(scheduler.candidate_log_weight(job, "gather")) < weight, "fractional scarcity inside the same displayed band affects the draw")
	Options.reset_defaults()
	_check_runtime_jobs()
	_check_batch_observation()
	_check_resource_entrances()
	_world.free()
	print("smoke_weighted_dispatch: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check_runtime_jobs() -> void:
	_setup("wood", 24, Vector2i(2, 2))
	_manager.set_dispatch_seed(401)
	_economy.register_building(40, 10)
	_manager.add_worksite(40, Vector2i(0, 4), 1)
	_economy.register_building(41, 13)
	_manager.add_worksite(41, Vector2i(0, -5), 1)
	_economy.refund({"wood": 12})
	_economy.place_building(51, 0)
	_economy.register_collected_cargo("wood", 20)
	_economy.put_logistics_goods(51, "wood", 20)
	_manager.add_construction_task(51, Vector2i(5, 6), Vector2i.ONE, self)
	_mark_source()
	_manager._run_task_scheduler()
	_manager._process(1.0) # 广场仅有 12 木，先经过短暂并单时间。
	for i in 8:
		_add_worker("worker-%d" % i, SQUARE, SQUARE)
	var jobs: Array = _manager._collect_jobs()
	var kinds := {}
	for raw in jobs:
		var job: Dictionary = _manager._observe_job_candidate("worker-0", raw)
		if not job.is_empty():
			kinds[job.kind] = true
	_expect(kinds.size() == 4, "actual worker sees gathering, ready processing, construction and shipping together")
	_expect(not jobs.any(func(job): return job.id == "process_41"), "mill with no local inputs cannot reserve a production slot")
	_manager._run_task_scheduler()
	var claims := {}
	var gatherers := 0
	var processors := 0
	for id in _manager.get_worker_ids():
		var worker: Dictionary = _manager.get_worker_snapshot(id)
		claims[worker.get("last_job_kind", "")] = true
		if worker.worksite_id == 40:
			processors += 1
		if not worker.resource_node_id.is_empty():
			gatherers += 1
	_expect(claims.has("process") and claims.has("haul") and claims.has("build") and claims.has("gather"), "one runtime dispatch fills all four executable job kinds")
	_expect(processors == 1 and gatherers == 2, "occupied positions and remaining harvest capacity are reserved once")
	var active: Dictionary = _manager.export_worker_logistics(_first_hauler())
	_manager._run_task_scheduler()
	_expect(active == _manager.export_worker_logistics(_first_hauler()), "a live unpaid haul keeps its reservation on reevaluation")
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		_grid.place(Vector2i(20, 0) + direction, Vector2i.ONE)
	var blocked := {"id": "blocked", "kind": "gather", "node": "blocked", "entry": Vector2i(20, 0), "remaining": 8, "output_resource": "wood"}
	_expect(_manager._observe_job_candidate("worker-0", blocked).is_empty(), "disconnected target never enters the lottery")


func _check_batch_observation() -> void:
	_setup("stone", 0)
	_economy.register_building(79, 10)
	_economy.set_logistics_cell(79, Vector2i(6, 0))
	_economy.set_assigned_workers(79, 1, 1)
	for i in 11:
		_economy.run_production_tick()
	for id in ["a", "b"]:
		_add_worker(id, SQUARE, SQUARE)
	# 同轮第一人占 20，第二人必须立刻观察剩余 2 件，不能沿用整批资格。
	var job_id := "79/0/stone"
	_manager._run_task_scheduler()
	_expect(_manager.export_worker_logistics("a").get("amount") == 20 and _manager.export_worker_logistics("b").is_empty(), "first carrier reserves twenty before the next draw")
	_expect(_manager._batch_waits.get(job_id) == {"amount": 2, "delay": 8.0, "ready_at": 8.0}, "the second draw starts the tail timer in the same round")
	_manager._workers.b.dragging = true
	_manager._elapsed = 7.0
	_economy.run_production_tick()
	var offer: Dictionary = _economy.get_logistics_jobs()[0]
	var original := offer.duplicate(true)
	var waits: Dictionary = _manager._batch_waits.duplicate(true)
	_expect(_manager._haul_remainder(offer).amount == 4 and _manager._haul_remainder(offer, "a").amount == 20, "remaining supply excludes the current carrier only on request")
	_expect(offer == original and _manager._batch_waits == waits, "querying changed supply leaves both the offer and the old deadline untouched")
	_manager._run_task_scheduler()
	_expect(_manager.export_worker_logistics("a").get("amount") == 20 and _manager._batch_waits.get(job_id) == {"amount": 4, "delay": 8.0, "ready_at": 15.0}, "changed tail restarts while nobody is free and the current claim excludes itself")
	_manager._workers.b.dragging = false
	_manager._elapsed = 14.999
	_manager._run_task_scheduler()
	_expect(_manager.export_worker_logistics("b").is_empty(), "the previous deadline cannot release a changed tail early")
	_manager._elapsed = 15.0
	_manager._run_task_scheduler()
	_expect(_manager.export_worker_logistics("b").get("amount") == 4 and _manager._batch_waits.is_empty(), "exactly eight seconds release the tail and clear its timer")

	_setup("wood", 0)
	_economy.register_building(41, 13)
	_economy.set_logistics_cell(41, Vector2i(0, -5))
	_economy.refund({"wood": 12})
	_add_worker("a", SQUARE, SQUARE)
	_manager._run_task_scheduler()
	_manager._elapsed = 0.999
	_manager._run_task_scheduler()
	_expect(_manager.export_worker_logistics("a").is_empty(), "partial plaza load waits the full second")
	_manager._elapsed = 1.25
	_manager._run_task_scheduler(0.5)
	var loading: Dictionary = _manager.export_worker_logistics("a")
	_expect(loading.get("amount") == 12 and loading.get("loading_elapsed") == 0.25, "a long frame credits loading only after the one-second deadline")


func _first_hauler() -> String:
	for id in _manager.get_worker_ids():
		if _manager._workers[id].has("logistics"):
			return id
	return ""


func _check_resource_entrances() -> void:
	_setup("wood", 12)
	_add_worker("forager", SQUARE, SQUARE)
	var enclosed := Vector2i(9, 0)
	for direction in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
		_grid.place(enclosed + direction, Vector2i.ONE)
	_mark_source()
	_manager._run_task_scheduler()
	var worker: Dictionary = _manager.get_worker_snapshot("forager")
	_expect(worker.task_state == "to_marked_resource" and worker.resource_node_cell != enclosed and worker.route.back() == worker.resource_node_cell, "a resource with an enclosed first entrance is reached at a different open edge")
	_grid.place(Vector2i(2, 0), Vector2i.ONE)
	_expect(_manager._travel_steps(SQUARE, Vector2i(4, 0)) == 6, "an obstacle increases the four-cell displacement to six traversable steps")
