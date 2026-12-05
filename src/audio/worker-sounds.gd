extends Node2D

const BUS := &"Workers"
const LOW_VOICE := preload("res://assets/audio/sfx/worker/murmur-low.wav")
const HIGH_VOICE := preload("res://assets/audio/sfx/worker/murmur-high.wav")
const MATERIAL_PICKUP := preload("res://assets/audio/sfx/worker/material-pickup.wav")

var _voices: Array[AudioStreamPlayer2D] = []
var _pickups: Array[AudioStreamPlayer2D] = []
var _variation := RandomNumberGenerator.new()


func _ready() -> void:
	if AudioServer.get_bus_index(BUS) == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
	_make_players(_voices, 2, 620.0)
	_make_players(_pickups, 4, 490.0)


func _make_players(pool: Array[AudioStreamPlayer2D], count: int, radius: float) -> void:
	for i in count:
		var player := AudioStreamPlayer2D.new()
		player.bus = BUS
		player.max_distance = radius
		player.attenuation = 1.5
		add_child(player)
		pool.append(player)


func chatter(at: Vector2, female: bool) -> void:
	_play(_voices, at, HIGH_VOICE if female else LOW_VOICE, -10.0)


## 一次实提对应一次木箱声；满载时仍留出多人同时取货的混音余量。
func plaza_material_picked(at: Vector2, amount: int, capacity: int) -> void:
	if amount <= 0 or capacity <= 0:
		return
	var load_ratio := float(clampi(amount, 1, capacity) - 1) / maxi(1, capacity - 1)
	_play(_pickups, at, MATERIAL_PICKUP, lerpf(-25.0, -11.0, load_ratio))


## 仅在发声事件到达时检查距离与固定声道池；相机以外的远处工人不占声道。
func _play(pool: Array[AudioStreamPlayer2D], at: Vector2, clip: AudioStream, gain: float) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null or at.distance_squared_to(camera.get_screen_center_position()) >= pool[0].max_distance ** 2:
		return
	for player in pool:
		if not player.playing:
			player.global_position = at
			player.stream = clip
			player.volume_db = gain
			player.pitch_scale = _variation.randf_range(0.93, 1.07)
			player.play()
			return
