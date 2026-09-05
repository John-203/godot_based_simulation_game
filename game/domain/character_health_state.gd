extends Resource
class_name CharacterHealthState

## Serializable health container. Health is represented by named, durable
## physical and mental conditions instead of a depleted hit-point value.

const NUTRITION_NORMAL := "normal"
const NUTRITION_HUNGRY := "hungry"
const NUTRITION_MALNOURISHED := "malnourished"

const MENTAL_STABLE := "stable"
const MENTAL_UNEASY := "uneasy"
const MENTAL_ANXIOUS := "anxious"

const ACTION_EXPLORATION := "exploration"

const INJURY_EXPLORATION := "exploration_injury"
const SEVERITY_MINOR := "minor"
const SEVERITY_SERIOUS := "serious"

const _VALID_NUTRITION_STAGES := [
	NUTRITION_NORMAL,
	NUTRITION_HUNGRY,
	NUTRITION_MALNOURISHED,
]
const _VALID_MENTAL_STAGES := [
	MENTAL_STABLE,
	MENTAL_UNEASY,
	MENTAL_ANXIOUS,
]

var nutrition_stage: String = NUTRITION_NORMAL
var consecutive_low_satiety_checks: int = 0
var consecutive_sufficient_satiety_checks: int = 0
var nutrition_since_day: int = 1
var nutrition_since_phase_id: String = ""
var nutrition_last_check_day: int = 0
var nutrition_last_check_phase_id: String = ""
var nutrition_last_check_was_low: bool = false

var mental_stage: String = MENTAL_STABLE
var consecutive_high_stress_checks: int = 0
var consecutive_mental_recovery_checks: int = 0
var consecutive_anxious_high_stress_checks: int = 0
var mental_since_day: int = 1
var mental_since_phase_id: String = ""
var mental_last_check_day: int = 0
var mental_last_check_phase_id: String = ""
var mental_last_check_band: String = ""

var injuries: Array[Dictionary] = []
var illnesses: Array[Dictionary] = []


func duplicate_state() -> CharacterHealthState:
	return from_dictionary(to_dictionary())


func to_dictionary() -> Dictionary:
	return {
		"nutrition_stage": nutrition_stage,
		"consecutive_low_satiety_checks": consecutive_low_satiety_checks,
		"consecutive_sufficient_satiety_checks": consecutive_sufficient_satiety_checks,
		"nutrition_since_day": nutrition_since_day,
		"nutrition_since_phase_id": nutrition_since_phase_id,
		"nutrition_last_check_day": nutrition_last_check_day,
		"nutrition_last_check_phase_id": nutrition_last_check_phase_id,
		"nutrition_last_check_was_low": nutrition_last_check_was_low,
		"mental_stage": mental_stage,
		"consecutive_high_stress_checks": consecutive_high_stress_checks,
		"consecutive_mental_recovery_checks": consecutive_mental_recovery_checks,
		"consecutive_anxious_high_stress_checks": consecutive_anxious_high_stress_checks,
		"mental_since_day": mental_since_day,
		"mental_since_phase_id": mental_since_phase_id,
		"mental_last_check_day": mental_last_check_day,
		"mental_last_check_phase_id": mental_last_check_phase_id,
		"mental_last_check_band": mental_last_check_band,
		"injuries": injuries.duplicate(true),
		"illnesses": illnesses.duplicate(true),
	}


