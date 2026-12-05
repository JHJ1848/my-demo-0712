extends RefCounted

const WINDOWS := [5, 10, 30]
var gained := {}
var spent := {}
var _previous_gained := {}
var _previous_spent := {}
# 最近 30 个模拟秒的实际收支，各方向独立；写入位置指向最老的样本。
var _buckets: Array = []
var _cursor := 0
var rates := {}


func record(totals: Dictionary, goods: Dictionary) -> void:
	for key in goods:
		totals[key] = int(totals.get(key, 0)) + int(goods[key])


func sample(keys: Array) -> void:
	var income := {}
	var expense := {}
	for key in keys:
		var gain := int(gained.get(key, 0)) - int(_previous_gained.get(key, 0))
		var spend := int(spent.get(key, 0)) - int(_previous_spent.get(key, 0))
		if gain != 0:
			income[key] = gain
		if spend != 0:
			expense[key] = spend
	_previous_gained = gained.duplicate()
	_previous_spent = spent.duplicate()
	var bucket := [income, expense]
	if _buckets.size() < 30:
		_buckets.append(bucket)
	else:
		_buckets[_cursor] = bucket
	_cursor = (_cursor + 1) % 30
	_rebuild_rates(keys)


func _rebuild_rates(keys: Array) -> void:
	for key in keys:
		var row := {}
		var gains := 0
		var spends := 0
		for age in range(1, 31):
			if age <= _buckets.size():
				var bucket: Array = _buckets[posmod(_cursor - age, _buckets.size())]
				gains += int(bucket[0].get(key, 0))
				spends += int(bucket[1].get(key, 0))
			if age in WINDOWS:
				row["gain_rate_%d" % age] = float(gains) / age
				row["spend_rate_%d" % age] = float(spends) / age
		rates[key] = row


func snapshot(keys: Array) -> Dictionary:
	var result := rates.duplicate(true)
	for key in keys:
		result[key]["gained_total"] = int(gained.get(key, 0))
		result[key]["spent_total"] = int(spent.get(key, 0))
	return result


func export_state() -> Dictionary:
	return {"gained": gained.duplicate(), "spent": spent.duplicate(), "previous_gained": _previous_gained.duplicate(), "previous_spent": _previous_spent.duplicate(), "buckets": _buckets.duplicate(true), "cursor": _cursor}


func import_state(state: Dictionary, keys: Array) -> void:
	gained = state.get("gained", {}).duplicate()
	spent = state.get("spent", {}).duplicate()
	_previous_gained = state.get("previous_gained", {}).duplicate()
	_previous_spent = state.get("previous_spent", {}).duplicate()
	_buckets = state.get("buckets", []).duplicate(true)
	_cursor = int(state.get("cursor", 0))
	_rebuild_rates(keys)
