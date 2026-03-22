extends Node
class_name NpcInteractionPolicy

# ==================================================
# NpcInteractionPolicy
# --------------------------------------------------
# 职责：
# 1. 在 interaction session 中，为 NPC 选择当前 step 的 move
# 2. 只处理“互动中的决策”
#
# 不负责：
# - NPC 是否主动发起互动
# - NPC 选择谁作为 target
# - mode / purpose 的发起规划
# - interaction scene 的状态推进
# - 数值结算
# ==================================================


# =====================
# 依赖
# =====================

var rules: InteractionRules = null
var game_state = null


# =====================
# 可调参数
# =====================

# 为了避免永远机械地选同一个 move，可以保留一点随机性
# 0.0 = 完全按最高分选
# 1.0 = 随机扰动较明显
var randomness: float = 0.15

# 当只有 end 时，直接结束
var prefer_end_when_only_option: bool = true


# ==================================================
# 初始化
# ==================================================

func setup(p_rules: InteractionRules, p_game_state) -> void:
	rules = p_rules
	game_state = p_game_state


# ==================================================
# 外部主入口
# ==================================================

func choose_move(session_state: Dictionary, available_moves: Array[String]) -> String:
	if session_state.is_empty():
		return "end"

	if available_moves.is_empty():
		return "end"

	if prefer_end_when_only_option and available_moves.size() == 1:
		return available_moves[0]

	var context = _build_context(session_state, available_moves)
	var scored_moves = _score_moves(session_state, available_moves, context)
	return _pick_best_move(scored_moves, available_moves)


# ==================================================
# 上下文构建
# ==================================================

func _build_context(session_state: Dictionary, available_moves: Array[String]) -> Dictionary:
	var current_actor_id = String(session_state.get("current_actor_id", ""))
	var current_target_id = String(session_state.get("current_target_id", ""))
	var mode = String(session_state.get("mode", ""))
	var purpose = String(session_state.get("purpose", ""))
	var stage = String(session_state.get("stage", ""))

	var actor = _get_character(current_actor_id)
	var target = _get_character(current_target_id)

	var actor_favor_to_target := 0.0
	var target_favor_to_actor := 0.0

	if actor != null:
		actor_favor_to_target = actor.get_favor(current_target_id)
	if target != null:
		target_favor_to_actor = target.get_favor(current_actor_id)

	var actor_stress := 0.0
	var target_stress := 0.0
	var actor_extroversion := 0.0
	var actor_altruism := 0.0
	var actor_rationality := 0.0

	if actor != null:
		actor_stress = actor.stress
		actor_extroversion = actor.extroversion
		actor_altruism = actor.altruism
		actor_rationality = actor.rationality

	if target != null:
		target_stress = target.stress

	return {
		"actor_id": current_actor_id,
		"target_id": current_target_id,
		"mode": mode,
		"purpose": purpose,
		"stage": stage,
		"available_moves": available_moves,

		"actor": actor,
		"target": target,

		"actor_favor_to_target": actor_favor_to_target,
		"target_favor_to_actor": target_favor_to_actor,

		"actor_stress": actor_stress,
		"target_stress": target_stress,

		"actor_extroversion": actor_extroversion,
		"actor_altruism": actor_altruism,
		"actor_rationality": actor_rationality
	}

# ==================================================
# 打分逻辑
# ==================================================

func _score_moves(
	session_state: Dictionary,
	available_moves: Array[String],
	context: Dictionary
) -> Dictionary:
	var result := {}

	for move in available_moves:
		var score = 0.0

		# 1. 通用基础偏好
		score += _score_generic(move, context)

		# 2. 按 mode 区分
		match String(context.get("mode", "")):
			"social":
				score += _score_social_move(move, context)

			"resource_exchange":
				score += _score_resource_move(move, context)

		# 3. 按 stage 微调
		score += _score_stage_adjustment(move, context)

		# 4. 加一点随机扰动，避免太死板
		score += randf_range(-randomness, randomness)

		result[move] = score

	return result

