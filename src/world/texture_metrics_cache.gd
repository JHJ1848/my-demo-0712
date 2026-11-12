class_name TextureMetricsCache
extends RefCounted

## 纹理指标一次性缓存：used_rect 底部透明边距 + Alpha 位图。
## 帧循环禁止直接调 Texture2D.get_image()（GPU→CPU 回读），统一走本缓存。
## 命中判定阈值与原有逐像素拾取一致：alpha > 0.1。
const ALPHA_THRESHOLD := 0.1

## 运行期 get_image 实际调用计数：仅在注册新纹理时增长，游戏帧中应保持不变。
static var get_image_calls := 0
static var _frame_rects := {}

var _bottom_padding := {} # resource_path -> float
var _alpha_masks := {} # resource_path -> BitMap


## One image read per atlas layout. Each rect is relative to its own frame.
static func get_frame_used_rects(texture: Texture2D, columns: int, rows: int) -> Array[Rect2i]:
	var key := "%d:%d:%d" % [texture.get_instance_id(), columns, rows]
	if not _frame_rects.has(key):
		var image := texture.get_image()
		get_image_calls += 1
		var frame_size := image.get_size() / Vector2i(columns, rows)
		var bounds: Array[Rect2i] = []
		for y in rows:
			for x in columns:
				var region := Rect2i(Vector2i(x, y) * frame_size, frame_size)
				bounds.append(image.get_region(region).get_used_rect())
		_frame_rects[key] = bounds
	return _frame_rects[key]


func _get_texture_key(texture: Texture2D) -> String:
	if not texture.resource_path.is_empty():
		return texture.resource_path
	return "dynamic_tex_%d" % texture.get_instance_id()


func register_texture(texture: Texture2D) -> void:
	if texture == null:
		return
	var key := _get_texture_key(texture)
	if _bottom_padding.has(key):
		return
	var image := texture.get_image()
	get_image_calls += 1
	if image == null:
		_bottom_padding[key] = 0.0
		return
	var used := image.get_used_rect()
	_bottom_padding[key] = float(texture.get_height() - used.end.y)
	var mask := BitMap.new()
	mask.create_from_image_alpha(image, ALPHA_THRESHOLD)
	_alpha_masks[key] = mask


## 纹理底部透明边距（像素）：用于可见底部锚定 offset。
func get_bottom_padding(texture: Texture2D) -> float:
	register_texture(texture)
	var key := _get_texture_key(texture)
	return float(_bottom_padding.get(key, 0.0))


## 像素级 Alpha 命中：替代 get_image().get_pixelv(...).a > 0.1。
func alpha_hit(texture: Texture2D, pixel: Vector2i) -> bool:
	register_texture(texture)
	var key := _get_texture_key(texture)
	var mask: BitMap = _alpha_masks.get(key)
	if mask == null:
		return false
	if pixel.x < 0 or pixel.y < 0 or pixel.x >= mask.get_size().x or pixel.y >= mask.get_size().y:
		return false
	return mask.get_bit(pixel.x, pixel.y)
