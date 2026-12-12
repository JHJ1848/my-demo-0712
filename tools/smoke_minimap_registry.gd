extends SceneTree

## 小地图烟测：验证注册表契约和鼠标输入映射到的世界位置。
const RegistryClass = preload("res://src/world/world_element_registry.gd")
const MinimapControlScript = preload("res://src/ui/minimap_control.gd")
const SAVE_PATH := "user://minimap-registry-smoke.json"

var _failures := 0
var _signal_log: Array = []


func _initialize() -> void:
	_run_checks.call_deferred()


func _run_checks() -> void:
	_cleanup()
	var registry = RegistryClass.new()
	registry.element_registered.connect(func(element: Dictionary) -> void: _signal_log.append(["registered", element["id"]]))
	registry.element_updated.connect(func(element: Dictionary) -> void: _signal_log.append(["updated", element["id"]]))
	registry.element_removed.connect(func(element: Dictionary) -> void: _signal_log.append(["removed", element["id"]]))
	registry.registry_reloaded.connect(func() -> void: _signal_log.append(["reloaded", ""]))

	# 信号契约：register/update/remove 各发射一次且载荷 id 正确。
	registry.register({"id": "main.decoration.001", "scenario": "main", "kind": "decoration", "cell": Vector2i(2, 3), "world_position": Vector2(10.0, 20.0)})
	_expect(_signal_log == [["registered", "main.decoration.001"]], "register 发射 element_registered 且 id 正确")
	registry.update("main.decoration.001", {"world_position": Vector2(11.0, 21.0)})
	_expect(_signal_log.back() == ["updated", "main.decoration.001"], "update 发射 element_updated 且 id 正确")
	registry.register({"id": "main.decoration.002", "scenario": "main", "kind": "decoration", "cell": Vector2i(4, 4)})
	registry.remove("main.decoration.002")
	_expect(_signal_log.back() == ["removed", "main.decoration.002"], "remove 发射 element_removed 且 id 正确")

	# transient 契约：注册/更新/移除 transient 元素不置脏。
	_expect(registry.save(SAVE_PATH)["ok"] and not registry.is_dirty(), "保存后脏标记清除")
	registry.register({"id": "role_0", "scenario": "main", "kind": "role", "cell": Vector2i(0, 0), "world_position": Vector2.ZERO, "transient": true})
	_expect(not registry.is_dirty(), "register transient 不置脏")
	registry.update("role_0", {"cell": Vector2i(1, 1), "world_position": Vector2(16.0, 8.0)})
	_expect(not registry.is_dirty(), "update transient 不置脏")
	registry.remove("role_0")
	_expect(not registry.is_dirty(), "remove transient 不置脏")
	_expect(not registry.register({"id": "bad", "scenario": "main", "kind": "role", "transient": 1})["ok"], "非 bool transient 被拒绝")

	# transient 永不落盘：save 后重新 load，transient 元素消失、非 transient 保留。
	registry.register({"id": "building_9", "scenario": "main", "kind": "building", "cell": Vector2i(5, 5), "world_position": Vector2(80.0, 40.0), "footprint": Vector2i(4, 4), "transient": true})
	_expect(registry.save(SAVE_PATH)["ok"], "含 transient 元素时保存成功")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	_expect(raw["version"] == 1 and raw["elements"].size() == 1, "文档 version=1 且只写出非 transient 元素")
	_signal_log.clear()
	_expect(registry.load(SAVE_PATH)["ok"], "重新 load 成功")
	_expect(_signal_log == [["reloaded", ""]], "load 成功发射 registry_reloaded")
	_expect(not registry.has_element("building_9"), "load 后 transient 元素不存在")
	_expect(registry.has_element("main.decoration.001"), "load 后非 transient 元素存在")

	# 查询 API：get_element/has_element/elements_by_kind（含 scenario 过滤）。
	registry.register({"id": "port.decoration.001", "scenario": "port", "kind": "decoration", "cell": Vector2i(9, 9)})
	var fetched: Dictionary = registry.get_element("main.decoration.001")
	_expect(fetched["id"] == "main.decoration.001" and fetched["world_position"] == [11.0, 21.0], "get_element 返回最新数据")
	fetched["world_position"][0] = 999.0
	_expect(registry.get_element("main.decoration.001")["world_position"] == [11.0, 21.0], "get_element 返回副本")
	_expect(registry.get_element("missing").is_empty() and not registry.has_element("missing"), "缺失 id 返回空字典且 has_element=false")
	_expect(registry.elements_by_kind("decoration").size() == 2, "elements_by_kind 不过滤 scenario 返回全部")
	var filtered: Array = registry.elements_by_kind("decoration", "main")
	_expect(filtered.size() == 1 and filtered[0]["id"] == "main.decoration.001", "elements_by_kind 按 scenario 过滤正确")
	_signal_log.clear()
	registry.clear()
	_expect(_signal_log == [["reloaded", ""]], "clear 发射 registry_reloaded")

	# MinimapControl 绑定：set_registry 连接四个信号，注册元素驱动回调不报错。
	var minimap_registry = RegistryClass.new()
	var minimap := MinimapControlScript.new()
	root.add_child(minimap)
	_expect(not minimap.has_node("MinimapTopBar/RecenterButton") and minimap.get_node("MinimapTopBar/HomeHint").text == "H 回城", "移除回城按钮并保留 H 提示")
	_expect(minimap.get_node("MinimapTopBar/ExpandMap").visible, "小地图显示全屏入口")
	minimap.set_registry(minimap_registry, "main")
	_expect(minimap_registry.element_registered.get_connections().size() == 1 \
		and minimap_registry.element_updated.get_connections().size() == 1 \
		and minimap_registry.element_removed.get_connections().size() == 1 \
		and minimap_registry.registry_reloaded.get_connections().size() == 1, "set_registry 连接四个注册表信号")
	_expect(minimap_registry.register({"id": "building_1", "scenario": "main", "kind": "building", "cell": Vector2i(-5, -5), "world_position": Vector2(0.0, 0.0), "footprint": Vector2i(10, 10), "metadata": {"name": "主广场"}, "transient": true})["ok"], "绑定后注册建筑元素成功")
	_expect(minimap_registry.register({"id": "role_0", "scenario": "main", "kind": "role", "cell": Vector2i(3, 5), "world_position": Vector2(48.0, 24.0), "transient": true})["ok"], "绑定后注册工人元素成功")
	await _checkMinimapInput(minimap)
	minimap.queue_free()

	_cleanup()
	_finish()


