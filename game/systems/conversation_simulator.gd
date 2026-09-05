extends RefCounted
class_name ConversationSimulator

const RESPONSE_IDS := ["respond_openly", "listen_carefully", "keep_distance"]
const INTENT_IDS := ["share_feeling", "seek_support", "practical_talk", "confront_issue"]


func plan_player_conversation(state: ShelterState, target_id: String, intent_id: String) -> Dictionary:
	if intent_id not in INTENT_IDS:
		return {"error": "unknown_intent", "intent_id": intent_id}
	return _build_conversation(state, state.player_id, target_id, true, intent_id)


func plan_forced_conversation(state: ShelterState, initiator_id: String, target_id: String) -> Dictionary:
	return _build_conversation(state, initiator_id, target_id, false)


func plan_ai_action(state: ShelterState, initiator_id: String) -> Dictionary:
	var initiator: ShelterCharacter = state.character(initiator_id)
	var die := state.roll_d20()
	var modifier := roundi(
		initiator.extroversion * 4.0
		+ initiator.stress * 2.0
		+ absf(initiator.memory_bias("conversation")) * 2.0
	)
	var total := die + modifier
	if total < 10:
		return {
			"kind": "idle",
			"initiator_id": initiator_id,
			"action_roll": {"die": die, "modifier": modifier, "total": total, "difficulty": 10}
		}

	var target_pick := _pick_target(state, initiator)
	var conversation := _build_conversation(state, initiator_id, String(target_pick["id"]), false)
	conversation["action_roll"] = {"die": die, "modifier": modifier, "total": total, "difficulty": 10}
	conversation["target_roll"] = target_pick
	return conversation


func pick_ai_response(state: ShelterState, conversation: Dictionary) -> Dictionary:
	var initiator: ShelterCharacter = state.character(String(conversation["initiator_id"]))
	var responder: ShelterCharacter = state.character(String(conversation["target_id"]))
	var intent := String(conversation["intent"])
	var candidates: Array[Dictionary] = []
	for response_id in RESPONSE_IDS:
		var die := state.roll_d20()
		var modifier := _response_modifier(responder, initiator, intent, response_id)
		candidates.append({"id": response_id, "die": die, "modifier": modifier, "total": die + modifier})
	return _highest(candidates)


func resolve_conversation(state: ShelterState, conversation: Dictionary, response_id: String, response_roll: Dictionary = {}) -> Dictionary:
	if response_id not in RESPONSE_IDS:
		return {"error": "unknown_response", "response_id": response_id}

	var initiator: ShelterCharacter = state.character(String(conversation["initiator_id"]))
	var responder: ShelterCharacter = state.character(String(conversation["target_id"]))
	var die := state.roll_d20()
	var ability_modifier := roundi(initiator.social * 7.0)
	var state_modifier := roundi(-initiator.stress * 2.0)
	var relationship_modifier := roundi((initiator.get_favor(responder.id) + responder.get_favor(initiator.id)) * 2.0)
	var response_modifier: int = {
		"respond_openly": 3,
		"listen_carefully": 2,
		"keep_distance": -1
	}.get(response_id, 0)
	var difficulty := 11 + roundi(initiator.stress * 2.0)
	var total := die + ability_modifier + state_modifier + relationship_modifier + response_modifier
	var grade := _grade_roll(die, total - difficulty)
	var resolution := {
		"response_id": response_id,
		"response_roll": response_roll,
		"die": die,
		"ability_modifier": ability_modifier,
		"state_modifier": state_modifier,
		"relationship_modifier": relationship_modifier,
		"response_modifier": response_modifier,
		"difficulty": difficulty,
		"total": total,
		"grade": grade,
		"initiator_favor_delta": 0.0,
		"responder_favor_delta": 0.0,
		"effects": []
	}
	_apply_resolution(state, conversation, resolution)
	return resolution


func simulate_ai_conversation(state: ShelterState, conversation: Dictionary) -> Dictionary:
	var response_roll := pick_ai_response(state, conversation)
	return resolve_conversation(state, conversation, String(response_roll["id"]), response_roll)


func simulate_unattended_phase(state: ShelterState) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for character in state.all_characters():
		if state.has_acted(character.id):
			continue
		var action := plan_ai_action(state, character.id)
		state.mark_action_spent(character.id)
		if String(action["kind"]) == "idle":
			resolve_idle(state, character.id)
			records.append({"action": action})
			continue
		var resolution := simulate_ai_conversation(state, action)
		records.append({"action": action, "resolution": resolution})
	return records