static func from_dictionary(data: Dictionary) -> CharacterHealthState:
	var result := CharacterHealthState.new()
	var stored_stage := String(data.get("nutrition_stage", NUTRITION_NORMAL))
	result.nutrition_stage = stored_stage if stored_stage in _VALID_NUTRITION_STAGES else NUTRITION_NORMAL
	result.consecutive_low_satiety_checks = maxi(0, int(data.get("consecutive_low_satiety_checks", 0)))
	result.consecutive_sufficient_satiety_checks = maxi(0, int(data.get("consecutive_sufficient_satiety_checks", 0)))
	result.nutrition_since_day = maxi(1, int(data.get("nutrition_since_day", 1)))
	result.nutrition_since_phase_id = String(data.get("nutrition_since_phase_id", ""))
	result.nutrition_last_check_day = maxi(0, int(data.get("nutrition_last_check_day", 0)))
	result.nutrition_last_check_phase_id = String(data.get("nutrition_last_check_phase_id", ""))
	result.nutrition_last_check_was_low = bool(data.get("nutrition_last_check_was_low", false))
	var stored_mental_stage := String(data.get("mental_stage", MENTAL_STABLE))
	result.mental_stage = stored_mental_stage if stored_mental_stage in _VALID_MENTAL_STAGES else MENTAL_STABLE
	result.consecutive_high_stress_checks = maxi(0, int(data.get("consecutive_high_stress_checks", 0)))
	result.consecutive_mental_recovery_checks = maxi(0, int(data.get("consecutive_mental_recovery_checks", 0)))
	result.consecutive_anxious_high_stress_checks = maxi(0, int(data.get("consecutive_anxious_high_stress_checks", 0)))
	result.mental_since_day = maxi(1, int(data.get("mental_since_day", 1)))
	result.mental_since_phase_id = String(data.get("mental_since_phase_id", ""))
	result.mental_last_check_day = maxi(0, int(data.get("mental_last_check_day", 0)))
	result.mental_last_check_phase_id = String(data.get("mental_last_check_phase_id", ""))
	var stored_mental_band := String(data.get("mental_last_check_band", ""))
	result.mental_last_check_band = stored_mental_band if stored_mental_band in ["high", "middle", "recovery"] else ""
	result.injuries = _conditions_from_data(data.get("injuries", []))
	result.illnesses = _conditions_from_data(data.get("illnesses", []))
	return result


func is_well() -> bool:
	return (
		nutrition_stage == NUTRITION_NORMAL
		and mental_stage == MENTAL_STABLE
		and injuries.is_empty()
		and illnesses.is_empty()
	)


func nutrition_label() -> String:
	return {
		NUTRITION_NORMAL: "营养正常",
		NUTRITION_HUNGRY: "饥饿",
		NUTRITION_MALNOURISHED: "营养不良",
	}.get(nutrition_stage, "营养状态未知")


func mental_label() -> String:
	return _mental_label_for(mental_stage)


func summary() -> String:
	var labels: Array[String] = []
	if nutrition_stage != NUTRITION_NORMAL:
		labels.append(nutrition_label())
	if mental_stage != MENTAL_STABLE:
		labels.append(mental_label())
	for condition in injuries:
		_append_unique(labels, String(condition.get("label", "未命名伤情")))
	for condition in illnesses:
		_append_unique(labels, String(condition.get("label", "未命名疾病")))
	return "安康" if labels.is_empty() else "、".join(labels)


func can_perform(action_id: String) -> bool:
	return action_block_reason(action_id).is_empty()


func action_block_reason(action_id: String) -> String:
	if action_id == ACTION_EXPLORATION and nutrition_stage == NUTRITION_MALNOURISHED:
		return "营养不良，身体已无法承担外出探索"
	for condition in injuries + illnesses:
		var blocked_actions = condition.get("blocks_actions", [])
		if blocked_actions is Array and action_id in blocked_actions:
			return "%s使其无法进行%s" % [
				String(condition.get("label", "当前身体状况")),
				_action_label(action_id),
			]
	return ""


func action_modifier(action_id: String) -> int:
	var result := 0
	if action_id == ACTION_EXPLORATION:
		match nutrition_stage:
			NUTRITION_HUNGRY: result -= 2
			NUTRITION_MALNOURISHED: result -= 5
	for condition in injuries + illnesses:
		var modifiers = condition.get("action_modifiers", {})
		if modifiers is Dictionary:
			result += int(modifiers.get(action_id, 0))
	return result


func evaluate_nutrition_check(
		is_low_satiety: bool,
		day: int,
		phase_id: String,
		hungry_after_checks: int,
		malnourished_after_checks: int,
		recovery_after_checks: int
	) -> Dictionary:
	var previous_stage := nutrition_stage
	nutrition_last_check_day = day
	nutrition_last_check_phase_id = phase_id
	nutrition_last_check_was_low = is_low_satiety
	if is_low_satiety:
		consecutive_low_satiety_checks += 1
		consecutive_sufficient_satiety_checks = 0
		if consecutive_low_satiety_checks >= malnourished_after_checks:
			nutrition_stage = NUTRITION_MALNOURISHED
		elif consecutive_low_satiety_checks >= hungry_after_checks and nutrition_stage == NUTRITION_NORMAL:
			nutrition_stage = NUTRITION_HUNGRY
	else:
		consecutive_low_satiety_checks = 0
		if nutrition_stage == NUTRITION_NORMAL:
			consecutive_sufficient_satiety_checks = 0
		else:
			consecutive_sufficient_satiety_checks += 1
			if consecutive_sufficient_satiety_checks >= recovery_after_checks:
				nutrition_stage = (
					NUTRITION_HUNGRY
					if nutrition_stage == NUTRITION_MALNOURISHED
					else NUTRITION_NORMAL
				)
				consecutive_sufficient_satiety_checks = 0
	if nutrition_stage == previous_stage:
		return {}
	nutrition_since_day = day
	nutrition_since_phase_id = phase_id
	return {
		"kind": "nutrition_changed",
		"from": previous_stage,
		"to": nutrition_stage,
		"from_label": _nutrition_label_for(previous_stage),
		"to_label": nutrition_label(),
		"low_satiety": is_low_satiety,
		"low_checks": consecutive_low_satiety_checks,
		"recovery_checks": consecutive_sufficient_satiety_checks,
		"day": day,
		"phase_id": phase_id,
	}


