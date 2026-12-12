extends RefCounted

## 工期按实际到岗工秒计，图集只决定哪些构件可见。
const STAGED_WORK_SECONDS := {0: 24.0, 13: 36.0}
const LEGACY_WORK_SECONDS := 4.0
const SHEET_SIDE := 5
const MATERIALS_READY := 5
const FINISHED := 24


static func work_seconds(definition_index: int) -> float:
	return STAGED_WORK_SECONDS.get(definition_index, LEGACY_WORK_SECONDS)


static func is_staged(definition_index: int) -> bool:
	return STAGED_WORK_SECONDS.has(definition_index)


## 只在显示时吸收整数百分比下方的浮点尾差。未达到终点时最多显示 99%。
static func display_percent(ratio: float) -> int:
	if ratio >= 1.0:
		return 100
	return clampi(floori(ratio * 100.0 + 1e-12), 0, 99)


static func sheet_path(view_path: String) -> String:
	return "res://assets/processed/main/building/construction/" + view_path.get_file()


## 未齐料时只显示已签收的材料。加工厂允许石材先到。
static func material_frame(definition_index: int, delivered: Dictionary, cost: Dictionary) -> int:
	var wood := int(delivered.get("wood", 0))
	if definition_index == 13:
		if int(delivered.get("stone", 0)) > 0:
			return 4 if wood > 0 else 3
		if wood > 0:
			return 2 if wood >= int(cost.wood) else 1
		return 0
	if wood == 0:
		return 0
	# 住宅第一件木材即可见，其后每四分之一用量增加一堆。
	return 1 + floori(4.0 * wood / int(cost.wood))


static func assembly_frame(progress: float) -> int:
	if progress >= 1.0:
		return FINISHED
	return mini(FINISHED - 1, MATERIALS_READY + floori((FINISHED - MATERIALS_READY) * progress))