func resolve_idle(state: ShelterState, character_id: String) -> String:
	var character: ShelterCharacter = state.character(character_id)
	character.stress -= 0.035
	character.clamp_values()
	return "%s没有找任何人交谈。短暂的独处让压力下降了 4%%。" % character.display_name


func _build_conversation(
		state: ShelterState,
		initiator_id: String,
		target_id: String,
		player_selected_target: bool,
		player_selected_intent: String = ""
	) -> Dictionary:
	var initiator: ShelterCharacter = state.character(initiator_id)
	var intent_pick := (
		{
			"id": player_selected_intent,
			"die": 0,
			"modifier": 0,
			"total": 0,
			"player_selected": true,
		}
		if not player_selected_intent.is_empty()
		else _pick_intent(state, initiator, target_id)
	)
	return {
		"kind": "conversation",
		"id": "conversation_d%d_p%d_%s_%s" % [state.day, state.phase_index, initiator_id, target_id],
		"initiator_id": initiator_id,
		"target_id": target_id,
		"intent": intent_pick["id"],
		"intent_roll": intent_pick,
		"player_selected_target": player_selected_target,
		"player_selected_intent": not player_selected_intent.is_empty(),
		"action_roll": {},
		"target_roll": {}
	}


func _pick_target(state: ShelterState, initiator: ShelterCharacter) -> Dictionary:
	var candidates: Array[Dictionary] = []
	for target in state.all_characters():
		if target.id == initiator.id:
			continue
		var die := state.roll_d20()
		var favor := initiator.get_favor(target.id)
		var modifier := roundi(
			absf(favor) * 3.0
			+ maxf(favor, 0.0) * 2.0
			+ absf(initiator.memory_bias("conversation", target.id)) * 3.0
		)
		candidates.append({"id": target.id, "die": die, "modifier": modifier, "total": die + modifier})
	return _highest(candidates)


func _pick_intent(state: ShelterState, initiator: ShelterCharacter, target_id: String) -> Dictionary:
	var favor := initiator.get_favor(target_id)
	var candidates: Array[Dictionary] = []
	for intent_id in INTENT_IDS:
		var die := state.roll_d20()
		var modifier := 0
		match intent_id:
			"share_feeling":
				modifier = roundi(-initiator.rationality * 3.0 + initiator.extroversion * 2.0 + favor * 2.0)
			"seek_support":
				modifier = roundi(initiator.stress * 5.0 + favor * 3.0 - initiator.altruism)
			"practical_talk":
				modifier = roundi(initiator.rationality * 4.0 + initiator.social * 2.0 - initiator.stress)
			"confront_issue":
				modifier = roundi(-favor * 6.0 + initiator.extroversion * 2.0 + initiator.stress * 2.0 - initiator.altruism)
		candidates.append({"id": intent_id, "die": die, "modifier": modifier, "total": die + modifier})
	return _highest(candidates)


func _response_modifier(responder: ShelterCharacter, initiator: ShelterCharacter, intent: String, response_id: String) -> int:
	var favor := responder.get_favor(initiator.id)
	var modifier := 0.0
	match response_id:
		"respond_openly":
			modifier = responder.altruism * 3.0 + responder.extroversion * 2.0 + favor * 4.0 - responder.stress * 2.0
			if intent in ["share_feeling", "seek_support"]:
				modifier += 2.0
		"listen_carefully":
			modifier = responder.rationality * 2.0 + responder.altruism * 2.0 - responder.extroversion + favor * 2.0
			if intent == "practical_talk":
				modifier += 2.0
		"keep_distance":
			modifier = responder.stress * 3.0 - favor * 3.0 - responder.altruism + responder.rationality
			if intent == "confront_issue":
				modifier += 3.0
	return roundi(modifier)