func _score_generic(move: String, context: Dictionary) -> float:
	var score := 0.0

	var actor_stress = float(context.get("actor_stress", 0.0))
	var actor_favor = float(context.get("actor_favor_to_target", 0.0))
	var altruism = float(context.get("actor_altruism", 0.0))
	var rationality = float(context.get("actor_rationality", 0.0))

	match move:
		"end":
			# 压力高时更容易想结束
			score += actor_stress * 0.8
			# 理性高时，在关系差或没必要时更愿意收束
			score += rationality * 0.2
			if actor_favor > 0.3:
				score -= 0.2

		"soften":
			score += altruism * 0.6
			score += max(actor_favor, 0.0) * 0.4

		"press":
			score += max(-actor_favor, 0.0) * 0.8
			score += actor_stress * 0.4

		"question":
			score += rationality * 0.5

		"resist":
			score += max(-actor_favor, 0.0) * 0.6
			score += actor_stress * 0.3

	return score

func _score_social_move(move: String, context: Dictionary) -> float:
	var score := 0.0

	var purpose = String(context.get("purpose", ""))
	var actor_favor = float(context.get("actor_favor_to_target", 0.0))
	var target_stress = float(context.get("target_stress", 0.0))
	var extroversion = float(context.get("actor_extroversion", 0.0))
	var altruism = float(context.get("actor_altruism", 0.0))

	match purpose:
		"closeness":
			match move:
				"approach", "advance":
					score += 0.6
					score += extroversion * 0.4
					score += max(actor_favor, 0.0) * 0.5

				"soften":
					score += 0.4
					score += altruism * 0.3

				"press":
					score -= 0.4

				"hesitate":
					score -= 0.1

		"comfort":
			match move:
				"approach", "advance", "respond":
					score += 0.4
					score += altruism * 0.6
					score += target_stress * 0.5

				"soften":
					score += 0.7
					score += altruism * 0.5

				"press":
					score -= 0.6

		"mock":
			match move:
				"press":
					score += 0.8
					score += max(-actor_favor, 0.0) * 0.6

				"advance":
					score += 0.4

				"soften":
					score -= 0.3

	return score

func _score_resource_move(move: String, context: Dictionary) -> float:
	var score := 0.0

	var purpose = String(context.get("purpose", ""))
	var actor_favor = float(context.get("actor_favor_to_target", 0.0))
	var altruism = float(context.get("actor_altruism", 0.0))
	var rationality = float(context.get("actor_rationality", 0.0))

	match purpose:
		"give":
			match move:
				"propose":
					score += 0.5
					score += altruism * 0.5

				"accept":
					score += 0.3

				"soften":
					score += 0.4
					score += rationality * 0.2

				"refuse":
					score -= 0.4

		"request":
			match move:
				"propose", "insist":
					score += 0.4
					score += rationality * 0.2

				"question":
					score += 0.3

				"accept":
					score += max(actor_favor, 0.0) * 0.4

				"refuse":
					score += max(-actor_favor, 0.0) * 0.5

	return score

func _score_stage_adjustment(move: String, context: Dictionary) -> float:
	var score := 0.0
	var stage = String(context.get("stage", ""))

	match stage:
		"opening":
			if move in ["approach", "propose"]:
				score += 0.2
			if move == "end":
				score -= 0.1

		"response":
			if move in ["respond", "question", "accept", "refuse"]:
				score += 0.2

		"exchange":
			if move in ["advance", "soften", "press", "insist"]:
				score += 0.2

		"closing":
			if move == "end":
				score += 1.0

	return score

# ==================================================
# 选择最终 move
# ==================================================

func _pick_best_move(scored_moves: Dictionary, fallback_moves: Array[String]) -> String:
	if scored_moves.is_empty():
		if fallback_moves.is_empty():
			return "end"
		return fallback_moves[0]

	var best_move := ""
	var best_score := -INF

	for move in scored_moves.keys():
		var score = float(scored_moves[move])
		if score > best_score:
			best_score = score
			best_move = String(move)

	if best_move == "":
		return fallback_moves[0]

	return best_move

# ==================================================
# 工具
# ==================================================

func _get_character(character_id: String):
	if game_state == null:
		return null
	if not game_state.has_method("get_character"):
		return null
	return game_state.get_character(character_id)
