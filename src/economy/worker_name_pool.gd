class_name WorkerNamePool
extends RefCounted

## 100+ 工人随机姓名库
const NAMES: Array[String] = [
	"张伟", "王芳", "李伟", "王秀英", "李秀英", "李娜", "张秀英", "刘伟", "张敏", "李静",
	"张丽", "王静", "王丽", "李强", "张静", "李敏", "王敏", "王磊", "李军", "刘洋",
	"王勇", "张勇", "王杰", "张磊", "王强", "刘敏", "张杰", "李杰", "张涛", "刘杰",
	"李涛", "王涛", "李明", "张军", "王超", "王秀兰", "李霞", "刘强", "张秀兰", "王平",
	"王刚", "王辉", "李平", "刘芳", "张平", "李辉", "张刚", "李玲", "李桂英", "刘涛",
	"赵敏", "赵强", "赵军", "赵杰", "赵磊", "赵涛", "赵勇", "赵平", "赵辉", "赵刚",
	"孙伟", "孙芳", "孙强", "孙杰", "孙磊", "孙涛", "孙勇", "孙平", "孙辉", "孙刚",
	"周伟", "周芳", "周强", "周杰", "周磊", "周涛", "周勇", "周平", "周辉", "周刚",
	"吴伟", "吴芳", "吴强", "吴杰", "吴磊", "吴涛", "吴勇", "吴平", "吴辉", "吴刚",
	"郑伟", "郑芳", "郑强", "郑杰", "郑磊", "郑涛", "郑勇", "郑平", "郑辉", "郑刚",
	"陈明", "陈浩", "陈晨", "陈华", "陈龙", "林冲", "林峰", "林静", "黄勇", "黄超"
]

const TITLES: Array[String] = [
	"初级采矿工", "镇区搬运工", "资深建筑师", "能干的农工", "熟练冶炼工",
	"勤奋杂工", "矿山护卫", "勘探能手", "经验搬运工", "能干的厨工"
]


## 随机获取一个未使用的名字
static func get_random_name(used_names: Array = []) -> String:
	var candidates: Array[String] = []
	for n in NAMES:
		if not used_names.has(n):
			candidates.append(n)
	if candidates.is_empty():
		return NAMES[randi() % NAMES.size()]
	return candidates[randi() % candidates.size()]


## 生成一组招聘候选人（默认5名）
static func generate_candidates(count: int = 5, used_names: Array = []) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var available: Array[String] = []
	for n in NAMES:
		if not used_names.has(n):
			available.append(n)
	if available.size() < count:
		available = NAMES.duplicate()
	
	available.shuffle()
	var actual_count := mini(count, available.size())
	for i in range(actual_count):
		var name_val: String = available[i]
		var title_val: String = TITLES[randi() % TITLES.size()]
		result.append({
			"id": "candidate_%d_%d" % [Time.get_ticks_msec(), i],
			"name": name_val,
			"title": title_val,
			"cost": 50,
			"category": "普通工人" if i % 2 == 0 else "特种工匠"
		})
	return result
