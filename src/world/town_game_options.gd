extends RefCounted

const PATH := "user://town-game-options.cfg"
const RESOURCES := {
	"wood": "木材", "stone": "石材", "plank": "木板", "crop": "农作物", "food": "食物",
	"meat": "肉类", "wool": "羊毛", "leather": "皮革", "crafts": "手工品",
	"coal": "煤炭", "iron_ore": "铁矿", "copper_ore": "铜矿", "iron_ingot": "铁锭",
	"copper_ingot": "铜锭", "water": "水", "gold": "金币",
}
# 每行依次为键、名称、分组、最小、最大、步长、初值；设置面板与模拟共用同一份定义。
const OPTIONS := [
	["master_volume", "总音量", "声音", 0, 100, 1, 100],
	["camera_smoothing", "平滑移动", "相机", 0, 1, 1, 1],
	["camera_smoothing_speed", "平滑速度", "相机", 25, 200, 5, 100],
	["camera_mouse_sensitivity", "鼠标移屏灵敏度", "相机", 25, 200, 5, 100],
	["camera_wasd_sensitivity", "WASD 灵敏度", "相机", 25, 200, 5, 100],
	["scarcity_n", "覆盖需求系数", "资源", 0.01, 0.99, 0.01, 0.5],
	["scarcity_refresh_s", "派工稀缺度刷新间隔（秒）", "调度", 1, 5, 4, 1],
	["demand_horizon_s", "需求覆盖期（秒）", "资源", 1, 120, 1, 10],
	["demand_weight_5s", "5 秒流量权重", "资源", 0, 100, 1, 20],
	["demand_weight_10s", "10 秒流量权重", "资源", 0, 100, 1, 50],
	["demand_weight_30s", "30 秒流量权重", "资源", 0, 100, 1, 30],
	["coverage_band_ratio", "覆盖等级倍率", "资源", 1.1, 4.0, 0.1, 2.0],
	["distance_half_cells", "距离减半格数", "调度", 1, 120, 1, 12],
	["priority_gather", "采集权重", "调度", 0.1, 10.0, 0.1, 1.0],
	["priority_process", "加工权重", "调度", 0.1, 10.0, 0.1, 2.0],
	["priority_build", "建造权重", "调度", 0.1, 10.0, 0.1, 3.0],
	["priority_haul", "运输权重", "调度", 0.1, 10.0, 0.1, 2.5],
	["continue_bonus", "同类任务加成", "调度", 0.0, 5.0, 0.1, 0.6],
	["scarcity_bonus", "紧缺加成", "调度", 0.0, 10.0, 0.1, 3.0],
	["wait_bonus", "等待加成", "调度", 0.0, 10.0, 0.1, 1.0],
	["wait_half_s", "等待加成半程（秒）", "调度", 1, 300, 1, 30],
	["crowding_weight", "已预订人数系数", "调度", 0.0, 5.0, 0.1, 1.0],
	["gather_rate", "每秒采集件数", "工人", 1, 20, 1, 4],
	["run_path_maturity", "跑步道路成熟度", "工人", 0.0, 1.0, 0.05, 0.5],
	["run_entry_cells", "开始跑步的连续道路格数", "工人", 1, 10, 1, 2],
	["grid_radius", "建造网格半径", "网格", 2, 30, 1, 10],
	["grid_major_width", "网格粗线宽度", "网格", 1.0, 5.0, 0.25, 2.0],
	["grid_fade_power", "网格淡出指数", "网格", 0.25, 4.0, 0.25, 1.0],
]

static var _definitions := {}
static var _config := ConfigFile.new()
static var _dirty := false
static var revision := 0
static var camera_revision := 0


static func _initialize() -> void:
	if not _definitions.is_empty():
		return
	var rows := OPTIONS.duplicate()
	for resource in RESOURCES:
		rows.append(["resource_priority_" + resource, RESOURCES[resource], "资源偏好", 0.1, 10.0, 0.1, 1.0])
	for row: Array in rows:
		_definitions[row[0]] = {"key": row[0], "label": row[1], "group": row[2], "min": row[3], "max": row[4], "step": row[5], "default": row[6]}
	if FileAccess.file_exists(PATH):
		if _config.load(PATH) != OK:
			_config.clear()
		# 损坏或旧的配置可能三项均为零；恢复窗口权重的设计初值。
		if get_value("demand_weight_5s") + get_value("demand_weight_10s") + get_value("demand_weight_30s") <= 0.0:
			for key in ["demand_weight_5s", "demand_weight_10s", "demand_weight_30s"]:
				_config.set_value("game", key, _definitions[key]["default"])


static func get_definitions() -> Array:
	_initialize()
	return _definitions.values().duplicate(true)


static func get_value(key: String) -> float:
	_initialize()
	var spec: Dictionary = _definitions[key]
	var value: Variant = _config.get_value("game", key, spec["default"])
	return _bounded(spec, float(value)) if value is float or value is int else float(spec["default"])


static func _bounded(spec: Dictionary, value: float) -> float:
	if not is_finite(value):
		return float(spec["default"])
	var minimum := float(spec["min"])
	return clampf(minimum + snappedf(value - minimum, float(spec["step"])), minimum, float(spec["max"]))


static func set_value(key: String, value: float, persist := true) -> void:
	_initialize()
	var spec: Dictionary = _definitions[key]
	var bounded := _bounded(spec, value)
	if key.begins_with("demand_weight_") and bounded == 0.0:
		var total := get_value("demand_weight_5s") + get_value("demand_weight_10s") + get_value("demand_weight_30s")
		if total <= get_value(key):
			return
	if is_equal_approx(get_value(key), bounded):
		return
	_config.set_value("game", key, bounded)
	if key == "master_volume":
		apply_master_volume()
	elif key.begins_with("camera_"):
		camera_revision += 1
	else:
		# 仅模拟参数需要通知派工和网格重算。
		revision += 1
	_dirty = true
	if persist:
		flush_changes()


## Master 控制所有游戏声音，音乐盒仍单独控制播放器增益。
static func apply_master_volume() -> void:
	var volume := get_value("master_volume") / 100.0
	var master := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_linear(master, volume)
	AudioServer.set_bus_mute(master, volume == 0.0)


static func flush_changes() -> void:
	if _dirty:
		_dirty = _config.save(PATH) != OK
		if _dirty:
			push_warning("无法保存游戏选项，当前设置仅在本次运行中生效。")


static func reset_defaults() -> void:
	_initialize()
	_config.clear()
	apply_master_volume()
	_dirty = true
	flush_changes()
	revision += 1
	camera_revision += 1
