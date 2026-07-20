extends SceneTree

## 共享世界注册表确定性烟测：不接入场景，只验证数据契约和 user:// 原子保存路径。
const RegistryClass = preload("res://src/world/world_element_registry.gd")
const SAVE_PATH := "user://world-element-registry-smoke.json"

var _failures := 0


func _initialize() -> void:
	_run_checks()


func _run_checks() -> void:
	_cleanup()
	var registry = RegistryClass.new()
	var building := {
		"id": "main:building:hub-01",
		"scenario": "main",
		"kind": "building",
		"cell": Vector2i(3, -2),
		"footprint": Vector2i(4, 3),
		"asset_id": "building_command_hub",
		"metadata": {"level": 2, "economy_placement_id": 17, "tags": ["starter"]},
	}
	_expect(registry.register(building)["ok"], "注册合法建筑")
	_expect(not registry.register(building)["ok"], "拒绝重复稳定 id")
	var updated: Dictionary = registry.update("main:building:hub-01", {
		"world_position": Vector2(48.5, 12.0),
		"metadata": {"level": 3, "economy_placement_id": 17, "road_links": [Vector2i(3, -1)]},
	})
	_expect(updated["ok"] and updated["element"]["world_position"] == [48.5, 12.0], "更新位置与 metadata")
	var copied: Array = registry.snapshot()
	copied[0]["metadata"]["level"] = 99
	_expect(registry.snapshot()[0]["metadata"]["level"] == 3, "快照为深拷贝")
	_expect(registry.save(SAVE_PATH)["ok"], "首次保存")
	registry.clear()
	_expect(registry.snapshot().is_empty() and registry.is_dirty(), "clear 清空并标脏")
	var loaded: Dictionary = registry.load(SAVE_PATH)
	_expect(loaded["ok"] and loaded["loaded"] and not registry.is_dirty(), "save 后 clear 再 load")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	_expect(raw["version"] == 1 and raw["elements"].size() == 1, "文件包含固定 version 和 elements")

	# 删除后无残留；同一路径重写必须留下新文档，而非旧文件内容。
	var removed: Dictionary = registry.remove("main:building:hub-01")
	_expect(removed["ok"] and registry.snapshot().is_empty(), "删除后无残留")
	_expect(registry.register({
		"id": "port:decor:lamp-01", "scenario": "port", "kind": "decoration",
		"world_position": Vector2(8.0, 16.0), "metadata": {"lit": true},
	})["ok"], "注册覆盖保存用的新元素")
	_expect(registry.save(SAVE_PATH)["ok"], "原子覆盖旧文件")
	registry.clear()
	_expect(registry.load(SAVE_PATH)["ok"] and registry.snapshot()[0]["id"] == "port:decor:lamp-01", "覆盖文件可读")

	var stable_snapshot: Array = registry.snapshot()
	_write_text("{broken")
	_expect(not registry.load(SAVE_PATH)["ok"] and registry.snapshot() == stable_snapshot, "损坏 JSON 失败且内存不变")
	_write_text(JSON.stringify({"version": 2, "elements": []}))
	_expect(not registry.load(SAVE_PATH)["ok"] and registry.snapshot() == stable_snapshot, "未知 version 失败且内存不变")
	_cleanup()
	_finish()


func _write_text(text: String) -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _cleanup() -> void:
	for path in [SAVE_PATH, SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _finish() -> void:
	if _failures == 0:
		print("smoke_world_state: all checks passed")
		quit(0)
	else:
		printerr("smoke_world_state: %d check(s) failed" % _failures)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
