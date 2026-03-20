extends Resource
class_name CharacterData

# =====================
# 基本信息
# =====================

@export var id: String
@export var display_name: String = "Unknown"

enum Sex {
	MALE,
	FEMALE
}
@export var sex: Sex
@export_range(0, 100) var age: int = 20

# =====================
# 性格（-1 ~ 1）
# =====================

@export var extroversion: float = 0.0
@export var altruism: float = 0.0
@export var rationality: float = 0.0

# =====================
# 状态（0 ~ 1）
# =====================

@export var satiety: float = 1.0
@export var energy: float = 1.0
@export var health: float = 1.0		# 总体健康指标，未来可由疾病/受伤/疲劳等子状态推导
@export var stress: float = 0.0

# =====================
# 关系
# =====================

var favor: Dictionary[String, float] = {}  # target_id -> favor
@export var reputation: float = 0.0

# =====================
# 记忆（先简单）
# =====================

var memories: Array = []
# memory structure:
# {
#   "type": String,
#   "target": String,
#   "value": float,
#   "day": int
# }

# =====================
# 工具函数
# =====================

##将数值限定在设定区间内
func clamp_values():
	# 性格（-1 ~ 1）
	extroversion = clamp(extroversion, -1.0, 1.0)
	altruism = clamp(altruism, -1.0, 1.0)
	rationality = clamp(rationality, -1.0, 1.0)

	# 状态（0 ~ 1）
	satiety = clamp(satiety, 0.0, 1.0)
	energy = clamp(energy, 0.0, 1.0)
	health = clamp(health, 0.0, 1.0)
	stress = clamp(stress, 0.0, 1.0)

	# 关系
	reputation = clamp(reputation, -1.0, 1.0)

##初始化关系
func init_relations(all_ids: Array):
	for id in all_ids:
		if id != self.id:
			favor[id] = 0.0

##得到对目标角色好感
func get_favor(target_id: String) -> float:
	return favor.get(target_id, 0.0)

##变更对目标角色好感：alice.add_favor("bob_id", 0.1)
func add_favor(target_id: String, value: float):
	favor[target_id] = get_favor(target_id) + value
	favor[target_id] = clamp(favor[target_id], -1.0, 1.0)
