extends RefCounted
class_name ExplorationSimulator

## Production-facing staged exploration rules. Event order belongs to the
## session; every event resolves once and contributes to one final summary.

const ExplorationSessionScript = preload("res://game/systems/exploration_session.gd")
const CharacterGeneratorScript = preload("res://game/characters/character_generator.gd")

const LOCATION_ID := "abandoned_store"
const LOCATION_LABEL := "附近的废弃商店"
const INVITATION_DIFFICULTY := 10

const EVENT_SHELF := "shelf_search"
const EVENT_DANGER := "danger_crossing"
const EVENT_SURVIVOR := "survivor_encounter"
const VALID_EVENT_IDS: Array[String] = [EVENT_SHELF, EVENT_DANGER, EVENT_SURVIVOR]

const SHELF_SEARCH_COST := 0.05
const SHELF_DIFFICULTY := 11
const DANGER_SAFE_COST := 0.04
const DANGER_DIFFICULTY := 12


func consider_invitation(
		state: ShelterState,
		leader_id: String,
		companion_id: String
	) -> Dictionary:
	var leader := state.character(leader_id)
	var companion := state.character(companion_id)
	if not leader or not companion or leader_id == companion_id:
		return {"error": "invalid_participants", "accepted": false}
	if not leader.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION):
		return _health_action_error(leader, "leader", false)
	if not companion.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION):
		return _health_action_error(companion, "companion", false)

	var resident_count := maxi(1, state.all_characters().size())
	var desired_food := float(resident_count * 3)
	var food_pressure := clampf((desired_food - float(state.food)) / desired_food, -1.0, 1.0)
	var die := state.roll_d20()
	var relationship_modifier := roundi(companion.get_favor(leader_id) * 4.0)
	var altruism_modifier := roundi(companion.altruism * 2.0)
	var practical_modifier := roundi(food_pressure * companion.rationality * 3.0)
	var condition_modifier := roundi(
		companion.health_state.action_modifier(CharacterHealthState.ACTION_EXPLORATION)
		- companion.stress * 2.0
	)
	var total := die + relationship_modifier + altruism_modifier + practical_modifier + condition_modifier
	return {
		"kind": "exploration_invitation",
		"leader_id": leader_id,
		"companion_id": companion_id,
		"location_id": LOCATION_ID,
		"die": die,
		"relationship_modifier": relationship_modifier,
		"altruism_modifier": altruism_modifier,
		"practical_modifier": practical_modifier,
		"condition_modifier": condition_modifier,
		"food_pressure": food_pressure,
		"difficulty": INVITATION_DIFFICULTY,
		"total": total,
		"accepted": total >= INVITATION_DIFFICULTY,
	}


func begin_exploration(
		state: ShelterState,
		session: ExplorationSession,
		companion_id: String = ""
	) -> Dictionary:
	if not session or session.departure_committed:
		return {"error": "exploration_already_departed"}
	var validation := _validate_party(state, session.leader_id, companion_id, session.location_id)
	if not validation.is_empty():
		return validation
	if session.event_queue.is_empty():
		return {"error": "missing_exploration_events"}
	for event_id in session.event_queue:
		if event_id not in VALID_EVENT_IDS:
			return {"error": "unknown_exploration_event", "event_id": event_id}

	session.participant_ids.assign([session.leader_id])
	if not companion_id.is_empty():
		session.participant_ids.append(companion_id)
	session.suggested_companion_id = companion_id
	session.food_at_departure = state.food
	session.current_event_index = 0
	session.departure_committed = true
	session.status = "awaiting_event_choice"
	for participant_id in session.participant_ids:
		session.participant_deltas[participant_id] = _empty_participant_delta(participant_id)
	return {
		"started": true,
		"pending": true,
		"participant_ids": session.participant_ids.duplicate(),
		"event": current_event_data(state, session),
	}


func current_event_data(state: ShelterState, session: ExplorationSession) -> Dictionary:
	if not session or not session.has_pending_event():
		return {}
	var event_id := session.current_event_id()
	if event_id == EVENT_SURVIVOR:
		_ensure_pending_survivor(state, session)
	return {
		"id": event_id,
		"index": session.current_event_index,
		"number": session.current_event_index + 1,
		"total": session.event_queue.size(),
		"choices": event_choices(state, session),
		"pending_survivor": session.pending_survivor.duplicate(true),
	}


