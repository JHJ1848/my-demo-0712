extends SceneTree

const Economy = preload("res://src/economy/economy.gd")
const Display = preload("res://src/world/task_plaza_display.gd")

var checks := 0
var failures := 0
var changes := Vector3i.ZERO


func _initialize() -> void:
	call_deferred("_run")


func _texture(size: Vector2) -> Texture2D:
	var texture := PlaceholderTexture2D.new()
	texture.size = size
	return texture


func _run() -> void:
	var economy := Economy.new()
	economy.refund({"gold": 3000})
	economy.add_ground_goods(Vector2i.ZERO, {"stone": 1000})
	economy.register_carried_goods("food", 450)
	var plaza := Sprite2D.new()
	plaza.texture = _texture(Vector2(640, 640))
	plaza.offset = Vector2(0, -248.29)
	plaza.scale = Vector2.ONE * 320.0 / 568.0
	plaza.position = Vector2(43, 91)
	root.add_child(plaza)
	# 任意非对称裁切框，仅验证像素坐标系，不规定正式美术布局。
	var origins := PackedVector2Array([Vector2(36, 290), Vector2(233, 316), Vector2(405, 277)])
	var flagOrigin := Vector2(198, 83)
	var atlas := _texture(Vector2(768, 480))
	var flagAtlas := _texture(Vector2(1024, 112))
	var display := Display.new(economy, atlas, origins, flagAtlas, flagOrigin)
	plaza.add_child(display)
	var layers: Array[Sprite2D] = [display.get_node("Wood"), display.get_node("Stone"), display.get_node("Crates")]
	var flag: Sprite2D = display.get_node("Flag")
	for row in 3:
		var layer := layers[row]
		layer.frame_changed.connect(_changed.bind(row))
		_check(not layer.visible, "empty despite gold, ground and transit %d" % row)
		_check(layer.texture == atlas and layer.get_rect().size == Vector2(192, 160), "shared stock atlas")
		_check(layer.to_global(layer.get_rect().position).is_equal_approx(plaza.to_global(plaza.get_rect().position + origins[row])), "stock crop follows plaza")
	_check(flag.get_rect().size == Vector2(128, 112) and flag.to_global(flag.get_rect().position).is_equal_approx(plaza.to_global(plaza.get_rect().position + flagOrigin)), "flag crop")
	var previous := 0
	for amount: int in [1, 99, 100, 399, 400, 999, 1000, 5000]:
		var increment := amount - previous
		var before := changes
		economy.refund({"wood": increment, "stone": increment, "plank": increment})
		var column := [1, 100, 400, 1000].find(amount)
		if column == -1:
			_check(before == changes, "same tier no change %d" % amount)
		else:
			for row in 3:
				_check(layers[row].visible and layers[row].frame_coords == Vector2i(column, row), "amount %d row %d" % [amount, row])
		previous = amount
	_check(economy.take_logistics_goods(0, "wood", 4901) == 4901 and layers[0].frame == 0 and economy.get_total_stock().wood == 5000, "pickup drops wood tier while total stays constant")
	_check(economy.charge({"stone": 5000, "plank": 4901}) and not layers[1].visible and layers[2].frame_coords == Vector2i(0, 2), "independent withdrawals")
	economy.refund({"iron_ore": 1})
	_check(layers[2].frame_coords == Vector2i(1, 2), "99 planks plus one ore")
	_check(economy.put_logistics_goods(0, "food", 450) and layers[2].frame_coords == Vector2i(2, 2), "delivery included once")
	_check(economy.charge({"wood": 99, "food": 450, "iron_ore": 1, "plank": 99}) and not layers[0].visible and not layers[2].visible, "all empty again")
	display._process(0.124)
	_check(flag.frame == 0, "flag waits")
	display._process(0.001)
	_check(flag.frame == 1, "flag at 125ms")
	display._process(0.875)
	_check(flag.frame == 0, "one-second cycle")
	display._process(2.375)
	_check(flag.frame == 3, "flag catches up after stall")
	display.free()
	_check(economy.resources_changed.get_connections().is_empty(), "old display disconnected")
	economy.refund({"wood": 400})
	var restored := Display.new(economy, atlas, origins, flagAtlas, flagOrigin)
	plaza.add_child(restored)
	_check(restored.get_node("Wood").frame == 2 and restored.get_node("Wood").visible, "initial state from restored stock")
	plaza.free()
	economy.free()
	print("PLAZA checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _changed(row: int) -> void:
	changes[row] += 1


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
