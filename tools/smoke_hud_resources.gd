extends SceneTree

## HUD 资源契约：资源快照、卡片顺序和图标映射必须稳定且可加载。
const EconomyClass = preload("res://src/economy/economy.gd")
const HudControllerClass = preload("res://src/ui/hud_controller.gd")
const ResourceValueBarClass = preload("res://src/ui/resource_value_bar.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var economy: EconomyClass = EconomyClass.new()
	root.add_child(economy)
	var snapshot: Dictionary = economy.get_snapshot()
	_expect(snapshot.has("gold") and snapshot["gold"] == 0, "经济快照含真实金币初值 0")
	_expect(economy.place_starter_building(99, 12)["ok"] and economy.get_housing_capacity() == 10, "任务广场目录投影 10 个住宿位")
	var expected_order := ["residents", "food", "water", "gold", "wood", "stone", "plank", "coal", "crop", "iron_ore", "copper_ore", "iron_ingot", "copper_ingot", "meat", "wool", "leather", "crafts"]
	_expect(HudControllerClass.RESOURCE_BAR_ORDER == expected_order, "四种新货物接在原有库存之后")
	_expect(HudControllerClass.CORE_RESOURCE_ORDER == ["residents", "food", "water", "gold"], "核心资源为居民、食物、水、金币")
	var expected_icons := {
		"gold": "resource-icon-gold.png",
		"wood": "resource-icon-wood.png",
		"stone": "resource-icon-stone.png",
		"plank": "resource-icon-plank.png",
		"meat": "resource-icon-meat.png",
		"wool": "resource-icon-wool.png",
		"leather": "resource-icon-leather.png",
		"crafts": "resource-icon-crafts.png",
		"coal": "resource-icon-coal.png",
		"crop": "resource-icon-crop.png",
		"food": "resource-icon-food.png",
		"iron_ore": "resource-icon-iron-ore.png",
		"copper_ore": "resource-icon-copper-ore.png",
		"iron_ingot": "resource-icon-iron-ingot.png",
		"copper_ingot": "resource-icon-copper-ingot.png",
		"water": "resource-icon-water.png",
		"residents": "resource-icon-residents.png",
	}
	_expect(HudControllerClass.RESOURCE_ICON_FRAME == "resource-icon-frame.png", "所有资源卡共享单一底框纹理")
	var frame_path := "%s/%s" % [HudControllerClass.UI_ASSET_ROOT, HudControllerClass.RESOURCE_ICON_FRAME]
	_expect(ResourceLoader.exists(frame_path), "资源卡底框纹理路径存在")
	var shared_frame := load(frame_path) as Texture2D
	var bars: Array[ResourceValueBar] = []
	for resource in HudControllerClass.RESOURCE_BAR_ORDER:
		var config: Dictionary = HudControllerClass.RESOURCE_BAR_CONFIG[resource]
		var icon_name: String = config["icon"]
		_expect(icon_name == expected_icons[resource], "%s 映射到正确图标" % resource)
		var icon_path := "%s/%s" % [HudControllerClass.UI_ASSET_ROOT, icon_name]
		_expect(ResourceLoader.exists(icon_path), "%s 图标路径存在" % resource)
		var icon := load(icon_path) as Texture2D
		_expect(is_zero_approx(icon.get_image().get_pixel(0, 0).a), "%s 前景左上角透明" % resource)
		var bar: ResourceValueBar = ResourceValueBarClass.new()
		bar.set_resource(config["name"], "0", icon, "", shared_frame)
		root.add_child(bar)
		bars.append(bar)
	await process_frame
	for bar in bars:
		_expect(bar.get_node("IconBox/Frame").texture == shared_frame and bar.get_node("IconBox/Foreground").texture != null, "资源卡运行时复用同一底框并分离前景")
	for resource in HudControllerClass.SECONDARY_RESOURCE_ORDER:
		_expect(snapshot.has(resource), "%s 是真实经济资源" % resource)
	_finish()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _finish() -> void:
	if _failures == 0:
		print("smoke_hud_resources: all checks passed")
		quit(0)
	else:
		printerr("smoke_hud_resources: %d check(s) failed" % _failures)
		quit(1)
