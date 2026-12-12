extends RefCounted

const ROOT := "res://assets/processed/main/decoration/"
# 地皮左右角的中点 x、y 和水平间距，分别按图宽、图高、图宽归一化。
# 树干入土点偏离地皮中心，树冠和山体也可伸出占地。
const GROUND := {
	ROOT + "item-001.png": Vector3(129, 122.5, 236) / Vector3(256, 168, 256),
	ROOT + "item-002.png": Vector3(131.5, 310.5, 164.5) / Vector3(256, 390, 256),
	ROOT + "item-003.png": Vector3(128, 330, 152.5) / Vector3(256, 386, 256),
	ROOT + "item-004.png": Vector3(196.5, 321.5, 170.5) / Vector3(384, 465, 384),
	ROOT + "item-005.png": Vector3(195, 339.5, 205) / Vector3(384, 477, 384),
	ROOT + "item-016.png": Vector3(128.5, 130, 244) / Vector3(256, 206, 256),
	ROOT + "item-017.png": Vector3(127, 127, 245) / Vector3(256, 206, 256),
}
const TREE_ROOTS := {
	ROOT + "item-001.png": Vector2(131, 106) / Vector2(256, 168),
	ROOT + "item-002.png": Vector2(135, 302.5) / Vector2(256, 390),
	ROOT + "item-003.png": Vector2(126.5, 328) / Vector2(256, 386),
	ROOT + "item-004.png": Vector2(193.5, 313) / Vector2(384, 465),
	ROOT + "item-005.png": Vector2(195, 331) / Vector2(384, 477),
}


## 返回从纹理左上角量起的底座中心。其他素材保留各自的定位方式。
static func ground_center(texture: Texture2D) -> Vector2:
	if texture == null or not GROUND.has(texture.resource_path):
		return Vector2.INF
	var ground: Vector3 = GROUND[texture.resource_path]
	return Vector2(ground.x, ground.y) * texture.get_size()


## 返回地皮投影宽度（源像素），供调用方以同一倍率缩放两个轴。
static func ground_width(texture: Texture2D) -> float:
	if texture == null or not GROUND.has(texture.resource_path):
		return 0.0
	return GROUND[texture.resource_path].z * texture.get_width()


## 斧击使用树干入土点，坐标从纹理左上角量起。
static func tree_root(texture: Texture2D) -> Vector2:
	if texture == null or not TREE_ROOTS.has(texture.resource_path):
		return Vector2.INF
	return TREE_ROOTS[texture.resource_path] * texture.get_size()