func evaluate_stress_check(
		stress: float,
		day: int,
		phase_id: String,
		high_threshold: float,
		recovery_threshold: float,
		uneasy_after_checks: int,
		anxious_after_checks: int,
		recovery_after_checks: int
	) -> Dictionary:
	var previous_stage := mental_stage
	mental_last_check_day = day
	mental_last_check_phase_id = phase_id
	if stress >= high_threshold:
		mental_last_check_band = "high"
		consecutive_high_stress_checks += 1
		consecutive_mental_recovery_checks = 0
		if mental_stage == MENTAL_STABLE and consecutive_high_stress_checks >= uneasy_after_checks:
			mental_stage = MENTAL_UNEASY
		elif mental_stage == MENTAL_UNEASY and consecutive_high_stress_checks >= anxious_after_checks:
			mental_stage = MENTAL_ANXIOUS
			consecutive_anxious_high_stress_checks = 0
		elif mental_stage == MENTAL_ANXIOUS:
			consecutive_anxious_high_stress_checks += 1
	elif stress <= recovery_threshold:
		mental_last_check_band = "recovery"
		consecutive_high_stress_checks = 0
		if mental_stage == MENTAL_STABLE:
			consecutive_mental_recovery_checks = 0
			consecutive_anxious_high_stress_checks = 0
		else:
			consecutive_mental_recovery_checks += 1
			if mental_stage == MENTAL_ANXIOUS:
				consecutive_anxious_high_stress_checks = 0
			if consecutive_mental_recovery_checks >= recovery_after_checks:
				mental_stage = MENTAL_UNEASY if mental_stage == MENTAL_ANXIOUS else MENTAL_STABLE
				consecutive_mental_recovery_checks = 0
	else:
		mental_last_check_band = "middle"
		consecutive_high_stress_checks = 0
		consecutive_mental_recovery_checks = 0
	if mental_stage == previous_stage:
		return {}
	mental_since_day = day
	mental_since_phase_id = phase_id
	return {
		"kind": "mental_state_changed",
		"from": previous_stage,
		"to": mental_stage,
		"from_label": _mental_label_for(previous_stage),
		"to_label": mental_label(),
		"stress": stress,
		"high_stress_checks": consecutive_high_stress_checks,
		"recovery_checks": consecutive_mental_recovery_checks,
		"anxious_high_stress_checks": consecutive_anxious_high_stress_checks,
		"day": day,
		"phase_id": phase_id,
	}


func advance_temporary_conditions(day: int, phase_id: String) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	injuries = _advance_condition_group(injuries, "injury", day, phase_id, events)
	illnesses = _advance_condition_group(illnesses, "illness", day, phase_id, events)
	return events


