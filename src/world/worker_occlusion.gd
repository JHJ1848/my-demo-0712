extends Node2D

## 脚圈和描边共用一个可见性与深度。采样点是相对脚点的精灵局部坐标。
# 矿石顶沿可能只遮到腰部，腿间的透明像素不能代表整个下半身。
const BODY := [Vector2(0, -32), Vector2(0, -48), Vector2(0, -24), Vector2(0, -16)]
const RESOURCES := ["tree", "stone"]
const OUTLINE_SHADER := preload("res://src/world/worker_occlusion.gdshader")
static var _outline_material: ShaderMaterial

var _world
var _worker: Dictionary
var _outline := Sprite2D.new()


func _init(world, worker: Dictionary) -> void:
	name = "WorkerOcclusion"
	_world = world
	_worker = worker
	process_priority = 1 # 在本帧工人移动、换帧、切层之后取样。
	z_as_relative = false
	if _outline_material == null:
		_outline_material = ShaderMaterial.new()
		_outline_material.shader = OUTLINE_SHADER
	_outline.name = "Outline"
	_outline.material = _outline_material
	_outline.region_enabled = true
	_outline.region_filter_clip_enabled = true
	add_child(_outline)
	hide()


func _process(_delta: float) -> void:
	var sprite: Sprite2D = _worker.sprite
	position = _worker.get("builder_offset", Vector2.ZERO)
	if _worker.dragging or not sprite.is_visible_in_tree():
		hide()
		return
	# 采果、普通采集与工具作业从实际开采开始高亮，去程和返程只按遮挡判断。
	var target := _gather_target()
	var front := maxi(sprite.z_index, target.z_index) if target != null else sprite.z_index
	for offset: Vector2 in BODY:
		var point := to_global(offset)
		var cell: Vector2i = _world.grid.world_to_cell(point)
		for item: Sprite2D in _world._decoration_hit_index.candidates(cell):
			if item.z_index <= front or item.is_queued_for_deletion() or not item.is_visible_in_tree():
				continue
			if item.get_meta("display_kind", "") not in RESOURCES or item.modulate.a * item.self_modulate.a <= 0.1:
				continue
			# 共用拾取遮罩，忽略树冠空隙、透明边距和角色当前帧的空白。
			if _world._sprite_hit_at(item, point) and _world._sprite_hit_at(sprite, point):
				front = item.z_index
	visible = target != null or front > sprite.z_index
	if visible:
		z_index = front + 1 if front > sprite.z_index else sprite.z_index
		_sync_outline(sprite)


func _gather_target() -> Sprite2D:
	var id: String
	match _worker.task_state:
		"gathering_marked_resource":
			id = _worker.resource_node_id
		"gathering":
			id = _worker.fruit_tree_id
		_:
			return null
	var target: Sprite2D = _world._decoration_sprites.get(id)
	return target if is_instance_valid(target) and not target.is_queued_for_deletion() else null


func _sync_outline(sprite: Sprite2D) -> void:
	# 跑步、待机和工具在同一 AtlasTexture 上换裁区，不能只在纹理引用变化时同步。
	var frame := sprite.texture as AtlasTexture
	var texture := frame.atlas if frame != null else sprite.texture
	var region := frame.region if frame != null else Rect2(Vector2.ZERO, texture.get_size())
	if _outline.texture != texture:
		_outline.texture = texture
	if _outline.region_rect != region:
		_outline.region_rect = region
	_outline.offset = sprite.offset - position
	_outline.flip_h = sprite.flip_h
	_outline.flip_v = sprite.flip_v


func _draw() -> void:
	# 和地格同一投影比。深色衬边让浅色脚圈在亮岩石和暗树冠上都可辨。
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.57735))
	draw_arc(Vector2.ZERO, 21.0, 0.0, TAU, 40, Color("153832cc"), 8.0, true)
	draw_arc(Vector2.ZERO, 21.0, 0.0, TAU, 40, Color("fff9dc"), 4.0, true)
