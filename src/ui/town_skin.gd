extends StyleBox

## 面板和按钮沿用业务材质名。圆角与包边已包含在新的整张图内。
const Assets = preload("res://src/ui/panel_assets.gd")
const MATERIALS := {
	"parchment": "guild-paper", "warm-paper": "guild-paper", "paper": "guild-paper",
	"timber": "guild-slate", "dark-wood": "guild-slate", "board": "guild-slate",
	"title": "guild-teal", "blue": "guild-teal", "slot": "guild-coffee",
	"slate": "guild-slate", "teal": "guild-teal", "coffee": "guild-coffee",
	"wood": "guild-wood", "gold": "guild-gold", "red": "guild-red", "iron": "guild-iron",
}
static var _textures := {}

var material := "wood"
var tint := Color.WHITE


static func layer(key: String) -> Texture2D:
	if not _textures.has(key):
		var entry := Assets.skinLayer(key)
		if entry.is_empty() or not ResourceLoader.exists("res://" + entry.runtime_path, "Texture2D"):
			return null
		_textures[key] = load("res://" + entry.runtime_path)
	return _textures[key]


func _draw(item: RID, rect: Rect2) -> void:
	if not rect.has_area():
		return
	var key: String = MATERIALS.get(material, material)
	var texture := layer(key)
	if not texture:
		return
	var edge := float(Assets.skinLayer(key).slice_px)
	var margin := minf(edge * 0.5, minf(rect.size.x, rect.size.y) * 0.38)
	# 整板外框约占角宽的一半。建造卡、音乐条等窄边距容器要留出内容区。
	var padding := minf(content_margin_left, content_margin_top)
	if key in ["guild-paper", "guild-slate"] and padding > 0:
		margin = minf(margin, 2.0 * padding)
	var columns := _spans(rect.position.x, rect.size.x, texture.get_width(), edge, margin)
	var rows := _spans(rect.position.y, rect.size.y, texture.get_height(), edge, margin)
	for y in rows:
		for x in columns:
			texture.draw_rect_region(item, Rect2(x.x, y.x, x.y, y.y), Rect2(x.z, y.z, x.w, y.w), tint, false, false)


## 每轴只拉伸一次中段。相邻切片共用端点，小控件同步缩小四角并为中央留出空间。
func _spans(start: float, length: float, pixels: float, edge: float, margin: float) -> Array[Vector4]:
	return [
		Vector4(start, margin, 0, edge),
		Vector4(start + margin, length - 2 * margin, edge, pixels - 2 * edge),
		Vector4(start + length - margin, margin, pixels - edge, edge),
	]
