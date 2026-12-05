extends SceneTree

## 独立经济节点不入树，测试逐次推进模拟秒。游戏选项于退出前恢复。
const Economy = preload("res://src/economy/economy.gd")
const Options = preload("res://src/world/town_game_options.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var original := FileAccess.get_file_as_bytes(Options.PATH) if FileAccess.file_exists(Options.PATH) else PackedByteArray()
	_options()
	_windows()
	_sampling_phase()
	_boundaries()
	_factory_order()
	await _clock_pause()
	if original.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
	else:
		var file := FileAccess.open(Options.PATH, FileAccess.WRITE)
		file.store_buffer(original)
		file.close()
	print("smoke_town_resource_pressure: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL ", label)


func _options() -> void:
	var old := ConfigFile.new()
	old.set_value("game", "scarcity_n", 4.0)
	for key in ["demand_weight_5s", "demand_weight_10s", "demand_weight_30s"]:
		old.set_value("game", key, 0)
	old.save(Options.PATH)
	_expect(Options.get_value("scarcity_n") < 1.0, "legacy n clamped below one")
	_expect(Options.get_value("demand_weight_5s") == 20 and Options.get_value("demand_weight_10s") == 50, "invalid all-zero profile restores weights")
	Options.set_value("scarcity_n", -1)
	_expect(Options.get_value("scarcity_n") > 0, "n stays positive")
	Options.set_value("scarcity_n", NAN)
	_expect(Options.get_value("scarcity_n") == 0.5, "nonfinite n uses default")
	Options.set_value("coverage_band_ratio", 0)
	_expect(Options.get_value("coverage_band_ratio") > 1, "logarithm base exceeds one")
	Options.set_value("scarcity_refresh_s", 4)
	_expect(Options.get_value("scarcity_refresh_s") == 5, "refresh is discrete")
	Options.set_value("demand_weight_5s", 0)
	Options.set_value("demand_weight_30s", 0)
	Options.set_value("demand_weight_10s", 0)
	_expect(Options.get_value("demand_weight_5s") == 0 and Options.get_value("demand_weight_10s") > 0 and Options.get_value("demand_weight_30s") == 0, "one positive window suffices")
	Options.reset_defaults()


func _windows() -> void:
	var e := Economy.new()
	e.refund({"wood": 30})
	_expect(e.get_resource_flow_snapshot().wood.gained_total == 0, "opening stock does not count as new wood")
	e.register_collected_cargo("wood", 30)
	e.put_logistics_goods(0, "wood", 30)
	e.charge({"wood": 30})
	var flow := e.get_resource_flow_snapshot()
	_expect(e.get_total_stock().wood == 30 and flow.wood.gained_total == 30 and flow.wood.spent_total == 30, "no net change records both directions")
	_expect(flow.wood.gain_rate_5 == 0 and e.get_scarcity_snapshot().wood.level == 1, "transactions do not publish before first tick")
	_expect(e.take_logistics_goods(0, "wood", 17) == 17 and e.put_logistics_goods(0, "wood", 17), "17 units travel")
	_expect(e.get_resource_flow_snapshot() == flow, "transport has no income or expense")
	e.run_production_tick()
	flow = e.get_resource_flow_snapshot()
	for window: int in [5, 10, 30]:
		_expect(flow.wood["gain_rate_%d" % window] == 30.0 / window and flow.wood["spend_rate_%d" % window] == 30.0 / window, "zero padded window %d" % window)
	var cache := e.get_scarcity_snapshot()
	_expect(is_equal_approx(cache.wood.demand, 30.0), "20/50/30 weighted mean times ten seconds")
	_expect(cache.wood.gained_total == 30 and cache.wood.spent_total == 30 and cache.wood.gain_rate_10 == 3 and cache.wood.spend_rate_10 == 3, "HUD and ledger agree at publication")
	_expect(cache.wood.town_stock == 30 and cache.wood.square_stock == 30, "snapshot distinguishes reserved goods from available plaza stock")
	for second in range(2, 32):
		e.run_production_tick()
		var sample: Dictionary = e.get_resource_flow_snapshot().wood
		for window: int in [5, 10, 30]:
			var expected := 30.0 / window if second <= window else 0.0
			_expect(sample["gain_rate_%d" % window] == expected and sample["spend_rate_%d" % window] == expected, "second %d window %d" % [second, window])
	cache = e.get_scarcity_snapshot()
	_expect(cache.wood.score == 1 and cache.wood.pressure == 0 and cache.wood.level == 1 and cache.wood.coverage == null, "ample with zero pressure after last sample exits")
	e.free()


func _sampling_phase() -> void:
	Options.set_value("scarcity_refresh_s", 5)
	var e := Economy.new()
	e.place_building(41, 0)
	var publications := []
	var display_publications := []
	e.scarcity_changed.connect(func(snapshot: Dictionary): publications.append(snapshot))
	e.resource_display_changed.connect(func(snapshot: Dictionary): display_publications.append(snapshot))
	for i in 4:
		e.run_production_tick()
		_expect(display_publications.size() == i + 1 and display_publications[i].wood.level == 5, "board publishes the construction shortage once each second")
	_expect(publications.is_empty() and e.get_scarcity_snapshot().wood.level == 1, "five-second cache remains untouched at t=4")
	e.register_collected_cargo("wood", 3)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(e.export_state()))
	var loaded := Economy.new()
	_expect(loaded.import_state(saved).ok, "JSON transport + unsampled income restore")
	_expect(loaded.get_resource_display_snapshot() == e.get_resource_display_snapshot() and loaded.get_resource_display_snapshot().wood.town_stock == 0, "mid-second reload restores the displayed sample independently of new receipts")
	var legacy := Economy.new()
	var old_save := saved.duplicate(true)
	for key in ["scarcity_cache", "resource_display_cache"]:
		old_save[key].stone.merge({"score": 0.0, "level": 0, "neutral": true}, true)
	legacy.import_state(old_save)
	for cache in [legacy.get_scarcity_snapshot(), legacy.get_resource_display_snapshot()]:
		_expect(cache.stone.level == 1 and cache.stone.score == 1 and cache.stone.pressure == 0 and not cache.stone.neutral, "load immediately migrates an idle empty legacy resource to ample")
	old_save.erase("resource_display_cache")
	legacy.import_state(old_save)
	_expect(legacy.get_resource_display_snapshot().wood.town_stock == 3 and legacy.get_resource_display_snapshot().wood.gain_rate_10 == 0, "older saves seed current holdings without counting unsampled receipts twice")
	legacy.run_production_tick()
	_expect(is_equal_approx(legacy.get_resource_display_snapshot().wood.gain_rate_10, 0.3), "a legacy save publishes its pending gain in its first second")
	legacy.free()
	_expect(loaded.get_total_stock().wood == 3 and loaded.get_resource_flow_snapshot().wood.gain_rate_5 == 0, "load does not create a second sample")
	for unused in 8:
		loaded.get_scarcity_snapshot()
		loaded.get_resource_flow_snapshot()
	_expect(loaded.get_tick_count() == 4 and loaded.get_scarcity_snapshot().wood.level == 1, "repeated reads do not advance simulation")
	e.run_production_tick()
	loaded.run_production_tick()
	_expect(publications.size() == 1 and loaded.get_scarcity_snapshot() == e.get_scarcity_snapshot(), "first postload tick publishes at same phase")
	_expect(display_publications.size() == 5 and loaded.get_resource_display_snapshot() == e.get_resource_display_snapshot(), "fifth second publishes one display and the matching postload state")
	_expect(loaded.get_scarcity_snapshot().wood.town_stock == 3 and loaded.get_scarcity_snapshot().wood.square_stock == 0, "carried wood only enters town stock")
	_expect(loaded.get_resource_flow_snapshot().wood.gained_total == 3 and loaded.get_resource_flow_snapshot().wood.gain_rate_5 == 0.6, "unsampled income counted once")
	_expect(loaded.get_scarcity_snapshot().wood.level == 5 and loaded.get_scarcity_snapshot().wood.demand == 20, "unfilled build order can start town")
	var previous := loaded.get_scarcity_snapshot()
	loaded.put_logistics_goods(41, "wood", 3)
	loaded.register_collected_cargo("wood", 17)
	loaded.put_logistics_goods(41, "wood", 17)
	loaded.complete_construction(41)
	for i in 4:
		loaded.run_production_tick()
	_expect(loaded.get_scarcity_snapshot() == previous, "all deliveries and four more seconds leave published cache intact")
	loaded.run_production_tick()
	_expect(loaded.get_scarcity_snapshot().wood.spent_total == 20 and loaded.get_scarcity_snapshot().wood.spend_rate_10 == 2, "t=10 snapshot includes construction exactly once")
	e.free()
	loaded.free()
	Options.reset_defaults()


