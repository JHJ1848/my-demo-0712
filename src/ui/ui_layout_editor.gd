class_name RuntimeUILayoutEditor
extends Control

## Godot 4.x runtime HUD layout editor.
##
## Drop-in replacement goals:
## - F10 toggles edit mode.
## - Drag roots and editable descendants.
## - Corner resize, keyboard nudge, label text/font editing.
## - Undo/redo, atomic JSON save, visible save/error feedback.
## - Prevent accidental reparenting and clipping-related disappearance.
##
## Optional metadata placed on a Control:
## - ui_layout_editor_id: String       Stable child ID across scene-tree changes.
## - ui_layout_editor_locked: bool     Exclude this Control from selection/editing.
## - ui_layout_drop_target: bool       Allow this Control as a reparent target.
##
## Reparenting is disabled by default. It should only be enabled for explicit
## drop targets because a new parent may clip, resize, or otherwise affect a child.

const LAYOUT_PATH := "user://ui_layout.json"
const BACKUP_PATH := "user://ui_layout.json.bak"
const TEMP_PATH := "user://ui_layout.json.tmp"

const LAYOUT_VERSION := 3
const SCALE_STEP := 0.05
const MIN_SCALE := 0.35
const MAX_SCALE := 2.0
const GRAB_STRIP := 24.0
const HANDLE_VISUAL_SIZE := 10.0
const HANDLE_HIT_SIZE := 24.0
const SNAP_DISTANCE := 8.0
const HISTORY_LIMIT := 256
const TOAST_SECONDS := 3.5
const NUDGE_SMALL := 1.0
const NUDGE_LARGE := 10.0

const EDITOR_CHILD_ID_META := &"ui_layout_editor_id"
const EDITOR_LOCKED_META := &"ui_layout_editor_locked"
const DROP_TARGET_META := &"ui_layout_drop_target"
const DROP_TARGET_GROUP := &"ui_layout_drop_target"

@export var enable_runtime_reparenting := false
@export var reject_clipping_reparent_targets := true
@export var clamp_controls_to_viewport := true
@export var clamp_children_to_clipping_ancestor := true
@export var show_editor_toolbar := true

var _roots: Dictionary = {}
var _root_order: Array[String] = []
var _defaults: Dictionary = {}
var _custom_transforms: Dictionary = {}

# 持久化索引保留隐藏子控件，保存、恢复和历史快照都需要它们。
var _children: Dictionary = {}
var _child_order: Array[String] = []
var _child_defaults: Dictionary = {}
var _child_ids_by_control: Dictionary = {}
var _original_parents: Dictionary = {}
var _container_managed_children: Dictionary = {}
var _detached_container_textures: Dictionary = {}
var _logical_child_parents: Dictionary = {}
var _detached_container_z: Dictionary = {}

var _saved_components: Dictionary = {}
var _editing := false
var _dirty := false
var _ready_complete := false

var _selected_name := ""
var _selected_child_id := ""
var _selected_ids: Array[String] = []

var _drag_offset := Vector2.ZERO
var _drag_start_position := Vector2.ZERO
var _moving := false
var _drag_was_clamped := false
var _group_drag_start_pointer := Vector2.ZERO
var _group_drag_start_positions: Dictionary = {}

var _marquee_start := Vector2.ZERO
var _marquee_rect := Rect2()
var _marquee_active := false
var _marquee_additive := false

var _resize_corner := Vector2.ZERO
var _resize_anchor := Vector2.ZERO

var _transaction_snapshot: Dictionary = {}
var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []

var _pending_reparent_target_id := ""
var _pending_reparent_start_position := Vector2.ZERO

var _snap_guide_x_enabled := false
var _snap_guide_y_enabled := false
var _snap_guide_x := 0.0
var _snap_guide_y := 0.0

var _last_io_error := ""
var _toast_expires_at := 0

var _text_editor: LineEdit
var _text_edit_child_id := ""
var _text_edit_snapshot: Dictionary = {}

var _toolbar: PanelContainer
var _toolbar_title: Label
var _toolbar_status: Label
var _save_button: Button
var _undo_button: Button
var _redo_button: Button
var _reload_button: Button
var _reset_button: Button
var _close_button: Button

var _component_tree_panel: PanelContainer
var _component_tree_toggle: Button
var _component_tree_drag_strip: Label
var _component_tree: Tree
var _component_tree_items: Dictionary = {}
var _syncing_component_tree := false
var _component_tree_dragging := false
var _component_tree_drag_offset := Vector2.ZERO
var _selection_flash_expires_at := 0

var _toast_panel: PanelContainer
var _toast_label: Label

var _modal_blocker: ColorRect
var _confirm_dialog: PanelContainer
var _confirm_title: Label
var _confirm_message: Label
var _confirm_accept_button: Button
var _confirm_cancel_button: Button
var _dialog_mode := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 1000
	z_as_relative = false
	clip_contents = false
	_sync_overlay_size()
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	_build_editor_ui()
	_build_text_editor()
	_load_saved_components_from_disk()
	_ready_complete = true
	_update_toolbar()
	queue_redraw()


## Register each independently movable HUD root after it has entered the scene tree.
## Example: editor.register_root("BottomBuildBar", $HUD/BottomBuildBar)
func register_root(component_name: String, control: Control) -> void:
	if component_name.is_empty() or not is_instance_valid(control):
		return

	if not _roots.has(component_name):
		# 居中 pivot 只改缩放原点，不允许移动控件矩形：补偿 pivot 变化引起的位移。
		var authored_rect_position := control.get_global_rect().position
		control.pivot_offset = control.size * 0.5
		control.global_position += authored_rect_position - control.get_global_rect().position
		_root_order.append(component_name)
		_defaults[component_name] = {
			"position": control.global_position,
			"scale": control.scale.x,
			"visible": control.visible,
		}

	_roots[component_name] = control
	_apply_saved_component(component_name, control)
	_clamp_control(control)
	_scan_editable_children()
	_apply_saved_children_for_component(component_name)
	_refresh_component_tree()
	call_deferred("_finish_registration_refresh")
	queue_redraw()


func unregister_root(component_name: String) -> void:
	_roots.erase(component_name)
	_root_order.erase(component_name)
	_selected_name = ""
	_selected_child_id = ""
	_selected_ids.clear()
	_scan_editable_children()
	_refresh_component_tree()
	_update_toolbar()
	queue_redraw()


func _finish_registration_refresh() -> void:
	_scan_editable_children()
	_apply_saved_children()
	_refresh_component_tree()
	_update_toolbar()
	queue_redraw()


func set_editing_mode(enabled: bool) -> void:
	if _editing == enabled:
		return

	_editing = enabled
	if _editing:
		_scan_editable_children()
		_apply_saved_children()
		_refresh_component_tree()
		_show_toast("已进入 UI 布局编辑模式", false)
	else:
		_cancel_label_text_edit()
		_hide_confirm_dialog()
		_selected_name = ""
		_selected_child_id = ""
		_selected_ids.clear()
		_sync_component_tree_selection()
		# 退出时鼠标可能仍按住，重新进入后不能继续或提交旧框选。
		_marquee_active = false
		_marquee_start = Vector2.ZERO
		_marquee_rect = Rect2()
		_marquee_additive = false
		_moving = false
		_resize_corner = Vector2.ZERO
		_transaction_snapshot = {}
		_clear_snap_guides()

	_toolbar.visible = _editing and show_editor_toolbar
	_component_tree_panel.visible = _editing
	_update_toolbar()
	queue_redraw()


func toggle_editing_mode() -> void:
	set_editing_mode(not _editing)


func is_editing_mode() -> bool:
	return _editing


func _process(_delta: float) -> void:
	if _toast_panel.visible and Time.get_ticks_msec() >= _toast_expires_at:
		_toast_panel.hide()
	if _selection_flash_expires_at > 0 and Time.get_ticks_msec() >= _selection_flash_expires_at:
		_selection_flash_expires_at = 0
		queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_F10:
			toggle_editing_mode()
			_consume_input()
			return

	if not _editing:
		return

	# Let real GUI controls receive their own events. Consuming these in _input()
	# would prevent LineEdit/Button from receiving _gui_input().
	if _text_editor.visible:
		if event is InputEventKey:
			var text_key := event as InputEventKey
			if text_key.pressed and text_key.keycode == KEY_ESCAPE:
				_cancel_label_text_edit()
				_show_toast("已取消文字修改", false)
				_consume_input()
			return
		return

	if _confirm_dialog.visible:
		if event is InputEventKey:
			var dialog_key := event as InputEventKey
			if dialog_key.pressed and dialog_key.keycode == KEY_ESCAPE:
				_on_confirm_cancel_pressed()
				_consume_input()
				return
		if event is InputEventMouse:
			var dialog_mouse := event as InputEventMouse
			if _confirm_dialog.get_global_rect().has_point(dialog_mouse.position):
				return
		_consume_input()
		return

	if event is InputEventMouse:
		var mouse_event := event as InputEventMouse
		if _pointer_over_editor_ui(mouse_event.position):
			return

	if event is InputEventKey:
		if _handle_editor_key(event as InputEventKey):
			_consume_input()
		return

	if event is InputEventMouseButton:
		if _handle_editor_mouse_button(event as InputEventMouseButton):
			_consume_input()
		return

	if event is InputEventMouseMotion:
		if _handle_editor_mouse_motion(event as InputEventMouseMotion):
			_consume_input()


func _handle_editor_key(event: InputEventKey) -> bool:
	if not event.pressed or event.echo:
		return false

	var command := event.ctrl_pressed or event.meta_pressed

	if command and event.keycode == KEY_S:
		save_layout()
		return true

	if command and event.keycode == KEY_Z:
		if event.shift_pressed:
			redo_layout()
		else:
			undo_layout()
		return true

	if command and event.keycode == KEY_Y:
		redo_layout()
		return true

	if event.keycode == KEY_ESCAPE:
		_selected_name = ""
		_selected_child_id = ""
		_selected_ids.clear()
		_sync_component_tree_selection()
		_moving = false
		_resize_corner = Vector2.ZERO
		_transaction_snapshot = {}
		_clear_snap_guides()
		_update_toolbar()
		queue_redraw()
		return true

	if event.keycode == KEY_R and not command:
		_request_reset_confirmation()
		return true

	if event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		var amount := NUDGE_LARGE if event.shift_pressed else NUDGE_SMALL
		var direction := Vector2.ZERO
		match event.keycode:
			KEY_LEFT:
				direction = Vector2.LEFT
			KEY_RIGHT:
				direction = Vector2.RIGHT
			KEY_UP:
				direction = Vector2.UP
			KEY_DOWN:
				direction = Vector2.DOWN
		_nudge_selected(direction * amount)
		return true

	if _is_font_size_key(event):
		_resize_selected_font(_font_size_direction(event))
		return true

	if _is_scale_key(event):
		_scale_selected(_scale_direction(event))
		return true

	return false


