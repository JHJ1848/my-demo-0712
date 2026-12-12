extends RefCounted

const DEFAULT_PATH := "user://foundation-town.json"
const LEGACY_PATH := "user://main-scenario-world.json"
const MANUAL_COUNT := 5
const HISTORY_COUNT := 10
const HISTORY_BYTES := 64 * 1024 * 1024
const HEADER_ID := "main.system.save_info"
const STATE_ID := "main.system.game_state"
const PREFIX := '{"version":1,"elements":['


static func committed_path(path: String) -> String:
	return path + ".commit" if FileAccess.file_exists(path + ".commit") else path


static func manual_path(base_path: String, slot: int, reading := false) -> String:
	var path := "%s.slot-%d.json" % [base_path.get_basename(), slot]
	if reading and base_path == DEFAULT_PATH and not FileAccess.file_exists(committed_path(path)):
		var legacy := "%s.slot-%d.json" % [LEGACY_PATH.get_basename(), slot]
		if FileAccess.file_exists(committed_path(legacy)):
			return legacy
	return path


static func manual_slots(base_path: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for slot in range(1, MANUAL_COUNT + 1):
		var row := probe(manual_path(base_path, slot, true))
		row["slot"] = slot
		rows.append(row)
	return rows


## 摘要与正文同属一个 v1 文档，一起原子提交。列表只读第一行，真正载入仍须完整预检。
static func header(town_name: String, created: int, modified: int, bytes: int, history: String) -> String:
	var info := {"town_name": town_name, "created_at": created, "modified_at": modified, "bytes": bytes}
	if not history.is_empty():
		info["history"] = history
	return PREFIX + JSON.stringify({"id": HEADER_ID, "scenario": "main", "kind": "system", "metadata": info}) + ",\n"


static func _info(file: FileAccess) -> Dictionary:
	var head := file.get_buffer(mini(1024, file.get_length()))
	var end := head.find(10)
	if end <= PREFIX.length() or head[end - 1] != 44:
		return {}
	var line := head.slice(0, end - 1).get_string_from_utf8()
	var json := JSON.new()
	if not line.begins_with(PREFIX) or json.parse(line.substr(PREFIX.length())) != OK:
		return {}
	var entry = json.data
	if not entry is Dictionary or entry.get("id") != HEADER_ID or not entry.get("metadata") is Dictionary:
		return {}
	var info: Dictionary = entry.metadata
	if not info.get("town_name") is String or info.get("bytes") != file.get_length() - end - 1:
		return {}
	for key in ["created_at", "modified_at"]:
		if not info.get(key) is float or info[key] < 0 or info[key] != floor(info[key]):
			return {}
	return info


## 旧版没有摘要。分块从尾部定位原生 JSON 的镇名，重叠部分容纳跨块字段。
## 只解析带转义的字符串，不反序列化地物、工人和交通数组。
static func _legacy_name(file: FileAccess) -> String:
	file.seek(0)
	var start := file.get_buffer(mini(128, file.get_length())).get_string_from_ascii().strip_edges()
	var sorted_keys := start.begins_with('{"elements":[')
	if start.contains(HEADER_ID) or not (start.begins_with(PREFIX) or sorted_keys):
		return ""
	var end := file.get_length()
	var found_state := false
	var town := ""
	while end > 0:
		var offset := maxi(0, end - 65536)
		file.seek(offset)
		var bytes := file.get_buffer(end - offset)
		var text := bytes.get_string_from_ascii()
		if end == file.get_length() and not text.strip_edges().ends_with('],"version":1}' if sorted_keys else "]}"):
			return ""
		found_state = found_state or text.contains('"' + STATE_ID + '"')
		var at := text.find('"town_name":')
		if at >= 0:
			var begin := at + '"town_name":'.length()
			var finish := begin + 1
			while finish < mini(text.length(), begin + 512) and text[finish] != '"':
				finish += 2 if text[finish] == "\\" else 1
			if finish < text.length() and text[finish] == '"':
				var json := JSON.new()
				if json.parse(bytes.slice(begin, finish + 1).get_string_from_utf8()) == OK and json.data is String:
					town = json.data
		if found_state and not town.is_empty():
			return town
		if offset == 0:
			break
		end = offset + 512
	return "开拓者小镇" if found_state else ""


static func probe(path: String) -> Dictionary:
	var actual := committed_path(path)
	var row := {"path": path, "exists": FileAccess.file_exists(actual), "valid": false,
			"town_name": "", "created_at": 0, "modified_at": 0}
	if not row.exists:
		return row
	var file := FileAccess.open(actual, FileAccess.READ)
	if not file:
		return row
	var info := _info(file)
	if not info.is_empty():
		row.valid = true
		row.town_name = info.town_name
		row.created_at = int(info.created_at)
		row.modified_at = int(info.modified_at)
	else:
		row.town_name = _legacy_name(file)
		row.valid = not row.town_name.is_empty()
		row.modified_at = FileAccess.get_modified_time(actual)
	return row


## 历史仅认本热档独立目录内、文件名和摘要归属一致的快照。拒绝链接和任意外来文件。
static func history_dir(base_path: String) -> String:
	return base_path + ".history"


static func _history_owner(base_path: String, name: String) -> String:
	return base_path.sha256_text() + "/" + name


static func _history_files(base_path: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var folder := history_dir(base_path)
	var parent := DirAccess.open(folder.get_base_dir())
	if not parent or parent.is_link(folder.get_file()) or not parent.dir_exists(folder.get_file()):
		return rows
	var dir := DirAccess.open(folder)
	if not dir:
		return rows
	for name in dir.get_files():
		var key := name.trim_suffix(".commit")
		if key.length() != 29 or not key.begins_with("auto-") or not key.ends_with(".json") or not key.substr(5, 19).is_valid_int():
			continue
		var path := folder.path_join(key)
		var actual := committed_path(path)
		if actual.get_file() != name or dir.is_link(name):
			continue
		var file := FileAccess.open(actual, FileAccess.READ)
		if not file:
			continue
		var info := _info(file)
		if info.get("history") != _history_owner(base_path, key):
			continue
		rows.append({"path": path, "exists": true, "valid": true, "town_name": info.town_name,
				"created_at": int(info.created_at), "modified_at": int(info.modified_at)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.path > b.path)
	return rows


static func auto_slots(base_path: String) -> Array[Dictionary]:
	return _history_files(base_path)


static func new_history(base_path: String) -> Dictionary:
	var folder := history_dir(base_path)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
		return {}
	var parent := DirAccess.open(folder.get_base_dir())
	if not parent or parent.is_link(folder.get_file()):
		return {}
	var sequence := int(Time.get_unix_time_from_system() * 1000000.0)
	var rows := _history_files(base_path)
	if not rows.is_empty():
		sequence = maxi(sequence, rows[0].path.get_file().substr(5, 19).to_int() + 1)
	var name := "auto-%019d.json" % sequence
	var path := folder.path_join(name)
	for suffix in ["", ".commit", ".tmp"]:
		if FileAccess.file_exists(path + suffix) or DirAccess.dir_exists_absolute(path + suffix):
			return {}
	return {"path": path, "owner": _history_owner(base_path, name)}


## 只在新历史成功提交并能读到自己的摘要后轮换。至少保留最新一份，即使它单独超预算。
static func prune_history(base_path: String, published: String) -> void:
	var rows := _history_files(base_path)
	if rows.is_empty() or rows[0].path != published:
		return
	var total := 0
	for index in rows.size():
		var path: String = rows[index].path
		var actual := committed_path(path)
		var bytes := FileAccess.get_size(actual)
		if bytes < 0:
			return
		total += bytes
		if index > 0 and (index >= HISTORY_COUNT or total > HISTORY_BYTES):
			# 列举后可能发生提交归并，删除前核对实际文件的归属。
			var file := FileAccess.open(actual, FileAccess.READ)
			if file and _info(file).get("history") == _history_owner(base_path, path.get_file()):
				file.close()
				DirAccess.remove_absolute(ProjectSettings.globalize_path(actual))
