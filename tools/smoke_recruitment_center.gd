extends SceneTree

const WorkerNamePool = preload("res://src/economy/worker_name_pool.gd")
const EconomyClass = preload("res://src/economy/economy.gd")
const WorkerManagerClass = preload("res://src/world/worker_manager.gd")
const RoadTrafficTrackerClass = preload("res://src/world/road_traffic_tracker.gd")
const BuildGridClass = preload("res://src/world/build_grid.gd")


func _init() -> void:
	print("--- Smoke Test: Recruitment Center ---")
	
	# 1. 验证 100 姓名库规模与候选人生成
	var name_count := WorkerNamePool.NAMES.size()
	print("1. Name Pool Size: %d" % name_count)
	assert(name_count >= 100, "Name pool must contain at least 100 names, got %d" % name_count)

	var candidates := WorkerNamePool.generate_candidates(5)
	assert(candidates.size() == 5, "Candidate generator must return 5 candidates")
	for c in candidates:
		assert(c.has("name") and not str(c["name"]).is_empty(), "Candidate must have name")
		assert(int(c.get("cost", 0)) == 50, "Candidate cost must be 50 gold")
		print("   Candidate: [%s] (%s) - %d gold" % [c["name"], c["title"], c["cost"]])

	# 2. 验证经济系统金币扣除与校验逻辑
	var economy := EconomyClass.new()
	var initial_gold: int = int(economy.get_snapshot().get("gold", 0))
	print("2. Initial Gold: %d" % initial_gold)

	var check_cost := {"gold": 50}
	assert(economy.validate_affordability(check_cost)["ok"], "Initial gold (100) should afford 50 gold cost")

	var charge1 := economy.charge(check_cost)
	assert(charge1, "First 50 gold charge should succeed")
	var gold_after1: int = int(economy.get_snapshot().get("gold", 0))
	assert(gold_after1 == initial_gold - 50, "Gold should be reduced by 50, got %d" % gold_after1)

	var charge2 := economy.charge(check_cost)
	assert(charge2, "Second 50 gold charge should succeed")
	var gold_after2: int = int(economy.get_snapshot().get("gold", 0))
	assert(gold_after2 == 0, "Gold should be 0 after second charge")

	var charge3 := economy.charge(check_cost)
	assert(not charge3, "Third 50 gold charge should fail due to insufficient gold")

	# 3. 验证工人上限与 WorkerManager display_name
	print("3. Testing WorkerManager & Display Name")
	var grid := BuildGridClass.new()
	var traffic := RoadTrafficTrackerClass.new()
	var worker_mgr := WorkerManagerClass.new()
	worker_mgr.configure(grid, economy, traffic, null, null)

	var dummy_sprite := Sprite2D.new()
	var test_name := "张三"
	worker_mgr.register_worker("worker-test-1", dummy_sprite, Vector2i(10, 10), test_name)

	assert(worker_mgr.get_worker_count() == 1, "Worker count should be 1")
	var snap := worker_mgr.get_worker_snapshot("worker-test-1")
	assert(str(snap.get("display_name", "")) == test_name, "Registered worker display_name should match '%s', got '%s'" % [test_name, snap.get("display_name", "")])

	dummy_sprite.queue_free()

	print("RECRUITMENT_CENTER_SMOKE_OK")
	quit(0)