func apply_exploration_injury(severity: String, day: int, phase_id: String) -> Dictionary:
	var requested_severity := SEVERITY_SERIOUS if severity == SEVERITY_SERIOUS else SEVERITY_MINOR
	var duration := 15 if requested_severity == SEVERITY_SERIOUS else 5
	var label := "严重外伤" if requested_severity == SEVERITY_SERIOUS else "轻微外伤"
	var modifiers := {ACTION_EXPLORATION: -3 if requested_severity == SEVERITY_SERIOUS else -1}
	var blocked_actions: Array[String] = []
	if requested_severity == SEVERITY_SERIOUS:
		blocked_actions.append(ACTION_EXPLORATION)
	var index := _condition_index(injuries, INJURY_EXPLORATION)
	var event_kind := "injury_added"
	var previous_severity := ""
	if index < 0:
		injuries.append({
			"id": INJURY_EXPLORATION,
			"label": label,
			"severity": requested_severity,
			"remaining_phase_checks": duration,
			"since_day": day,
			"since_phase_id": phase_id,
			"blocks_actions": blocked_actions,
			"action_modifiers": modifiers,
		})
	else:
		var condition: Dictionary = injuries[index]
		previous_severity = String(condition.get("severity", SEVERITY_MINOR))
		if _severity_rank(requested_severity) > _severity_rank(previous_severity):
			event_kind = "injury_escalated"
			condition["severity"] = requested_severity
			condition["label"] = label
			condition["blocks_actions"] = blocked_actions
			condition["action_modifiers"] = modifiers
			condition["since_day"] = day
			condition["since_phase_id"] = phase_id
		else:
			event_kind = "injury_refreshed"
		condition["remaining_phase_checks"] = maxi(
			int(condition.get("remaining_phase_checks", 0)),
			duration
		)
		injuries[index] = condition
	var stored: Dictionary = injuries[_condition_index(injuries, INJURY_EXPLORATION)]
	return {
		"kind": event_kind,
		"condition_type": "injury",
		"condition_id": INJURY_EXPLORATION,
		"label": String(stored.get("label", label)),
		"severity": String(stored.get("severity", requested_severity)),
		"previous_severity": previous_severity,
		"remaining_phase_checks": int(stored.get("remaining_phase_checks", duration)),
		"day": day,
		"phase_id": phase_id,
	}


static func _conditions_from_data(value: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if value is not Array:
		return result
	for stored_condition in value:
		if stored_condition is not Dictionary:
			continue
		var condition: Dictionary = stored_condition.duplicate(true)
		var condition_id := String(condition.get("id", "")).strip_edges()
		if condition_id.is_empty():
			continue
		condition["id"] = condition_id
		condition["label"] = String(condition.get("label", condition_id))
		condition["severity"] = String(condition.get("severity", SEVERITY_MINOR))
		condition["remaining_phase_checks"] = maxi(-1, int(condition.get("remaining_phase_checks", -1)))
		var blocks: Array[String] = []
		var stored_blocks = condition.get("blocks_actions", [])
		if stored_blocks is Array:
			for action_id in stored_blocks:
				var resolved_action := String(action_id)
				if not resolved_action.is_empty() and resolved_action not in blocks:
					blocks.append(resolved_action)
		condition["blocks_actions"] = blocks
		var stored_modifiers = condition.get("action_modifiers", {})
		condition["action_modifiers"] = stored_modifiers.duplicate(true) if stored_modifiers is Dictionary else {}
		result.append(condition)
	return result


static func _advance_condition_group(
		conditions: Array[Dictionary],
		condition_type: String,
		day: int,
		phase_id: String,
		events: Array[Dictionary]
	) -> Array[Dictionary]:
	var retained: Array[Dictionary] = []
	for stored_condition in conditions:
		var condition: Dictionary = stored_condition.duplicate(true)
		var remaining := int(condition.get("remaining_phase_checks", -1))
		if remaining > 0:
			remaining -= 1
			condition["remaining_phase_checks"] = remaining
		if remaining == 0:
			events.append({
				"kind": "condition_recovered",
				"condition_type": condition_type,
				"condition_id": String(condition.get("id", "")),
				"label": String(condition.get("label", "身体状况")),
				"day": day,
				"phase_id": phase_id,
			})
			continue
		retained.append(condition)
	return retained


static func _condition_index(conditions: Array[Dictionary], condition_id: String) -> int:
	for index in conditions.size():
		if String(conditions[index].get("id", "")) == condition_id:
			return index
	return -1


static func _severity_rank(severity: String) -> int:
	return 2 if severity == SEVERITY_SERIOUS else 1


static func _nutrition_label_for(stage: String) -> String:
	return {
		NUTRITION_NORMAL: "营养正常",
		NUTRITION_HUNGRY: "饥饿",
		NUTRITION_MALNOURISHED: "营养不良",
	}.get(stage, "营养状态未知")


static func _mental_label_for(stage: String) -> String:
	return {
		MENTAL_STABLE: "稳定",
		MENTAL_UNEASY: "不安",
		MENTAL_ANXIOUS: "焦虑",
	}.get(stage, "心理状态未知")


static func _action_label(action_id: String) -> String:
	return {ACTION_EXPLORATION: "外出探索"}.get(action_id, action_id)


static func _append_unique(values: Array[String], value: String) -> void:
	if not value.is_empty() and value not in values:
		values.append(value)
