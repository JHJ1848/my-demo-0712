extends SceneTree

const ResourceValueBarClass = preload("res://src/ui/resource_value_bar.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const HudScene = preload("res://src/ui/main_hud.tscn")
const TooltipPlacement = preload("res://src/ui/tooltip_placement.gd")
const MainScene = preload("res://src/main.tscn")
const GameOptions = preload("res://src/world/town_game_options.gd")
const SaveFixture = preload("res://tools/smoke_game_save.gd")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	node_added.connect(SaveFixture.silence_fixture_music)
	var bar := ResourceValueBarClass.new()
	bar.custom_minimum_size = Vector2(93, 46)
	bar.icon_size = Vector2(40, 40)
	bar.set_resource("木材", "0")
	bar.set_stock_amount(12)
	root.add_child(bar)
	await process_frame
	var meter := bar.get_stock_meter()
	var icon := bar.get_node("IconBox") as Control
	_expect(meter.get_rect().end.x < icon.position.x, "stock meter sits left of the resource icon")
	_expect(is_equal_approx(meter.get_rect().get_center().y, icon.get_rect().get_center().y), "meter and icon share the same vertical center")
	_expect(meter.change_direction == 0, "opening stock shows no change arrow")
	bar.set_amount("12/25")
	var amount := bar.get_node("Values/Amount") as Label
	var amount_width := amount.get_theme_font("font").get_string_size(amount.text, HORIZONTAL_ALIGNMENT_LEFT, -1, amount.get_theme_font_size("font_size")).x
	_expect(amount_width <= amount.size.x and amount.get_rect().end.x + (amount.get_parent() as Control).position.x <= bar.size.x, "resident count fits inside the 93-pixel cell")
	bar.set_stock_amount(0)
	_expect(meter.change_direction == -1, "stock decrease shows a down arrow")
	bar.set_stock_amount(1000)
	_expect(meter.change_direction == 1, "stock increase shows an up arrow")
	var colors := {}
	for level in range(1, 6):
		bar.set_scarcity_level(level)
		colors[meter.get_lit_color()] = true
		_expect(meter.get_lit_segments() == 6 - level, "scarcity level %d fills %d supply bars" % [level, 6 - level])
	_expect(colors.size() == 5, "each scarcity level has a distinct color")
	for pair in [[-2, 5], [0, 5], [3.9, 3], [4.99, 2], [5, 1], [5.7, 1], [1000, 1]]:
		bar.set_scarcity_level(pair[0])
		_expect(meter.get_lit_segments() == pair[1], "%s displays %s bars" % pair)
	bar.set_scarcity_level(0)
	_expect(meter.get_lit_color() == TownUiTheme.SCARCITY_COLORS[1] and "充足" in str(meter.get_meta(TooltipPlacement.TEXT_META)), "no demand has a green full meter and ample label")
	await create_timer(ResourceValueBarClass.STOCK_FEEDBACK_SECONDS + 0.2).timeout
	_expect(meter.change_direction == 0, "arrow clears after stock stops changing")
	bar.set_stock_amount(1000)
	_expect(meter.change_direction == 0, "an unchanged stock snapshot stays quiet")
	# A final ledger signal may arrive after the old HUD leaves the tree on load.
	root.remove_child(bar)
	bar.set_stock_amount(1001)
	root.add_child(bar)
	bar.set_stock_amount(1001)
	_expect(meter.change_direction == 0, "a detached stock update sets the baseline without flashing")
	bar.set_stock_amount(1000)
	_expect(meter.change_direction == -1, "the next live change after reattachment shows a down arrow")
	bar.queue_free()
	var hud = HudScene.instantiate()
	root.add_child(hud)
	await process_frame
	var cards: Dictionary = hud._resource_bars
	cards["residents"].set_capacity_meter(10, 10)
	var snapshot := {}
	for key in cards:
		snapshot[key] = {"level": 0, "score": 3.9}
	snapshot["wood"] = {"level": 3, "score": 3.9, "gained_total": 123, "spent_total": 108, "gain_rate_10": 2.3, "spend_rate_10": 2.3, "town_stock": 15, "square_stock": 4}
	hud.set_resource_scarcity(snapshot)
	_expect(cards["residents"].get_stock_meter().get_lit_segments() == 5 and cards["residents"].get_stock_meter().get_lit_color() == TownUiTheme.STOCK_METER_LOW, "full housing stays red independently of the snapshot")
	for key in cards:
		if key != "residents":
			_expect(cards[key].get_stock_meter().get_lit_segments() == 6 - maxi(1, snapshot[key]["level"]), "%s displays the published level" % key)
	var hint: String = cards["wood"].get_node("IconBox").get_meta(TooltipPlacement.TEXT_META)
	_expect("累计收入 123" in hint and "累计消耗 108" in hint and hint.count("2.30 件/秒") == 2, "icon shows both turnover counters and both ten-second rates when net flow is zero")
	_expect("全镇持有 15" in hint and "广场可取 4" in hint and cards["wood"].get_node("Values/Rate").text == "0/s", "town stock and square availability are labelled beside independent gross rates")
	var food: ResourceValueBar = cards["food"]
	var food_rate: Label = food.get_node("Values/Rate")
	for value: float in [0.5, 10.2, 24, 120.8, 999.9, 1204, 100000, 999999.9]:
		food.set_scarcity_snapshot({"gain_rate_10": value})
		var measured := food_rate.get_theme_font("font").get_string_size(food_rate.text, HORIZONTAL_ALIGNMENT_LEFT, -1, food_rate.get_theme_font_size("font_size"))
		_expect(food_rate.text.ends_with("/s") and measured.x <= food_rate.size.x, "net rate %s fits the narrower core-resource column" % value)
	cards["wood"].set_stock_amount(120000)
	cards["wood"].set_amount(hud._format_amount(120000))
	_expect(cards["wood"].amount_text == "120.0K" and cards["wood"].get_stock_meter().get_lit_segments() == 3, "uncapped stock updates independently between scarcity ticks")
	cards["residents"].set_capacity_meter(1, 10)
	hud.set_resource_scarcity({"residents": {"level": 5}, "wood": {"level": 5}})
	_expect(cards["residents"].get_stock_meter().get_lit_color() == TownUiTheme.STOCK_METER_HIGH and cards["wood"].get_stock_meter().get_lit_color() == TownUiTheme.STOCK_METER_LOW, "low housing load remains green while critical wood is red")
	hud.queue_free()
	await process_frame
	await _check_economy_ticks()
	if _failures == 0:
		print("smoke_resource_stock_meter: PASS")
		quit(0)
		return
	printerr("smoke_resource_stock_meter: %d check(s) failed" % _failures)
	quit(1)


func _check_economy_ticks() -> void:
	var previous_interval := int(GameOptions.get_value("scarcity_refresh_s"))
	GameOptions.set_value("scarcity_refresh_s", 5)
	var main = MainScene.instantiate()
	main.save_path = "user://scarcity-hud-%d.json" % Time.get_ticks_usec()
	root.add_child(main)
	for frame in 6:
		await process_frame
	var hud = main.hud
	var economy = main._economy
	var wood: ResourceValueBar = hud._resource_bars["wood"]
	var meter := wood.get_stock_meter()
	economy.register_collected_cargo("wood", 40)
	_expect(economy.put_logistics_goods(0, "wood", 40) and wood.amount_text == "0", "receipt within a second waits for the board sample")
	economy.run_production_tick()
	_expect(wood.amount_text == "40" and meter.change_direction == 1, "first second publishes the balance and up arrow")
	_expect(economy.charge({"wood": 40}) and wood.amount_text == "40", "spending within a second leaves the displayed balance intact")
	economy.register_collected_cargo("stone", 5)
	_expect(meter.get_lit_segments() == 5, "inventory transactions wait for the simulation's scarcity clock")
	economy.run_production_tick()
	_expect(wood.amount_text == "0" and meter.change_direction == -1 and economy.get_scarcity_snapshot().wood.level == 1, "second sample shows the debit while dispatch still uses its old cache")
	var hint: String = wood.get_node("IconBox").get_meta(TooltipPlacement.TEXT_META)
	_expect(meter.get_lit_segments() == 1 and "累计收入 40" in hint and "累计消耗 40" in hint and hint.count("4.00 件/秒") == 2, "one published economic snapshot shows both real flows and an empty-stock shortage")
	var stone: ResourceValueBar = hud._resource_bars["stone"]
	var rate: Label = stone.get_node("Values/Rate")
	var stone_hint: String = stone.get_node("IconBox").get_meta(TooltipPlacement.TEXT_META)
	_expect(rate.text == "+0.5/s" and rate.get_theme_color("font_color") == TownUiTheme.PAPER_GAIN and "全镇持有 5" in stone_hint and "广场可取 0" in stone_hint, "five field-collected items give +0.5/s before delivery to the square")
	var rate_width := rate.get_theme_font("font").get_string_size(rate.text, HORIZONTAL_ALIGNMENT_LEFT, -1, rate.get_theme_font_size("font_size")).x
	_expect(rate_width <= rate.size.x, "fractional net rate fits the actual HUD text slot")
	economy.put_logistics_goods(0, "stone", 5)
	economy.refund({"coal": 5})
	economy.charge({"coal": 5})
	economy.register_collected_cargo("wood", 1000001)
	economy.put_logistics_goods(0, "wood", 1000001)
	economy.charge({"wood": 1})
	economy.run_production_tick()
	_expect(wood.amount_text == "1.0M" and meter.get_lit_segments() == 5 and meter.get_lit_color() == TownUiTheme.STOCK_METER_HIGH, "large delivered stock relieves real demand at the next refresh")
	var coal_rate: Label = hud._resource_bars["coal"].get_node("Values/Rate")
	stone_hint = stone.get_node("IconBox").get_meta(TooltipPlacement.TEXT_META)
	_expect(coal_rate.text == "-0.5/s" and coal_rate.get_theme_color("font_color") == TownUiTheme.PAPER_LOSS and "广场可取 5" in stone_hint and "累计收入 5" in stone_hint, "net spending is red and moving cargo to the square preserves cumulative income")
	economy.refund({"wood": 2})
	economy.charge({"wood": 2})
	economy.run_production_tick()
	_expect(meter.change_direction == 0, "a sample with unchanged stock clears the earlier arrow")
	economy.charge({"stone": 4})
	var save_path: String = main.save_path
	main.queue_free()
	await process_frame
	var restored = MainScene.instantiate()
	restored.save_path = save_path
	root.add_child(restored)
	var restored_stone: ResourceValueBar = restored.hud._resource_bars["stone"]
	_expect(restored._economy.get_snapshot().stone == 1 and restored_stone.amount_text == "5" and restored_stone.get_stock_meter().change_direction == 0, "world reload restores the last displayed balance with no phantom arrow before the pending debit")
	await process_frame
	restored._economy.run_production_tick()
	_expect(restored_stone.amount_text == "1" and restored_stone.get_stock_meter().change_direction == -1, "the next world sample shows the pending debit exactly once")
	GameOptions.set_value("scarcity_refresh_s", previous_interval)
	restored.queue_free()
	await process_frame
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
		return
	_failures += 1
	printerr("FAIL: %s" % message)
