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
		return a["queued_at"] < b["queued_at"]
	)
