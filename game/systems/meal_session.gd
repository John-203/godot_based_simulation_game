extends RefCounted
class_name MealSession

## Runtime state for one communal meal. The session deliberately receives an
## ordered participant list from its caller so a future allocation policy can
## replace the temporary stable resident order without changing meal rules.

var meal_id := "meal"
var meal_label := "进食"
var occurrence_id := ""
var participant_ids: Array[String] = []
var current_index := 0
var food_cost_per_person := 1
var satiety_gain := 0.14
var presentation_mode := "observe"
var return_context := "phase_entry"
var scheduled := false
var status := "preparing"
var food_before := 0
var food_after := 0
var results: Array[Dictionary] = []
var resolution: Dictionary = {}


func configure(request: Dictionary, state: ShelterState) -> MealSession:
	meal_id = String(request.get("meal_id", "meal"))
	meal_label = String(request.get("meal_label", "进食"))
	occurrence_id = String(request.get("occurrence_id", "%d:%s" % [state.day, meal_id]))
	food_cost_per_person = maxi(1, int(request.get("food_cost_per_person", 1)))
	satiety_gain = maxf(0.0, float(request.get("satiety_gain", 0.14)))
	presentation_mode = String(request.get("presentation_mode", "observe"))
	return_context = String(request.get("return_context", "phase_entry"))
	scheduled = bool(request.get("scheduled", false))
	participant_ids.clear()
	var requested_participants = request.get("participant_ids", null)
	if requested_participants == null:
		for resident in state.all_characters():
			participant_ids.append(resident.id)
	elif requested_participants is Array:
		for value in requested_participants:
			var character_id := String(value)
			if state.character(character_id) and character_id not in participant_ids:
				participant_ids.append(character_id)
	current_index = 0
	food_before = state.food
	food_after = state.food
	status = "preparing"
	results.clear()
	resolution.clear()
	return self


func is_complete() -> bool:
	return current_index >= participant_ids.size()


func to_dictionary() -> Dictionary:
	return {
		"meal_id": meal_id,
		"meal_label": meal_label,
		"occurrence_id": occurrence_id,
		"participant_ids": participant_ids.duplicate(),
		"current_index": current_index,
		"food_cost_per_person": food_cost_per_person,
		"satiety_gain": satiety_gain,
		"presentation_mode": presentation_mode,
		"return_context": return_context,
		"scheduled": scheduled,
		"status": status,
		"food_before": food_before,
		"food_after": food_after,
		"results": results.duplicate(true),
		"resolution": resolution.duplicate(true),
	}