func event_choices(state: ShelterState, session: ExplorationSession) -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	match session.current_event_id():
		EVENT_SHELF:
			var can_search := _team_can_pay(state, session.participant_ids, SHELF_SEARCH_COST)
			choices.append({
				"id": "shelf_search",
				"enabled": can_search,
				"cost_per_person": SHELF_SEARCH_COST,
				"disabled_reason": "有成员的饱食度不足以承担搜索" if not can_search else "",
			})
			choices.append({"id": "shelf_skip", "enabled": true})
		EVENT_DANGER:
			var can_take_safe_route := _team_can_pay(state, session.participant_ids, DANGER_SAFE_COST)
			choices.append({
				"id": "danger_safe",
				"enabled": can_take_safe_route,
				"cost_per_person": DANGER_SAFE_COST,
				"disabled_reason": "有成员的饱食度不足以选择稳妥路线" if not can_take_safe_route else "",
			})
			choices.append({"id": "danger_risk", "enabled": true})
		EVENT_SURVIVOR:
			choices.append({"id": "survivor_accept", "enabled": true})
			choices.append({"id": "survivor_refuse", "enabled": true})
	return choices


func choose_for_leader(state: ShelterState, session: ExplorationSession) -> String:
	var leader := state.character(session.leader_id)
	if not leader:
		return ""
	var enabled_ids: Array[String] = []
	for choice in event_choices(state, session):
		if bool(choice.get("enabled", true)):
			enabled_ids.append(String(choice["id"]))
	match session.current_event_id():
		EVENT_SHELF:
			if "shelf_search" not in enabled_ids:
				return "shelf_skip"
			var desired_food := float(maxi(1, state.all_characters().size()) * 3)
			var shortage := clampf((desired_food - float(state.food)) / desired_food, -1.0, 1.0)
			var search_score := shortage * 3.0 + leader.rationality + leader.intelligence - leader.stress
			return "shelf_search" if search_score >= 0.25 else "shelf_skip"
		EVENT_DANGER:
			if "danger_safe" not in enabled_ids:
				return "danger_risk"
			var caution_score := leader.rationality + leader.stress + (0.5 - leader.strength)
			return "danger_safe" if caution_score >= 0.15 else "danger_risk"
		EVENT_SURVIVOR:
			var projected_food_per_person := float(state.food) / float(maxi(1, state.all_characters().size() + 1))
			var welcome_score := (
				leader.altruism * 1.6
				+ leader.extroversion * 0.45
				+ (projected_food_per_person - 1.5) * 0.35
				- leader.stress * 0.35
			)
			return "survivor_accept" if welcome_score >= -0.10 else "survivor_refuse"
	return enabled_ids[0] if not enabled_ids.is_empty() else ""


func resolve_event_choice(
		state: ShelterState,
		session: ExplorationSession,
		choice_id: String
	) -> Dictionary:
	if not session or not session.departure_committed:
		return {"error": "exploration_not_departed"}
	if session.finalized:
		return {"error": "exploration_already_finalized"}
	var event_id := session.current_event_id()
	if event_id.is_empty():
		return {"error": "no_pending_exploration_event"}
	var allowed := false
	var enabled := false
	for choice in event_choices(state, session):
		if String(choice.get("id", "")) == choice_id:
			allowed = true
			enabled = bool(choice.get("enabled", true))
			break
	if not allowed:
		return {"error": "invalid_exploration_choice", "event_id": event_id, "choice_id": choice_id}
	if not enabled:
		return {"error": "exploration_choice_unavailable", "event_id": event_id, "choice_id": choice_id}

	var stage_result: Dictionary
	match event_id:
		EVENT_SHELF:
			stage_result = _resolve_shelf(state, session, choice_id)
		EVENT_DANGER:
			stage_result = _resolve_danger(state, session, choice_id)
		EVENT_SURVIVOR:
			stage_result = _resolve_survivor(state, session, choice_id)
		_:
			return {"error": "unknown_exploration_event", "event_id": event_id}
	if stage_result.has("error"):
		return stage_result

	session.resolved_event_ids.append(event_id)
	session.event_results.append(stage_result.duplicate(true))
	session.current_event_index += 1
	var completed := not session.has_pending_event()
	session.status = "ready_to_finalize" if completed else "awaiting_event_choice"
	return {
		"resolved": true,
		"completed": completed,
		"stage_result": stage_result,
		"next_event": {} if completed else current_event_data(state, session),
	}