func _boundaries() -> void:
	var e := Economy.new()
	for row: Array in [[160, 1], [80, 2], [40, 3], [20, 4], [10, 5], [0, 5], [1_000_000, 1], [1, 5], [22, 3]]:
		e.import_state({"resources": {"wood": row[0]}, "buildings": {"1": {"definition_index": 0, "level": 1, "is_constructing": true}}})
		e.run_production_tick()
		var item: Dictionary = e.get_scarcity_snapshot().wood
		_expect(item.level == row[1] and item.score <= 5 and item.score >= 1 and item.pressure == (item.score - 1.0) / 4.0, "coverage from %s wood" % row[0])
	# 只保留 10 秒窗口，H=10，使需求等于本秒实际支付的数量。
	Options.set_value("demand_weight_5s", 0)
	Options.set_value("demand_weight_30s", 0)
	e.import_state({"resources": {"wood": 12_000_000_000_001}})
	e.charge({"wood": 8_000_000_000_000})
	e.run_production_tick()
	var item: Dictionary = e.get_scarcity_snapshot().wood
	_expect(item.score < 5.0 and item.score > 4.999999999999 and item.level == 4, "strict floor just below five")
	print("boundary stock=4000000000001 demand=8000000000000 score=", String.num(item.score, 15), " level=", item.level)
	e.free()
	Options.reset_defaults()


