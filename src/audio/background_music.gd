extends AudioStreamPlayer

signal music_state_changed

const PLAYLIST: Array[String] = [
	"res://assets/audio/bgm/early-light-at-the-forge.mp3",
	"res://assets/audio/bgm/morning-in-the-green.mp3",
	"res://assets/audio/bgm/morning-at-the-workbench.mp3",
	"res://assets/audio/bgm/slow-work-by-the-window.mp3",
]
const COLLECTION := "res://assets/audio/bgm/collected/"
const SLOTS := ["H01", "B01", "B02", "B03", "B04", "BGM"]

# 场景切换只交接一次播放状态，不保留旧场景或播放器引用。
static var _handoff: Dictionary = {}
var _current_index: int = -1
var _tracks: Array[String] = []
var _titles: Dictionary[String, String] = {}
var _home_track := ""


func _ready() -> void:
	# 首页动态创建音乐节点，主场景已有独立的 UiSoundEffects。两者都随页面释放。
	var page := get_parent().scene_file_path
	if page == "res://src/ui/title_screen.tscn":
		var effects := UiSoundEffects.new()
		effects.name = "UiSoundEffects"
		get_parent().add_child(effects)
	# 设置弹窗暂停世界时，音乐仍由播放器自己的暂停键控制。
	process_mode = Node.PROCESS_MODE_ALWAYS
	finished.connect(_on_finished)
	_read_collection(page in ["res://src/ui/title_screen.tscn", "res://src/ui/loading_screen.tscn"])
	_tracks.append_array(PLAYLIST)
	if not consume_handoff():
		_play_first(stream_paused)


## 只读本地索引，文件名必须由内容 ID 推导。逆序取最后一次分配，BGM 可追加多首。
func _read_collection(front_page: bool) -> void:
	var library := COLLECTION + "library.json"
	if not FileAccess.file_exists(library):
		return
	var directory := DirAccess.open("res://assets/audio/bgm")
	if directory.is_link("collected") or directory.is_link("collected/library.json"):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(library)) != OK or not json.data is Dictionary:
		return
	var rows: Variant = json.data.get("tracks")
	if not rows is Array:
		return
	var id_pattern := RegEx.create_from_string("^[0-9a-f]{64}\\z")
	var assigned := {}
	for i in range(rows.size() - 1, -1, -1):
		var row: Variant = rows[i]
		if not row is Dictionary or not row.get("id") is String or not row.get("title") is String:
			continue
		var id: String = row.id
		var title: String = row.title.strip_edges()
		if title.is_empty() or id_pattern.search(id) == null or not row.get("file") is String or row.file != id + ".mp3":
			continue
		var slot: Variant = row.get("slot")
		var path := COLLECTION + id + ".mp3"
		if not slot is String or slot not in SLOTS or assigned.has(slot) or _titles.has(path):
			continue
		if directory.is_link("collected/" + row.file) or not (FileAccess.file_exists(path) or ResourceLoader.exists(path)):
			continue
		_titles[path] = title
		if slot != "BGM":
			assigned[slot] = true
		if slot == "H01":
			if front_page:
				_home_track = path
		else:
			_tracks.append(path)
	if not _home_track.is_empty():
		_tracks.push_front(_home_track)


func capture_handoff() -> void:
	if not has_stream_playback():
		return
	_handoff = {
		"path": _tracks[_current_index],
		"position": get_playback_position(),
		"volume_db": volume_db,
		"paused": stream_paused,
	}
	stop()


## 在首曲随机选择前恢复，清空交接数据后再发出状态变化信号。
func consume_handoff() -> bool:
	if _handoff.is_empty():
		return false
	var state := _handoff
	_handoff = {}
	volume_db = state["volume_db"]
	# 首页和小镇的列表不同。按路径接续同曲，进镇换掉首页专曲时不继承其秒数。
	if not _home_track.is_empty() and state.path != _home_track:
		# 上一页已跳过损坏的专曲，加载页沿用当时正常播放的曲目。
		_tracks.erase(_home_track)
	var index := _tracks.find(state.path)
	if index < 0:
		_play_first(state.paused)
	else:
		_play_track(index, state.position, state.paused)
	return true


## Snapshot for the music box. Playlist indices are zero-based.
func get_music_state() -> Dictionary:
	var title := ""
	if _current_index >= 0:
		var path := _tracks[_current_index]
		title = _titles[path] if _titles.has(path) else path.get_file().get_basename().replace("-", " ").capitalize()
	return {
		"title": title,
		"index": _current_index,
		"count": _tracks.size(),
		"paused": stream_paused,
		"volume": clampf(volume_linear, 0.0, 1.0),
		"duration": stream.get_length() if stream != null else 0.0,
	}


func toggle_playback() -> void:
	# Pausing the active stream preserves its position for resume.
	stream_paused = not stream_paused
	music_state_changed.emit()


func next_track() -> void:
	_play_track(wrapi(_current_index + 1, 0, _tracks.size()))


func previous_track() -> void:
	_play_track(wrapi(_current_index - 1, 0, _tracks.size()), 0.0, stream_paused, -1)


func set_music_volume(value: float) -> void:
	var previous_volume_db := volume_db
	# The node's gain affects BGM only, including when sound effects share its bus.
	volume_linear = clampf(value, 0.0, 1.0)
	if volume_db != previous_volume_db:
		music_state_changed.emit()


func _on_finished() -> void:
	_play_random_track()


func _play_first(paused: bool) -> void:
	if _tracks.size() > PLAYLIST.size():
		_play_track(0, 0.0, paused)
	else:
		_play_random_track(paused)


func _play_random_track(paused := stream_paused) -> void:
	if _tracks.is_empty():
		return
	if _tracks.size() == 1 and _current_index == 0:
		# 首页专曲播完时复用当前流，避免再从磁盘读取整首 MP3。
		play()
		stream_paused = paused
		music_state_changed.emit()
		return
	var next_index := randi() % _tracks.size()
	if _tracks.size() > 1 and next_index == _current_index:
		next_index = (next_index + 1) % _tracks.size()
	_play_track(next_index, 0.0, paused)


func _load_track(path: String) -> AudioStreamMP3:
	if ResourceLoader.exists(path):
		return load(path) as AudioStreamMP3
	if not _titles.has(path):
		return null
	# 刚收集的文件还没有导入缓存。过滤明显截断或不含 ID3 / MPEG 帧头的文件。
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 4:
		return null
	var header := file.get_buffer(3)
	if header != "ID3".to_ascii_buffer() and not (header[0] == 0xff and (header[1] & 0xe0) == 0xe0):
		return null
	return AudioStreamMP3.load_from_file(path)


func _play_track(index: int, position := 0.0, was_paused := stream_paused, step := 1) -> void:
	while not _tracks.is_empty():
		var path := _tracks[index]
		var audio_stream := _load_track(path)
		if audio_stream == null or audio_stream.get_length() <= 0.0:
			_tracks.remove_at(index)
			if _tracks.is_empty():
				_current_index = -1
				return
			index = wrapi(index - 1 if step < 0 else index, 0, _tracks.size())
			position = 0.0
			continue
		# 只有确认专曲可播放后才收起其他候选，失效的首页文件不会让播放器停住。
		if path == _home_track:
			_tracks.resize(1)
		audio_stream.loop = false
		stream = audio_stream
		play(position)
		stream_paused = was_paused
		_current_index = index
		music_state_changed.emit()
		return

