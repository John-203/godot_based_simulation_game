extends Resource
class_name ShelterCharacter

const CharacterHealthStateScript = preload("res://game/domain/character_health_state.gd")

var id: String
var display_name: String
var color: Color
var appearance: CharacterAppearanceSpec

# 最小性格轴：只影响选择倾向，不直接保证行为。
var extroversion: float = 0.0
var altruism: float = 0.0
var rationality: float = 0.0

# 最小能力轴：只影响行动检定和代价。
var strength: float = 0.5
var intelligence: float = 0.5
var social: float = 0.5

# 动态状态轴。
var satiety: float = 0.7
var health_state: CharacterHealthState = CharacterHealthStateScript.new()
var stress: float = 0.3

var reputation: float = 0.0
var favor: Dictionary[String, float] = {}
var memories: Array[Dictionary] = []


func configure(character_id: String, name: String, accent: Color) -> ShelterCharacter:
	id = character_id
	display_name = name
	color = accent
	return self


func configure_profile(profile: CharacterProfile) -> ShelterCharacter:
	if not profile:
		return self
	configure(profile.character_id, profile.display_name, profile.accent_color)
	appearance = profile.appearance.duplicate_spec() if profile.appearance else null
	extroversion = profile.extroversion
	altruism = profile.altruism
	rationality = profile.rationality
	strength = profile.strength
	intelligence = profile.intelligence
	social = profile.social
	return self


func to_profile() -> CharacterProfile:
	var profile := CharacterProfile.new().configure(
		id,
		display_name,
		appearance.duplicate_spec() if appearance else CharacterAppearanceSpec.new(),
		color
	)
	return profile.configure_traits(
		extroversion,
		altruism,
		rationality,
		strength,
		intelligence,
		social
	)


func to_dictionary() -> Dictionary:
	return {
		"id": id,
		"display_name": display_name,
		"color": color.to_html(true),
		"appearance": appearance.to_dictionary() if appearance else {},
		"personality": {
			"extroversion": extroversion,
			"altruism": altruism,
			"rationality": rationality,
		},
		"abilities": {
			"strength": strength,
			"intelligence": intelligence,
			"social": social,
		},
		"condition": {
			"satiety": satiety,
			"health_state": health_state.to_dictionary() if health_state else {},
			"stress": stress,
			"reputation": reputation,
		},
		"favor": favor.duplicate(true),
		"memories": memories.duplicate(true),
	}


static func from_dictionary(data: Dictionary) -> ShelterCharacter:
	var result := ShelterCharacter.new().configure(
		String(data.get("id", "")),
		String(data.get("display_name", "")),
		Color(String(data.get("color", "d9b26fff")))
	)
	var appearance_data = data.get("appearance", {})
	if appearance_data is Dictionary and not appearance_data.is_empty():
		result.appearance = CharacterAppearanceSpec.from_dictionary(appearance_data)
	var personality = data.get("personality", {})
	if personality is Dictionary:
		result.extroversion = clampf(float(personality.get("extroversion", 0.0)), -1.0, 1.0)
		result.altruism = clampf(float(personality.get("altruism", 0.0)), -1.0, 1.0)
		result.rationality = clampf(float(personality.get("rationality", 0.0)), -1.0, 1.0)
	var abilities = data.get("abilities", {})
	if abilities is Dictionary:
		result.strength = clampf(float(abilities.get("strength", 0.5)), 0.0, 1.0)
		result.intelligence = clampf(float(abilities.get("intelligence", 0.5)), 0.0, 1.0)
		result.social = clampf(float(abilities.get("social", 0.5)), 0.0, 1.0)
	var condition = data.get("condition", {})
	if condition is Dictionary:
		result.satiety = float(condition.get("satiety", 0.7))
		var stored_health_state = condition.get("health_state", {})
		if stored_health_state is Dictionary and not stored_health_state.is_empty():
			result.health_state = CharacterHealthState.from_dictionary(stored_health_state)
		# Legacy saves may still contain condition.energy and condition.health.
		# Both belonged to removed prototype meters and are intentionally ignored.
		result.stress = float(condition.get("stress", 0.3))
		result.reputation = float(condition.get("reputation", 0.0))
	result.clamp_values()
	var stored_favor = data.get("favor", {})
	if stored_favor is Dictionary:
		for target_id in stored_favor:
			result.favor[String(target_id)] = clampf(float(stored_favor[target_id]), -1.0, 1.0)
	var stored_memories = data.get("memories", [])
	if stored_memories is Array:
		for memory in stored_memories:
			if memory is Dictionary:
				result.memories.append(memory.duplicate(true))
	return result


func personality_impression(run_seed: int) -> String:
	var e := _axis_positive(extroversion, run_seed, "extroversion")
	var a := _axis_positive(altruism, run_seed, "altruism")
	var r := _axis_positive(rationality, run_seed, "rationality")
	var key := "%d%d%d" % [int(e), int(a), int(r)]
	return {
		"111": "可靠的奉献者",
		"110": "乐观的老好人",
		"101": "精明的狐狸",
		"100": "任性的要求者",
		"011": "沉默的实干家",
		"010": "心软的倾听者",
		"001": "冷静的独狼",
		"000": "敏感的刺猬"
	}.get(key, "难以捉摸的人")


func personality_axes_text() -> String:
	return "外向 %s　利他 %s　理性 %s" % [
		_signed_percent(extroversion),
		_signed_percent(altruism),
		_signed_percent(rationality)
	]