func _handle_editor_mouse_button(event: InputEventMouseButton) -> bool:
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if event.double_click:
				_select_target_at(event.position)
				var selected := _selected_control()
				if selected is Label and not _selected_child_id.is_empty():
					_begin_label_text_edit(_selected_child_id)
				return true

			var corner := _resize_corner_at(event.position)
			if corner != Vector2.ZERO:
				var resize_control := _selected_control()
				if not _can_transform_control(resize_control, true):
					return true
				_begin_transaction()
				_begin_resize(resize_control, corner)
				return true

			var target_id := _selection_id_at(event.position)
			if target_id.is_empty():
				_marquee_start = event.position
				_marquee_rect = Rect2(event.position, Vector2.ZERO)
				_marquee_active = true
				_marquee_additive = event.ctrl_pressed or event.meta_pressed or event.shift_pressed
				if not _marquee_additive:
					_set_single_selection("")
				return true

			if not _selected_ids.has(target_id) or _selected_ids.size() <= 1:
				_set_single_selection(target_id)
			var controls := _movable_selected_controls()
			if controls.is_empty():
				return true
			for control in controls:
				if not _can_transform_control(control, false):
					return true
			_begin_transaction()
			_drag_offset = event.position - (controls[0] as Control).global_position
			_drag_start_position = (controls[0] as Control).global_position
			_group_drag_start_pointer = event.position
			_group_drag_start_positions.clear()
			for control in controls:
				_group_drag_start_positions[control.get_instance_id()] = control.global_position
			_drag_was_clamped = false
			_moving = true
			_update_toolbar()
			queue_redraw()
			return true

		# Mouse release.
		if _marquee_active:
			_finish_marquee_selection()
			_marquee_active = false
		if _moving:
			_finish_drag()
		_moving = false
		_group_drag_start_positions.clear()
		if _resize_corner != Vector2.ZERO:
			_resize_corner = Vector2.ZERO
			_commit_transaction()
		_clear_snap_guides()
		_update_toolbar()
		queue_redraw()
		return true

	if event.ctrl_pressed or event.meta_pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_select_target_at(event.position)
			_scale_selected(1.0)
			return true
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_select_target_at(event.position)
			_scale_selected(-1.0)
			return true

	return false


func _handle_editor_mouse_motion(event: InputEventMouseMotion) -> bool:
	if _marquee_active:
		_marquee_rect = Rect2(_marquee_start, event.position - _marquee_start).abs()
		queue_redraw()
		return true

	if _resize_corner != Vector2.ZERO:
		_resize_selected(event.position)
		return true

	if not _moving:
		return false

	var controls := _movable_selected_controls()
	if controls.is_empty():
		_moving = false
		_transaction_snapshot = {}
		return false

	var delta := event.position - _group_drag_start_pointer
	if controls.size() == 1 and not event.alt_pressed:
		var control := controls[0] as Control
		var start_position := _group_drag_start_positions.get(control.get_instance_id(), control.global_position) as Vector2
		var snapped_position := _snap_drag_position(control, start_position + delta)
		delta = snapped_position - start_position
	else:
		_clear_snap_guides()
	var clamped_delta := _clamp_group_delta(controls, delta)
	_drag_was_clamped = _drag_was_clamped or not clamped_delta.is_equal_approx(delta)
	for control in controls:
		var start_position := _group_drag_start_positions.get(control.get_instance_id(), control.global_position) as Vector2
		control.global_position = start_position + clamped_delta
	queue_redraw()
	return true


func _can_transform_control(control: Control, resizing: bool) -> bool:
	if not control:
		return false
	if _is_editor_locked(control):
		_show_toast("该控件已锁定，无法编辑", true)
		return false
	if _is_container_managed(control):
		if control is TextureRect:
			_detach_container_texture(control as TextureRect)
			return true
		var action := "缩放" if resizing else "移动"
		_show_toast("无法%s：该控件的位置或尺寸由父级 Container 管理" % action, true)
		return false
	return true


func _control_for_selection_id(selection_id: String) -> Control:
	return _children.get(selection_id) as Control if _children.has(selection_id) else _roots.get(selection_id) as Control


func _movable_selected_controls() -> Array[Control]:
	var controls: Array[Control] = []
	for selection_id in _selected_ids:
		var control := _control_for_selection_id(selection_id)
		if not control or controls.has(control):
			continue
		# Moving both an ancestor and its descendant would move the descendant twice.
		var nested := false
		for other_id in _selected_ids:
			var other := _control_for_selection_id(other_id)
			if other and other != control and other.is_ancestor_of(control):
				nested = true
				break
		if not nested:
			controls.append(control)
	return controls


func _clamp_group_delta(controls: Array[Control], desired_delta: Vector2) -> Vector2:
	var min_delta := Vector2(-INF, -INF)
	var max_delta := Vector2(INF, INF)
	for control in controls:
		var start_position: Vector2 = _group_drag_start_positions.get(control.get_instance_id(), control.global_position)
		var bounds := control.get_global_rect()
		bounds.position += start_position - control.global_position
		var allowed := _allowed_rect_for(control)
		min_delta.x = maxf(min_delta.x, allowed.position.x - bounds.position.x)
		min_delta.y = maxf(min_delta.y, allowed.position.y - bounds.position.y)
		max_delta.x = minf(max_delta.x, allowed.end.x - bounds.end.x)
		max_delta.y = minf(max_delta.y, allowed.end.y - bounds.end.y)
	if min_delta.x > max_delta.x or min_delta.y > max_delta.y:
		return Vector2.ZERO
	return Vector2(clampf(desired_delta.x, min_delta.x, max_delta.x), clampf(desired_delta.y, min_delta.y, max_delta.y))


func _finish_marquee_selection() -> void:
	if _marquee_rect.size.length_squared() < 9.0:
		if not _marquee_additive:
			_set_single_selection("")
		return
	var contained: Array[String] = []
	for component_name in _root_order:
		var root := _roots.get(component_name) as Control
		if root and root.is_visible_in_tree() and not _is_editor_locked(root) and _rect_is_fully_inside(root.get_global_rect(), _marquee_rect):
			contained.append(component_name)
	for child_id in _child_order:
		var child := _children.get(child_id) as Control
		if child and child.is_visible_in_tree() and not _is_editor_locked(child) and (not _is_container_managed(child) or child is TextureRect) and _rect_is_fully_inside(child.get_global_rect(), _marquee_rect):
			contained.append(child_id)
	if _marquee_additive:
		var combined := _selected_ids.duplicate()
		for selection_id in contained:
			if combined.has(selection_id):
				combined.erase(selection_id)
			else:
				combined.append(selection_id)
		_set_multiple_selection(combined)
	else:
		_set_multiple_selection(contained)


func _rect_is_fully_inside(inner: Rect2, outer: Rect2) -> bool:
	return outer.has_point(inner.position) and outer.has_point(Vector2(inner.end.x, inner.position.y)) and outer.has_point(Vector2(inner.position.x, inner.end.y)) and outer.has_point(inner.end)


func _finish_drag() -> void:
	var controls := _movable_selected_controls()
	if controls.is_empty():
		_transaction_snapshot = {}
		return
	var control := controls[0]

	if controls.size() == 1 and enable_runtime_reparenting and not _selected_child_id.is_empty():
		var target := _overlap_drop_target(control)
		if target:
			_pending_reparent_target_id = String(
				_child_ids_by_control.get(target.get_instance_id(), "")
			)
			_pending_reparent_start_position = _drag_start_position
			_show_reparent_confirmation(target)
			return

	_commit_transaction()
	if _drag_was_clamped:
		var clipping_ancestor := _nearest_clipping_ancestor(control)
		if clipping_ancestor:
			_show_toast("控件已限制在 %s 的可见范围内，避免被裁剪隐藏" % clipping_ancestor.name, false)
		else:
			_show_toast("控件已限制在屏幕可见范围内", false)


func _nudge_selected(delta: Vector2) -> void:
	var control := _selected_control()
	if not _can_transform_control(control, false):
		return
	var before := get_layout_snapshot()
	control.global_position = _clamped_position_for_control(
		control, control.global_position + delta
	)
	_commit_snapshot(before)
	queue_redraw()


func move_root_to(component_name: String, desired_position: Vector2) -> void:
	if not _roots.has(component_name):
		return
	var before := get_layout_snapshot()
	var control := _roots[component_name] as Control
	control.global_position = _clamped_position_for_control(control, desired_position)
	_commit_snapshot(before)
	queue_redraw()


func select_root(component_name: String) -> void:
	_set_single_selection(component_name if _roots.has(component_name) else "")


func select_scanned_child(child_id: String) -> void:
	_set_single_selection(child_id if child_id in get_scanned_child_ids() else "")


func get_selected_child_id() -> String:
	return _selected_child_id


func get_registered_names() -> Array[String]:
	return _root_order.duplicate()


func get_scanned_child_ids() -> Array[String]:
	_refresh_rebuilt_children()
	# 扫描已排除 Container。查询时再判断整条父链，显隐切换无需重建默认值。
	var visible_ids: Array[String] = []
	for child_id in _child_order:
		if _children[child_id].is_visible_in_tree():
			visible_ids.append(child_id)
	return visible_ids


func get_visible_selection_outline_ids() -> Array[String]:
	if not _editing:
		return []
	if _selected_ids.size() > 1:
		return _selected_ids.duplicate()
	if not _selected_child_id.is_empty():
		var child := _children.get(_selected_child_id) as Control
		var parent := _selected_child_parent(child)
		if child and parent and child.is_visible_in_tree() and parent.is_visible_in_tree():
			return [_outline_id_for_parent(parent), _selected_child_id]
		return []
	if not _selected_name.is_empty():
		var root := _roots.get(_selected_name) as Control
		return [_selected_name] if root and root.is_visible_in_tree() else []
	return []


func get_selected_ids() -> Array[String]:
	return _selected_ids.duplicate()


func get_component_tree_item_count() -> int:
	return _component_tree_items.size()


func select_component_tree_item_for_testing(selection_id: String) -> bool:
	var item := _component_tree_items.get(selection_id) as TreeItem
	if not item:
		return false
	item.select(0)
	_on_component_tree_item_selected()
	return _selected_ids.size() == 1 and _selected_ids[0] == selection_id


func marquee_select_for_testing(bounds: Rect2, additive := false) -> void:
	_marquee_rect = bounds.abs()
	_marquee_additive = additive
	_finish_marquee_selection()


func move_selected_group_by_for_testing(delta: Vector2) -> bool:
	var controls := _movable_selected_controls()
	if controls.size() < 2:
		return false
	var before := get_layout_snapshot()
	_group_drag_start_positions.clear()
	for control in controls:
		_group_drag_start_positions[control.get_instance_id()] = control.global_position
	var clamped_delta := _clamp_group_delta(controls, delta)
	for control in controls:
		var start_position: Vector2 = _group_drag_start_positions[control.get_instance_id()]
		control.global_position = start_position + clamped_delta
	_group_drag_start_positions.clear()
	return _commit_snapshot(before)


