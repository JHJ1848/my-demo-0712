class_name LoadingScreen
extends Control

## 开拓者小镇加载转场页：优先静音播放开场视频，超过视频时长后经高斯模糊交叉溶解至同构图静态图并呼吸承接。
const RegistryClass = preload("res://src/world/world_element_registry.gd")
const TownUiTheme = preload("res://src/ui/ui_theme.gd")
const BackgroundMusicScript = preload("res://src/audio/background_music.gd")
const TitleGallery = preload("res://src/ui/title_gallery.gd")
const MousePointerManagerClass = preload("res://src/ui/mouse_pointer_manager.gd")
const BLUR_SHADER_PATH := "res://src/ui/shaders/loading_blur_dissolve.gdshader"
const LOADING_SCENE_PATH := "res://src/ui/loading_screen.tscn"
const TARGET_MAIN_SCENE := "res://src/main.tscn"

const VIDEO_MAX_SECONDS := 7.8
const BLUR_TRANSITION_SECONDS := 0.85
const MIN_DISPLAY_SECONDS := 3.0
const SKIP_UNLOCK_SECONDS := 0.5
const BLUR_PEAK_RADIUS := 5.0
const STILL_BREATHE_SCALE_MAX := 1.012
const STILL_BREATHE_PERIOD := 18.0
const EXIT_FADE_SECONDS := 0.35
const SEAL_PATH := "res://assets/ui/processed/town-seal.png"
const MEDIA_SIZE := Vector2(1920, 1080)
const SEAL_CENTER := Vector2(1740, 900)
const SEAL_DIAMETER := 136.0
const SEAL_MARGIN := 16.0
const STAR_RADIUS := 60.0 # 含原片亮尖、稳像偏移和溶解模糊的留量。

const PHASE_VIDEO := "video"
const PHASE_BLUR_CROSSFADE := "blur_crossfade"
const PHASE_STILL := "still"
const PHASE_FINISHING := "finishing"

# 双套加载主题池：优先随机有视频的主题，后续补入男矿工 ogv 即自动启用双套随机。
const LOADING_THEMES: Array[Dictionary] = [
	{
		"id": "carpenter",
		"video": "res://assets/video/loading-carpenter.ogv",
		"still": "res://assets/ui/processed/loading-carpenter-still.png",
		"caption": "木作工坊正在备料与校准锯台",
	},
	{
		"id": "miner",
		"video": "res://assets/video/loading-miner.ogv",
		"still": "res://assets/ui/processed/loading-miner-still.png",
		"caption": "矿脉勘探队正在点亮坑道矿灯",
	},
]

const STAGE_TIPS: Array[String] = [
	"正在勘测矿脉与林地资源...",
	"正在整理小镇工坊与货仓账本...",
	"正在铺设主广场道路与调度路线...",
	"正在唤醒驻镇工人与运输队...",
]

static var _pending_request: Dictionary = {}
static var startup_error := ""

@export var auto_load_target := true

var _target_scene_path := TARGET_MAIN_SCENE
var _pending_town_name := ""
var _save_path := ""
var _manual_snapshot: RegistryClass
var _continue_game := false
var _load_failed := false
var _theme: Dictionary = {}
var _has_video := false
var _phase := PHASE_STILL
var _elapsed := 0.0
var _ready_elapsed := 0.0
var _phase_elapsed := 0.0
var _video_blur := 0.0
var _video_alpha := 0.0
var _still_blur := 0.0
var _still_alpha := 1.0
var _video_finished := false
var _load_requested := false
var _target_ready := false
var _loaded_packed_scene: PackedScene
var _raw_progress := 0.0
var _display_progress := 0.0
var _skip_hint_visible := false
var _transition_committed := false
var _shimmer_phase := 0.0

var _media_stage: Control
var _video_holder: Control
var _video_player: VideoStreamPlayer
var _video_material: ShaderMaterial
var _seal: TextureRect
var _still_rect: TextureRect
var _still_material: ShaderMaterial
var _stage_tip_label: Label
var _percent_label: Label
var _progress_tray: PanelContainer
var _progress_bar_canvas: Control
var _skip_hint_label: Label
var _fade_curtain: ColorRect
var _bgm: BackgroundMusicScript


