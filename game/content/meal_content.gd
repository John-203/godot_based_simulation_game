extends RefCounted
class_name MealContent


static func meal_intro(session: MealSession, state: ShelterState) -> Dictionary:
	var ordered_names: Array[String] = []
	for character_id in session.participant_ids:
		var resident := state.character(character_id)
		if resident:
			ordered_names.append(resident.display_name)
	return {
		"stage": "%s · 配给准备" % state.current_phase()["label"],
		"kicker": "%s · 公共食堂" % session.meal_label,
		"headline": "开始本次%s" % session.meal_label,
		"narration": (
			"[color=#e2d6bf]居民已经在公共食堂集合。[/color]\n\n"
			+ "本轮暂时按照固定顺序发放食物：%s。每人最多领取 [color=#d1a862]%d[/color] 份，"
			+ "领取后恢复约 [color=#9fc69f]%d[/color] 点饱食度。食物耗尽后，排在后面的居民将无法进食。\n\n"
			+ "当前公共食物：[color=#d1a862]%d[/color]。进食不会消耗任何人的阶段行动，也不会推进时间。"
		) % [
			" → ".join(ordered_names),
			session.food_cost_per_person,
			roundi(session.satiety_gain * 100.0),
			state.food,
		],
		"prompt": "确认配给，或先返回当前时段",
		"choices": [
			{
				"id": "meal_resolve",
				"title": "开始发放食物",
				"detail": "依次结算所有居民；食物不足时不会透支公共库存。",
				"tag": "%d 人 · 最多消耗 %d 份" % [
					session.participant_ids.size(),
					session.participant_ids.size() * session.food_cost_per_person,
				],
			},
			{
				"id": "meal_cancel",
				"title": "先返回当前时段",
				"detail": "暂不分配食物，稍后仍可从行动页再次进入。",
				"tag": "返回 · 不消耗行动",
			},
		],
	}


static func meal_outcome(result: Dictionary, state: ShelterState, continue_text: String = "返回当前时段  →") -> Dictionary:
	var details: Array[String] = []
	for entry in result.get("results", []):
		var resident := state.character(String(entry.get("character_id", "")))
		var resident_name := resident.display_name if resident else "未知居民"
		if bool(entry.get("ate", false)):
			details.append("%s获得配给　食物 %d → %d　饱食 %d → %d" % [
				resident_name,
				int(entry.get("food_before", 0)),
				int(entry.get("food_after", 0)),
				roundi(float(entry.get("satiety_before", 0.0)) * 100.0),
				roundi(float(entry.get("satiety_after", 0.0)) * 100.0),
			])
		else:
			details.append("%s没有获得配给　公共食物已经耗尽　饱食保持 %d" % [
				resident_name,
				roundi(float(entry.get("satiety_before", 0.0)) * 100.0),
			])

	var unfed_count := int(result.get("unfed_count", 0))
	var headline := "所有人都领到了食物"
	if int(result.get("fed_count", 0)) == 0:
		headline = "储藏处没有可供分配的食物"
	elif unfed_count > 0:
		headline = "食物在队伍中途耗尽"
	return {
		"stage": "%s · 配给结果" % state.current_phase()["label"],
		"kicker": "%s · 已完成" % String(result.get("meal_label", "进食")),
		"headline": headline,
		"narration": (
			"本次共有 [color=#9fc69f]%d[/color] 人获得食物，"
			+ "[color=#d79278]%d[/color] 人未能进食。\n\n"
			+ "公共食物 [color=#d1a862]%d → %d[/color]，共消耗 %d 份。"
		) % [
			int(result.get("fed_count", 0)),
			unfed_count,
			int(result.get("food_before", 0)),
			int(result.get("food_after", 0)),
			int(result.get("food_consumed", 0)),
		],
		"whispers": details,
		"prompt": "本次进食结算",
		"continue_text": continue_text,
	}