func get_selection_outline_presentation() -> Array[Dictionary]:
	if not _editing:
		return []
	if not _selected_child_id.is_empty():
		var child := _children.get(_selected_child_id) as Control
		var parent := _selected_child_parent(child)
		if child and parent and child.is_visible_in_tree() and parent.is_visible_in_tree():
			return [
				{"role": "parent", "id": _outline_id_for_parent(parent)},
				{"role": "child", "id": _selected_child_id},
			]
		return []
	if not _selected_name.is_empty():
		return [{"role": "root", "id": _selected_name}]
	return []


func hit_test_resize_handle(component_name: String, point: Vector2) -> Vector2:
	if not _roots.has(component_name):
		return Vector2.ZERO
	var control := _roots[component_name] as Control
	if not control.visible:
		return Vector2.ZERO
	var bounds := control.get_global_rect()
	for corner in _corners():
		if _handle_hit_rect(_corner_position(bounds, corner)).has_point(point):
			return corner
	return Vector2.ZERO


func get_resize_handle_center(component_name: String, corner: Vector2) -> Vector2:
	if not _roots.has(component_name):
		return Vector2.ZERO
	return _corner_position((_roots[component_name] as Control).get_global_rect(), corner)


func resize_root_from_corner(component_name: String, corner: Vector2, target: Vector2) -> void:
	if not _roots.has(component_name):
		return
	var control := _roots[component_name] as Control
	if not _can_transform_control(control, true):
		return
	var before := get_layout_snapshot()
	_set_single_selection(component_name)
	_begin_resize(control, corner)
	_resize_selected(target)
	_resize_corner = Vector2.ZERO
	_commit_snapshot(before)
	queue_redraw()


func _resize_corner_at(point: Vector2) -> Vector2:
	var control := _selected_control()
	if not control or (_is_container_managed(control) and not control is TextureRect):
		return Vector2.ZERO
	var bounds := control.get_global_rect()
	for corner in _corners():
		if _handle_hit_rect(_corner_position(bounds, corner)).has_point(point):
			return corner
	return Vector2.ZERO


func _begin_resize(control: Control, corner: Vector2) -> void:
	_resize_corner = corner
	_resize_anchor = _corner_position(control.get_global_rect(), -corner)
	_moving = false
	_clear_snap_guides()


func _resize_selected(target: Vector2) -> void:
	var control := _selected_control()
	if not control:
		return

	var span := target - _resize_anchor
	var parent_scale := _parent_global_scale(control)
	var base_width := maxf(absf(control.size.x * parent_scale.x), 1.0)
	var base_height := maxf(absf(control.size.y * parent_scale.y), 1.0)
	var scale_value := clampf(
		maxf(absf(span.x) / base_width, absf(span.y) / base_height), MIN_SCALE, MAX_SCALE
	)

	control.scale = Vector2.ONE * scale_value
	var opposite_corner := _corner_position(control.get_global_rect(), -_resize_corner)
	control.global_position += _resize_anchor - opposite_corner
	_clamp_control(control)
	queue_redraw()


func _scale_selected(direction: float) -> void:
	var control := _selected_control()
	if not control:
		_select_target_at(get_viewport().get_mouse_position())
		control = _selected_control()
	if not _can_transform_control(control, true):
		return

	var before := get_layout_snapshot()
	var scale_value := clampf(control.scale.x + SCALE_STEP * direction, MIN_SCALE, MAX_SCALE)
	control.scale = Vector2.ONE * scale_value
	_clamp_control(control)
	_commit_snapshot(before)
	queue_redraw()


func _resize_selected_font(direction: int) -> void:
	var control := _selected_control()
	if control is Label:
		var before := get_layout_snapshot()
		var label := control as Label
		var current_size := label.get_theme_font_size("font_size")
		label.add_theme_font_size_override("font_size", maxi(8, current_size + direction))
		_commit_snapshot(before)
		queue_redraw()


func begin_label_text_edit(child_id: String) -> bool:
	var label := _children.get(child_id) as Label
	if not label or not _editing or _is_editor_locked(label):
		return false

	_selected_child_id = child_id
	_selected_name = _component_name_from_child_id(child_id)
	_text_edit_child_id = child_id
	_text_edit_snapshot = get_layout_snapshot()

	var label_rect := label.get_global_rect()
	var editor_size := Vector2(maxf(label_rect.size.x, 220.0), maxf(label_rect.size.y, 38.0))
	var editor_position := label_rect.position
	var viewport_rect := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	editor_position.x = clampf(
		editor_position.x, viewport_rect.position.x, maxf(0.0, viewport_rect.end.x - editor_size.x)
	)
	editor_position.y = clampf(
		editor_position.y, viewport_rect.position.y, maxf(0.0, viewport_rect.end.y - editor_size.y)
	)

	_text_editor.position = editor_position
	_text_editor.size = editor_size
	_text_editor.text = label.text
	_text_editor.show()
	_text_editor.grab_focus()
	_text_editor.select_all()
	_update_toolbar()
	queue_redraw()
	return true


func is_label_text_editing() -> bool:
	return _text_editor.visible


func confirm_label_text_edit_for_testing(text: String) -> void:
	if _text_editor.visible:
		_text_editor.text = text
		_confirm_label_text_edit(text)


func _begin_label_text_edit(child_id: String) -> void:
	begin_label_text_edit(child_id)


func _confirm_label_text_edit(_submitted_text := "") -> void:
	if _text_edit_child_id.is_empty():
		return

	var child_id := _text_edit_child_id
	var snapshot := _text_edit_snapshot
	_text_edit_child_id = ""
	_text_edit_snapshot = {}

	var label := _children.get(child_id) as Label
	if label:
		label.text = _text_editor.text
		_commit_snapshot(snapshot)
		_show_toast("文字已更新，尚未保存到磁盘", false)

	_text_editor.hide()
	_update_toolbar()
	queue_redraw()


func _cancel_label_text_edit() -> void:
	_text_edit_child_id = ""
	_text_edit_snapshot = {}
	if _text_editor:
		_text_editor.hide()
	queue_redraw()


func save_layout() -> bool:
	return _save_layout_to(LAYOUT_PATH)


func save_layout_to(path: String) -> bool:
	return _save_layout_to(path)


func _save_layout_to(path: String) -> bool:
	_last_io_error = ""
	var snapshot := get_layout_snapshot()
	var json_text := JSON.stringify(snapshot, "\t", true, true)

	var temp_path := TEMP_PATH if path == LAYOUT_PATH else path + ".tmp"
	var backup_path := BACKUP_PATH if path == LAYOUT_PATH else path + ".bak"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		_last_io_error = "无法创建临时文件：%s" % error_string(FileAccess.get_open_error())
		_show_save_result(false, path)
		return false

	file.store_string(json_text)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		_last_io_error = "写入失败：%s" % error_string(write_error)
		_remove_file_if_exists(temp_path)
		_show_save_result(false, path)
		return false

	var verified: Variant = _read_layout_file(temp_path)
	if verified == null:
		_last_io_error = "临时文件校验失败：%s" % _last_io_error
		_remove_file_if_exists(temp_path)
		_show_save_result(false, path)
		return false

	var target_absolute := ProjectSettings.globalize_path(path)
	var temp_absolute := ProjectSettings.globalize_path(temp_path)
	var backup_absolute := ProjectSettings.globalize_path(backup_path)

	if FileAccess.file_exists(path):
		var backup_error := DirAccess.copy_absolute(target_absolute, backup_absolute)
		if backup_error != OK:
			# Backup failure should not destroy a valid existing layout.
			_last_io_error = "无法创建备份：%s" % error_string(backup_error)
			_remove_file_if_exists(temp_path)
			_show_save_result(false, path)
			return false

	var replace_error := DirAccess.rename_absolute(temp_absolute, target_absolute)
	if replace_error != OK:
		_last_io_error = "替换布局文件失败：%s" % error_string(replace_error)
		_remove_file_if_exists(temp_path)
		_show_save_result(false, path)
		return false

	_dirty = false
	_saved_components = (snapshot.get("components", {}) as Dictionary).duplicate(true)
	_show_save_result(true, path)
	_update_toolbar()
	return true


func load_layout() -> void:
	var before := get_layout_snapshot()
	var loaded := _load_saved_components_from_disk()
	if not loaded:
		return

	_restore_original_child_parents()
	_scan_editable_children()
	_apply_saved_roots()
	_apply_saved_children()
	if _ready_complete and not _root_order.is_empty():
		_commit_snapshot(before)
	_dirty = false
	_show_toast("已重新载入磁盘布局", false)
	_update_toolbar()
	queue_redraw()


func _load_saved_components_from_disk() -> bool:
	_last_io_error = ""
	if not FileAccess.file_exists(LAYOUT_PATH):
		_saved_components = {}
		return true

	var layout: Variant = _read_layout_file(LAYOUT_PATH)
	if layout == null and FileAccess.file_exists(BACKUP_PATH):
		var primary_error := _last_io_error
		layout = _read_layout_file(BACKUP_PATH)
		if layout != null:
			_show_toast("主布局文件损坏，已从备份恢复\n%s" % primary_error, true)

	if layout == null:
		_show_toast("布局加载失败\n%s" % _last_io_error, true)
		return false

	_saved_components = ((layout as Dictionary).get("components", {}) as Dictionary).duplicate(true)
	return true


func _read_layout_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		_last_io_error = "文件不存在：%s" % ProjectSettings.globalize_path(path)
		return null

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_last_io_error = "无法打开文件：%s" % error_string(FileAccess.get_open_error())
		return null

	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	var parse_error := json.parse(text)
	if parse_error != OK:
		_last_io_error = "JSON 第 %d 行：%s" % [json.get_error_line(), json.get_error_message()]
		return null
	if not json.data is Dictionary:
		_last_io_error = "JSON 根节点不是 Dictionary"
		return null

	var layout := json.data as Dictionary
	var version := int(layout.get("version", 0))
	if version not in [1, 2, LAYOUT_VERSION]:
		_last_io_error = "不支持的布局版本：%d" % version
		return null
	if not layout.get("components", {}) is Dictionary:
		_last_io_error = "components 字段无效"
		return null
	return layout


func delete_saved_layout() -> bool:
	var ok := true
	for path in [LAYOUT_PATH, BACKUP_PATH, TEMP_PATH]:
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			ok = ok and error == OK
	if ok:
		_show_toast("已删除保存的布局文件", false)
	else:
		_show_toast("部分布局文件删除失败", true)
	return ok


