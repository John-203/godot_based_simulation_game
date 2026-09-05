extends RefCounted
class_name MealResolver

## Authoritative meal mutation logic. UI and scheduling code call this service
## rather than changing public food or character satiety directly.


func resolve_next(state: ShelterState, session: MealSession) -> Dictionary:
	if session.is_complete():
		return {"error": "meal_already_resolved"}
	var character_id: String = session.participant_ids[session.current_index]
	var resident := state.character(character_id)
	if not resident:
		return {"error": "invalid_meal_participant", "character_id": character_id}

	var food_before := state.food
	var satiety_before := resident.satiety
	var ate := state.food >= session.food_cost_per_person
	if ate:
		state.food = maxi(0, state.food - session.food_cost_per_person)
		resident.satiety += session.satiety_gain
		resident.clamp_values()

	var entry := {
		"order_index": session.current_index,
		"character_id": character_id,
		"ate": ate,
		"reason": "ration_available" if ate else "no_food",
		"food_before": food_before,
		"food_after": state.food,
		"food_consumed": food_before - state.food,
		"satiety_before": satiety_before,
		"satiety_after": resident.satiety,
		"satiety_delta": resident.satiety - satiety_before,
	}
	session.results.append(entry.duplicate(true))
	session.current_index += 1
	session.food_after = state.food
	session.status = "completed" if session.is_complete() else "resolving"
	return entry


func resolve_all(state: ShelterState, session: MealSession) -> Dictionary:
	if session.status == "completed" and not session.resolution.is_empty():
		return session.resolution.duplicate(true)
	while not session.is_complete():
		var entry := resolve_next(state, session)
		if entry.has("error"):
			return entry

	var fed_ids: Array[String] = []
	var unfed_ids: Array[String] = []
	for entry in session.results:
		var character_id := String(entry.get("character_id", ""))
		if bool(entry.get("ate", false)):
			fed_ids.append(character_id)
		else:
			unfed_ids.append(character_id)
	session.food_after = state.food
	session.status = "completed"
	session.resolution = {
		"kind": "meal",
		"meal_id": session.meal_id,
		"meal_label": session.meal_label,
		"occurrence_id": session.occurrence_id,
		"day": state.day,
		"phase_id": state.current_phase_id(),
		"participant_ids": session.participant_ids.duplicate(),
		"results": session.results.duplicate(true),
		"fed_ids": fed_ids,
		"unfed_ids": unfed_ids,
		"fed_count": fed_ids.size(),
		"unfed_count": unfed_ids.size(),
		"food_before": session.food_before,
		"food_after": session.food_after,
		"food_consumed": session.food_before - session.food_after,
		"food_cost_per_person": session.food_cost_per_person,
		"satiety_gain": session.satiety_gain,
	}
	return session.resolution.duplicate(true)