func finalize_exploration(state: ShelterState, session: ExplorationSession) -> Dictionary:
	if not session:
		return {"error": "missing_exploration_session"}
	if session.finalized:
		return session.resolution.duplicate(true)
	if session.has_pending_event():
		return {"error": "exploration_events_remaining", "event_id": session.current_event_id()}

	var leader := state.character(session.leader_id)
	if not leader:
		return {"error": "invalid_leader", "leader_id": session.leader_id}
	var companion_id := session.participant_ids[1] if session.participant_ids.size() > 1 else ""
	var companion := state.character(companion_id) if not companion_id.is_empty() else null
	var food_gained := state.food - session.food_at_departure
	var injury_count := 0
	var serious_injury := false
	for delta in session.participant_deltas.values():
		for injury_event in delta.get("injury_events", []):
			injury_count += 1
			if String(injury_event.get("severity", "")) == CharacterHealthState.SEVERITY_SERIOUS:
				serious_injury = true
	var grade := "success"
	if serious_injury or (food_gained <= 0 and injury_count > 0):
		grade = "failure"
	elif food_gained < 3 or injury_count > 0:
		grade = "partial"

	var relation_delta := 0.0
	if companion:
		relation_delta = {"success": 0.06, "partial": 0.02, "failure": -0.035}.get(grade, 0.0)
		leader.change_favor(companion.id, relation_delta)
		companion.change_favor(leader.id, relation_delta)
	var reputation_delta: float = {"success": 0.025, "partial": 0.01, "failure": 0.0}.get(grade, 0.0)
	for participant_id in session.participant_ids:
		var participant := state.character(participant_id)
		if not participant:
			continue
		participant.reputation += reputation_delta
		participant.clamp_values()
		_record_delta(session, participant_id, "reputation", reputation_delta)

	var survivor := session.pending_survivor_character()
	var survivor_name := survivor.display_name if survivor else ""
	var memory_text := _memory_text(leader, companion, grade, food_gained, survivor_name, not session.accepted_survivor_id.is_empty())
	var memory_valence: float = {"success": 1.0, "partial": 0.3, "failure": -1.0}.get(grade, 0.0)
	var memory_intensity: float = {"success": 0.65, "partial": 0.48, "failure": 0.74}.get(grade, 0.4)
	for participant_id in session.participant_ids:
		var participant := state.character(participant_id)
		if participant:
			participant.remember(
				"exploration_%s" % grade,
				leader.id,
				companion.id if companion else "",
				memory_valence,
				memory_intensity,
				state.day,
				memory_text
			)
	if not session.accepted_survivor_id.is_empty():
		var accepted_survivor := state.character(session.accepted_survivor_id)
		if accepted_survivor:
			accepted_survivor.remember(
				"joined_shelter",
				leader.id,
				accepted_survivor.id,
				0.75,
				0.8,
				state.day,
				"%s在废弃商店接纳了%s，带其返回聚居地。" % [leader.display_name, accepted_survivor.display_name]
			)

	var participant_delta_list: Array[Dictionary] = []
	for participant_id in session.participant_ids:
		participant_delta_list.append((session.participant_deltas[participant_id] as Dictionary).duplicate(true))
	var returning_ids := session.participant_ids.duplicate()
	if not session.accepted_survivor_id.is_empty():
		returning_ids.append(session.accepted_survivor_id)
	var result := {
		"kind": "exploration",
		"location_id": session.location_id,
		"leader_id": leader.id,
		"companion_id": companion_id,
		"participant_ids": session.participant_ids.duplicate(),
		"returning_ids": returning_ids,
		"event_queue": session.event_queue.duplicate(),
		"event_results": session.event_results.duplicate(true),
		"grade": grade,
		"food_before": session.food_at_departure,
		"food_gained": food_gained,
		"food_after": state.food,
		"participant_deltas": participant_delta_list,
		"relation_delta": relation_delta,
		"memory_tag": "exploration_%s" % grade,
		"survivor": {
			"encountered": not session.pending_survivor.is_empty(),
			"accepted": not session.accepted_survivor_id.is_empty(),
			"character_id": String(session.pending_survivor.get("id", "")),
			"display_name": survivor_name,
			"character": session.pending_survivor.duplicate(true),
		},
	}
	if not session.invitation.is_empty():
		result["invitation"] = session.invitation.duplicate(true)
	state.remember_event({
		"day": state.day,
		"phase": state.current_phase_id(),
		"kind": "exploration",
		"location_id": session.location_id,
		"leader_id": leader.id,
		"companion_id": companion_id,
		"grade": grade,
		"food_gained": food_gained,
		"survivor_id": session.accepted_survivor_id,
		"event_results": session.event_results.duplicate(true),
	})
	session.finalized = true
	session.status = "completed"
	session.resolution = result.duplicate(true)
	return result


