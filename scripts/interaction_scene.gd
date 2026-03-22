extends Node
class_name InteractionScene

# ==================================================
# InteractionScene
# --------------------------------------------------
# 只负责“交流会话”的状态推进，不负责：
# - 具体规则定义
# - NPC 如何选项
# - 数值结算
# - 文本生成
#
# 这个脚本的职责：
# 1. 保存一次 interaction session 的上下文
# 2. 管理阶段推进
# 3. 区分当前轮到谁行动
# 4. 提供统一的状态读取接口
# 5. 记录会话历史
# 6. 向 InteractionRules 请求当前可选 moves
# ==================================================


# =====================
# 依赖
# =====================

var rules: InteractionRules = null


# =====================
# 会话是否激活
# =====================

var is_active: bool = false


# =====================
# 发起层输入
# =====================

var actor_id: String = ""
var target_id: String = ""
var mode: String = ""
var purpose: String = ""


# =====================
# 会话流程状态
# =====================

# idle -> opening -> response -> exchange -> closing -> ended
var stage: String = "idle"

var current_actor_id: String = ""
var current_target_id: String = ""

var turn_index: int = 0
## exchange 阶段最多循环的次数（不包含 opening / response / closing）
var max_exchange_rounds: int = 2

var waiting_for_input: bool = false
var closing_requested: bool = false


# =====================
# 会话历史
# =====================

var history: Array[Dictionary] = []


# =====================
# 会话结果缓存
# =====================

var result_payload: Dictionary = {}


# ==================================================
# 初始化
# ==================================================

func setup(p_rules: InteractionRules) -> void:
	rules = p_rules


# ==================================================
# 会话启动
# ==================================================

func start_session(
	p_actor_id: String,
	p_target_id: String,
	p_mode: String,
	p_purpose: String,
	p_max_exchange_rounds: int = 2
) -> Dictionary:
	if rules == null:
		return _failure("rules_not_set")

	if is_active:
		return _failure("session_already_active")

	if p_actor_id == "" or p_target_id == "":
		return _failure("invalid_actor_or_target")

	if p_actor_id == p_target_id:
		return _failure("same_actor_and_target")

	if not rules.is_valid_mode(p_mode):
		return _failure("invalid_mode")

	if not rules.is_valid_purpose(p_mode, p_purpose):
		return _failure("invalid_purpose")

	_reset_session()

	actor_id = p_actor_id
	target_id = p_target_id
	mode = p_mode
	purpose = p_purpose

	max_exchange_rounds = max(1, p_max_exchange_rounds)

	is_active = true
	stage = "opening"
	turn_index = 1

	current_actor_id = actor_id
	current_target_id = target_id

	waiting_for_input = true
	closing_requested = false

	_record("session_started", "interaction session started")

	return {
		"success": true,
		"type": "interaction_session_started",
		"state": get_session_state(),
		"available_moves": get_available_moves()
	}


# ==================================================
# 状态读取
# ==================================================

func get_session_state() -> Dictionary:
	return {
		"is_active": is_active,
		"actor_id": actor_id,
		"target_id": target_id,
		"mode": mode,
		"purpose": purpose,
		"stage": stage,
		"turn_index": turn_index,
		"max_exchange_rounds": max_exchange_rounds,
		"current_actor_id": current_actor_id,
		"current_target_id": current_target_id,
		"waiting_for_input": waiting_for_input,
		"closing_requested": closing_requested,
		"is_finished": stage == "ended",
		"history_size": history.size()
	}


func get_history() -> Array[Dictionary]:
	return history.duplicate(true)


func get_available_moves() -> Array[String]:
	if rules == null:
		return []
	return rules.get_available_moves(get_session_state())


func is_finished() -> bool:
	return stage == "ended"


func is_waiting_for_input() -> bool:
	return is_active and waiting_for_input


func should_wait_for_player(player_id: String) -> bool:
	return is_active and waiting_for_input and current_actor_id == player_id


# ==================================================
# 推进接口
# ==================================================

func submit_move(move: String, note: String = "") -> Dictionary:
	if rules == null:
		return _failure("rules_not_set")

	if not is_active:
		return _failure("session_not_active")

	if stage == "ended":
		return _failure("session_already_ended")

	if not waiting_for_input:
		return _failure("session_not_waiting_for_input")

	if not rules.is_valid_move(get_session_state(), move):
		return _failure("invalid_move_for_current_stage")

	_record(move, note)
	waiting_for_input = false

	return _advance_state_after_move(move)


func advance_without_move(note: String = "") -> Dictionary:
	if not is_active:
		return _failure("session_not_active")

	if stage == "ended":
		return _failure("session_already_ended")

	_record("auto_advance", note)
	waiting_for_input = false

	return _advance_state_after_move("auto_advance")


func request_closing() -> void:
	if not is_active:
		return
	closing_requested = true


func force_end(note: String = "force_end") -> Dictionary:
	if not is_active:
		return _failure("session_not_active")

	stage = "ended"
	is_active = false
	waiting_for_input = false

	_record("force_end", note)

	result_payload = {
		"success": true,
		"type": "interaction_session_ended",
		"reason": "forced",
		"state": get_session_state(),
		"history": get_history()
	}
	return result_payload


# ==================================================
# 内部状态推进
# ==================================================

func _advance_state_after_move(move: String) -> Dictionary:
	# 统一处理提前结束
	if move == "end" and stage != "closing" and stage != "ended":
		stage = "closing"
		waiting_for_input = true

		return {
			"success": true,
			"type": "interaction_session_advanced",
			"state": get_session_state(),
			"available_moves": get_available_moves()
		}

	match stage:
		"opening":
			stage = "response"
			_swap_roles()
			waiting_for_input = true

		"response":
			stage = "exchange"
			_swap_roles()
			waiting_for_input = true

		"exchange":
			if closing_requested or turn_index >= max_exchange_rounds:
				stage = "closing"
				waiting_for_input = true
			else:
				_swap_roles()
				turn_index += 1
				waiting_for_input = true

		"closing":
			stage = "ended"
			is_active = false
			waiting_for_input = false

			result_payload = {
				"success": true,
				"type": "interaction_session_ended",
				"reason": "normal",
				"state": get_session_state(),
				"history": get_history()
			}
			return result_payload

		_:
			return _failure("invalid_stage")

	return {
		"success": true,
		"type": "interaction_session_advanced",
		"state": get_session_state(),
		"available_moves": get_available_moves()
	}


# ==================================================
# 工具
# ==================================================

func _swap_roles() -> void:
	var temp = current_actor_id
	current_actor_id = current_target_id
	current_target_id = temp


func _record(move: String, note: String) -> void:
	history.append({
		"turn": turn_index,
		"stage": stage,
		"actor": current_actor_id,
		"target": current_target_id,
		"move": move,
		"note": note
	})


func _reset_session() -> void:
	is_active = false

	actor_id = ""
	target_id = ""
	mode = ""
	purpose = ""

	stage = "idle"
	current_actor_id = ""
	current_target_id = ""

	turn_index = 0
	max_exchange_rounds = 2

	waiting_for_input = false
	closing_requested = false

	history.clear()
	result_payload.clear()


func _failure(reason: String) -> Dictionary:
	return {
		"success": false,
		"type": "interaction_session",
		"reason": reason
	}
