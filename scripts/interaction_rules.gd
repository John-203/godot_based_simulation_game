extends Node
class_name InteractionRules

# ==================================================
# InteractionRules
# --------------------------------------------------
# 负责：
# 1. mode / purpose 的注册与合法性检查
# 2. 不同 stage 下可用 moves 的定义
# 3. 为 interaction_scene 提供查询接口
#
# 当前不负责：
# - 数值结算
# - NPC 决策
# - 文本生成
# - tone 导出
# ==================================================


# =====================
# 互动定义表
# =====================
# 结构：
# {
#   "social": {
#       "purposes": ["closeness", "comfort", "mock"],
#       "stages": {
#           "opening": [...],
#           "response": [...],
#           "exchange": [...],
#           "closing": [...]
#       }
#   },
#   ...
# }

var interaction_defs: Dictionary = {}


# ==================================================
# 初始化
# ==================================================

func _ready() -> void:
	_build_default_defs()


func _build_default_defs() -> void:
	interaction_defs = {
		"social": {
			"purposes": ["closeness", "comfort", "mock"],
			"stages": {
				"opening": ["approach", "hesitate", "end"],
				"response": ["respond", "resist", "question", "end"],
				"exchange": ["advance", "soften", "press", "end"],
				"closing": ["end"]
			}
		},
		"resource_exchange": {
			"purposes": ["give", "request"],
			"stages": {
				"opening": ["propose", "hesitate", "end"],
				"response": ["accept", "refuse", "question", "end"],
				"exchange": ["insist", "soften", "accept", "refuse", "end"],
				"closing": ["end"]
			}
		}
	}


# ==================================================
# mode / purpose 查询
# ==================================================

func get_all_modes() -> Array[String]:
	var result: Array[String] = []
	for key in interaction_defs.keys():
		result.append(String(key))
	return result


func get_purposes(mode: String) -> Array[String]:
	if not is_valid_mode(mode):
		return []

	var raw = interaction_defs[mode].get("purposes", [])
	var result: Array[String] = []
	for item in raw:
		result.append(String(item))
	return result


func is_valid_mode(mode: String) -> bool:
	return interaction_defs.has(mode)


func is_valid_purpose(mode: String, purpose: String) -> bool:
	if not is_valid_mode(mode):
		return false
	return purpose in get_purposes(mode)


# ==================================================
# stage / move 查询
# ==================================================

func get_available_moves(session_state: Dictionary) -> Array[String]:
	if session_state.is_empty():
		return []

	var mode = String(session_state.get("mode", ""))
	var stage = String(session_state.get("stage", ""))

	if not is_valid_mode(mode):
		return []

	var stage_defs = interaction_defs[mode].get("stages", {})
	if not stage_defs.has(stage):
		return []

	var raw = stage_defs[stage]
	var result: Array[String] = []
	for item in raw:
		result.append(String(item))
	return result


func is_valid_move(session_state: Dictionary, move: String) -> bool:
	return move in get_available_moves(session_state)


# ==================================================
# 可选：描述接口（以后 UI 可用）
# ==================================================

func get_move_label(move: String) -> String:
	match move:
		"approach":
			return "接近"
		"hesitate":
			return "犹豫"
		"end":
			return "结束"

		"respond":
			return "回应"
		"resist":
			return "抗拒"
		"question":
			return "追问"

		"advance":
			return "推进"
		"soften":
			return "缓和"
		"press":
			return "施压"

		"propose":
			return "提出"
		"accept":
			return "接受"
		"refuse":
			return "拒绝"
		"insist":
			return "坚持"

	return move


func get_mode_label(mode: String) -> String:
	match mode:
		"social":
			return "交流"
		"resource_exchange":
			return "资源交换"
	return mode


func get_purpose_label(mode: String, purpose: String) -> String:
	match mode:
		"social":
			match purpose:
				"closeness":
					return "亲近"
				"comfort":
					return "安慰"
				"mock":
					return "嘲讽"

		"resource_exchange":
			match purpose:
				"give":
					return "赠与"
				"request":
					return "索取"

	return purpose
