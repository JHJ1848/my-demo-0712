extends SceneTree

const EconomyClass = preload("res://src/economy/economy.gd")
const InspectionPanelClass = preload("res://src/ui/inspection_panel.gd")

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var economy := EconomyClass.new()
	root.add_child(economy)
	var placement_id := 901
	_expect(economy.get_production_options(placement_id).is_empty(), "absent building has no choices")
	# 通过首建与实物交料解锁矿井，实际生产只进入井口待运库存。
	for index in [0, 13, 10]:
		var site: int = placement_id if index == 10 else index + 1
		var order := economy.place_building(site, index)
		if not order.ok:
			_expect(false, "legal placement %d" % index)
			_finish(economy)
			return
		for key in order.cost:
			economy.register_collected_cargo(key, order.cost[key])
			_expect(economy.put_logistics_goods(site, key, order.cost[key]), "deliver " + key)
		economy.complete_construction(site)
	economy.set_assigned_workers(placement_id, 1, 1)
	var options := economy.get_production_options(placement_id)
	_expect(options.size() == 3 and options[0].id == "stone_mining", "mine offers three choices starting with stone")
	_expect(economy.select_production_option(placement_id, "iron_mining").ok, "switch to iron")
	var building := economy.get_building_snapshot(placement_id)
	_expect(building.selected_production_id == "iron_mining" and building.output_per_second == {"iron_ore": 2}, "snapshot projects selected output")
	var before := economy.export_state()
	_expect(not economy.select_production_option(placement_id, "copper_mining").ok and economy.export_state() == before, "invalid choice leaves stock and selection unchanged")
	economy.run_production_tick()
	_expect(economy.get_building_snapshot(placement_id).output_inventory == {"iron_ore": 2} and economy.get_snapshot().iron_ore == 0, "ore waits at the mine")

	var panel := InspectionPanelClass.new()
	root.add_child(panel)
	await process_frame
	panel.production_selected.connect(func(id: String): economy.select_production_option(placement_id, id))
	building.building_type = building.id
	building.rows = [["等级", "1"]]
	panel.show_inspection(building)
	var selector := panel.find_child("ProductionSelector", true, false) as OptionButton
	_expect(is_instance_valid(selector) and selector.item_count == 3 and selector.selected == 1, "details show three choices with iron selected")
	if is_instance_valid(selector) and selector.item_count == 3:
		selector.select(2)
		selector.item_selected.emit(2)
		economy.run_production_tick()
		var switched := economy.get_building_snapshot(placement_id)
		_expect(switched.selected_production_id == "coal_mining" and switched.output_inventory == {"iron_ore": 2, "coal": 2}, "selector changes real production and preserves earlier ore")
	_finish(economy, panel)


func _finish(economy: Node, panel: Node = null) -> void:
	if is_instance_valid(panel):
		panel.queue_free()
	if is_instance_valid(economy):
		economy.queue_free()
	if _failures.is_empty():
		print("smoke_production_selector: PASS")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append("FAIL: %s" % message)