func _apply_resolution(state: ShelterState, conversation: Dictionary, resolution: Dictionary) -> void:
	var initiator: ShelterCharacter = state.character(String(conversation["initiator_id"]))
	var responder: ShelterCharacter = state.character(String(conversation["target_id"]))
	var response_id := String(resolution["response_id"])
	var grade := String(resolution["grade"])
	var intent := String(conversation["intent"])
	var failed := grade in ["failure", "critical_failure"]
	var scale := _success_scale(grade)
	var initiator_delta := 0.0
	var responder_delta := 0.0
	var effects: Array = resolution["effects"]

	match response_id:
		"respond_openly":
			initiator_delta = 0.055 * scale if not failed else -0.025
			responder_delta = 0.045 * scale if not failed else -0.02
			initiator.stress += -0.055 * scale if not failed else 0.025
			responder.stress += -0.025 * scale if not failed else 0.015
			effects.append("双方都直接回应了这次接近。")
		"listen_carefully":
			initiator_delta = 0.065 * scale if not failed else -0.01
			responder_delta = 0.025 * scale if not failed else -0.005
			initiator.stress += -0.075 * scale if not failed else 0.01
			effects.append("发起者获得了表达空间，回应者暂时没有作出承诺。")
		"keep_distance":
			responder.stress -= 0.025
			if not failed:
				initiator_delta = 0.02 * maxf(initiator.rationality, 0.0) - 0.025 * maxf(-initiator.rationality, 0.0)
				responder_delta = 0.01 * maxf(responder.rationality, 0.0)
			else:
				initiator_delta = -0.045
				responder_delta = -0.02
				initiator.stress += 0.035
			effects.append("回应者保住了自己的空间，发起者必须消化这条界限。")

	if intent == "confront_issue":
		if failed:
			initiator_delta -= 0.025
			responder_delta -= 0.035
		else:
			initiator_delta += 0.015 * scale
			responder_delta += 0.01 * scale
	if grade == "critical_success":
		initiator.stress -= 0.025
		responder.stress -= 0.025
	if grade == "critical_failure":
		initiator.stress += 0.04
		responder.stress += 0.025

	initiator.change_favor(responder.id, initiator_delta)
	responder.change_favor(initiator.id, responder_delta)
	initiator.clamp_values()
	responder.clamp_values()
	var memory_text := _memory_text(initiator, responder, intent, response_id, failed)
	var valence := signf(initiator_delta + responder_delta)
	var intensity := clampf(absf(initiator_delta + responder_delta) * 6.0 + (0.30 if failed else 0.22), 0.18, 1.0)
	initiator.remember("conversation", initiator.id, responder.id, valence, intensity, state.day, memory_text)
	responder.remember("conversation", initiator.id, responder.id, valence, intensity, state.day, memory_text)
	state.remember_event({
		"day": state.day,
		"phase": state.current_phase_id(),
		"kind": "conversation",
		"initiator_id": initiator.id,
		"target_id": responder.id,
		"intent": intent,
		"response": response_id,
		"grade": grade,
		"roll": resolution["die"]
	})
	resolution["initiator_favor_delta"] = initiator_delta
	resolution["responder_favor_delta"] = responder_delta


func _memory_text(initiator: ShelterCharacter, responder: ShelterCharacter, intent: String, response_id: String, failed: bool) -> String:
	var intent_name: String = {
		"share_feeling": "分享感受",
		"seek_support": "寻求支持",
		"practical_talk": "认真谈谈",
		"confront_issue": "提出矛盾"
	}.get(intent, "发起交谈")
	var response_name: String = {
		"respond_openly": "坦率回应",
		"listen_carefully": "先听下去",
		"keep_distance": "保持距离"
	}.get(response_id, "作出回应")
	return "%s向%s%s，%s选择%s；这次交流%s。" % [
		initiator.display_name,
		responder.display_name,
		intent_name,
		responder.display_name,
		response_name,
		"留下了芥蒂" if failed else "改变了彼此的印象"
	]


func _grade_roll(die: int, margin: int) -> String:
	if die == 1:
		return "critical_failure"
	if die == 20:
		return "critical_success"
	if margin >= 5:
		return "strong_success"
	if margin >= 0:
		return "success"
	if margin >= -4:
		return "partial"
	return "failure"


func _success_scale(grade: String) -> float:
	match grade:
		"partial": return 0.40
		"success": return 1.0
		"strong_success": return 1.30
		"critical_success": return 1.60
	return 0.0


func _highest(candidates: Array[Dictionary]) -> Dictionary:
	var best: Dictionary = candidates[0]
	for candidate in candidates:
		if int(candidate["total"]) > int(best["total"]):
			best = candidate
	return best