func ability_impression() -> String:
	var best := maxf(strength, maxf(intelligence, social))
	if is_equal_approx(best, strength):
		return "体能见长"
	if is_equal_approx(best, intelligence):
		return "善于分析"
	return "擅长沟通"


func relation_label(target_id: String) -> String:
	var value := get_favor(target_id)
	if value < -0.55:
		return "明显敌视"
	if value < -0.18:
		return "心存芥蒂"
	if value <= 0.18:
		return "尚未熟悉"
	if value <= 0.55:
		return "愿意亲近"
	return "十分信赖"


func axis_band(value: float) -> int:
	if value < -0.2:
		return -1
	if value > 0.2:
		return 1
	return 0


func get_favor(target_id: String) -> float:
	return favor.get(target_id, 0.0)


func change_favor(target_id: String, amount: float) -> void:
	favor[target_id] = clampf(get_favor(target_id) + amount, -1.0, 1.0)


func ability_value(ability_id: String) -> float:
	match ability_id:
		"strength": return strength
		"intelligence": return intelligence
		"social": return social
	return 0.0


func remember(tag: String, actor_id: String, target_id: String, valence: float, intensity: float, day: int, text: String) -> void:
	memories.push_front({
		"tag": tag,
		"actor_id": actor_id,
		"target_id": target_id,
		"valence": clampf(valence, -1.0, 1.0),
		"intensity": clampf(intensity, 0.0, 1.0),
		"day": day,
		"text": text
	})
	if memories.size() > 8:
		memories.resize(8)


func memory_bias(tag: String, related_id: String = "") -> float:
	var result := 0.0
	for memory in memories:
		if String(memory.get("tag", "")) != tag:
			continue
		var actor_id := String(memory.get("actor_id", ""))
		var target_id := String(memory.get("target_id", ""))
		if not related_id.is_empty() and actor_id != related_id and target_id != related_id:
			continue
		result += float(memory.get("valence", 0.0)) * float(memory.get("intensity", 0.0))
	return clampf(result, -1.0, 1.0)


func decay_memories(factor: float = 0.80) -> void:
	var retained: Array[Dictionary] = []
	for memory in memories:
		memory["intensity"] = float(memory.get("intensity", 0.0)) * factor
		if float(memory["intensity"]) >= 0.08:
			retained.append(memory)
	memories = retained


func recent_memory_text(tag: String = "", related_id: String = "") -> String:
	for memory in memories:
		if not tag.is_empty() and String(memory.get("tag", "")) != tag:
			continue
		if not related_id.is_empty():
			var actor_id := String(memory.get("actor_id", ""))
			var target_id := String(memory.get("target_id", ""))
			if actor_id != related_id and target_id != related_id:
				continue
		return String(memory.get("text", "还没有留下鲜明记忆。"))
	return "还没有留下鲜明记忆。"


func clamp_values() -> void:
	satiety = clampf(satiety, 0.0, 1.0)
	if not health_state:
		health_state = CharacterHealthStateScript.new()
	stress = clampf(stress, 0.0, 1.0)
	reputation = clampf(reputation, -1.0, 1.0)


func presence_toward(player_id: String) -> String:
	if id == player_id:
		if health_state.nutrition_stage == CharacterHealthState.NUTRITION_MALNOURISHED:
			return "营养不良让你连站稳都需要费力。"
		if health_state.mental_stage == CharacterHealthState.MENTAL_ANXIOUS:
			return "持续的焦虑让你开始怀疑自己还能在这里坚持多久。"
		if health_state.mental_stage == CharacterHealthState.MENTAL_UNEASY:
			return "积累的不安让你始终无法真正放松。"
		if health_state.nutrition_stage != CharacterHealthState.NUTRITION_NORMAL or not health_state.injuries.is_empty() or not health_state.illnesses.is_empty():
			return "你能感觉到身体状况正在拖慢行动。"
		if stress > 0.70:
			return "你的思绪怎么也安静不下来。"
		return "你仍能保持行动。"

	var attitude := get_favor(player_id)
	if health_state.mental_stage == CharacterHealthState.MENTAL_ANXIOUS:
		return "长期焦虑使其不断打量出口，像是在考虑离开。"
	if health_state.mental_stage == CharacterHealthState.MENTAL_UNEASY:
		return "持续显得不安，很难长时间停留在同一个地方。"
	if stress > 0.78:
		return "神经紧绷，反复观察周围。"
	if health_state.nutrition_stage == CharacterHealthState.NUTRITION_MALNOURISHED:
		return "营养不良，连日常动作都显得吃力。"
	if not health_state.injuries.is_empty() or not health_state.illnesses.is_empty():
		return "身体状况不佳，动作比平时迟缓。"
	if attitude < -0.30:
		return "刻意避开你的目光。"
	if attitude < -0.08:
		return "回答你时显得过分谨慎。"
	if attitude > 0.45:
		return "你靠近时，明显放松了一些。"
	if attitude > 0.15:
		return "愿意在你附近停留。"
	if satiety < 0.30:
		return "注意力总被食物吸引。"
	return "暂时很难读懂态度。"


func _axis_positive(value: float, run_seed: int, axis_id: String) -> bool:
	if not is_zero_approx(value):
		return value > 0.0
	var token := "%d|%s|%s" % [run_seed, id, axis_id]
	var stable_value := 17
	for index in token.length():
		stable_value = posmod(stable_value * 33 + token.unicode_at(index), 2147483647)
	return stable_value % 2 == 0


func _signed_percent(value: float) -> String:
	return "%+d" % roundi(value * 100.0)
