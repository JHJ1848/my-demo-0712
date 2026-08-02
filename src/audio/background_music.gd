extends AudioStreamPlayer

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


func _on_finished() -> void:
	_play_random_track()


func _play_random_track() -> void:
	if PLAYLIST.is_empty():
		return
	var next_index := randi() % PLAYLIST.size()
	if PLAYLIST.size() > 1 and next_index == _current_index:
		next_index = (next_index + 1) % PLAYLIST.size()
	_current_index = next_index

	var track_path := PLAYLIST[_current_index]
	if ResourceLoader.exists(track_path):
		var audio_stream: AudioStream = load(track_path)
		if audio_stream is AudioStreamMP3:
			(audio_stream as AudioStreamMP3).loop = false
		stream = audio_stream
		play()

