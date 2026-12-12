extends RefCounted

const ZOOM_SHADER := preload("res://src/ui/shaders/title_gallery.gdshader")
const FILM_SHADER := preload("res://src/ui/shaders/title_film.gdshader")
const PERIOD := 12.0
const FADE := 1.6
const PUSH := 0.018
const COUNT := 10
const VIDEO_DIR := "res://assets/video/gallery/"

var _paths := PackedStringArray()
var _current: TextureRect
var _next: TextureRect
var _index := 0
var _elapsed := 0.0
var _fade_elapsed := 0.0
var _pending := false
var _video: VideoStreamPlayer
var _cover: AspectRatioContainer


## Theora 支持直接打开新写入的 OGV，不必先启动编辑器生成缓存。
static func video_available(path: String) -> bool:
	return FileAccess.file_exists(path) or ResourceLoader.exists(path)


static func open_video(path: String) -> VideoStream:
	if ResourceLoader.exists(path):
		return load(path) as VideoStream
	if not FileAccess.file_exists(path):
		return null
	var stream := VideoStreamTheora.new()
	stream.file = path
	return stream


func _init(opening: TextureRect) -> void:
	_current = opening
	if not opening.texture:
		return
	_paths.append(opening.texture.resource_path)
	for number in range(1, COUNT + 1):
		var path := "res://assets/ui/processed/town-gallery/town-%02d.png" % number
		if ResourceLoader.exists(path, "Texture2D"):
			_paths.append(path)
	_current.material = ShaderMaterial.new()
	_current.material.shader = ZOOM_SHADER
	_current.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# 只解码当前画面。视频位于原画之上、下一张淡入层之下，菜单及暗角不动。
	_cover = AspectRatioContainer.new()
	_cover.name = "GalleryVideoCover"
	_cover.stretch_mode = AspectRatioContainer.STRETCH_COVER
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_current.add_child(_cover)
	_video = VideoStreamPlayer.new()
	_video.name = "GalleryVideo"
	_video.expand = true
	_video.loop = false
	_video.volume = 0.0
	_video.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_video.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	_video.material = ShaderMaterial.new()
	_video.material.shader = FILM_SHADER
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.add_child(_video)
	_play_current_video()
	_next = TextureRect.new()
	_next.name = "GalleryIncoming"
	_next.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_next.stretch_mode = _current.stretch_mode
	_next.texture_filter = _current.texture_filter
	_next.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_next.hide()
	_current.get_parent().add_child(_next)


func _play_current_video() -> void:
	_video.stop()
	_cover.hide()
	# 按静帧名配对，缺少中间一幅时后续视频也不会串位。
	var stem := "title" if _index == 0 else _paths[_index].get_file().get_basename()
	_video.stream = open_video(VIDEO_DIR + stem + ".ogv")
	if not _video.stream:
		return
	_video.paused = false
	_video.play()
	if _video.is_playing():
		_cover.modulate.a = 0.0
		_cover.show()


func set_paused(paused: bool) -> void:
	if _video and _video.is_playing():
		_video.paused = paused


## 首页打开弹窗时停止传入时间。预载只请求下一幅，未就绪时继续显示完整的当前画面。
func advance(delta: float) -> void:
	if _paths.is_empty():
		return
	var step := minf(delta, 0.1)
	_elapsed = minf(_elapsed + step, PERIOD)
	if _cover.visible and _cover.modulate.a < 1.0:
		# 解码首帧前保留原画，拿到实际尺寸再等比覆盖。
		var frame := _video.get_video_texture()
		if frame and frame.get_height() > 0:
			_cover.ratio = frame.get_size().aspect()
			_cover.modulate.a = smoothstep(0.0, 0.35, _elapsed)
	if _paths.size() < 2:
		return
	# 暂停时 is_playing() 仍为真。影片按实际片尾切换，静帧沿用原来的 12 秒节奏。
	var ended := _cover.visible and not _video.is_playing()
	if (_elapsed >= 2.0 or ended) and not _pending and not _next.texture:
		_preload_next()
	if not _cover.visible:
		var push := smoothstep(0.0, PERIOD, _elapsed)
		_current.material.set_shader_parameter("zoom", 1.0 + PUSH * push)
	var ready_to_fade := ended if _cover.visible else _elapsed >= PERIOD - FADE
	if not ready_to_fade or not _next.texture:
		return
	# 保留播放器的末帧，直到下一幅原画完全盖住它再换流，慢盘也不会闪黑。
	_fade_elapsed = minf(_fade_elapsed + step, FADE)
	_next.modulate.a = smoothstep(0.0, FADE, _fade_elapsed)
	_next.show()
	if _fade_elapsed >= FADE:
		_index = (_index + 1) % _paths.size()
		_current.texture = _next.texture
		_current.material.set_shader_parameter("zoom", 1.0)
		_next.hide()
		_next.texture = null
		_elapsed = 0.0
		_fade_elapsed = 0.0
		_play_current_video()


func _preload_next() -> void:
	var next_index := (_index + 1) % _paths.size()
	var path := _paths[next_index]
	var tree := _current.get_tree()
	var image: Texture2D
	if ResourceLoader.load_threaded_request(path, "Texture2D") == OK:
		# 协程需保留轮播对象直到取回请求，避免退出首页后加载器一直持有海报。
		var gallery := self
		gallery._pending = true
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
		image = ResourceLoader.load_threaded_get(path)
		gallery._pending = false
	if not is_instance_valid(_next):
		return
	if image:
		_next.texture = image
	else:
		push_warning("首页海报未能读取：" + path)
		_paths.remove_at(next_index)
		_index = _paths.find(_current.texture.resource_path)
