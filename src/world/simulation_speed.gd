extends Node

const Economy = preload("res://src/economy/economy.gd")
const Workers = preload("res://src/world/worker_manager.gd")

signal changed(rate: int)

var rate := 1
var _resume_rate := 1
var _economy: Economy
var _workers: Workers
var _buildings: Node


func _init(economy: Economy, workers: Workers, buildings: Node) -> void:
	name = "SimulationSpeed"
	_economy = economy
	_workers = workers
	_buildings = buildings


func _ready() -> void:
	set_process(false)


## 暂停只管本镇。设置弹窗另由 SceneTree 暂停，关闭时仍保留玩家选中的档位。
func select(value: int) -> void:
	if value < 0 or value > 3 or get_tree().paused:
		return
	if value == 0 and rate == 0:
		value = _resume_rate
	if value == rate:
		return
	rate = value
	if rate > 0:
		_resume_rate = rate
	_buildings.process_mode = Node.PROCESS_MODE_DISABLED if rate == 0 else Node.PROCESS_MODE_INHERIT
	# 1× 完全交还原生更新。加速时仅此节点推进秒拍和工人，防止重复计时。
	if rate == 1:
		# 只复原后续周期，当前秒的余额不变，避免首个超时回调重启计时并丢掉跨帧余量。
		_economy._timer.wait_time = Economy.PRODUCTION_INTERVAL_SECONDS
	_economy._timer.paused = rate != 1
	_workers.set_process(rate == 1)
	set_process(rate > 1)
	changed.emit(rate)


func _process(delta: float) -> void:
	# 分步推进，保留工人逐格通行、领料和抵达的先后关系。
	var timer := _economy._timer
	for step in rate:
		var left := timer.time_left - delta
		while left <= 0.0:
			left += Economy.PRODUCTION_INTERVAL_SECONDS
			_economy.run_production_tick()
		# 沿用经济存档的 time_left，读档和切回 1× 均从相同的剩余模拟秒继续。
		timer.start(left)
		_workers._process(delta)
