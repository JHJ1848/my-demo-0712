class_name TaskStrategyPriority
extends TaskStrategy

var type_priority := {
	"supply": 1,
	"construct_build": 2,
	"construct_haul": 3,
	"gather": 4
}


func sort_tasks(tasks: Array) -> void:
	tasks.sort_custom(func(a, b): 
		var pa = type_priority.get(a["type"], 10)
		var pb = type_priority.get(b["type"], 10)
		if pa != pb:
			return pa < pb
		if a["type"] == "gather" and b["type"] == "gather":
			var left: Dictionary = a["extra"]
			var right: Dictionary = b["extra"]
			for key in ["negative_shortfall", "stock", "base_distance"]:
				if left.get(key, 0) != right.get(key, 0):
					return left.get(key, 0) < right.get(key, 0)
			return a["target_id"] < b["target_id"]
		return a["queued_at"] < b["queued_at"]
	)