## 静态启动入口：登记目标场景及附带参数（如新建小镇名）后切入加载页。
static func launch_to_scene(tree: SceneTree, target_path: String, options: Dictionary = {}) -> Error:
	_pending_request = {
		"target_path": target_path,
		"options": options.duplicate(true),
	}
	var result := tree.change_scene_to_file(LOADING_SCENE_PATH)
	if result != OK:
		_pending_request = {}
	return result


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	MousePointerManagerClass.setup_custom_cursors()
	_build_ui()
	_attach_bgm()
	_media_stage.resized.connect(_layout_media_cover)

	var request := _pending_request
	_pending_request = {}
	if not request.is_empty():
		configure_request(str(request.get("target_path", TARGET_MAIN_SCENE)), request.get("options", {}))
	else:
		configure_request(TARGET_MAIN_SCENE, {})


## 配置加载目标与转场主题；支持无头脚本通过 options 覆盖自动加载与视频态。
func configure_request(target_path: String, options: Dictionary = {}) -> void:
	_target_scene_path = target_path if not target_path.is_empty() else TARGET_MAIN_SCENE
	_pending_town_name = str(options.get("pending_town_name", "")).strip_edges()
	_save_path = str(options.get("save_path", ""))
	_manual_snapshot = options.get("manual_snapshot")
	_continue_game = options.get("continue_game", false)
	_load_failed = false
	if options.has("auto_load_target"):
		auto_load_target = bool(options["auto_load_target"])

	_elapsed = 0.0
	_ready_elapsed = 0.0
	_phase_elapsed = 0.0
	_video_finished = false
	_load_requested = false
	_target_ready = false
	_loaded_packed_scene = null
	_raw_progress = 0.0
	_display_progress = 0.0
	_skip_hint_visible = false
	_transition_committed = false
	if _fade_curtain:
		_fade_curtain.color.a = 0.0

	_theme = _select_loading_theme(str(options.get("theme_id", "")))
	_apply_theme_media(bool(options.get("simulate_video", false)))
	_layout_media_cover()
	if auto_load_target:
		_start_threaded_load()
	_refresh_progress_ui()


func _process(delta: float) -> void:
	advance_transition(delta)


## 核心状态机推进函数：供每帧 _process 与无头自动化脚本统一驱动。
func advance_transition(delta: float) -> void:
	if delta < 0.0 or _load_failed or _transition_committed:
		return
	_elapsed += delta
	_phase_elapsed += delta
	_shimmer_phase = fmod(_shimmer_phase + delta * 0.55, 1.0)

	# 跳过计时从确认加载完成后开始，不能把读盘时间算进去。
	if _target_ready:
		_ready_elapsed += delta
	elif auto_load_target:
		_poll_threaded_load()
		if _load_failed:
			return

	match _phase:
		PHASE_VIDEO:
			if _video_finished or _phase_elapsed >= VIDEO_MAX_SECONDS:
				_enter_blur_crossfade()
		PHASE_BLUR_CROSSFADE:
			var t := clampf(_phase_elapsed / BLUR_TRANSITION_SECONDS, 0.0, 1.0)
			var weight := smoothstep(0.0, 1.0, t)
			_video_blur = lerpf(0.0, BLUR_PEAK_RADIUS, weight)
			_video_alpha = lerpf(1.0, 0.0, weight)
			_still_blur = lerpf(BLUR_PEAK_RADIUS, 0.0, weight)
			_still_alpha = lerpf(0.0, 1.0, weight)
			_apply_shader_uniforms()
			if t >= 1.0:
				_enter_still_phase()
		PHASE_STILL:
			_update_still_breathing()
		PHASE_FINISHING:
			var fade_t := clampf(_phase_elapsed / EXIT_FADE_SECONDS, 0.0, 1.0)
			if _fade_curtain:
				_fade_curtain.color.a = fade_t * 0.28
			if fade_t >= 1.0 and not _transition_committed:
				_commit_scene_transition()
				return

	_update_progress_smoothing(delta)
	_skip_hint_visible = _target_ready and _ready_elapsed >= SKIP_UNLOCK_SECONDS and _phase != PHASE_FINISHING
	if _target_ready and _elapsed >= MIN_DISPLAY_SECONDS and _phase != PHASE_FINISHING:
		_begin_finish()
	_refresh_progress_ui()