func _clock_pause() -> void:
	var e := Economy.new()
	root.add_child(e)
	e.register_collected_cargo("coal", 3)
	await create_timer(0.35).timeout
	paused = true
	var before := e.export_state()
	await create_timer(1.1, true).timeout
	_expect(e.get_tick_count() == 0 and e.get_resource_flow_snapshot().coal.gain_rate_5 == 0, "paused engine ignores elapsed wall time")
	_expect(is_equal_approx(e.export_state().tick_time_left, before.tick_time_left), "pause freezes remaining simulated fraction")
	_expect(e.get_resource_display_snapshot() == before.resource_display_cache and e.get_resource_display_snapshot().coal.gained_total == 0, "display stays at its last complete sample during pause")
	var restored := Economy.new()
	root.add_child(restored)
	restored.import_state(JSON.parse_string(JSON.stringify(before)))
	_expect(absf(restored.export_state().tick_time_left - before.tick_time_left) < 0.001, "subsecond timer phase restored")
	paused = false
	await create_timer(0.8).timeout
	_expect(restored.get_tick_count() == 1 and e.get_tick_count() == 1 and restored.get_resource_flow_snapshot() == e.get_resource_flow_snapshot(), "resume finishes same partial second in both towns")
	_expect(restored.get_resource_display_snapshot() == e.get_resource_display_snapshot() and e.get_resource_display_snapshot().coal.gained_total == 3, "resume publishes the pending gain after the saved fraction")
	e.free()
	restored.free()


func _factory_order() -> void:
	var forward := Economy.new()
	var reverse := Economy.new()
	# 矿井与两个铁匠铺同秒入、出煤炭；所有加工输入已在各厂。
	for town: Economy in [forward, reverse]:
		var ids := [1, 2, 3] if town == forward else [3, 2, 1]
		var buildings := {}
		for id: int in ids:
			if id == 1:
				buildings[str(id)] = {"definition_index": 10, "level": 1, "selected_production_id": "coal_mining", "present_workers": 1}
			else:
				buildings[str(id)] = {"definition_index": 3, "level": 1, "input_inventory": {"coal": 1}, "present_workers": 1}
		town.import_state({"buildings": buildings})
		town.run_production_tick()
	_expect(forward.get_total_stock().coal == 2 and forward.get_resource_flow_snapshot().coal.gained_total == 2 and forward.get_resource_flow_snapshot().coal.spent_total == 2, "three factories, unchanged coal stock")
	_expect(forward.get_resource_flow_snapshot() == reverse.get_resource_flow_snapshot() and forward.get_scarcity_snapshot() == reverse.get_scarcity_snapshot(), "reordered factories give identical flows and pressure")
	_expect(forward.get_scarcity_snapshot().coal.demand == 2, "production commitment and recent use are not added twice")
	forward.free()
	reverse.free()
