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
	_expect(economy.place_building(placement_id, 3)["ok"], "blacksmith placement succeeds")
	economy.set_assigned_workers(placement_id, 1)
	if not economy.has_method("get_production_options") or not economy.has_method("select_production_option"):
		_expect(false, "economy exposes bounded production selection APIs")
		_finish(economy)
		return
	var options: Array = economy.get_production_options(placement_id)
	_expect(options.size() == 2, "blacksmith exposes its two catalog production options")
	_expect(str(options[0].get("id", "")) == "coin_minting", "default production option remains catalog output")
	_expect(economy.select_production_option(placement_id, "iron_forging")["ok"], "economy accepts a catalog production choice")
	var building := economy.get_building_snapshot(placement_id)
	_expect(building.get("selected_production_id", "") == "iron_forging", "snapshot projects the selected production id")
	_expect(building.get("output_per_second", {}) == {"iron_ingot": 1}, "snapshot projects selected real output")
	economy.refund({"coal": 1})
	var before := economy.get_snapshot()
	economy.run_production_tick()
	var after := economy.get_snapshot()
	_expect(after["iron_ingot"] == before["iron_ingot"] + 1 and after["gold"] == before["gold"], "selected option changes the authoritative production tick")

	var panel := InspectionPanelClass.new()
	root.add_child(panel)
	await process_frame
	panel.show_inspection({
		"name": "铁匠铺",
		"category": "建筑",
		"rows": [["等级", "1"], ["每秒产出", "铁锭 1/s"]],
		"production_options": options,
		"selected_production_id": "iron_forging",
	})
	var selector := panel.find_child("ProductionSelector", true, false) as OptionButton
	_expect(is_instance_valid(selector) and selector.item_count == 2 and selector.selected == 1, "details render an OptionButton for multiple catalog options")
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