func _input(event: InputEvent) -> void:
	MousePointerManagerClass.handle_mouse_button_event(event)
	if not _load_failed and (not _skip_hint_visible or _phase == PHASE_FINISHING):
		return
	var triggered := false
	if event is InputEventKey:
		var key_event := event as InputEventKey
		triggered = key_event.pressed and not key_event.echo
	elif event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		triggered = mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT
	if triggered:
		get_viewport().set_input_as_handled()
		if _load_failed:
			_bgm.capture_handoff()
			get_tree().change_scene_to_file("res://src/ui/title_screen.tscn")
		else:
			_begin_finish()


## 无头烟测与调试只读状态快照。
func get_loading_state() -> Dictionary:
	return {
		"phase": _phase,
		"theme_id": str(_theme.get("id", "")),
		"has_video": _has_video,
		"video_blur": _video_blur,
		"still_blur": _still_blur,
		"still_alpha": _still_alpha,
		"progress": _display_progress,
		"elapsed": _elapsed,
		"target_ready": _target_ready,
		"load_failed": _load_failed,
		"skip_hint_visible": _skip_hint_visible,
	}


func _build_ui() -> void:
	var fallback := Control.new()
	fallback.name = "FallbackBackdrop"
	fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fallback.draw.connect(func() -> void:
		_draw_fallback_backdrop(fallback)
	)
	add_child(fallback)

	_media_stage = Control.new()
	_media_stage.name = "MediaStage"
	_media_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_media_stage.clip_contents = true
	_media_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_media_stage)

	var blur_shader := load(BLUR_SHADER_PATH) as Shader
	_video_material = ShaderMaterial.new()
	_still_material = ShaderMaterial.new()
	if blur_shader != null:
		_video_material.shader = blur_shader
		_still_material.shader = blur_shader

	# 静态图放在底层并在模糊溶解阶段淡入，视频层覆盖其上并在超 8 秒前淡出。
	_still_rect = TextureRect.new()
	_still_rect.name = "StillRect"
	_still_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_still_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_still_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_still_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_still_rect.material = _still_material
	_media_stage.add_child(_still_rect)

	_video_holder = Control.new()
	_video_holder.name = "VideoCoverHolder"
	_video_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_media_stage.add_child(_video_holder)

	_video_player = VideoStreamPlayer.new()
	_video_player.name = "LoadingVideoPlayer"
	_video_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_player.expand = true
	_video_player.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# 视频本身保持静音，统一由游戏 BGM 承担音乐。
	_video_player.volume_db = -80.0
	_video_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_player.material = _video_material
	_video_player.finished.connect(_on_video_finished)
	_video_holder.add_child(_video_player)

	# 徽标在视频和静帧之上，沿用媒体裁切，但不参与视频的模糊与溶解。
	_seal = TextureRect.new()
	_seal.name = "TownSeal"
	_seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_seal.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SEAL_PATH):
		_seal.texture = load(SEAL_PATH)
	_media_stage.add_child(_seal)

	# 底部柔和暖暗角，保证进度托盘与提示文案高对比度。
	var vignette := Control.new()
	vignette.name = "BottomVignette"
	vignette.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	vignette.offset_top = -260.0
	vignette.offset_bottom = 0.0
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.draw.connect(func() -> void:
		_draw_bottom_vignette(vignette)
	)
	add_child(vignette)

	var bottom_margin := MarginContainer.new()
	bottom_margin.name = "BottomOverlay"
	bottom_margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_margin.offset_top = -176.0
	bottom_margin.offset_bottom = 0.0
	bottom_margin.add_theme_constant_override("margin_left", 72)
	bottom_margin.add_theme_constant_override("margin_right", 72)
	bottom_margin.add_theme_constant_override("margin_bottom", 34)
	bottom_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_margin)

	var center_box := CenterContainer.new()
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_margin.add_child(center_box)

	_progress_tray = PanelContainer.new()
	_progress_tray.name = "ProgressTray"
	_progress_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_tray.add_theme_stylebox_override("panel", TownUiTheme.surface("dark-wood", 24, 16, Color(1.0, 1.0, 1.0, 0.94)))
	center_box.add_child(_progress_tray)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_tray.add_child(stack)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(header)

	var cart := TownUiTheme.ornament("guild-cart", Vector2(46, 32))
	header.add_child(cart)

	_stage_tip_label = Label.new()
	_stage_tip_label.name = "StageTipLabel"
	_stage_tip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_tip_label.clip_text = true
	_stage_tip_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	TownUiTheme.apply_label(_stage_tip_label, TownUiTheme.FONT_ICON, TownUiTheme.TEXT_PRIMARY)
	header.add_child(_stage_tip_label)

	_percent_label = Label.new()
	_percent_label.name = "PercentLabel"
	_percent_label.custom_minimum_size = Vector2(68.0, 0.0)
	TownUiTheme.apply_label(_percent_label, TownUiTheme.FONT_TITLE, TownUiTheme.TEXT_TITLE, HORIZONTAL_ALIGNMENT_RIGHT)
	header.add_child(_percent_label)

	var bar_frame := PanelContainer.new()
	bar_frame.name = "ProgressBarFrame"
	bar_frame.custom_minimum_size = Vector2(0.0, 22.0)
	bar_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_frame.add_theme_stylebox_override("panel", TownUiTheme.inset_panel())
	stack.add_child(bar_frame)

	_progress_bar_canvas = Control.new()
	_progress_bar_canvas.name = "ProgressBarFill"
	_progress_bar_canvas.custom_minimum_size = Vector2(0.0, 12.0)
	_progress_bar_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress_bar_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_progress_bar_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_bar_canvas.draw.connect(_draw_progress_bar)
	bar_frame.add_child(_progress_bar_canvas)

	_skip_hint_label = Label.new()
	_skip_hint_label.name = "SkipHintLabel"
	_skip_hint_label.text = "加载就绪 · 点击或按任意键立即进入"
	TownUiTheme.apply_label(_skip_hint_label, TownUiTheme.FONT_BODY, TownUiTheme.TEXT_ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	_skip_hint_label.visible = false
	# 预留提示行。就绪或跳过只改变标签可见性，托盘、矿车和进度条不再上下跳。
	var hint_slot := Control.new()
	hint_slot.custom_minimum_size.y = _skip_hint_label.get_combined_minimum_size().y
	hint_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(hint_slot)
	hint_slot.add_child(_skip_hint_label)
	_skip_hint_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_fade_curtain = ColorRect.new()
	_fade_curtain.name = "FadeCurtain"
	_fade_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_curtain.color = Color(0.10, 0.06, 0.03, 0.0)
	_fade_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_curtain)