## Convenience background resolver for rules tests and non-scene callers. The
## leader policy selects from the same event choices exposed to interactive UI.
func resolve_exploration(
		state: ShelterState,
		leader_id: String,
		companion_id: String = "",
		location_id: String = LOCATION_ID
	) -> Dictionary:
	var session = ExplorationSessionScript.new().configure({
		"leader_id": leader_id,
		"companion_id": companion_id,
		"companion_confirmed": true,
		"location_id": location_id,
		"presentation_mode": "background",
		"consume_actions": false,
	}, state)
	var started := begin_exploration(state, session, companion_id)
	if started.has("error"):
		return started
	while session.has_pending_event():
		var choice_id := choose_for_leader(state, session)
		var stage_result := resolve_event_choice(state, session, choice_id)
		if stage_result.has("error"):
			return stage_result
	return finalize_exploration(state, session)


func _resolve_shelf(state: ShelterState, session: ExplorationSession, choice_id: String) -> Dictionary:
	if choice_id == "shelf_skip":
		return {
			"event_id": EVENT_SHELF,
			"choice_id": choice_id,
			"outcome": "skipped",
			"food_gained": 0,
			"participant_cost": 0.0,
		}
	_apply_team_satiety_cost(state, session, SHELF_SEARCH_COST)
	var participants := _participants(state, session.participant_ids)
	var die := state.roll_d20()
	var intelligence_modifier := roundi((_best_intelligence(participants) - 0.5) * 6.0)
	var condition_modifier := roundi(_average_health_modifier(participants) - _average_stress(participants) * 2.0)
	var companion_modifier := 1 if participants.size() > 1 else 0
	var total := die + intelligence_modifier + condition_modifier + companion_modifier
	var outcome := "failure"
	var food_gained := 0
	if die == 20 or total >= SHELF_DIFFICULTY:
		outcome = "success"
		food_gained = 4 if die == 20 else 3
	elif die != 1 and total >= SHELF_DIFFICULTY - 3:
		outcome = "partial"
		food_gained = 1
	state.food += food_gained
	return {
		"event_id": EVENT_SHELF,
		"choice_id": choice_id,
		"outcome": outcome,
		"die": die,
		"intelligence_modifier": intelligence_modifier,
		"condition_modifier": condition_modifier,
		"companion_modifier": companion_modifier,
		"total": total,
		"difficulty": SHELF_DIFFICULTY,
		"food_gained": food_gained,
		"participant_cost": -SHELF_SEARCH_COST,
	}


