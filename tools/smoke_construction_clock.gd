extends SceneTree

## 只使用内存中的测试图集，不加载小镇、正式素材或玩家存档。
const Site = preload("res://src/world/animated_building_sprite.gd")
const Stages = preload("res://src/world/construction_stages.gd")
const Metrics = preload("res://src/world/texture_metrics_cache.gd")
const Feedback = preload("res://src/world/map_item_click_feedback.gd")
const HOUSE := {"wood": 20}
const MILL := {"wood": 20, "stone": 10}

class ObservedSite extends Site:
	var bar_updates := 0

	func update_status_bar(hauling: bool, ratio: float, label: String) -> void:
		bar_updates += 1
		super.update_status_bar(hauling, ratio, label)


var _checks := 0
var _failures := 0
var _completions := 0


func _initialize() -> void:
	for index in 18:
		_check(Stages.is_staged(index) == (index in [0, 13]), "试点范围 %d" % index)
		if index not in [0, 13]:
			_check(Stages.work_seconds(index) == 4.0, "原工期 %d" % index)
	for stem in ["item-001", "lumberjack"]:
		for suffix in ["", "-r90", "-r180", "-r270"]:
			var name := "%s%s.png" % [stem, suffix]
			var path := "res://assets/processed/main/building/"
			_check(Stages.sheet_path(path + name) == path + "construction/" + name, name)
	var sheet := _sheet(5, 5)
	_check_delivery(sheet)
	_check_work(sheet, 0, HOUSE, 24, 1)
	_check_work(sheet, 13, MILL, 36, 2)
	_check_restore_and_view(sheet)
	_check_pending_completion(sheet)
	_check_status_queries(sheet)
	_check_display_percent(sheet)
	_check_legacy()
	print("smoke_construction_clock: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _sheet(columns: int, rows: int, top := 0) -> Texture2D:
	var image := Image.create_empty(columns * 8, rows * 8, false, Image.FORMAT_RGBA8)
	for y in rows:
		for x in columns:
			image.fill_rect(Rect2i(x * 8 + 1, y * 8 + top + x % 3, 6, 3), Color.WHITE)
	return ImageTexture.create_from_image(image)


func _site(sheet: Texture2D, index: int) -> ObservedSite:
	var site := ObservedSite.new()
	site.texture = sheet
	site.setup_construction(index)
	site.fixed_base = true
	site.offset = Vector2(2, -3)
	site.setup_alignment()
	Feedback.prepare(site)
	site.construction_completed.connect(func(): _completions += 1)
	return site


func _check_delivery(sheet: Texture2D) -> void:
	var house := _site(sheet, 0)
	var mill := _site(sheet, 13)
	var reads := Metrics.get_image_calls
	for amount in [0, 1, 5, 10, 15, 19, 20]:
		house.set_material_status({"wood": amount}, HOUSE, amount / 20.0, amount == 20)
		var expected := {0: 0, 1: 1, 5: 2, 10: 3, 15: 4, 19: 4, 20: 5}
		_check(house.frame == expected[amount] and house.progress == 0, "住宅签收 %d 木" % amount)
	for delivery in [[0, 0, 0], [0, 10, 3], [1, 10, 4], [1, 0, 1], [20, 0, 2], [20, 9, 4], [20, 10, 5]]:
		var delivered := {"wood": delivery[0], "stone": delivery[1]}
		var ratio: float = (delivery[0] + delivery[1]) / 30.0
		mill.set_material_status(delivered, MILL, ratio, ratio == 1.0)
		_check(mill.frame == delivery[2], "加工厂签收 %s" % delivered)
		if ratio < 1.0:
			_check(not mill.advance_construction(36.0) and mill.progress == 0, "缺料不推进")
	_check(reads == Metrics.get_image_calls, "收料复用帧边界")
	house.free()
	mill.free()


func _check_work(sheet: Texture2D, index: int, cost: Dictionary, seconds: int, builders: int) -> void:
	var site := _site(sheet, index)
	site.set_material_status(cost, cost, 1.0, true)
	_check(site.work_seconds == seconds and site.total_frames == 25, "工期与图集帧数独立")
	site.frame_duration = 0.01
	site.is_active = true
	site._process(2.0)
	_check(site.progress == 0.0 and site.frame == 5, "仅画面刷新不增加工时")
	var reads := Metrics.get_image_calls
	var before := _completions
	var finished := false
	for tick in range(seconds * 60 / builders):
		for worker in builders:
			site.set_material_status(cost, cost, 1.0, true)
			finished = site.advance_construction(1.0 / 60.0)
		if tick + 1 == seconds * 30 / builders:
			_check(is_equal_approx(site.progress, 0.5) and site.frame == 14, "半程 %d 人" % builders)
			var saved := site.progress
			site.advance_construction(0.0)
			site.set_material_status(cost, cost, 1.0, true)
			_check(saved == site.progress, "暂停和重复查询保留进度")
		if tick + 1 == seconds * 60 / builders - 1:
			_check(not finished and _completions == before and site.frame == 23, "最后一拍前仍在建")
	_check(finished and site.frame == 24 and site.progress == 1.0, "第 %d 工秒完成" % seconds)
	_check(not site.advance_construction(1.0) and _completions == before + 1, "多人交错回调只竣工一次")
	_check(reads == Metrics.get_image_calls, "施工全程无图像回读")
	site.free()


func _check_restore_and_view(sheet: Texture2D) -> void:
	var site := _site(sheet, 13)
	var before := _completions
	var other := _sheet(5, 5, 1)
	site.set_material_status({"stone": 2}, MILL, 2.0 / 30.0, false)
	site.change_view(other)
	_check(site.frame == 3, "换向保留仅石状态")
	site.set_material_status(MILL, MILL, 1.0, true)
	for step in range(1, 20):
		site.set_construction_progress(step / 19.0 - 1e-9)
		_check(site.frame == 4 + step, "装配阈值前 %d" % step)
		site.set_construction_progress(step / 19.0)
		_check(site.frame == 5 + step, "装配阈值 %d" % step)
	_check(_completions == before, "恢复和预览末帧无竣工事件")
	site.set_construction_progress(0.625)
	var reads := Metrics.get_image_calls
	site.flip_h = true
	site.change_view(sheet)
	var glow := site.get_node(Feedback.HOVER_GLOW_NAME) as Sprite2D
	_check(site.progress == 0.625 and site.frame == 16 and site.offset == Vector2(2, -3), "换向保留工时和基点")
	_check(glow.texture == sheet and glow.frame == site.frame and glow.flip_h and glow.offset == site.offset, "镜像和悬停描边同步")
	var bar := site.get_node("FloatingProgressBar") as Control
	_check(bar.position.y + 12.0 == Site.visible_top_local_y(site) - 10.0, "进度条跟随当前帧顶边")
	_check(reads == Metrics.get_image_calls, "切回已知方向无需重新回读")
	_check(site.advance_construction(13.5) and _completions == before + 1, "读档按剩余工时完成")
	site.free()


func _check_pending_completion(sheet: Texture2D) -> void:
	var site := _site(sheet, 0)
	var before := _completions
	site.set_construction_progress(1.0)
	site.set_material_status(HOUSE, HOUSE, 1.0, true)
	_check(_completions == before and not site.advance_construction(0.0), "100% 在建档读入和到岗瞬间均不结算")
	_check(site.advance_construction(0.1) and _completions == before + 1, "100% 在建档首次正工时完成")
	site.set_material_status(HOUSE, HOUSE, 1.0, true)
	_check(not site.advance_construction(0.1) and _completions == before + 1, "完成后再次查询和推进不重发")
	site.free()


func _check_status_queries(sheet: Texture2D) -> void:
	var site := _site(sheet, 0)
	for query in 10:
		site.set_material_status({"wood": 10}, HOUSE, 0.5, false)
	_check(site.bar_updates == 1, "相同收料状态只更新一次")
	site.set_material_status(HOUSE, HOUSE, 1.0, true)
	for query in 10:
		site.set_material_status(HOUSE, HOUSE, 1.0, true)
		site.advance_construction(0.01)
	_check(site.bar_updates == 2 and absf(site.progress - 0.1 / 24.0) < 1e-12, "百分比不变仍精确累计工时")
	site.set_construction_progress(0.052)
	var updates := site.bar_updates
	site.advance_construction(0.024)
	_check(site.frame == 6 and site.bar_updates == updates, "同一百分比内跨装配边界仍切帧")
	site.free()


func _check_display_percent(sheet: Texture2D) -> void:
	_check(Stages.display_percent(0.29) == 29, "整数百分比 29%")
	_check(Stages.display_percent(0.9899) == 98, "98.99% 向下取整")
	_check(Stages.display_percent(0.9899999999999999) == 99, "99% 浮点尾差")
	# RC1 会把十进制字面量 0.9999999999999999 解析成 1，直接构造 1 的前一个双精度数。
	var almost_done := 1.0 - pow(2.0, -53)
	_check(Stages.display_percent(almost_done) == 99, "接近竣工也不提前显示 100%")
	_check(Stages.display_percent(1.0) == 100, "达到终点显示 100%")
	for index in [0, 13]:
		var site := _site(sheet, index)
		var cost := HOUSE if index == 0 else MILL
		site.set_material_status(cost, cost, 1.0, true)
		site.advance_construction(site.work_seconds * 0.5)
		site.advance_construction(site.work_seconds * 0.49)
		var label := site._progress_bar_label.text
		_check(label == "建造中 99%", "分段累计 50%% + 49%% 建筑 %d，实际 %s" % [index, label])
		_check(is_equal_approx(site._progress_bar_fill.size.x, 124.74), "分段累计填充宽度")
		site.free()


func _check_legacy() -> void:
	for columns in [1, 4]:
		var site := Site.new()
		site.hframes = columns
		site.vframes = 1 if columns == 1 else 2
		site.texture = _sheet(columns, site.vframes)
		site.setup_alignment()
		site.set_material_status({"wood": 10}, HOUSE, 0.5, false)
		_check(site.frame == (0 if columns == 1 else 2), "旧收料帧")
		site.set_material_status(HOUSE, HOUSE, 1.0, true)
		site.advance_construction(2.0)
		_check(site.progress == 0.5 and site.frame == (0 if columns == 1 else 6), "旧施工帧")
		_check(site.advance_construction(2.0) and site.total_frames * site.frame_duration == 4.0, "旧工期")
		site.free()


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label)