func _attach_bgm() -> void:
	_bgm = BackgroundMusicScript.new()
	_bgm.name = "BackgroundMusic"
	_bgm.volume_db = -16.0
	add_child(_bgm)


func _select_loading_theme(preferred_id: String) -> Dictionary:
	if not preferred_id.is_empty():
		for item in LOADING_THEMES:
			if item["id"] == preferred_id:
				return item
	var video_pool: Array[Dictionary] = []
	var still_pool: Array[Dictionary] = []
	for item in LOADING_THEMES:
		if TitleGallery.video_available(item["video"]):
			video_pool.append(item)
		if ResourceLoader.exists(str(item["still"])):
			still_pool.append(item)
	if not video_pool.is_empty():
		return video_pool[randi() % video_pool.size()]
	if not still_pool.is_empty():
		return still_pool[randi() % still_pool.size()]
	return LOADING_THEMES[0]


func _apply_theme_media(simulate_video: bool) -> void:
	var still_path := str(_theme.get("still", ""))
	if not still_path.is_empty() and ResourceLoader.exists(still_path):
		_still_rect.texture = load(still_path) as Texture2D
	else:
		_still_rect.texture = null

	_video_player.stop()
	_video_player.stream = TitleGallery.open_video(_theme["video"])
	if _video_player.stream:
		_video_player.paused = false
		_video_player.play()
	_has_video = _video_player.is_playing() or simulate_video
	_seal.visible = _has_video and _theme.id == "carpenter"
	_seal.modulate.a = 1.0
	_still_rect.scale = Vector2.ONE
	if _has_video:
		_phase = PHASE_VIDEO
		_video_blur = 0.0
		_video_alpha = 1.0
		_still_blur = BLUR_PEAK_RADIUS
		_still_alpha = 0.0
		_video_holder.visible = true
	else:
		_phase = PHASE_STILL
		_video_blur = BLUR_PEAK_RADIUS
		_video_alpha = 0.0
		_still_blur = 0.0
		_still_alpha = 1.0
		_video_holder.visible = false
	_apply_shader_uniforms()


