extends RefCounted

const MINE_ART_DIR := "res://assets/processed/mine/foundation/"


## 基础建筑目录保持稳定编号，默认与旧档迁移后的石矿配方一致。
static func building_path(definition_index: int, production_id: String = "") -> String:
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