func reset_to_defaults() -> void:
	var before := get_layout_snapshot()
	_saved_components = {}
	_custom_transforms.clear()
	_restore_original_child_parents()
	_scan_editable_children()

	for component_name in _root_order:
		var control := _roots.get(component_name) as Control
		if not control or not _defaults.has(component_name):
			continue
		var defaults := _defaults[component_name] as Dictionary
		control.scale = Vector2.ONE * float(defaults.get("scale", 1.0))
		control.global_position = defaults.get("position", control.global_position)
		control.visible = bool(defaults.get("visible", true))
		_clamp_control(control)

	for child_id in _child_defaults:
		var child := _children.get(child_id) as Control
		if child:
			_apply_child_state(child, _child_defaults[child_id] as Dictionary)

	_commit_snapshot(before)
	_show_toast("已恢复默认布局，尚未保存到磁盘", false)
	_update_toolbar()
	queue_redraw()


func undo_layout() -> bool:
	if _undo_stack.is_empty():
		_show_toast("没有可撤销的操作", false)
		return false
	_push_history(_redo_stack, get_layout_snapshot())
	_apply_history_snapshot(_undo_stack.pop_back())
	_dirty = true
	_show_toast("已撤销", false)
	_update_toolbar()
	return true


func redo_layout() -> bool:
	if _redo_stack.is_empty():
		_show_toast("没有可重做的操作", false)
		return false
	_push_history(_undo_stack, get_layout_snapshot())
	_apply_history_snapshot(_redo_stack.pop_back())
	_dirty = true
	_show_toast("已重做", false)
	_update_toolbar()
	return true


func clear_history_for_testing() -> void:
	_undo_stack.clear()
	_redo_stack.clear()
	_update_toolbar()


func get_undo_count() -> int:
	return _undo_stack.size()


func get_redo_count() -> int:
	return _redo_stack.size()


func get_save_feedback_text() -> String:
	return _toast_label.text if _toast_panel.visible else ""


func get_history_feedback_text() -> String:
	return get_save_feedback_text()


func is_save_feedback_visible() -> bool:
	return _toast_panel.visible


func is_history_feedback_visible() -> bool:
	return _toast_panel.visible


func expire_save_feedback_for_testing() -> void:
	_toast_expires_at = 0


func get_layout_snapshot() -> Dictionary:
	_refresh_rebuilt_children()
	var components := {}
	for component_name in _root_order:
		var control := _roots.get(component_name) as Control
		if not control:
			continue
		var children := {}
		for child_id in _child_order:
			if _component_name_from_child_id(child_id) == component_name:
				var child := _children.get(child_id) as Control
				if child:
					children[_child_storage_key(component_name, child_id)] = _child_state(child)
		var pos := control.global_position
		if control is InspectionPanel:
			pos = control.layout_position()
		components[component_name] = {
			"position": [pos.x, pos.y],
			"scale": control.scale.x,
			"custom_transform": _differs_from_default(component_name, pos, control.scale.x),
			"visible": control.visible,
			"children": children,
		}

	var viewport_size := get_viewport().get_visible_rect().size
	return {
		"version": LAYOUT_VERSION,
		"viewport":
		{
			"width": roundi(viewport_size.x),
			"height": roundi(viewport_size.y),
		},
		"components": components,
	}


func _apply_saved_roots() -> void:
	for component_name in _root_order:
		var control := _roots.get(component_name) as Control
		if control:
			_apply_saved_component(component_name, control)
			_clamp_control(control)


func _apply_saved_component(component_name: String, control: Control) -> void:
	if not _saved_components.has(component_name):
		return
	var saved := _saved_components[component_name] as Dictionary
	var defaults := _defaults[component_name] as Dictionary
	var pos: Vector2 = defaults.position
	var factor := clampf(float(saved.get("scale", 1.0)), MIN_SCALE, MAX_SCALE)
	var saved_position := saved.get("position", []) as Array
	if saved_position.size() >= 2:
		pos = Vector2(float(saved_position[0]), float(saved_position[1]))
	# 旧布局没有标记，保留与当前默认值不同的位置和缩放。
	if saved.get("custom_transform", _differs_from_default(component_name, pos, factor)):
		_custom_transforms[component_name] = {"position": pos, "scale": factor}
	else:
		_custom_transforms.erase(component_name)
	_apply_root_transform(control, _custom_transforms.get(component_name, defaults))
	control.visible = bool(saved.get("visible", true))


func _differs_from_default(key: String, pos: Vector2, factor: float) -> bool:
	var base := _defaults[key] as Dictionary
	return pos.distance_to(base.position) > 0.5 or not is_equal_approx(factor, base.scale)


func _apply_root_transform(control: Control, state: Dictionary) -> void:
	control.scale = Vector2.ONE * float(state.scale)
	control.global_position = state.position
	_clamp_control(control)


## HUD 已按新画布完成默认排版。只重放玩家改过的根节点，缩窄时临时夹紧，不覆盖原坐标。
func adopt_resized_defaults() -> void:
	for key in _root_order:
		var control := _roots[key] as Control
		_defaults[key].position = control.global_position
		_defaults[key].scale = control.scale.x
		if _custom_transforms.has(key):
			_apply_root_transform(control, _custom_transforms[key])


func has_custom_transform(key: String) -> bool:
	return _custom_transforms.has(key)


## 切换建造页后，查询和快照都可能早于下次进入 F10。
func _refresh_rebuilt_children() -> void:
	for child in _children.values():
		if not is_instance_valid(child):
			_scan_editable_children()
			return


func _scan_editable_children() -> void:
	# 路径会被新卡片复用。只清除已释放实例的成对记录，保留仍存活控件换父级前的默认值。
	for child_id in _original_parents.keys():
		var released_child := _children.has(child_id) and not is_instance_valid(_children[child_id])
		if released_child or not is_instance_valid(_original_parents[child_id]):
			_original_parents.erase(child_id)
			_child_defaults.erase(child_id)
	_children.clear()
	_child_order.clear()
	_child_ids_by_control.clear()
	_container_managed_children.clear()

	for component_name in _root_order:
		var root := _roots.get(component_name) as Control
		if root:
			_scan_control_children(component_name, root, root)
	_register_detached_container_textures()


func _scan_control_children(component_name: String, root: Control, parent: Control) -> void:
	for node in parent.get_children():
		if not node is Control:
			continue
		var child := node as Control
		if child == self or self.is_ancestor_of(child):
			continue

		if not child is Container:
			var child_id := String(child.get_meta(EDITOR_CHILD_ID_META, ""))
			if child_id.is_empty():
				child_id = (
					"%s/%s" % [component_name, root.get_path_to(child).get_concatenated_names()]
				)
				child.set_meta(EDITOR_CHILD_ID_META, child_id)
			elif not child_id.begins_with(component_name + "/"):
				child_id = "%s/%s" % [component_name, child_id]
				child.set_meta(EDITOR_CHILD_ID_META, child_id)

			if _children.has(child_id) and _children[child_id] != child:
				var fallback_id := (
					"%s/%s" % [component_name, root.get_path_to(child).get_concatenated_names()]
				)
				push_warning("重复的 UI 编辑器 ID：%s，已改用路径：%s" % [child_id, fallback_id])
				child_id = fallback_id
				child.set_meta(EDITOR_CHILD_ID_META, child_id)

			_children[child_id] = child
			_child_ids_by_control[child.get_instance_id()] = child_id
			_child_order.append(child_id)
			_container_managed_children[child_id] = child.get_parent() is Container

			if not _child_defaults.has(child_id):
				_child_defaults[child_id] = _child_state(child)
				_original_parents[child_id] = child.get_parent()

		_scan_control_children(component_name, root, child)


func _register_detached_container_textures() -> void:
	for child_id in _detached_container_textures:
		var child := _detached_container_textures.get(child_id) as TextureRect
		if not is_instance_valid(child):
			continue
		_children[child_id] = child
		_child_ids_by_control[child.get_instance_id()] = child_id
		_child_order.append(child_id)
		_container_managed_children[child_id] = false


func _child_state(control: Control) -> Dictionary:
	var state := {
		"position": [control.position.x, control.position.y],
		"scale": control.scale.x,
		"visible": control.visible,
	}
	if control is Label:
		state["font_size"] = (control as Label).get_theme_font_size("font_size")
		state["text"] = (control as Label).text

	var child_id := String(_child_ids_by_control.get(control.get_instance_id(), ""))
	if _detached_container_textures.has(child_id):
		state["detached_from_container"] = true
	var original_parent: Variant = _original_parents.get(child_id)
	if is_instance_valid(original_parent) and control.get_parent() != original_parent:
		var parent_id := String(
			_child_ids_by_control.get(control.get_parent().get_instance_id(), "")
		)
		if not parent_id.is_empty():
			state["parent_override"] = parent_id
	return state


func _apply_saved_children() -> void:
	_apply_parent_overrides()
	for component_name in _root_order:
		_apply_saved_children_for_component(component_name)


func _apply_saved_children_for_component(component_name: String) -> void:
	if not _saved_components.has(component_name):
		return
	var component := _saved_components[component_name] as Dictionary
	var saved_children := component.get("children", {}) as Dictionary
	for child_id in _child_order:
		if _component_name_from_child_id(child_id) != component_name:
			continue
		var storage_key := _child_storage_key(component_name, child_id)
		if saved_children.has(storage_key):
			var child := _children.get(child_id) as Control
			if child:
				var state := saved_children[storage_key] as Dictionary
				if not enable_runtime_reparenting and state.has("parent_override"):
					# A legacy local position is relative to its overridden parent.
					# Keep the authored parent/default position instead of applying
					# coordinates that could move the child outside a clipped area.
					var safe_state := state.duplicate(true)
					safe_state.erase("position")
					safe_state.erase("parent_override")
					_apply_child_state(child, safe_state)
				else:
					_apply_child_state(child, state)
				_clamp_control(child)


func _apply_child_state(control: Control, state: Dictionary) -> void:
	if bool(state.get("detached_from_container", false)) and control is TextureRect:
		_detach_container_texture(control as TextureRect)
	var saved_position := state.get("position", []) as Array
	if saved_position.size() >= 2:
		control.position = Vector2(float(saved_position[0]), float(saved_position[1]))
	control.scale = Vector2.ONE * clampf(float(state.get("scale", 1.0)), MIN_SCALE, MAX_SCALE)
	control.visible = bool(state.get("visible", true))
	if control is Label and state.has("font_size"):
		(control as Label).add_theme_font_size_override(
			"font_size", maxi(8, int(state["font_size"]))
		)
	if control is Label and state.has("text"):
		(control as Label).text = String(state["text"])