func _enter_blur_crossfade() -> void:
	if _phase == PHASE_BLUR_CROSSFADE or _phase == PHASE_STILL:
		return
	_video_player.paused = true
	_phase = PHASE_BLUR_CROSSFADE
	_phase_elapsed = 0.0


func _enter_still_phase() -> void:
	_phase = PHASE_STILL
	_phase_elapsed = 0.0
	_video_blur = BLUR_PEAK_RADIUS
	_video_alpha = 0.0
	_still_blur = 0.0
	_still_alpha = 1.0
	if _video_player:
		_video_player.stop()
	if _video_holder:
		_video_holder.visible = false
	_apply_shader_uniforms()


func _on_video_finished() -> void:
	_video_finished = true
	if _phase == PHASE_VIDEO:
		_enter_blur_crossfade()


func _apply_shader_uniforms() -> void:
	if _video_material:
		_video_material.set_shader_parameter("blur_radius", _video_blur)
		_video_material.set_shader_parameter("fade_alpha", _video_alpha)
	if _still_material:
		_still_material.set_shader_parameter("blur_radius", _still_blur)
		# 视频在上层淡出，底图保持不透明，避免中点露出黑底。
		_still_rect.visible = _still_alpha > 0.0


func _update_still_breathing() -> void:
	if _still_rect == null:
		return
	if _seal.visible:
		_seal.modulate.a = 1.0 - smoothstep(0.0, EXIT_FADE_SECONDS, _phase_elapsed)
		_seal.visible = _phase_elapsed < EXIT_FADE_SECONDS
	var wave := 0.5 - 0.5 * cos(_phase_elapsed * TAU / STILL_BREATHE_PERIOD)
	var factor := lerpf(1.0, STILL_BREATHE_SCALE_MAX, wave)
	_still_rect.scale = Vector2(factor, factor)


## 按 16:9 比例 COVER 铺满容器，保证宽屏与窄窗均无黑边、不拉伸变形。
func _layout_media_cover() -> void:
	if _media_stage == null or _video_holder == null:
		return
	var stage_size := _media_stage.size
	if stage_size.x <= 1.0 or stage_size.y <= 1.0:
		stage_size = get_viewport_rect().size
	var scale_factor := maxf(stage_size.x / MEDIA_SIZE.x, stage_size.y / MEDIA_SIZE.y)
	var span := stage_size / scale_factor
	var origin := (span - MEDIA_SIZE) * 0.5
	var tray_width := 780.0
	if _has_video and _theme.id == "carpenter":
		# 在源片坐标里取景。能把星完整裁掉时保留人物，徽章单独靠边；
		# 否则让出足够位置，使徽章仍正对星心，避免边缘露白。
		var limit := span - Vector2.ONE * (SEAL_DIAMETER * 0.5 + SEAL_MARGIN)
		var star_start := SEAL_CENTER - Vector2.ONE * STAR_RADIUS
		if span.x <= star_start.x:
			origin.x = maxf(origin.x, span.x - star_start.x)
		else:
			origin.x = minf(origin.x, limit.x - SEAL_CENTER.x)
		if span.y <= star_start.y:
			# 超宽画面最多裁掉上方 64 像素，保留木匠头巾与面部。
			origin.y = maxf(-64.0, span.y - star_start.y)
		else:
			origin.y = minf(origin.y, limit.y - SEAL_CENTER.y)
		_seal.size = Vector2.ONE * SEAL_DIAMETER * scale_factor
		_seal.position = (origin + SEAL_CENTER).min(limit) * scale_factor - _seal.size * 0.5
		# 小视口下保持托盘居中，右端与徽章至少留 8 个逻辑像素。
		tray_width = minf(tray_width, 2.0 * (_seal.position.x - 8.0) - stage_size.x)

	_progress_tray.custom_minimum_size.x = tray_width
	# 溶解和静帧共用同一取景，不随徽章淡出重新居中。
	for layer: Control in [_video_holder, _still_rect]:
		layer.size = MEDIA_SIZE * scale_factor
		layer.position = origin * scale_factor
	_still_rect.pivot_offset = _still_rect.size * 0.5