func _resolve_danger(state: ShelterState, session: ExplorationSession, choice_id: String) -> Dictionary:
	if choice_id == "danger_safe":
		_apply_team_satiety_cost(state, session, DANGER_SAFE_COST)
		return {
			"event_id": EVENT_DANGER,
			"choice_id": choice_id,
			"outcome": "safe",
			"participant_cost": -DANGER_SAFE_COST,
			"injury_event": {},
		}
	var participants := _participants(state, session.participant_ids)
	var die := state.roll_d20()
	var strength_modifier := roundi((_average_strength(participants) - 0.5) * 6.0)
	var condition_modifier := roundi(_average_health_modifier(participants) - _average_stress(participants) * 2.0)
	var companion_modifier := 1 if participants.size() > 1 else 0
	var total := die + strength_modifier + condition_modifier + companion_modifier
	if die != 1 and (die == 20 or total >= DANGER_DIFFICULTY):
		return {
			"event_id": EVENT_DANGER,
			"choice_id": choice_id,
			"outcome": "escaped",
			"die": die,
			"strength_modifier": strength_modifier,
			"condition_modifier": condition_modifier,
			"companion_modifier": companion_modifier,
			"total": total,
			"difficulty": DANGER_DIFFICULTY,
			"participant_cost": 0.0,
			"injury_event": {},
		}
	var injured := participants[state.rng.randi_range(0, participants.size() - 1)]
	var severity := (
		CharacterHealthState.SEVERITY_SERIOUS
		if die == 1 or total <= DANGER_DIFFICULTY - 5
		else CharacterHealthState.SEVERITY_MINOR
	)
	var injury_event := injured.health_state.apply_exploration_injury(severity, state.day, state.current_phase_id())
	for participant in participants:
		participant.stress += 0.03
		participant.clamp_values()
		_record_delta(session, participant.id, "stress", 0.03)
	_record_injury(session, injured.id, injury_event)
	return {
		"event_id": EVENT_DANGER,
		"choice_id": choice_id,
		"outcome": "injured",
		"die": die,
		"strength_modifier": strength_modifier,
		"condition_modifier": condition_modifier,
		"companion_modifier": companion_modifier,
		"total": total,
		"difficulty": DANGER_DIFFICULTY,
		"participant_cost": 0.0,
		"injured_character_id": injured.id,
		"injury_event": injury_event,
	}


func _resolve_survivor(state: ShelterState, session: ExplorationSession, choice_id: String) -> Dictionary:
	_ensure_pending_survivor(state, session)
	var survivor := session.pending_survivor_character()
	if not survivor:
		return {"error": "missing_pending_survivor"}
	var accepted := choice_id == "survivor_accept"
	if accepted:
		if state.character(survivor.id):
			return {"error": "survivor_id_conflict", "character_id": survivor.id}
		for resident in state.all_characters():
			resident.favor[survivor.id] = 0.0
			survivor.favor[resident.id] = 0.0
		state.add_character(survivor)
		state.mark_action_spent(survivor.id)
		session.accepted_survivor_id = survivor.id
	return {
		"event_id": EVENT_SURVIVOR,
		"choice_id": choice_id,
		"outcome": "accepted" if accepted else "refused",
		"accepted": accepted,
		"survivor_id": survivor.id,
		"survivor_name": survivor.display_name,
		"survivor": session.pending_survivor.duplicate(true),
	}


func _ensure_pending_survivor(state: ShelterState, session: ExplorationSession) -> void:
	if not session.pending_survivor.is_empty():
		return
	session.survivor_seed = state.rng.randi_range(1, 2147483646)
	var generator := CharacterGeneratorScript.new()
	var survivor: ShelterCharacter
	for attempt in 8:
		var candidate_seed := posmod(session.survivor_seed + attempt * 104729, 2147483647)
		var candidate_id := "arrival_d%02d_%08x" % [state.day, candidate_seed]
		var candidate := generator.generate_random_character(maxi(1, candidate_seed), candidate_id)
		var duplicate_name := false
		for resident in state.all_characters():
			if resident.display_name == candidate.display_name:
				duplicate_name = true
				break
		if not state.character(candidate.id) and not duplicate_name:
			survivor = candidate
			break
	if not survivor:
		var fallback_id := "arrival_d%02d_%08x" % [state.day, session.survivor_seed]
		survivor = generator.generate_random_character(session.survivor_seed, fallback_id)
		survivor.display_name = "%s·新" % survivor.display_name
	survivor.satiety = 0.32
	survivor.stress = 0.72
	survivor.clamp_values()
	session.pending_survivor = survivor.to_dictionary()


func _validate_party(state: ShelterState, leader_id: String, companion_id: String, location_id: String) -> Dictionary:
	var leader := state.character(leader_id)
	var companion := state.character(companion_id) if not companion_id.is_empty() else null
	if not leader or (not companion_id.is_empty() and not companion) or leader_id == companion_id:
		return {"error": "invalid_participants"}
	if location_id != LOCATION_ID:
		return {"error": "unknown_location", "location_id": location_id}
	if not leader.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION):
		return _health_action_error(leader, "leader")
	if companion and not companion.health_state.can_perform(CharacterHealthState.ACTION_EXPLORATION):
		return _health_action_error(companion, "companion")
	return {}


