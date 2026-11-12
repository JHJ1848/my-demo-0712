extends AudioStreamPlayer

signal music_state_changed

const PLAYLIST: Array[String] = [
	"res://assets/audio/bgm/early-light-at-the-forge.mp3",
	"res://assets/audio/bgm/morning-in-the-green.mp3",
	"res://assets/audio/bgm/morning-at-the-workbench.mp3",
	"res://assets/audio/bgm/slow-work-by-the-window.mp3",
]

var _current_index: int = -1


func _ready() -> void:
	finished.connect(_on_finished)
	_play_random_track()


## Snapshot for the music box. Playlist indices are zero-based.
func get_music_state() -> Dictionary:
	var title := ""
	if _current_index >= 0:
		title = PLAYLIST[_current_index].get_file().get_basename().replace("-", " ").capitalize()
	return {
		"title": title,
		"index": _current_index,
		"count": PLAYLIST.size(),
		"paused": stream_paused,
		"volume": clampf(volume_linear, 0.0, 1.0),
		"duration": stream.get_length() if stream != null else 0.0,
	}


func toggle_playback() -> void:
	# Pausing the active stream preserves its position for resume.
	stream_paused = not stream_paused
	music_state_changed.emit()


func next_track() -> void:
	_play_track(wrapi(_current_index + 1, 0, PLAYLIST.size()))


func previous_track() -> void:
	_play_track(wrapi(_current_index - 1, 0, PLAYLIST.size()))


func set_music_volume(value: float) -> void:
	var previous_volume_db := volume_db
	# The node's gain affects BGM only, including when sound effects share its bus.
	volume_linear = clampf(value, 0.0, 1.0)
	if volume_db != previous_volume_db:
		music_state_changed.emit()


func _on_finished() -> void:
	_play_random_track()


func _play_random_track() -> void:
	if PLAYLIST.is_empty():
		return
	var next_index := randi() % PLAYLIST.size()
	if PLAYLIST.size() > 1 and next_index == _current_index:
		next_index = (next_index + 1) % PLAYLIST.size()
	_play_track(next_index)


func _play_track(index: int) -> void:
	var track_path := PLAYLIST[index]
	if ResourceLoader.exists(track_path):
		var audio_stream: AudioStream = load(track_path)
		if audio_stream is AudioStreamMP3:
			(audio_stream as AudioStreamMP3).loop = false
		# Setting the stream replaces its playback, so reapply the pause to the new track.
		var was_paused := stream_paused
		stream = audio_stream
		play()
		stream_paused = was_paused
		_current_index = index
		music_state_changed.emit()

