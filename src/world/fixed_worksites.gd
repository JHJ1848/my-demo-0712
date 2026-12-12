extends RefCounted

## 固定关系独立于当前任务。读档时先登记工号，工人和在途运单随后恢复。
var by_worker: Dictionary[String, int] = {}


func ids_at(site: int) -> Array[String]:
	var ids: Array[String] = []
	for id in by_worker:
		if by_worker[id] == site:
			ids.append(id)
	return ids


func other_count(workers: Dictionary, site: int, except_id: String) -> int:
	var count := 0
	for id in workers:
		if id != except_id and by_worker.get(id, workers[id].worksite_id) == site:
			count += 1
	return count


func staff(workers: Dictionary, site: int) -> Array[Dictionary]:
	var fixed: Array[Dictionary] = []
	var temporary: Array[Dictionary] = []
	for id in workers:
		var worker: Dictionary = workers[id]
		if by_worker.get(id, worker.worksite_id) != site:
			continue
		var reserved := by_worker.has(id)
		var list := fixed if reserved else temporary
		list.append({"id": id, "display_name": worker.display_name,
			"avatar_index": int(worker.sprite.get_meta("avatar_index", 0)), "fixed": reserved})
	fixed.append_array(temporary)
	return fixed


## 经济按建材、指定存仓、配方顺序卸货。混合需求先由兼职送，避免驻厂工人去运升级材料。
static func is_input(job: Dictionary, building: Dictionary, cycles: int) -> bool:
	if job.source < 0:
		return false
	if job.get("market_sale", false):
		return true
	if building.id == "market":
		return false
	var rate: int = building.upkeep_per_second.get(job.resource, 0)
	var missing := rate * cycles - int(building.input_inventory.get(job.resource, 0))
	return rate > 0 and job.needed == missing
