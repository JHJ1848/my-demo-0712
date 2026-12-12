class_name UiSoundEffects
extends Node

const CLICK := preload("res://assets/audio/sfx/ui/interface/button.ogg")
const OPEN := preload("res://assets/audio/sfx/ui/interface/panel-open.ogg")
const CLOSE := preload("res://assets/audio/sfx/ui/interface/panel-close.ogg")

var _click := AudioStreamPlayer.new()
var _panel := AudioStreamPlayer.new()
var _drawer_open := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_click.name = "ButtonDown"
	_click.stream = CLICK
	_click.volume_db = -15.0
	add_child(_click)
	_panel.name = "PanelTransition"
	_panel.volume_db = -15.0
	add_child(_panel)
	get_parent().ready.connect(_bind_scene, CONNECT_ONE_SHOT)


## 在页面建好后接入，避免将初始隐藏和布局初始化当作用户收起。
func _bind_scene() -> void:
	var page := get_parent()
	for button in page.find_children("*", "BaseButton", true, false):
		_bind_button(button)
	get_tree().node_added.connect(_bind_button)
	for window in page.find_children("*", "Window", true, false):
		window.visibility_changed.connect(_on_panel_visibility.bind(window))
	# 设置内页会暂时隐藏菜单，只有遮罩才代表整个设置弹窗的开关。
	for panel_name in ["SettingsBackdrop", "WorkerRecruitmentDialog", "BottomPanel"]:
		var panel := page.find_child(panel_name, true, false)
		if panel:
			panel.visibility_changed.connect(_on_panel_visibility.bind(panel))
	var drawer := page.find_child("InspectionPanel", true, false)
	if drawer:
		_drawer_open = drawer.is_expanded()
		drawer.item_rect_changed.connect(_on_drawer_moved.bind(drawer), CONNECT_DEFERRED)


## 动态卡片和存档位也走按下事件。重排时同一按钮不重复绑定。
func _bind_button(node: Node) -> void:
	if node is BaseButton and get_parent().is_ancestor_of(node) and not node.button_down.is_connected(_click.play):
		node.button_down.connect(_click.play)


func _on_panel_visibility(panel: Node) -> void:
	if panel.is_inside_tree():
		_play_panel(panel.visible)


func _on_drawer_moved(drawer: Control) -> void:
	if _drawer_open != drawer.is_expanded():
		_drawer_open = drawer.is_expanded()
		_play_panel(_drawer_open)


func _play_panel(opened: bool) -> void:
	_panel.stream = OPEN if opened else CLOSE
	_panel.play()


## Semantic UI SFX entry point. Keep world-selection audio separate from BGM.
func play_entity_selection() -> void:
	$EntitySelection.play()


func play_worker_selection() -> void:
	$WorkerSelection.play()


func play_entity_drag_start() -> void:
	$EntityDragStart.play()


func play_entity_drag_accepted() -> void:
	$EntityDragAccepted.play()


func play_building_placed() -> void:
	$BuildingCommit.play()


func play_construction_complete() -> void:
	$BuildingCommit.play()


func play_entity_action_rejected() -> void:
	if has_node("EntitySelection"):
		$EntitySelection.play()