func _team_can_pay(state: ShelterState, participant_ids: Array[String], cost: float) -> bool:
	for participant_id in participant_ids:
		var participant := state.character(participant_id)
		if not participant or participant.satiety + 0.0001 < cost:
			return false
	return true


func _apply_team_satiety_cost(state: ShelterState, session: ExplorationSession, cost: float) -> void:
	for participant_id in session.participant_ids:
		var participant := state.character(participant_id)
		participant.satiety -= cost
		participant.clamp_values()
		_record_delta(session, participant_id, "satiety", -cost)


func _empty_participant_delta(character_id: String) -> Dictionary:
	return {
		"character_id": character_id,
		"satiety": 0.0,
		"stress": 0.0,
		"reputation": 0.0,
		"injury_events": [],
	}


func _record_delta(session: ExplorationSession, character_id: String, key: String, amount: float) -> void:
	if not session.participant_deltas.has(character_id):
		session.participant_deltas[character_id] = _empty_participant_delta(character_id)
	var delta: Dictionary = session.participant_deltas[character_id]
	delta[key] = float(delta.get(key, 0.0)) + amount
	session.participant_deltas[character_id] = delta


func _record_injury(session: ExplorationSession, character_id: String, injury_event: Dictionary) -> void:
	if not session.participant_deltas.has(character_id):
		session.participant_deltas[character_id] = _empty_participant_delta(character_id)
	var delta: Dictionary = session.participant_deltas[character_id]
	var injury_events: Array = delta.get("injury_events", [])
	injury_events.append(injury_event.duplicate(true))
	delta["injury_events"] = injury_events
	session.participant_deltas[character_id] = delta


func _participants(state: ShelterState, ids: Array[String]) -> Array[ShelterCharacter]:
	var result: Array[ShelterCharacter] = []
	for character_id in ids:
		var participant := state.character(character_id)
		if participant:
			result.append(participant)
	return result


func _best_intelligence(participants: Array[ShelterCharacter]) -> float:
	var result := 0.0
	for participant in participants:
		result = maxf(result, participant.intelligence)
	return result


func _average_strength(participants: Array[ShelterCharacter]) -> float:
	var total := 0.0
	for participant in participants:
		total += participant.strength
	return total / float(maxi(1, participants.size()))


func _average_stress(participants: Array[ShelterCharacter]) -> float:
	var total := 0.0
	for participant in participants:
		total += participant.stress
	return total / float(maxi(1, participants.size()))


func _average_health_modifier(participants: Array[ShelterCharacter]) -> float:
	var total := 0.0
	for participant in participants:
		total += participant.health_state.action_modifier(CharacterHealthState.ACTION_EXPLORATION)
	return total / float(maxi(1, participants.size()))


func _health_action_error(character: ShelterCharacter, role: String, accepted: Variant = null) -> Dictionary:
	var result := {
		"error": "action_blocked_by_health",
		"action_id": CharacterHealthState.ACTION_EXPLORATION,
		"character_id": character.id,
		"role": role,
		"reason": character.health_state.action_block_reason(CharacterHealthState.ACTION_EXPLORATION),
	}
	if accepted != null:
		result["accepted"] = bool(accepted)
	return result


func _memory_text(
		leader: ShelterCharacter,
		companion: ShelterCharacter,
		grade: String,
		food_gained: int,
		survivor_name: String,
		survivor_accepted: bool
	) -> String:
	var group_name := "%s和%s" % [leader.display_name, companion.display_name] if companion else leader.display_name
	var base := ""
	match grade:
		"success": base = "%s从废弃商店带回了 %d 份食物。" % [group_name, food_gained]
		"partial": base = "%s完成了废弃商店探索，收获和风险都留在了记忆里。" % group_name
		_: base = "%s在废弃商店遭遇危险，几乎空手返回。" % group_name
	if not survivor_name.is_empty():
		base += " 他们%s了途中遇到的%s。" % ["接纳" if survivor_accepted else "没有接纳", survivor_name]
	return base