func _start_threaded_load() -> void:
	if not ResourceLoader.exists(_target_scene_path, "PackedScene"):
		_fail_loading()
		return
	var err := ResourceLoader.load_threaded_request(_target_scene_path, "PackedScene")
	if err == OK:
		_load_requested = true
	else:
		_fail_loading()


func _poll_threaded_load() -> void:
	if not _load_requested:
		return
	var progress_arr: Array = []
	var status := ResourceLoader.load_threaded_get_status(_target_scene_path, progress_arr)
	match status:
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			if not progress_arr.is_empty():
				_raw_progress = clampf(float(progress_arr[0]), 0.0, 0.96)
		ResourceLoader.THREAD_LOAD_LOADED:
			_loaded_packed_scene = ResourceLoader.load_threaded_get(_target_scene_path) as PackedScene
			_load_requested = false
			if not _loaded_packed_scene or not _loaded_packed_scene.can_instantiate():
				_fail_loading()
				return
			_target_ready = true
			_raw_progress = 1.0
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_fail_loading()


func _fail_loading() -> void:
	_load_failed = true
	_load_requested = false
	_target_ready = false
	_skip_hint_visible = false
	_fade_curtain.color.a = 0.0
	_refresh_progress_ui()


func _update_progress_smoothing(delta: float) -> void:
	var target_pct := 1.0 if _target_ready else clampf(maxf(_raw_progress, minf(0.92, _elapsed / 6.0)), 0.0, 0.96)
	var rate := 4.5 if _target_ready else 2.2
	_display_progress = clampf(lerpf(_display_progress, target_pct, clampf(delta * rate, 0.0, 1.0)), 0.0, 1.0)
	if _target_ready and _display_progress > 0.992:
		_display_progress = 1.0


func _refresh_progress_ui() -> void:
	if _stage_tip_label == null:
		return
	if _load_failed:
		_stage_tip_label.text = "载入失败，存档未改动。点击或按任意键返回首页"
	elif _target_ready:
		_stage_tip_label.text = "准备就绪 · 即将进入开拓者小镇"
	else:
		var tip_index := int(floor(_elapsed / 2.6)) % STAGE_TIPS.size()
		var caption := str(_theme.get("caption", ""))
		_stage_tip_label.text = caption if (_elapsed < 2.2 and not caption.is_empty()) else STAGE_TIPS[tip_index]
	_percent_label.text = "%d%%" % clampi(int(round(_display_progress * 100.0)), 0, 100)
	_skip_hint_label.visible = _skip_hint_visible
	if _skip_hint_visible:
		_skip_hint_label.modulate.a = 0.70 + 0.30 * sin(_elapsed * 3.6)
	if _progress_bar_canvas:
		_progress_bar_canvas.queue_redraw()


func _begin_finish() -> void:
	if _phase == PHASE_FINISHING:
		return
	_phase = PHASE_FINISHING
	_phase_elapsed = 0.0
	_skip_hint_visible = false
	_video_player.paused = true


func _commit_scene_transition() -> void:
	if not _loaded_packed_scene:
		_fail_loading()
		return
	var next_scene := _loaded_packed_scene.instantiate()
	if not next_scene:
		_fail_loading()
		return
	if _target_scene_path == TARGET_MAIN_SCENE and not _prepare_town(next_scene):
		next_scene.free()
		_fail_loading()
		return
	if not _pending_town_name.is_empty() and "pending_town_name" in next_scene:
		next_scene.set("pending_town_name", _pending_town_name)
	_bgm.capture_handoff()
	if get_tree().change_scene_to_node(next_scene) != OK:
		next_scene.free()
		_bgm.consume_handoff()
		_fail_loading()
		return
	_transition_committed = true


## 复用正式读档的地图、建筑和账本校验。仅加载校验需要的角色图，不进入场景树或触发存档。
static func read_world(candidate: RegistryClass, path: String) -> Dictionary:
	var main_script := load("res://src/main.gd") as GDScript
	if not main_script or not main_script.can_instantiate():
		return {"ok": false}
	var reader = main_script.new()
	reader._assets["role"] = reader._load_textures(reader.CATEGORY_PATHS["role"])
	var result: Dictionary = reader._read_save_slot(candidate, path)
	reader.free()
	return result