func _restore_original_child_parents() -> void:
	for child_id in _detached_container_textures:
		var detached := _detached_container_textures.get(child_id) as TextureRect
		var original: Variant = _original_parents.get(child_id)
		if detached and is_instance_valid(original) and detached.get_parent() != original:
			_preserve_global_scale_reparent(detached, original)
		var original_z := _detached_container_z.get(child_id, {}) as Dictionary
		detached.z_index = int(original_z.get("z_index", detached.z_index))
		detached.z_as_relative = bool(original_z.get("z_as_relative", detached.z_as_relative))
	_detached_container_textures.clear()
	_logical_child_parents.clear()
	_detached_container_z.clear()
	for child_id in _original_parents:
		var child: Variant = _children.get(child_id)
		var original_parent: Variant = _original_parents[child_id]
		if is_instance_valid(child) and is_instance_valid(original_parent) and child.get_parent() != original_parent:
			_preserve_global_scale_reparent(child, original_parent)


func _detach_container_texture(control: TextureRect) -> void:
	var child_id := String(_child_ids_by_control.get(control.get_instance_id(), ""))
	if child_id.is_empty() or _detached_container_textures.has(child_id):
		return
	var container_parent := control.get_parent() as Container
	if not container_parent:
		return
	# Containers own direct-child layout.  Reparenting only this texture to the
	# editor overlay preserves its screen transform while freeing manual placement.
	_logical_child_parents[child_id] = container_parent
	_detached_container_textures[child_id] = control
	_detached_container_z[child_id] = {
		"z_index": control.z_index,
		"z_as_relative": control.z_as_relative,
	}
	_preserve_global_scale_reparent(control, self)
	control.z_as_relative = false
	control.z_index = 60
	_container_managed_children[child_id] = false


func _apply_parent_overrides() -> void:
	if not enable_runtime_reparenting:
		return
	for child_id in _child_order:
		var component_name := _component_name_from_child_id(child_id)
		if not _saved_components.has(component_name):
			continue
		var component := _saved_components[component_name] as Dictionary
		var saved_children := component.get("children", {}) as Dictionary
		var state := (
			saved_children.get(_child_storage_key(component_name, child_id), {}) as Dictionary
		)
		var parent_id := String(state.get("parent_override", ""))
		if parent_id.is_empty():
			continue
		var child := _children.get(child_id) as Control
		var target := _children.get(parent_id) as Control
		if _can_reparent(child, target, false):
			_preserve_global_scale_reparent(child, target)


func _component_name_from_child_id(child_id: String) -> String:
	var separator := child_id.find("/")
	return child_id.left(separator) if separator >= 0 else ""


func _child_storage_key(component_name: String, child_id: String) -> String:
	var prefix := component_name + "/"
	return child_id.trim_prefix(prefix) if child_id.begins_with(prefix) else child_id


func _begin_transaction() -> void:
	if _transaction_snapshot.is_empty():
		_transaction_snapshot = get_layout_snapshot()


func _commit_transaction() -> void:
	if _transaction_snapshot.is_empty():
		return
	var before := _transaction_snapshot
	_transaction_snapshot = {}
	_commit_snapshot(before)


func _commit_snapshot(before: Dictionary) -> bool:
	var after := get_layout_snapshot()
	if before == after:
		return false
	for key in after.components:
		var state: Dictionary = after.components[key]
		var prior: Dictionary = before.components.get(key, {})
		if prior.get("position") == state.position and prior.get("scale") == state.scale:
			continue
		if state.custom_transform:
			_custom_transforms[key] = {"position": Vector2(state.position[0], state.position[1]), "scale": state.scale}
		else:
			_custom_transforms.erase(key)
	_push_history(_undo_stack, before)
	_redo_stack.clear()
	_dirty = true
	_update_toolbar()
	return true


func _push_history(stack: Array[Dictionary], snapshot: Dictionary) -> void:
	if stack.size() >= HISTORY_LIMIT:
		stack.pop_front()
	stack.append(snapshot.duplicate(true))


func _apply_history_snapshot(snapshot: Dictionary) -> void:
	_saved_components = (snapshot.get("components", {}) as Dictionary).duplicate(true)
	_restore_original_child_parents()
	_scan_editable_children()
	_apply_saved_roots()
	_apply_saved_children()
	_selected_name = ""
	_selected_child_id = ""
	_selected_ids.clear()
	_sync_component_tree_selection()
	_moving = false
	_resize_corner = Vector2.ZERO
	_transaction_snapshot = {}
	_clear_snap_guides()
	queue_redraw()


func _set_single_selection(selection_id: String) -> void:
	_selected_ids.clear()
	if not selection_id.is_empty():
		_selected_ids.append(selection_id)
	_selected_child_id = selection_id if _children.has(selection_id) else ""
	_selected_name = (
		_component_name_from_child_id(selection_id)
		if not _selected_child_id.is_empty()
		else selection_id if _roots.has(selection_id) else ""
	)
	_sync_component_tree_selection()
	_update_toolbar()
	queue_redraw()


func _set_multiple_selection(selection_ids: Array[String]) -> void:
	_selected_ids.clear()
	for selection_id in selection_ids:
		if _roots.has(selection_id) or _children.has(selection_id):
			_selected_ids.append(selection_id)
	if _selected_ids.size() == 1:
		_set_single_selection(_selected_ids[0])
		return
	_selected_name = ""
	_selected_child_id = ""
	_sync_component_tree_selection()
	_update_toolbar()
	queue_redraw()


func _selection_id_at(point: Vector2) -> String:
	var best_child_id := ""
	var best_depth := -1
	var best_z := -1000000
	var best_area := 1.0e30
	for child_id in _child_order:
		var child := _children.get(child_id) as Control
		if not child or not child.is_visible_in_tree() or _is_editor_locked(child):
			continue
		var rect := child.get_global_rect()
		if not rect.has_point(point):
			continue
		var depth := _node_depth(child)
		var z_value := child.z_index
		var area := maxf(1.0, rect.size.x * rect.size.y)
		if depth > best_depth or (depth == best_depth and z_value > best_z) or (depth == best_depth and z_value == best_z and area < best_area):
			best_child_id = child_id
			best_depth = depth
			best_z = z_value
			best_area = area
	return best_child_id if not best_child_id.is_empty() else _root_name_at(point)


func _select_target_at(point: Vector2) -> void:
	_set_single_selection(_selection_id_at(point))


func _root_name_at(point: Vector2) -> String:
	for index in range(_root_order.size() - 1, -1, -1):
		var component_name := _root_order[index]
		var control := _roots.get(component_name) as Control
		if control and control.is_visible_in_tree() and not _is_editor_locked(control):
			if control.get_global_rect().has_point(point):
				return component_name
	return ""


func _selected_control() -> Control:
	var control: Control
	if not _selected_child_id.is_empty():
		control = _children.get(_selected_child_id) as Control
	else:
		control = _roots.get(_selected_name) as Control
	return control if is_instance_valid(control) else null


func _selected_child_parent(child: Control) -> Control:
	if not child:
		return null
	var child_id := String(_child_ids_by_control.get(child.get_instance_id(), ""))
	var logical_parent := _logical_child_parents.get(child_id) as Control
	if logical_parent and is_instance_valid(logical_parent):
		return logical_parent
	var current := child.get_parent()
	while current:
		if current is Control:
			return current as Control
		current = current.get_parent()
	return null


func _outline_id_for_parent(parent: Control) -> String:
	for component_name in _root_order:
		if _roots.get(component_name) == parent:
			return component_name
	return parent.get_path().get_concatenated_names()


func _node_depth(node: Node) -> int:
	return node.get_path().get_name_count()


func _is_editor_locked(control: Control) -> bool:
	return bool(control.get_meta(EDITOR_LOCKED_META, false))


func _is_container_managed(control: Control) -> bool:
	if control.get_parent() is Container:
		return true
	var child_id := String(_child_ids_by_control.get(control.get_instance_id(), ""))
	return bool(_container_managed_children.get(child_id, false))


func _editable_controls_except(selected: Control) -> Array[Control]:
	var controls: Array[Control] = []
	for component_name in _root_order:
		var root := _roots.get(component_name) as Control
		if _is_valid_snap_candidate(selected, root):
			controls.append(root)
	for child_id in _child_order:
		var child := _children.get(child_id) as Control
		if _is_valid_snap_candidate(selected, child):
			controls.append(child)
	return controls


func _is_valid_snap_candidate(selected: Control, candidate: Control) -> bool:
	return (
		candidate
		and candidate != selected
		and candidate.is_visible_in_tree()
		and not _is_editor_locked(candidate)
		and not candidate.is_ancestor_of(selected)
		and not selected.is_ancestor_of(candidate)
	)


func _snap_drag_position(control: Control, desired_position: Vector2) -> Vector2:
	_clear_snap_guides()
	var current_bounds := control.get_global_rect()
	var bounds := Rect2(
		current_bounds.position + desired_position - control.global_position, current_bounds.size
	)
	var best_dx := SNAP_DISTANCE + 1.0
	var best_dy := SNAP_DISTANCE + 1.0
	var chosen_dx := 0.0
	var chosen_dy := 0.0
	var chosen_x_line := 0.0
	var chosen_y_line := 0.0

	var own_x_values := [bounds.position.x, bounds.get_center().x, bounds.end.x]
	var own_y_values := [bounds.position.y, bounds.get_center().y, bounds.end.y]

	var target_rects: Array[Rect2] = []
	for candidate in _editable_controls_except(control):
		target_rects.append(candidate.get_global_rect())

	var allowed_rect := _allowed_rect_for(control)
	target_rects.append(allowed_rect)

	for target_rect in target_rects:
		var target_x_values := [
			target_rect.position.x, target_rect.get_center().x, target_rect.end.x
		]
		var target_y_values := [
			target_rect.position.y, target_rect.get_center().y, target_rect.end.y
		]

		for own_x in own_x_values:
			for target_x in target_x_values:
				var dx := float(target_x) - float(own_x)
				if absf(dx) <= SNAP_DISTANCE and absf(dx) < best_dx:
					best_dx = absf(dx)
					chosen_dx = dx
					chosen_x_line = float(target_x)

		for own_y in own_y_values:
			for target_y in target_y_values:
				var dy := float(target_y) - float(own_y)
				if absf(dy) <= SNAP_DISTANCE and absf(dy) < best_dy:
					best_dy = absf(dy)
					chosen_dy = dy
					chosen_y_line = float(target_y)

	if best_dx <= SNAP_DISTANCE:
		desired_position.x += chosen_dx
		_snap_guide_x_enabled = true
		_snap_guide_x = chosen_x_line
	if best_dy <= SNAP_DISTANCE:
		desired_position.y += chosen_dy
		_snap_guide_y_enabled = true
		_snap_guide_y = chosen_y_line
	return desired_position


func get_snapped_drag_position_for_testing(child_id: String, desired_position: Vector2) -> Vector2:
	var control := _children.get(child_id) as Control
	return _snap_drag_position(control, desired_position) if control else desired_position


func _clear_snap_guides() -> void:
	_snap_guide_x_enabled = false
	_snap_guide_y_enabled = false


