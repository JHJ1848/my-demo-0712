extends RefCounted

const MINE_ART_DIR := "res://assets/processed/mine/foundation/"


# 同一正交相机输出的四向图，底座中心 (160, 202.16)，投影宽 284px。
# MODELS 同时定义有配套工作图集的建筑。静态住宅只共用模型投影。
const MODELS := {1: "farm", 2: "kitchen", 14: "foundry", 15: "market", 16: "workshop", 17: "ranch"}


static func is_model(path: String) -> bool:
	var base := path.get_file().get_basename().get_slice("-r", 0)
	return base in MODELS.values() or (base == "item-001" and path.get_base_dir() == "res://assets/processed/main/building")


## 基础建筑目录保持稳定编号，默认与旧档迁移后的石矿配方一致。
static func building_path(definition_index: int, production_id: String = "") -> String:
	if MODELS.has(definition_index):
		return "res://assets/processed/main/building/%s.png" % MODELS[definition_index]
	match definition_index:
		0:
			return "res://assets/processed/main/building/item-001.png"
		13:
			return "res://assets/processed/main/building/lumberjack.png"
		10:
			match production_id:
				"iron_mining":
					return MINE_ART_DIR + "iron-mine.png"
				"coal_mining":
					return MINE_ART_DIR + "coal-mine.png"
				_:
					return MINE_ART_DIR + "stone-mine.png"
	return ""
