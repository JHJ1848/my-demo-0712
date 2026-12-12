extends Node2D

const Economy = preload("res://src/economy/economy.gd")
const STOCK_ROWS := [&"Wood", &"Stone", &"Crates"]
const THRESHOLDS := [1, 100, 400, 1000]
const FLAG_FPS := 8.0

var _layers: Array[Sprite2D] = []
var _tiers := Vector3i.ZERO
var _flag := Sprite2D.new()
var _elapsed := 0.0


## 挂在广场精灵下。四个坐标都是底图左上角到各裁切框左上角的原图像素偏移。
func _init(economy: Economy, stockAtlas: Texture2D, stockOrigins: PackedVector2Array,
		flagAtlas: Texture2D, flagOrigin: Vector2) -> void:
	name = "TaskPlazaDisplay"
	for row in STOCK_ROWS.size():
		var layer := Sprite2D.new()
		layer.name = STOCK_ROWS[row]
		layer.centered = false
		layer.position = stockOrigins[row]
		layer.texture = stockAtlas
		layer.hframes = THRESHOLDS.size()
		layer.vframes = STOCK_ROWS.size()
		layer.hide()
		add_child(layer)
		_layers.append(layer)
	_flag.name = "Flag"
	_flag.centered = false
	_flag.position = flagOrigin
	_flag.texture = flagAtlas
	_flag.hframes = 8
	add_child(_flag)
	economy.resources_changed.connect(_updateStock)
	_updateStock(economy.get_snapshot())


func _ready() -> void:
	position = (get_parent() as Sprite2D).get_rect().position


## 只读广场可领库存。背包、地面、工地和其他建筑的库存均不在这个快照里。
func _updateStock(stock: Dictionary) -> void:
	var crates := 0
	for resource in stock:
		if resource not in ["gold", "wood", "stone"]:
			crates += int(stock[resource])
	_setTier(0, stock.wood)
	_setTier(1, stock.stone)
	_setTier(2, crates)


func _setTier(row: int, amount: int) -> void:
	# 右侧插入位置即达到的门槛数，0 隐藏，1 至 4 对应图集四列。
	var tier := THRESHOLDS.bsearch(amount, false)
	if _tiers[row] == tier:
		return
	_tiers[row] = tier
	var layer := _layers[row]
	layer.visible = tier > 0
	if tier > 0:
		layer.frame_coords = Vector2i(tier - 1, row)


func _process(delta: float) -> void:
	_elapsed += delta
	var steps := floori(_elapsed * FLAG_FPS)
	if steps > 0:
		_elapsed -= steps / FLAG_FPS
		_flag.frame = (_flag.frame + steps) % _flag.hframes
