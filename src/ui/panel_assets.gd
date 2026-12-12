extends RefCounted

const MANIFEST_PATH := "res://assets/processed/manifest.json"
const PANEL_PREFIX := "ui.panel-kit-v2."
const BUILD_TRAY_PREFIX := "ui.build-tray."
const BUILDING_PREFIX := BUILD_TRAY_PREFIX + "building."
const CATEGORY_PREFIX := BUILD_TRAY_PREFIX + "category."
const PORTRAIT_PREFIX := "ui.worker-portrait."
const WORKER_PORTRAITS := [
	"res://assets/ui/processed/worker-portraits/male.png",
	"res://assets/ui/processed/worker-portraits/female.png",
]
const TOWN_ICON_PREFIX := "ui.town-icon."
const SKIN_PREFIX := "ui.town-skin."

static var _entries: Dictionary = {}
static var _portraits: Dictionary[int, Texture2D] = {}


static func texture(id: String) -> Texture2D:
	return load("res://" + _entry(id)["runtime_path"]) as Texture2D


static func insets(id: String) -> Vector4i:
	var edges: Array = _entry(id)["safe_insets"]
	return Vector4i(int(edges[0]), int(edges[1]), int(edges[2]), int(edges[3]))


static func size(id: String) -> Vector2:
	var dimensions: Array = _entry(id)["display_px"]
	return Vector2(float(dimensions[0]), float(dimensions[1]))


## Both art tiers use the same saved definition indices as their world sprites.
static func buildingThumbnail(definitionIndex: int, compact: bool = false) -> Texture2D:
	var entry := _entry("%s%d.%s" % [BUILDING_PREFIX, definitionIndex, _variantName(compact)])
	if entry.is_empty():
		return null
	return load("res://" + entry["runtime_path"]) as Texture2D


static func resourceIcon(resourceId: String, compact: bool = true) -> Texture2D:
	var suffix := "-sm" if compact else ""
	var path := "res://assets/ui/processed/resource-icon-%s%s.png" % [resourceId.replace("_", "-"), suffix]
	if not ResourceLoader.exists(path, "Texture2D"):
		return null
	return load(path) as Texture2D


static func categoryIcon(categoryKey: String, compact: bool = false) -> Texture2D:
	return texture("%s%s.%s" % [CATEGORY_PREFIX, categoryKey, _variantName(compact)])


## 与 Main._spawn_worker 的人物图集一致，偶数男、奇数女。
static func workerPortrait(avatarIndex: int) -> Texture2D:
	var index := avatarIndex % 2
	if not _portraits.has(index):
		_portraits[index] = load(WORKER_PORTRAITS[index]) as Texture2D
	return _portraits[index]


## HUD and camera-scaled world art share a semantic key but use separate native textures.
static func townIcon(key: String, layer: String = "hud") -> Texture2D:
	return texture("%s%s.%s" % [TOWN_ICON_PREFIX, key, layer])


static func skinLayer(key: String) -> Dictionary:
	return _entry(SKIN_PREFIX + key)


static func _variantName(compact: bool) -> String:
	return "compact" if compact else "standard"


## Read the UI asset records once. Textures load only when the UI requests them.
static func _entry(id: String) -> Dictionary:
	if _entries.is_empty():
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
		for item: Dictionary in manifest["items"]:
			var logical_id: String = item.get("logical_id", "")
			if (logical_id.begins_with(PANEL_PREFIX)
					or logical_id.begins_with(BUILD_TRAY_PREFIX)
					or logical_id.begins_with(PORTRAIT_PREFIX)
					or logical_id.begins_with(TOWN_ICON_PREFIX)
					or logical_id.begins_with("ui.waterworks.")
					or logical_id.begins_with(SKIN_PREFIX)):
				_entries[logical_id] = item
	return _entries.get(id, {})