func _allowed_rect_for(control: Control) -> Rect2:
	var is_registered_child := _child_ids_by_control.has(control.get_instance_id())
	if is_registered_child:
		var parent := _selected_child_parent(control)
		if parent:
			var allowed_rect := parent.get_global_rect()
			if clamp_children_to_clipping_ancestor:
				var current := control.get_parent()
				while current:
					if current is Control:
						var ancestor := current as Control
						if ancestor.clip_contents or ancestor.clip_children != CanvasItem.CLIP_CHILDREN_DISABLED:
							allowed_rect = allowed_rect.intersection(ancestor.get_global_rect())
					current = current.get_parent()
			return allowed_rect
	return Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)


func _nearest_clipping_ancestor(control: Control) -> Control:
	var current := control.get_parent()
	while current:
		if current is Control:
			var current_control := current as Control
			if (
				current_control.clip_contents
				or current_control.clip_children != CanvasItem.CLIP_CHILDREN_DISABLED
			):
				return current_control
		current = current.get_parent()
	return null


func _clamped_position_for_control(control: Control, desired_position: Vector2) -> Vector2:
	var is_registered_child := _child_ids_by_control.has(control.get_instance_id())
	if not is_registered_child and not clamp_controls_to_viewport:
		return desired_position
	var allowed_rect := _allowed_rect_for(control)
	return _clamped_position_in_rect(control, desired_position, allowed_rect, is_registered_child)


func _clamped_position_in_rect(
	control: Control, desired_position: Vector2, allowed_rect: Rect2, require_full_containment := false
) -> Vector2:
	var bounds := control.get_global_rect()
	var bounds_offset := bounds.position - control.global_position
	var result := desired_position

	if bounds.size.x <= allowed_rect.size.x:
		var min_x := allowed_rect.position.x - bounds_offset.x
		var max_x := allowed_rect.end.x - bounds.size.x - bounds_offset.x
		result.x = clampf(result.x, min_x, max_x)
	elif require_full_containment:
		result.x = allowed_rect.get_center().x - bounds.size.x * 0.5 - bounds_offset.x
	else:
		var min_large_x := allowed_rect.position.x + GRAB_STRIP - bounds.size.x - bounds_offset.x
		var max_large_x := allowed_rect.end.x - GRAB_STRIP - bounds_offset.x
		result.x = clampf(result.x, min_large_x, max_large_x)

	if bounds.size.y <= allowed_rect.size.y:
		var min_y := allowed_rect.position.y - bounds_offset.y
		var max_y := allowed_rect.end.y - bounds.size.y - bounds_offset.y
		result.y = clampf(result.y, min_y, max_y)
	elif require_full_containment:
		result.y = allowed_rect.get_center().y - bounds.size.y * 0.5 - bounds_offset.y
	else:
		var min_large_y := allowed_rect.position.y + GRAB_STRIP - bounds.size.y - bounds_offset.y
		var max_large_y := allowed_rect.end.y - GRAB_STRIP - bounds_offset.y
		result.y = clampf(result.y, min_large_y, max_large_y)

	return result


func _clamp_control(control: Control) -> bool:
	if not control:
		return false
	var before := control.global_position
	control.global_position = _clamped_position_for_control(control, before)
	return not before.is_equal_approx(control.global_position)


func _parent_global_scale(control: Control) -> Vector2:
	var parent_canvas := control.get_parent() as CanvasItem
	if not parent_canvas:
		return Vector2.ONE
	var scale_value := parent_canvas.get_global_transform().get_scale()
	return Vector2(maxf(absf(scale_value.x), 0.0001), maxf(absf(scale_value.y), 0.0001))


func _global_scale(control: Control) -> Vector2:
	var scale_value := control.get_global_transform().get_scale()
	return Vector2(maxf(absf(scale_value.x), 0.0001), maxf(absf(scale_value.y), 0.0001))


func _overlap_drop_target(control: Control) -> Control:
	var bounds := control.get_global_rect()
	var center := bounds.get_center()
	var best: Control
	var best_depth := -1
	for candidate in _editable_controls_except(control):
		if not _is_drop_target(candidate):
			continue
		if not candidate.get_global_rect().has_point(center):
			continue
		if not _can_reparent(control, candidate, true):
			continue
		var depth := _node_depth(candidate)
		if depth > best_depth:
			best = candidate
			best_depth = depth
	return best


func _is_drop_target(control: Control) -> bool:
	return bool(control.get_meta(DROP_TARGET_META, false)) or control.is_in_group(DROP_TARGET_GROUP)


func _can_reparent(child: Control, target: Control, require_explicit_target := true) -> bool:
	if not child or not target or child == target:
		return false
	if child is Container or target is Container:
		return false
	if child.is_ancestor_of(target):
		return false
	if require_explicit_target and not _is_drop_target(target):
		return false
	if reject_clipping_reparent_targets and target.clip_contents:
		return false
	return true


func _preserve_global_scale_reparent(control: Control, new_parent: Node) -> void:
	if not control or not new_parent or control.get_parent() == new_parent:
		return
	var old_global_position := control.global_position
	var old_global_scale := _global_scale(control)
	control.reparent(new_parent, true)
	var new_parent_scale := _parent_global_scale(control)
	control.scale = Vector2(
		old_global_scale.x / new_parent_scale.x, old_global_scale.y / new_parent_scale.y
	)
	control.global_position = old_global_position


func finish_drag_for_testing(child_id: String, drop_position: Vector2) -> bool:
	var control := _children.get(child_id) as Control
	if not _can_transform_control(control, false):
		return false
	_set_single_selection(child_id)
	control = _selected_control()
	if not control:
		return false
	_drag_start_position = control.global_position
	_transaction_snapshot = get_layout_snapshot()
	control.global_position = _clamped_position_for_control(
		control, _snap_drag_position(control, drop_position)
	)
	_finish_drag()
	return not _pending_reparent_target_id.is_empty()


func has_pending_reparent() -> bool:
	return not _pending_reparent_target_id.is_empty()


func confirm_pending_reparent() -> bool:
	if _pending_reparent_target_id.is_empty():
		return false
	var control := _selected_control()
	var target := _children.get(_pending_reparent_target_id) as Control
	if not _can_reparent(control, target, true):
		cancel_pending_reparent()
		_show_toast("无法调整层级：目标不是有效的显式放置区域", true)
		return false

	_preserve_global_scale_reparent(control, target)
	_clamp_control(control)
	_pending_reparent_target_id = ""
	_hide_confirm_dialog()
	_scan_editable_children()
	_commit_transaction()
	_show_toast("层级调整完成，尚未保存到磁盘", false)
	_update_toolbar()
	queue_redraw()
	return true


func cancel_pending_reparent() -> void:
	var control := _selected_control()
	if control:
		control.global_position = _pending_reparent_start_position
	_pending_reparent_target_id = ""
	_transaction_snapshot = {}
	_hide_confirm_dialog()
	_show_toast("已取消层级调整", false)
	queue_redraw()


func _show_reparent_confirmation(target: Control) -> void:
	_dialog_mode = "reparent"
	_confirm_title.text = "确认调整组件层级"
	_confirm_message.text = "将所选控件加入「%s」作为子级？\n仅显式标记为放置目标的控件可接收子级。" % target.name
	_confirm_accept_button.text = "确认调整"
	_show_confirm_dialog()


func _request_reset_confirmation() -> void:
	_dialog_mode = "reset"
	_confirm_title.text = "恢复默认布局"
	_confirm_message.text = "恢复场景中定义的初始位置、缩放、文字和父子层级？\n该操作可以撤销，且不会立即覆盖磁盘文件。"
	_confirm_accept_button.text = "恢复默认"
	_show_confirm_dialog()


func _show_confirm_dialog() -> void:
	_modal_blocker.show()
	_confirm_dialog.show()
	_confirm_accept_button.grab_focus()


func _hide_confirm_dialog() -> void:
	_dialog_mode = ""
	_modal_blocker.hide()
	_confirm_dialog.hide()


func _on_confirm_accept_pressed() -> void:
	match _dialog_mode:
		"reparent":
			confirm_pending_reparent()
		"reset":
			_hide_confirm_dialog()
			reset_to_defaults()
		_:
			_hide_confirm_dialog()


func _on_confirm_cancel_pressed() -> void:
	if _dialog_mode == "reparent":
		cancel_pending_reparent()
	else:
		_hide_confirm_dialog()


func _draw() -> void:
	if not _editing:
		return
	_draw_snap_guides()
	_draw_marquee()
	_draw_selected_outline()


func _draw_snap_guides() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var guide_color := Color(0.2, 0.85, 1.0, 0.85)
	if _snap_guide_x_enabled:
		draw_line(
			Vector2(_snap_guide_x, 0.0), Vector2(_snap_guide_x, viewport_size.y), guide_color, 1.0
		)
	if _snap_guide_y_enabled:
		draw_line(
			Vector2(0.0, _snap_guide_y), Vector2(viewport_size.x, _snap_guide_y), guide_color, 1.0
		)


func _draw_selected_outline() -> bool:
	if _selected_ids.size() > 1:
		var group_bounds := _selection_group_bounds()
		if group_bounds.size == Vector2.ZERO:
			return false
		var group_color := Color(1.0, 0.78, 0.22, 0.95)
		draw_dashed_line(group_bounds.position, Vector2(group_bounds.end.x, group_bounds.position.y), group_color, 2.0, 8.0)
		draw_dashed_line(Vector2(group_bounds.end.x, group_bounds.position.y), group_bounds.end, group_color, 2.0, 8.0)
		draw_dashed_line(group_bounds.end, Vector2(group_bounds.position.x, group_bounds.end.y), group_color, 2.0, 8.0)
		draw_dashed_line(Vector2(group_bounds.position.x, group_bounds.end.y), group_bounds.position, group_color, 2.0, 8.0)
		draw_string(ThemeDB.fallback_font, group_bounds.position + Vector2(4.0, -6.0), "%d 个组件" % _selected_ids.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, group_color)
		return true
	var control := _selected_control()
	if not control:
		return false
	var presentation := get_selection_outline_presentation()
	if presentation.is_empty():
		return false

	if not _selected_child_id.is_empty():
		var parent := _selected_child_parent(control)
		if not parent:
			return false
		_draw_parent_outline(parent)

	var bounds := control.get_global_rect()
	var is_child := not _selected_child_id.is_empty()
	var outline_id := _selected_child_id if is_child else _selected_name
	var color := _selected_outline_color(control)
	if Time.get_ticks_msec() < _selection_flash_expires_at:
		color = Color.WHITE

	draw_rect(bounds, color, false, 2.0)
	var title := outline_id
	if is_child:
		title = outline_id.get_file()
	if _is_container_managed(control) and not control is TextureRect:
		title += "  [Container 管理]"
	elif control is Label:
		title += "  字号:%d" % (control as Label).get_theme_font_size("font_size")
	else:
		title += "  缩放:%.2f" % control.scale.x

	var text_position := bounds.position + Vector2(4.0, -6.0)
	if text_position.y < 16.0:
		text_position.y = bounds.position.y + 16.0
	draw_string(
		ThemeDB.fallback_font, text_position, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color
	)

	if not _is_container_managed(control) or control is TextureRect:
		_draw_resize_handles(bounds, color)
	return true


