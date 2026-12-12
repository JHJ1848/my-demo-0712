class_name BuildingSounds
extends Node2D

## 建筑工作音效管理器：
## 1. 维护独立音频总线 "Buildings"，与背景音乐和 UI 点击音效解耦；
## 2. 使用空间 AudioStreamPlayer2D 池在相机视野附近克制播报运行中建筑的环境工作音；
## 3. 独立播放器供详情主动试听，优先于环境工作音。

const BUS := &"Buildings"
const SFX_DIR := "res://assets/audio/sfx/buildings"
const AMBIENT_POOL_SIZE := 1
const AMBIENT_MAX_DISTANCE := 760.0
const AMBIENT_VOLUME_DB := -22.0
const PREVIEW_VOLUME_DB := -10.0

## 与 Economy.BUILDING_CATALOG 下标 0..17 严格一一对应的音频文件名与中文展示名称。
const BUILDING_SOUND_DEFS: Array[Dictionary] = [
	{"id": "residence", "label": "居民生活低语"},
	{"id": "farm", "label": "田间风吹与农作声"},
	{"id": "kitchen", "label": "灶火炊烟与炖煮声"},
	{"id": "blacksmith", "label": "打铁锻锤声"},
	{"id": "ironworks", "label": "鼓风炼铁炉声"},
	{"id": "warehouse", "label": "货箱搬运与库门声"},
	{"id": "retail_shop", "label": "柜台叫卖与钱币声"},
	{"id": "water_tower", "label": "蓄水泵抽水与水流声"},
	{"id": "chemical_plant", "label": "蒸馏冒泡与气压声"},
	{"id": "copper_smelter", "label": "熔铜炉火与浇铸声"},
	{"id": "underground_mine", "label": "矿镐凿石与矿车声"},
	{"id": "tool_shop", "label": "木工刨削与磨具声"},
	{"id": "task_square", "label": "广场钟鸣与集散人声"},
	{"id": "sawmill", "label": "圆锯锯木声"},
	{"id": "foundry", "label": "高炉炼钢与铁水声"},
	{"id": "market", "label": "集市喧闹与叫卖声"},
	{"id": "workshop", "label": "手工敲打与机织声"},
	{"id": "ranch", "label": "牧场牲畜与草料声"},
]

var _streams: Array[AudioStream] = []
var _streams_by_id: Dictionary = {}
var _ambient_pool: Array[AudioStreamPlayer2D] = []
var _preview_player: AudioStreamPlayer
var _variation := RandomNumberGenerator.new()


func _init() -> void:
	_variation.randomize()
	_load_streams()


func _ready() -> void:
	if AudioServer.get_bus_index(BUS) == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
	_load_streams()
	_build_players()


func _exit_tree() -> void:
	stop_preview()
	for player in _ambient_pool:
		if is_instance_valid(player) and player.playing:
			player.stop()


## 按建筑目录索引加载全部 18 个 WAV 音频流（幂等，只加载一次）。
func _load_streams() -> void:
	if _streams.size() == BUILDING_SOUND_DEFS.size():
		return
	_streams.clear()
	_streams_by_id.clear()
	for entry in BUILDING_SOUND_DEFS:
		var building_id: String = entry["id"]
		var path := "%s/%s.wav" % [SFX_DIR, building_id]
		var stream := load(path) as AudioStream
		_streams.append(stream)
		if stream != null:
			_streams_by_id[building_id] = stream


func _build_players() -> void:
	if _ambient_pool.is_empty():
		for i in AMBIENT_POOL_SIZE:
			var player := AudioStreamPlayer2D.new()
			player.name = "AmbientPlayer_%d" % i
			player.bus = BUS
			player.max_distance = AMBIENT_MAX_DISTANCE
			player.attenuation = 1.4
			add_child(player)
			_ambient_pool.append(player)
	if _preview_player == null:
		_preview_player = AudioStreamPlayer.new()
		_preview_player.name = "PreviewPlayer"
		_preview_player.bus = BUS
		add_child(_preview_player)


## 静态查询建筑音效中文名，便于无节点上下文时拼装快照。
static func get_label_for_index(definition_index: int) -> String:
	if definition_index < 0 or definition_index >= BUILDING_SOUND_DEFS.size():
		return ""
	return str(BUILDING_SOUND_DEFS[definition_index]["label"])


## 返回指定建筑目录索引对应的精准中文音效名。
func get_sound_label(definition_index: int) -> String:
	return get_label_for_index(definition_index)


## 返回已加载的音频流（用于业务播放与自动化校验）。
func get_sound_stream(definition_index: int) -> AudioStream:
	if definition_index < 0 or definition_index >= _streams.size():
		return null
	return _streams[definition_index]


## 按建筑 ID 字符串查找对应音频流。
func get_sound_stream_by_id(building_id: String) -> AudioStream:
	return _streams_by_id.get(building_id, null) as AudioStream


## 在世界坐标克制播报运行建筑的空间环境工作音；超出相机监听范围或声道池占满时静默跳过。
func play_building_ambient(definition_index: int, world_pos: Vector2) -> bool:
	var clip := get_sound_stream(definition_index)
	if clip == null or _ambient_pool.is_empty() or _preview_player.playing:
		return false
	var viewport := get_viewport()
	var camera := viewport.get_camera_2d() if viewport != null else null
	if camera == null:
		return false
	var max_dist := _ambient_pool[0].max_distance
	if world_pos.distance_squared_to(camera.get_screen_center_position()) >= max_dist * max_dist:
		return false
	for player in _ambient_pool:
		if not player.playing:
			player.global_position = world_pos
			player.stream = clip
			player.volume_db = AMBIENT_VOLUME_DB
			player.pitch_scale = _variation.randf_range(0.95, 1.05)
			player.play()
			return true
	return false


## 主动试听时让环境声让位，保证只有一个工作片段在播放。
func preview_building_sound(definition_index: int) -> bool:
	var clip := get_sound_stream(definition_index)
	if clip == null or not is_instance_valid(_preview_player):
		return false
	stop_preview()
	for player in _ambient_pool:
		player.stop()
	_preview_player.stream = clip
	_preview_player.volume_db = PREVIEW_VOLUME_DB
	_preview_player.pitch_scale = 1.0
	_preview_player.play()
	return true


## 停止当前正在播放的选中试听音效。
func stop_preview() -> void:
	if is_instance_valid(_preview_player) and _preview_player.playing:
		_preview_player.stop()
