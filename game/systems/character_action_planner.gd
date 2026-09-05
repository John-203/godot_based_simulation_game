extends RefCounted
class_name CharacterActionPlanner

const ConversationSimulatorScript = preload("res://game/systems/conversation_simulator.gd")
const EXPLORATION_DIFFICULTY := 15
const COMPANION_PICK_DIFFICULTY := 13

var conversation_simulator := ConversationSimulatorScript.new()


func plan_action(
		state: ShelterState,
		initiator_id: String,
		unavailable_character_ids: Array[String] = []
	) -> Dictionary:
	var initiator := state.character(initiator_id)
	if not initiator:
		return {"kind": "invalid", "initiator_id": initiator_id}
	var exploration_roll := _exploration_decision(state, initiator)
	if bool(exploration_roll["available"]) and int(exploration_roll["total"]) >= EXPLORATION_DIFFICULTY:
		var companion_pick := _pick_companion(state, initiator, unavailable_character_ids)
		return {
			"kind": "exploration",
			"initiator_id": initiator_id,
			"location_id": "abandoned_store",
			"companion_id": String(companion_pick.get("id", "")),
			"action_roll": exploration_roll,
			"companion_pick": companion_pick,
		}
	var fallback := conversation_simulator.plan_ai_action(state, initiator_id)
	fallback["exploration_roll"] = exploration_roll
	return fallback


func _exploration_decision(state: ShelterState, initiator: ShelterCharacter) -> Dictionary:
	var resident_count := maxi(1, state.all_characters().size())
	var desired_food := float(resident_count * 3)
	var food_pressure := clampf((desired_food - float(state.food)) / desired_food, -1.0, 1.0)
	var die := state.roll_d20()
	var need_modifier := roundi(food_pressure * (2.0 + initiator.rationality * 2.0))
	var ability_modifier := roundi((maxf(initiator.intelligence, initiator.strength) - 0.5) * 3.0)
	var condition_modifier := roundi(
		initiator.health_state.action_modifier(CharacterHealthState.ACTION_EXPLORATION)
		- initiator.stress * 2.0
	)
	var memory_modifier := roundi(initiator.memory_bias("exploration") * 2.0)
	var modifier := need_modifier + ability_modifier + condition_modifier + memory_modifier
	return {
		"die": die,
		"modifier": modifier,
		"need_modifier": need_modifier,
		"ability_modifier": ability_modifier,
		"condition_modifier": condition_modifier,
		"memory_modifier": memory_modifier,
		"total": die + modifier,
		"difficulty": EXPLORATION_DIFFICULTY,
		"available": initiator.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION),
		"health_block_reason": initiator.health_state.action_block_reason(CharacterHealthState.ACTION_EXPLORATION),
		"phase_id": state.current_phase_id(),
	}


func _pick_companion(
		state: ShelterState,
		initiator: ShelterCharacter,
		unavailable_character_ids: Array[String]
	) -> Dictionary:
	var invite_die := state.roll_d20()
	var invite_modifier := roundi(initiator.altruism * 2.0 + initiator.social * 2.0 - initiator.stress)
	if invite_die + invite_modifier < COMPANION_PICK_DIFFICULTY:
		return {
			"id": "",
			"die": invite_die,
			"modifier": invite_modifier,
			"total": invite_die + invite_modifier,
			"difficulty": COMPANION_PICK_DIFFICULTY,
		}
	var candidates: Array[Dictionary] = []
	for candidate in state.all_characters():
		if candidate.id == initiator.id or candidate.id in unavailable_character_ids:
			continue
		if not candidate.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION):
			continue
		var die := state.roll_d20()
		var relation := initiator.get_favor(candidate.id) + candidate.get_favor(initiator.id)
		var capability := maxf(candidate.intelligence, candidate.strength)
		var modifier := roundi(
			relation * 3.0
			+ (capability - 0.5) * 2.0
			+ candidate.health_state.action_modifier(CharacterHealthState.ACTION_EXPLORATION)
			- candidate.stress
		)
		candidates.append({"id": candidate.id, "die": die, "modifier": modifier, "total": die + modifier})
	if candidates.is_empty():
		return {"id": "", "die": invite_die, "modifier": invite_modifier, "total": invite_die + invite_modifier, "difficulty": COMPANION_PICK_DIFFICULTY}
	var best: Dictionary = candidates[0]
	for candidate in candidates:
		if int(candidate["total"]) > int(best["total"]):
			best = candidate
	best["invitation_tendency"] = {
		"die": invite_die,
		"modifier": invite_modifier,
		"total": invite_die + invite_modifier,
		"difficulty": COMPANION_PICK_DIFFICULTY,
	}
	return best