func _selection_group_bounds() -> Rect2:
	var bounds := Rect2()
	var has_bounds := false
	for selection_id in _selected_ids:
		var control := _control_for_selection_id(selection_id)
		if not control or not control.is_visible_in_tree():
			continue
		bounds = control.get_global_rect() if not has_bounds else bounds.merge(control.get_global_rect())
		has_bounds = true
	return bounds if has_bounds else Rect2()


func _draw_marquee() -> void:
	if not _marquee_active:
		return
	var color := Color(0.38, 0.85, 1.0, 0.9)
	var fill := color
	fill.a = 0.13
	draw_rect(_marquee_rect, fill, true)
	draw_rect(_marquee_rect, color, false, 1.5)


func _draw_parent_outline(parent: Control) -> void:
	var color := _outline_color_for_control(parent)
	color.a = 0.45
	var bounds := parent.get_global_rect()
	draw_dashed_line(bounds.position, Vector2(bounds.end.x, bounds.position.y), color, 1.0, 7.0)
	draw_dashed_line(Vector2(bounds.end.x, bounds.position.y), bounds.end, color, 1.0, 7.0)
	draw_dashed_line(bounds.end, Vector2(bounds.position.x, bounds.end.y), color, 1.0, 7.0)
	draw_dashed_line(Vector2(bounds.position.x, bounds.end.y), bounds.position, color, 1.0, 7.0)


func _outline_color_for_control(control: Control) -> Color:
	var palette := [
		Color(0.16, 0.78, 1.0),
		Color(0.67, 0.45, 1.0),
		Color(0.34, 0.92, 0.67),
	]
	return palette[_outline_depth_for_control(control) % palette.size()]


func _selected_outline_color(control: Control) -> Color:
	return _outline_color_for_control(control).lightened(0.24)


func _outline_depth_for_control(control: Control) -> int:
	for component_name in _root_order:
		var root := _roots.get(component_name) as Control
		if root == control:
			return 0
		if root and root.is_ancestor_of(control):
			return root.get_path_to(control).get_name_count()
	return 0


func get_outline_color_for_testing(selection_id: String) -> Color:
	var control := _roots.get(selection_id) as Control
	if not control:
		control = _children.get(selection_id) as Control
	return _outline_color_for_control(control) if control else Color.TRANSPARENT


func _corners() -> Array[Vector2]:
	return [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]


func _corner_position(bounds: Rect2, corner: Vector2) -> Vector2:
	return Vector2(
		bounds.position.x if corner.x < 0.0 else bounds.end.x,
		bounds.position.y if corner.y < 0.0 else bounds.end.y
	)


func _handle_visual_rect(corner_position: Vector2) -> Rect2:
	return Rect2(
		corner_position - Vector2.ONE * HANDLE_VISUAL_SIZE * 0.5, Vector2.ONE * HANDLE_VISUAL_SIZE
	)


func _handle_hit_rect(corner_position: Vector2) -> Rect2:
	return Rect2(
		corner_position - Vector2.ONE * HANDLE_HIT_SIZE * 0.5, Vector2.ONE * HANDLE_HIT_SIZE
	)


func _draw_resize_handles(bounds: Rect2, color: Color) -> void:
	for corner in _corners():
		var rect := _handle_visual_rect(_corner_position(bounds, corner))
		draw_rect(rect, color, true)
		draw_rect(rect, Color(0.04, 0.06, 0.09), false, 1.0)


func _is_scale_key(event: InputEventKey) -> bool:
	return (
		event.keycode in [KEY_PLUS, KEY_MINUS, KEY_KP_ADD, KEY_KP_SUBTRACT]
		or event.unicode in [43, 45]
	)


func _scale_direction(event: InputEventKey) -> float:
	return -1.0 if event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT] or event.unicode == 45 else 1.0


func _is_font_size_key(event: InputEventKey) -> bool:
	return event.keycode in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT] or event.unicode in [91, 93]


func _font_size_direction(event: InputEventKey) -> int:
	return -1 if event.keycode == KEY_BRACKETLEFT or event.unicode == 91 else 1


