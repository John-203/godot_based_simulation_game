extends Node
class_name GameState

# =====================
# 时间
# =====================

var day: int = 1
var phase_index: int = 0
var phases: Array[String] = ["Breakfast", "Morning", "Lunch", "Afternoon", "Dinner", "Night"]

# =====================
# 群体状态
# =====================

var food: int = 10
var facility: float = 0.5	# 避难所整体设施水平，未来可由具体设施配置推导
var medicine: int = 3
var hope: float = 0.2

# =====================
# 玩家控制
# =====================

var current_player_id: String = ""

# =====================
# 角色集合
# =====================

var characters: Dictionary[String, CharacterData] = {}

# =====================
# 时间相关
# =====================

func get_current_phase() -> String:
	return phases[phase_index]

func next_phase() -> bool:
	phase_index += 1
	if phase_index >= phases.size():
		phase_index = 0
		day += 1
		return true
	return false

# =====================
# 角色管理
# =====================

func add_character(character: CharacterData) -> void:
	characters[character.id] = character

func get_character(character_id: String) -> CharacterData:
	return characters.get(character_id)

func get_all_character_ids() -> Array[String]:
	return characters.keys()

# =====================
# 玩家相关
# =====================

func set_current_player(character_id: String) -> void:
	current_player_id = character_id

func get_current_player() -> CharacterData:
	return get_character(current_player_id)

# =====================
# 工具函数
# =====================

func clamp_values() -> void:
	facility = clamp(facility, 0.0, 1.0)
	hope = clamp(hope, -1.0, 1.0)

	if food < 0:
		food = 0

	if medicine < 0:
		medicine = 0