func _prepare_town(main: Node) -> bool:
	if not "save_path" in main or not "pending_town_name" in main:
		return false
	if _save_path.is_empty():
		_save_path = main.save_path
	if _continue_game:
		if not read_world(RegistryClass.new(), _save_path)["ok"]:
			return false
		main.save_path = _save_path
		return true
	if _pending_town_name.is_empty() and not _manual_snapshot:
		main.save_path = _save_path
		return true
	# 新建和载入先用独立路径启动。场景切换、恢复或首份快照失败都不会删除原自动档。
	var staging := "%s.start-%s" % [_save_path, ResourceUID.create_id()]
	if _manual_snapshot and not _manual_snapshot.save_snapshot(staging)["ok"]:
		_clear_staging(staging)
		return false
	main.save_path = staging
	main.ready.connect(_publish_town.bind(main, _save_path), CONNECT_ONE_SHOT)
	return true


static func _publish_town(main: Node, destination: String) -> void:
	var staging: String = main.save_path
	var world := RegistryClass.new()
	if not main._automation_ready or not main._read_save_slot(world, staging)["ok"] or not world.save_snapshot(destination)["ok"]:
		startup_error = "启动小镇失败，请检查存档和磁盘空间。原自动档已保留。"
		main.tree_exited.connect(_clear_staging.bind(staging), CONNECT_ONE_SHOT)
		# 等 HUD 在本帧完成延后注册，再移出场景，避免已离树控件读取视口。
		var tree := main.get_tree()
		tree.process_frame.connect(tree.change_scene_to_file.bind("res://src/ui/title_screen.tscn"), CONNECT_ONE_SHOT)
		return
	main.save_path = destination
	_clear_staging(staging)


static func _clear_staging(staging: String) -> void:
	for suffix: String in ["", ".commit", ".tmp"]:
		var path := staging + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _draw_fallback_backdrop(canvas: Control) -> void:
	var rect := Rect2(Vector2.ZERO, canvas.size)
	canvas.draw_rect(rect, Color("1f130a"), true)
	var steps := 18
	for i in steps:
		var t := float(i) / float(steps)
		var y0 := rect.size.y * t
		var h := rect.size.y / float(steps) + 1.0
		var col := Color("2e1b0e").lerp(Color("170e08"), t)
		canvas.draw_rect(Rect2(0.0, y0, rect.size.x, h), col, true)
	canvas.draw_circle(Vector2(rect.size.x * 0.5, rect.size.y * 0.36), rect.size.x * 0.32, Color(0.92, 0.72, 0.31, 0.06))


func _draw_bottom_vignette(canvas: Control) -> void:
	var end := canvas.size
	var clear := Color(0.09, 0.05, 0.02, 0)
	var dark := Color(0.09, 0.05, 0.02, 0.72)
	canvas.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(end.x, 0), end, Vector2(0, end.y)]),
			PackedColorArray([clear, clear, dark, dark]))


func _draw_progress_bar() -> void:
	var sz := _progress_bar_canvas.size
	if sz.x <= 2.0 or sz.y <= 2.0:
		return
	var fill_w := sz.x * clampf(_display_progress, 0.0, 1.0)
	if fill_w <= 1.0:
		return
	var fill_rect := Rect2(Vector2.ZERO, Vector2(fill_w, sz.y))
	_progress_bar_canvas.draw_rect(fill_rect, Color("c78d2e"), true)
	_progress_bar_canvas.draw_rect(Rect2(0.0, 0.0, fill_w, sz.y * 0.45), Color(0.99, 0.87, 0.54, 0.45), true)
	# 锻铁暖金流光扫描条。
	var shimmer_w := minf(96.0, fill_w * 0.35)
	if shimmer_w > 4.0:
		var shimmer_x := lerpf(-shimmer_w, fill_w, _shimmer_phase)
		var clip_x0 := maxf(0.0, shimmer_x)
		var clip_x1 := minf(fill_w, shimmer_x + shimmer_w)
		if clip_x1 > clip_x0:
			_progress_bar_canvas.draw_rect(
				Rect2(clip_x0, 0.0, clip_x1 - clip_x0, sz.y),
				Color(1.0, 0.95, 0.78, 0.32),
				true
			)
	_progress_bar_canvas.draw_rect(fill_rect, TownUiTheme.BORDER_BRASS, false, 1.0)