func _build_editor_ui() -> void:
	_toolbar = PanelContainer.new()
	_toolbar.name = "UILayoutToolbar"
	_toolbar.position = Vector2(12, 12)
	_toolbar.mouse_filter = Control.MOUSE_FILTER_STOP
	_toolbar.z_index = 100
	_toolbar.add_theme_stylebox_override(
		"panel", _panel_style(Color(0.035, 0.055, 0.08, 0.96), Color(0.2, 0.72, 0.95, 0.9), 1, 7)
	)
	add_child(_toolbar)

	var toolbar_margin := MarginContainer.new()
	toolbar_margin.add_theme_constant_override("margin_left", 12)
	toolbar_margin.add_theme_constant_override("margin_right", 12)
	toolbar_margin.add_theme_constant_override("margin_top", 9)
	toolbar_margin.add_theme_constant_override("margin_bottom", 9)
	_toolbar.add_child(toolbar_margin)

	var toolbar_vbox := VBoxContainer.new()
	toolbar_vbox.add_theme_constant_override("separation", 6)
	toolbar_margin.add_child(toolbar_vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	toolbar_vbox.add_child(top_row)

	_toolbar_title = Label.new()
	_toolbar_title.text = "UI 布局编辑"
	_toolbar_title.add_theme_font_size_override("font_size", 16)
	_toolbar_title.add_theme_color_override("font_color", Color(0.86, 0.95, 1.0))
	_toolbar_title.custom_minimum_size.x = 116
	top_row.add_child(_toolbar_title)

	_save_button = _make_toolbar_button("保存")
	_save_button.pressed.connect(save_layout)
	top_row.add_child(_save_button)

	_undo_button = _make_toolbar_button("撤销")
	_undo_button.pressed.connect(undo_layout)
	top_row.add_child(_undo_button)

	_redo_button = _make_toolbar_button("重做")
	_redo_button.pressed.connect(redo_layout)
	top_row.add_child(_redo_button)

	_reload_button = _make_toolbar_button("重新载入")
	_reload_button.pressed.connect(load_layout)
	top_row.add_child(_reload_button)

	_reset_button = _make_toolbar_button("恢复默认")
	_reset_button.pressed.connect(_request_reset_confirmation)
	top_row.add_child(_reset_button)

	_close_button = _make_toolbar_button("完成")
	_close_button.pressed.connect(set_editing_mode.bind(false))
	top_row.add_child(_close_button)

	_toolbar_status = Label.new()
	_toolbar_status.text = ""
	_toolbar_status.add_theme_font_size_override("font_size", 13)
	_toolbar_status.add_theme_color_override("font_color", Color(0.72, 0.81, 0.9))
	toolbar_vbox.add_child(_toolbar_status)
	_toolbar.hide()
	_build_component_tree()

	_toast_panel = PanelContainer.new()
	_toast_panel.name = "UILayoutToast"
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.z_index = 300
	_toast_panel.custom_minimum_size = Vector2(520, 64)
	_toast_panel.add_theme_stylebox_override(
		"panel", _panel_style(Color(0.025, 0.08, 0.11, 0.97), Color(0.24, 0.9, 0.75, 0.95), 2, 7)
	)
	add_child(_toast_panel)

	var toast_margin := MarginContainer.new()
	toast_margin.add_theme_constant_override("margin_left", 14)
	toast_margin.add_theme_constant_override("margin_right", 14)
	toast_margin.add_theme_constant_override("margin_top", 10)
	toast_margin.add_theme_constant_override("margin_bottom", 10)
	_toast_panel.add_child(toast_margin)
	_toast_label = Label.new()
	_toast_label.add_theme_font_size_override("font_size", 15)
	_toast_label.add_theme_color_override("font_color", Color(0.78, 1.0, 0.9))
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_margin.add_child(_toast_label)
	_toast_panel.hide()

	_modal_blocker = ColorRect.new()
	_modal_blocker.name = "UILayoutModalBlocker"
	_modal_blocker.color = Color(0.0, 0.0, 0.0, 0.52)
	_modal_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_blocker.z_index = 400
	add_child(_modal_blocker)
	_modal_blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_blocker.hide()

	_confirm_dialog = PanelContainer.new()
	_confirm_dialog.name = "UILayoutConfirmDialog"
	_confirm_dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_dialog.z_index = 410
	_confirm_dialog.custom_minimum_size = Vector2(520, 164)
	_confirm_dialog.add_theme_stylebox_override(
		"panel", _panel_style(Color(0.04, 0.07, 0.105, 0.99), Color(0.2, 0.82, 1.0), 2, 9)
	)
	add_child(_confirm_dialog)

	var dialog_margin := MarginContainer.new()
	dialog_margin.add_theme_constant_override("margin_left", 18)
	dialog_margin.add_theme_constant_override("margin_right", 18)
	dialog_margin.add_theme_constant_override("margin_top", 15)
	dialog_margin.add_theme_constant_override("margin_bottom", 15)
	_confirm_dialog.add_child(dialog_margin)
	var dialog_vbox := VBoxContainer.new()
	dialog_vbox.add_theme_constant_override("separation", 10)
	dialog_margin.add_child(dialog_vbox)

	_confirm_title = Label.new()
	_confirm_title.add_theme_font_size_override("font_size", 18)
	_confirm_title.add_theme_color_override("font_color", Color.WHITE)
	dialog_vbox.add_child(_confirm_title)

	_confirm_message = Label.new()
	_confirm_message.add_theme_font_size_override("font_size", 14)
	_confirm_message.add_theme_color_override("font_color", Color(0.76, 0.84, 0.92))
	_confirm_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_message.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dialog_vbox.add_child(_confirm_message)

	var dialog_buttons := HBoxContainer.new()
	dialog_buttons.alignment = BoxContainer.ALIGNMENT_END
	dialog_buttons.add_theme_constant_override("separation", 8)
	dialog_vbox.add_child(dialog_buttons)
	_confirm_cancel_button = _make_toolbar_button("取消")
	_confirm_cancel_button.pressed.connect(_on_confirm_cancel_pressed)
	dialog_buttons.add_child(_confirm_cancel_button)
	_confirm_accept_button = _make_toolbar_button("确认")
	_confirm_accept_button.pressed.connect(_on_confirm_accept_pressed)
	dialog_buttons.add_child(_confirm_accept_button)
	_confirm_dialog.hide()

	_sync_editor_ui_positions()


func _build_component_tree() -> void:
	_component_tree_panel = PanelContainer.new()
	_component_tree_panel.name = "UILayoutComponentTree"
	_component_tree_panel.position = Vector2(12, 126)
	_component_tree_panel.size = Vector2(300, 390)
	_component_tree_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_component_tree_panel.z_index = 100
	_component_tree_panel.add_theme_stylebox_override(
		"panel", _panel_style(Color(0.035, 0.055, 0.08, 0.96), Color(0.2, 0.72, 0.95, 0.9), 1, 7)
	)
	add_child(_component_tree_panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_component_tree_panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	box.add_child(header)
	_component_tree_drag_strip = Label.new()
	_component_tree_drag_strip.text = "贴图组件 · 拖动此处移动"
	_component_tree_drag_strip.tooltip_text = "拖动此标题栏可移动目录"
	_component_tree_drag_strip.mouse_filter = Control.MOUSE_FILTER_STOP
	_component_tree_drag_strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_component_tree_drag_strip.add_theme_font_size_override("font_size", 14)
	_component_tree_drag_strip.add_theme_color_override("font_color", Color(0.72, 0.89, 1.0))
	_component_tree_drag_strip.gui_input.connect(_on_component_tree_drag_strip_gui_input)
	header.add_child(_component_tree_drag_strip)
	_component_tree_toggle = _make_toolbar_button("收起")
	_component_tree_toggle.custom_minimum_size = Vector2(58, 28)
	_component_tree_toggle.pressed.connect(_toggle_component_tree)
	header.add_child(_component_tree_toggle)
	_component_tree = Tree.new()
	_component_tree.name = "ComponentTree"
	_component_tree.hide_root = true
	_component_tree.custom_minimum_size = Vector2(280, 330)
	_component_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_component_tree.mouse_filter = Control.MOUSE_FILTER_STOP
	_component_tree.item_selected.connect(_on_component_tree_item_selected)
	box.add_child(_component_tree)
	_component_tree_panel.hide()


func _toggle_component_tree() -> void:
	_component_tree.visible = not _component_tree.visible
	_component_tree_toggle.text = "收起" if _component_tree.visible else "展开"
	_component_tree_panel.size.y = 390.0 if _component_tree.visible else 44.0
	_clamp_component_tree_panel()


func _refresh_component_tree() -> void:
	if not _component_tree:
		return
	_component_tree.clear()
	_component_tree_items.clear()
	var hidden_root := _component_tree.create_item()
	var visible_texture_items: Dictionary = {}
	for child_id in get_scanned_child_ids():
		var control := _children[child_id] as Control
		if control is TextureRect and not _is_editor_locked(control):
			visible_texture_items[child_id] = control
	for child_id in visible_texture_items:
		var control := visible_texture_items[child_id] as TextureRect
		var parent_item := _directory_parent_item_for(control, visible_texture_items, hidden_root)
		var item := _component_tree.create_item(parent_item)
		_setup_texture_tree_item(item, control, child_id)
	_sync_component_tree_selection()


func _directory_parent_item_for(
	control: Control, visible_texture_items: Dictionary, fallback: TreeItem
) -> TreeItem:
	var current := control.get_parent()
	while current:
		if current is Control:
			var ancestor_id := String(_child_ids_by_control.get(current.get_instance_id(), ""))
			if visible_texture_items.has(ancestor_id):
				var ancestor_item := _component_tree_items.get(ancestor_id) as TreeItem
				if ancestor_item:
					return ancestor_item
		current = current.get_parent()
	return fallback


func _setup_texture_tree_item(item: TreeItem, control: TextureRect, selection_id: String) -> void:
	item.set_text(0, _texture_directory_label(control, selection_id))
	item.set_metadata(0, selection_id)
	item.set_selectable(0, true)
	item.set_custom_color(0, _outline_color_for_control(control))
	_component_tree_items[selection_id] = item


func _texture_directory_label(control: TextureRect, child_id: String) -> String:
	var parent := _selected_child_parent(control)
	if parent is TextureRect and _component_tree_items.has(String(_child_ids_by_control.get(parent.get_instance_id(), ""))):
		return control.name
	var prefix := _component_name_from_child_id(child_id)
	var relative_path := _child_storage_key(prefix, child_id)
	return "%s › %s" % [prefix, relative_path]


func _on_component_tree_item_selected() -> void:
	if _syncing_component_tree:
		return
	var item := _component_tree.get_selected()
	if not item:
		return
	var selection_id := String(item.get_metadata(0))
	if not selection_id.is_empty():
		_set_single_selection(selection_id)
		_locate_selected_texture(selection_id)


func _sync_component_tree_selection() -> void:
	if not _component_tree:
		return
	_syncing_component_tree = true
	_component_tree.deselect_all()
	if _selected_ids.size() == 1:
		var item := _component_tree_items.get(_selected_ids[0]) as TreeItem
		if item:
			var parent := item.get_parent()
			while parent:
				parent.set_collapsed(false)
				parent = parent.get_parent()
			item.select(0)
			_component_tree.scroll_to_item(item, true)
	_syncing_component_tree = false


func _locate_selected_texture(selection_id: String) -> void:
	var control := _children.get(selection_id) as TextureRect
	if not control:
		return
	_selection_flash_expires_at = Time.get_ticks_msec() + 900
	_show_toast("已定位贴图：%s" % control.name, false)
	queue_redraw()


func _on_component_tree_drag_strip_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_component_tree_dragging = true
			_component_tree_drag_offset = event.global_position - _component_tree_panel.global_position
			_component_tree_drag_strip.accept_event()
		else:
			_component_tree_dragging = false
			_component_tree_drag_strip.accept_event()
		return
	if event is InputEventMouseMotion and _component_tree_dragging:
		_component_tree_panel.global_position = event.global_position - _component_tree_drag_offset
		_clamp_component_tree_panel()
		_component_tree_drag_strip.accept_event()


func _clamp_component_tree_panel() -> void:
	if not _component_tree_panel:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var panel_size := _component_tree_panel.size
	_component_tree_panel.position = Vector2(
		clampf(_component_tree_panel.position.x, 0.0, maxf(0.0, viewport_size.x - panel_size.x)),
		clampf(_component_tree_panel.position.y, 0.0, maxf(0.0, viewport_size.y - panel_size.y))
	)


func get_directory_texture_ids() -> Array[String]:
	var texture_ids: Array[String] = []
	for child_id in _component_tree_items:
		texture_ids.append(String(child_id))
	return texture_ids


func move_component_tree_panel_to_for_testing(desired_position: Vector2) -> Vector2:
	_component_tree_panel.position = desired_position
	_clamp_component_tree_panel()
	return _component_tree_panel.position


func _build_text_editor() -> void:
	_text_editor = LineEdit.new()
	_text_editor.name = "UILayoutTextEditor"
	_text_editor.visible = false
	_text_editor.z_index = 500
	_text_editor.mouse_filter = Control.MOUSE_FILTER_STOP
	_text_editor.add_theme_font_size_override("font_size", 16)
	_text_editor.text_submitted.connect(_confirm_label_text_edit)
	_text_editor.focus_exited.connect(_confirm_label_text_edit.bind(""))
	add_child(_text_editor)


func _make_toolbar_button(text_value: String) -> Button:
	var button := Button.new()
	button.text = text_value
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(76, 30)
	button.add_theme_font_size_override("font_size", 13)
	return button


func _panel_style(background: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	return style


func _update_toolbar() -> void:
	if not _toolbar:
		return
	_toolbar.visible = _editing and show_editor_toolbar
	_save_button.text = "保存 *" if _dirty else "保存"
	_undo_button.disabled = _undo_stack.is_empty()
	_redo_button.disabled = _redo_stack.is_empty()

	var selected_text := "未选择控件"
	var control := _selected_control()
	if _selected_ids.size() > 1:
		selected_text = "已框选 %d 个组件 · 仅可整体拖动" % _selected_ids.size()
	elif control:
		var selected_id := (
			_selected_child_id if not _selected_child_id.is_empty() else _selected_name
		)
		selected_text = (
			"已选：%s  位置：(%.0f, %.0f)  缩放：%.2f"
			% [
				selected_id,
				control.global_position.x,
				control.global_position.y,
				control.scale.x,
			]
		)
		if _is_container_managed(control) and not control is TextureRect:
			selected_text += "  [父级 Container 管理，禁止移动/缩放]"
	_toolbar_status.text = (
		"%s  ·  Alt 临时关闭吸附  ·  方向键微调  ·  Shift+方向键 10px  ·  双击文字编辑" % selected_text
	)


func _show_save_result(success: bool, path: String) -> void:
	if success:
		_show_toast("布局已保存\n%s" % ProjectSettings.globalize_path(path), false)
	else:
		_show_toast("布局保存失败\n%s" % _last_io_error, true)


func _show_toast(text: String, is_error: bool) -> void:
	if not _toast_panel:
		return
	_toast_label.text = text
	var border := Color(1.0, 0.36, 0.32, 0.98) if is_error else Color(0.24, 0.9, 0.75, 0.95)
	var foreground := Color(1.0, 0.82, 0.8) if is_error else Color(0.78, 1.0, 0.9)
	_toast_panel.add_theme_stylebox_override(
		"panel", _panel_style(Color(0.035, 0.07, 0.09, 0.98), border, 2, 7)
	)
	_toast_label.add_theme_color_override("font_color", foreground)
	_toast_expires_at = Time.get_ticks_msec() + roundi(TOAST_SECONDS * 1000.0)
	_toast_panel.show()
	_sync_editor_ui_positions()


func _pointer_over_editor_ui(point: Vector2) -> bool:
	if _toolbar.visible and _toolbar.get_global_rect().has_point(point):
		return true
	if _component_tree_panel.visible and _component_tree_panel.get_global_rect().has_point(point):
		return true
	if _toast_panel.visible and _toast_panel.get_global_rect().has_point(point):
		return true
	return false


func _on_viewport_size_changed() -> void:
	_sync_overlay_size()
	for component_name in _root_order:
		var control := _roots.get(component_name) as Control
		if control:
			control.pivot_offset = control.size * 0.5
			_clamp_control(control)
	_update_toolbar()
	queue_redraw()


func _sync_overlay_size() -> void:
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size
	_sync_editor_ui_positions()


func _sync_editor_ui_positions() -> void:
	if _toast_panel:
		var toast_width := minf(560.0, maxf(280.0, size.x - 24.0))
		_toast_panel.size = Vector2(toast_width, 64.0)
		_toast_panel.position = Vector2((size.x - toast_width) * 0.5, 104.0)
	if _confirm_dialog:
		var dialog_size := Vector2(minf(520.0, maxf(300.0, size.x - 32.0)), 164.0)
		_confirm_dialog.size = dialog_size
		_confirm_dialog.position = (size - dialog_size) * 0.5


func _remove_file_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _consume_input() -> void:
	get_viewport().set_input_as_handled()