func _checkMinimapInput(minimap: MinimapControlScript) -> void:
	minimap.configure(Rect2(-200.0, 100.0, 800.0, 400.0))
	minimap.set_camera_world_position(Vector2(300.0, 250.0))
	minimap.size = Vector2(210.0, 158.0)
	await process_frame
	root.notify_mouse_entered()
	var mapClip := minimap.get_node_or_null("MapClip") as Control
	_expect(mapClip != null and mapClip.clip_contents and mapClip.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and mapClip.get_rect() == Rect2(6.0, 32.0, 198.0, 120.0), "裁剪层覆盖地图内框并忽略鼠标")
	_expect(mapClip != null and not minimap.get_children().has(mapClip), "普通子控件扫描排除内部裁剪层")

	var positions: Array[Vector2] = []
	minimap.world_position_requested.connect(func(worldPos: Vector2) -> void: positions.append(worldPos))

	# 固定屏幕坐标与世界坐标配对，避免在烟测中复写投影公式。
	_clickMap(Vector2(128.5, 78.43227))
	_expectPositions(positions, [Vector2(300.0, 250.0)], "1x 宽度约束菱形内部映射")
	_clickMap(Vector2(199.0, 146.27092))
	_expectPositions(positions, [Vector2(400.0, 400.0)], "1x 菱形外点击夹紧至斜边")

	var mapCenter := Vector2(105.0, 92.0)
	_pushMouseButton(MOUSE_BUTTON_WHEEL_UP, mapCenter, true)
	_clickMap(mapCenter)
	_expectPositions(positions, [Vector2(300.0, 250.0)], "2x 中心映射到偏移后的相机位置")
	_clickMap(Vector2(152.0, 105.56773))
	_expectPositions(positions, [Vector2(400.0, 275.0)], "2x 偏移相机时菱形内部映射")

	_pushMouseButton(MOUSE_BUTTON_LEFT, mapCenter, true)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(293.0, 92.0)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag, true)
	_pushMouseButton(MOUSE_BUTTON_LEFT, drag.position, false)
	_expectPositions(positions, [Vector2(300.0, 250.0), Vector2(533.33333, 266.66667)], "2x 拖出控件仍发射夹紧的世界坐标")

	_pushMouseButton(MOUSE_BUTTON_WHEEL_DOWN, mapCenter, true)
	minimap.size = Vector2(410.0, 158.0)
	await process_frame
	_clickMap(Vector2(205.0, 63.5))
	_expectPositions(positions, [Vector2(200.0, 200.0)], "恢复 1x 后的高度约束菱形映射")
	_expect(mapClip != null and mapClip.get_rect() == Rect2(6.0, 32.0, 398.0, 120.0), "尺寸变化时裁剪层跟随地图内框")


func _clickMap(point: Vector2) -> void:
	_pushMouseButton(MOUSE_BUTTON_LEFT, point, true)
	_pushMouseButton(MOUSE_BUTTON_LEFT, point, false)


func _pushMouseButton(button: MouseButton, point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)


func _expectPositions(actual: Array[Vector2], expected: Array[Vector2], description: String) -> void:
	var matches := actual.size() == expected.size()
	if matches:
		for index in expected.size():
			if not actual[index].is_equal_approx(expected[index]):
				matches = false
				break
	_expect(matches, description if matches else "%s，预期 %s，实际 %s" % [description, expected, actual])
	actual.clear()


func _cleanup() -> void:
	for path in [SAVE_PATH, SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _finish() -> void:
	if _failures == 0:
		print("smoke_minimap_registry: all checks passed")
		quit(0)
	else:
		printerr("smoke_minimap_registry: %d check(s) failed" % _failures)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
