extends RefCounted
class_name DemoContent

const DialogueCatalogScript = preload("res://game/content/dialogue_catalog.gd")
const CharacterGeneratorScript = preload("res://game/characters/character_generator.gd")

const DEFAULT_CAST_SIZE := 4
const MAX_CAST_SIZE := 6


static func create_new_game(seed: int = 0, cast_size: int = DEFAULT_CAST_SIZE) -> ShelterState:
	var state := ShelterState.new()
	state.configure_seed(seed)
	var generator := CharacterGeneratorScript.new()
	var used_names: Dictionary[String, bool] = {}
	var resident_count := clampi(cast_size, 2, MAX_CAST_SIZE)
	for index in resident_count:
		var character := _generate_character(state, generator, index, used_names)
		state.add_character(character)
		if index == 0:
			state.player_id = character.id
	for actor in state.all_characters():
		for target in state.all_characters():
			if actor.id != target.id:
				actor.change_favor(target.id, state.rng.randf_range(-0.18, 0.18))
	return state


static func player_turn_scene(
		state: ShelterState,
		player_acted: bool,
		last_action_text: String = "",
		scheduled_meal: Dictionary = {}
	) -> Dictionary:
	var phase := state.current_phase()
	var player := state.character(state.player_id)
	var npc_names := _resident_names(state.npc_characters())
	var body := (
		"[color=#d9cfbd]%s，%s。[/color]\n\n"
		+ "本次避难所生成了 %d 名随机居民；你当前扮演 [color=#%s]%s[/color]。"
		+ "你可以与居民交谈、选择独处，或从当前时段发起外出探索。完成行动后，只有你明确结束本时段，其他尚未行动的居民才会依次自主行动。"
	) % [
		phase["time"],
		phase["label"],
		state.all_characters().size(),
		player.color.to_html(false),
		player.display_name,
	]
	var choices: Array[Dictionary] = []
	if not scheduled_meal.is_empty():
		var meal_label := String(scheduled_meal.get("meal_label", "进食"))
		body += "\n\n[color=#d1a862]本时段可以前往公共食堂准备%s；在开始分配前可以随时返回。[/color]" % meal_label
		choices.append(_choice(
			"scheduled_meal",
			"前往公共食堂 · %s" % meal_label,
			"查看本次配给顺序。开始发放前可以返回，进食本身不消耗行动，也不推进时间。",
			"时段事件 · 不消耗行动"
		))
	if player_acted:
		body += "\n\n[color=#f0d6a2]%s[/color]\n\n你的行动已经完成。只要你不结束这个时间段，其他居民就不会开始行动，时钟也不会前进。" % last_action_text
		choices.append(_choice(
			"end_player_turn",
			"结束这个时间段",
			"现在开始逐个结算%s的自主行动。" % npc_names,
			"进入居民行动阶段"
		))
	else:
		var exploration_block_reason := player.health_state.action_block_reason(CharacterHealthState.ACTION_EXPLORATION)
		if exploration_block_reason.is_empty():
			choices.append(_choice(
				"explore_start",
				"前往附近的废弃商店",
				"独自前往，或者邀请一名尚未行动的居民同行。探索不绑定当前时段，会消耗参与者的行动并降低饱食度。",
				"外出探索 · 当前食物 %d" % state.food
			))
		else:
			body += "\n\n[color=#d28f7b]当前不能外出探索：%s。[/color]" % exploration_block_reason
		if not state.npc_characters().is_empty():
			choices.append(_choice(
				"talk_start",
				"对话",
				"先选择一名居民，再进入独立对话界面决定谈话意图。",
				"社交行动 · %d 名可选居民" % state.npc_characters().size()
			))
		choices.append(_choice(
			"stay_alone",
			"这个时间段独处",
			"不发起谈话，让%s整理自己的状态。" % player.display_name,
			"主动选择不社交"
		))
		choices.append(_choice(
			"auto_phase",
			"托管整个时间段",
			"%s全部使用同一套 AI 行动与回应规则。" % _resident_names(state.all_characters()),
			"观察随机居民自主互动"
		))
		if state.current_phase_id() != "work":
			choices.append(_choice(
				"reroll_cast",
				"重新生成一组居民",
				"使用新的种子重新生成姓名、体型、五官、发型、颜色和人物属性。",
				"更换随机阵容"
			))

	return {
		"presentation": "scene",
		"stage": "玩家行动",
		"kicker": "聚居地行动 · 时间段开始",
		"title": "%s这段时间要做什么？" % player.display_name if not player_acted else "%s的行动已经完成" % player.display_name,
		"body": body,
		"choices": choices,
		"insights": _flow_insights(state, player_acted),
	}


static func player_talk_target_scene(state: ShelterState) -> Dictionary:
	var player := state.character(state.player_id)
	var choices: Array[Dictionary] = []
	for target in state.npc_characters():
		choices.append(_choice(
			"talk:%s" % target.id,
			target.display_name,
			"%s · 对你%s。选择后再决定这次谈话的意图。" % [
				target.personality_impression(state.seed_value),
				_favor_phrase(target, state.player_id),
			],
			"选择对话对象"
		))
	choices.append(_choice(
		"cancel_talk_target",
		"返回行动选择",
		"暂时不决定对话对象，不消耗行动机会。",
		"返回 · 不消耗行动"
	))
	return {
		"presentation": "scene",
		"stage": "玩家行动 · 选择对话对象",
		"kicker": "聚居地社交",
		"title": "%s想找谁谈谈？" % player.display_name,
		"body": "选择一名当前居民作为对话对象。此时谈话尚未开始，返回不会消耗行动，也不会推进时间。",
		"choices": choices,
		"insights": [
			"对话对象由玩家直接选择，不进行目标判定。",
			"选定对象后仍可在意图界面取消并回到行动页。",
		],
	}


static func player_intent_scene(state: ShelterState, target_id: String) -> Dictionary:
	var player := state.character(state.player_id)
	var target := state.character(target_id)
	var choices := DialogueCatalogScript.intent_choices()
	choices.append(_choice(
		"cancel_player_conversation",
		"暂时不谈",
		"返回当前时间段重新选择行动，不消耗行动机会。",
		"返回 · 不消耗行动"
	))
	return {
		"presentation": "conversation",
		"stage": "玩家行动 · 选择谈话意图",
		"speaker_id": target.id,
		"title": "你准备与%s交谈" % target.display_name,
		"speaker_caption": "%s · 对你%s" % [
			target.personality_impression(state.seed_value),
			_favor_phrase(target, player.id),
		],
		"opening": (
			"[color=#bdb6aa]%s注意到你走近，但谈话还没有真正开始。[/color]"
			+ "\n\n[font_size=20]你希望以什么意图开口？[/font_size]"
		) % target.display_name,
		"choices": choices,
		"prompt": "选择这次谈话的意图",
		"insights": [
			"目标与意图由玩家决定，不进行行动意愿、目标或意图检定。",
			"%s仍会按照性格、关系、压力与 d20 自主选择回应。" % target.display_name,
		],
	}


static func health_phase_outcome(evaluation: Dictionary, state: ShelterState) -> Dictionary:
	var details: Array[String] = []
	for event in evaluation.get("events", []):
		var display_name := String(event.get("display_name", "某位居民"))
		match String(event.get("kind", "")):
			"nutrition_changed":
				details.append("%s　%s → %s" % [
					display_name,
					String(event.get("from_label", "营养状态未知")),
					String(event.get("to_label", "营养状态未知")),
				])
			"mental_state_changed":
				details.append("%s　心理状态：%s → %s（压力 %d）" % [
					display_name,
					String(event.get("from_label", "心理状态未知")),
					String(event.get("to_label", "心理状态未知")),
					roundi(float(event.get("stress", 0.0)) * 100.0),
				])
			"condition_recovered":
				details.append("%s　%s已经恢复" % [display_name, String(event.get("label", "身体状况"))])
	for departure in evaluation.get("departures", []):
		var departure_details = departure.get("details", {})
		var display_name := String(departure.get("display_name", "某位居民"))
		if String(departure.get("reason", "")) == "chronic_anxiety":
			var anxious_checks := int(departure_details.get("consecutive_anxious_high_stress_checks", 0)) if departure_details is Dictionary else 0
			details.append("%s　进入焦虑后又持续高压 %d 个阶段，已经离开避难所" % [display_name, anxious_checks])
		else:
			var low_checks := int(departure_details.get("consecutive_low_satiety_checks", 0)) if departure_details is Dictionary else 0
			details.append("%s　连续 %d 个阶段低于饱食阈值，已从当前居民名单移除" % [display_name, low_checks])
	if details.is_empty():
		details.append("本阶段没有产生新的身心状态变化。")
	return {
		"stage": "阶段入口 · 身心状态判定",
		"kicker": "阶段判定 · 行动开始前",
		"headline": "居民的身心状态发生了变化",
		"narration": (
			"本阶段已按当前饱食度与压力完成一次营养和心理状态判定，并推进临时伤病的恢复进度。"
			+ "[color=#a9a397]\n\n同一阶段无论重进界面或读取存档，都不会再次累计。[/color]"
		),
		"dialogue": "",
		"whispers": details,
		"prompt": "当前身心状态",
		"continue_text": "进入本时段  →",
	}


static func character_departure_game_over(evaluation: Dictionary, state: ShelterState) -> Dictionary:
	var player_name := "主角"
	var low_checks := 35
	var anxious_checks := 15
	var reason := String(evaluation.get("player_removal_reason", "starvation"))
	for departure in evaluation.get("departures", []):
		if not bool(departure.get("was_player", false)):
			continue
		player_name = String(departure.get("display_name", player_name))
		reason = String(departure.get("reason", reason))
		var details = departure.get("details", {})
		if details is Dictionary:
			low_checks = int(details.get("consecutive_low_satiety_checks", low_checks))
			anxious_checks = int(details.get("consecutive_anxious_high_stress_checks", anxious_checks))
		break
	if reason == "chronic_anxiety":
		return {
			"stage": "避难所生活终止",
			"kicker": "持续焦虑",
			"headline": "%s离开了避难所" % player_name,
			"narration": (
				"%s进入焦虑状态后又连续 %d 个阶段承受高压，最终不再相信自己能继续留在这里。"
				+ "\n\n[color=#a9a397]这不是一次压力波动，而是长期心理状态达到明确的离去条件。[/color]"
			) % [player_name, anxious_checks],
			"dialogue": "",
			"whispers": ["第 %d 天 · %s" % [state.day, state.current_phase().get("label", "未知时段")]],
			"prompt": "本次生存已经结束",
			"continue_visible": false,
		}
	return {
		"stage": "生存终止",
		"kicker": "长期营养不足",
		"headline": "%s已经无法继续生存" % player_name,
		"narration": (
			"%s连续 %d 个阶段处于低饱食状态。身体状况已经越过当前原型允许继续行动的界限。"
			+ "\n\n[color=#a9a397]这不是健康值归零，而是长期营养状态达到明确的移除条件。[/color]"
		) % [player_name, low_checks],
		"dialogue": "",
		"whispers": ["第 %d 天 · %s" % [state.day, state.current_phase().get("label", "未知时段")]],
		"prompt": "本次验证已结束",
		"continue_visible": false,
	}


static func starvation_game_over(evaluation: Dictionary, state: ShelterState) -> Dictionary:
	return character_departure_game_over(evaluation, state)


static func exploration_party_scene(
		state: ShelterState,
		leader_id: String = "",
		candidate_ids: Variant = null,
		allow_cancel: bool = true
	) -> Dictionary:
	if leader_id.is_empty():
		leader_id = state.player_id
	var leader := state.character(leader_id)
	var resolved_candidates: Array[String] = []
	if candidate_ids == null:
		resolved_candidates = state.available_character_ids(leader_id)
	else:
		resolved_candidates.assign(candidate_ids)
	var choices: Array[Dictionary] = [_choice(
		"explore_solo",
		"独自前往",
		"只使用%s的能力和当前状态进行探索，不需要说服任何人。" % leader.display_name,
		"风险更集中 · 无协作加成"
	)]
	for companion_id in resolved_candidates:
		var companion := state.character(companion_id)
		if not companion or companion.id == leader_id:
			continue
		choices.append(_choice(
			"explore_invite:%s" % companion.id,
			"邀请 %s 同行" % companion.display_name,
			"%s · 力量 %d、智力 %d、身心%s；对你的态度是“%s”。" % [
				companion.personality_impression(state.seed_value),
				roundi(companion.strength * 100.0),
				roundi(companion.intelligence * 100.0),
				companion.health_state.summary(),
				companion.relation_label(leader_id),
			],
			"需要对方自主接受"
		))
	if allow_cancel:
		choices.append(_choice(
			"explore_cancel",
			"暂时不去",
			"返回当前时段，重新选择本次行动。",
			"不消耗行动"
		))
	return {
		"presentation": "exploration",
		"stage": "%s · 外出准备" % ("玩家行动" if leader_id == state.player_id else "居民行动"),
		"kicker": "%s · 废弃商店" % state.current_phase()["label"],
		"title": "谁和%s一起去？" % leader.display_name,
		"body": (
			"[color=#d9cfbd]附近的废弃商店可能还残留着密封食品，但倒塌的货架和阴暗通道同样危险。[/color]\n\n"
			+ "智力影响搜索路线，力量影响搬运与脱困；身体状态和压力会修正执行效果。"
			+ "同行者提供协作加成，但会自己判断是否接受邀请。当前公共食物为 [color=#d1a862]%d[/color]。"
		) % state.food,
		"choices": choices,
		"insights": [
			"① 选择独行或邀请同行者",
			"② 同行者根据关系、性格、状态、食物压力和 d20 回应",
			"③ 探索使用能力、状态、协作、关系和 d20 结算",
		],
	}


static func exploration_player_invitation_scene(
		state: ShelterState,
		leader_id: String,
		player_id: String
	) -> Dictionary:
	var leader := state.character(leader_id)
	var player := state.character(player_id)
	return {
		"presentation": "exploration",
		"stage": "居民行动 · 外出邀请",
		"kicker": "%s · 废弃商店" % state.current_phase()["label"],
		"title": "%s邀请你一起外出" % leader.display_name,
		"body": (
			"[color=#d9cfbd]%s准备前往附近的废弃商店，并邀请%s同行。[/color]\n\n"
			+ "接受后，你和%s都会消耗本阶段行动；拒绝则不消耗你的行动，%s会自行决定是否独自出发。"
		) % [leader.display_name, player.display_name, leader.display_name, leader.display_name],
		"prompt": "你是否接受邀请？",
		"choices": [
			_choice("explore_accept_invitation", "接受邀请", "加入%s的探索队伍。" % leader.display_name, "共同外出 · 消耗行动"),
			_choice("explore_decline_invitation", "拒绝邀请", "留在聚居地，不参与这次探索。", "不消耗你的行动"),
		],
	}


static func exploration_invitation_outcome(invitation: Dictionary, state: ShelterState) -> Dictionary:
	var leader := state.character(String(invitation["leader_id"]))
	var companion := state.character(String(invitation["companion_id"]))
	var roll_line := "接受邀请　d20（%d）%+d关系 %+d利他 %+d现实需要 %+d状态 ＝ %d / 难度 %d" % [
		invitation["die"],
		invitation["relationship_modifier"],
		invitation["altruism_modifier"],
		invitation["practical_modifier"],
		invitation["condition_modifier"],
		invitation["total"],
		invitation["difficulty"],
	]
	return {
		"stage": "%s · 外出准备" % ("玩家行动" if leader.id == state.player_id else "居民行动"),
		"kicker": "邀请被拒绝 · 行动尚未消耗",
		"headline": "%s不准备同行" % companion.display_name,
		"narration": "%s向%s说明了废弃商店的计划，但%s根据当前关系、自己的状态和避难所需要，决定这次不加入。\n\n[color=#a9a397]本次准备中不会再次邀请%s；你仍可以独自出发、邀请其他居民，或取消探索。[/color]" % [
			leader.display_name,
			companion.display_name,
			companion.display_name,
			companion.display_name,
		],
		"dialogue": "",
		"whispers": [roll_line],
		"prompt": "邀请判定",
		"continue_text": "重新选择同行者  →",
	}


static func exploration_event_scene(
		event_data: Dictionary,
		session: ExplorationSession,
		state: ShelterState
	) -> Dictionary:
	var leader := state.character(session.leader_id)
	var event_id := String(event_data.get("id", ""))
	var choices_by_id := {}
	for availability in event_data.get("choices", []):
		choices_by_id[String(availability.get("id", ""))] = availability
	var choices: Array[Dictionary] = []
	var title := "继续探索"
	var body := ""
	var prompt := "%s需要作出决定" % leader.display_name
	match event_id:
		"shelf_search":
			title = "倒塌货架后还藏着什么？"
			body = "[color=#d9cfbd]队伍在商店深处发现一排被杂物压住的货架。翻找需要额外消耗饱食度，但可能找到仍可食用的密封食品。[/color]\n\n搜索使用队伍最高智力进行检定；跳过则不会获得货架中的物资。"
			choices = [
				_event_choice("shelf_search", "搬开杂物并搜索", "全体成员各消耗 5 点饱食度，再进行搜索检定。", "可能获得 1—4 份食物", choices_by_id),
				_event_choice("shelf_skip", "跳过货架", "保存当前饱食度，继续深入商店。", "没有搜索收获", choices_by_id),
			]
		"danger_crossing":
			title = "前方通道正在坍塌"
			body = "[color=#d9cfbd]通往出口的地面布满碎玻璃，头顶的吊顶不断落下灰尘。队伍可以绕开危险区，也可以冒险快速穿过。[/color]\n\n稳妥路线保证无人受伤；冒险路线不消耗额外饱食度，但失败时会随机造成一名成员受伤。"
			choices = [
				_event_choice("danger_safe", "绕行稳妥路线", "全体成员各消耗 4 点饱食度，保证安全通过。", "稳定 · 无受伤判定", choices_by_id),
				_event_choice("danger_risk", "冒险穿过通道", "不消耗额外饱食度，使用队伍力量和身体状态检定。", "风险 · 可能受伤", choices_by_id),
			]
		"survivor_encounter":
			var survivor := session.pending_survivor_character()
			title = "货仓里传来微弱的声音"
			body = "[color=#d9cfbd]队伍找到了一名独自在商店中藏身的幸存者：%s。对方愿意跟随队伍离开，但是否将其带回营地，要由领队决定。[/color]\n\n当前公共食物为 [color=#d1a862]%d[/color]，营地现有 %d 名居民。接纳后，%s会成为正式居民，但本时段不会再执行行动。" % [
				survivor.display_name,
				state.food,
				state.all_characters().size(),
				survivor.display_name,
			]
			choices = [
				_event_choice("survivor_accept", "接纳%s" % survivor.display_name, "将这名随机生成的幸存者带回营地。", "增加一名居民", choices_by_id),
				_event_choice("survivor_refuse", "拒绝接纳", "让对方自行寻找其他去处。", "营地人数不变", choices_by_id),
			]
	return {
		"presentation": "exploration",
		"stage": "探索阶段 %d / %d" % [event_data.get("number", 1), event_data.get("total", 1)],
		"kicker": "%s · 领队 %s" % [state.current_phase()["label"], leader.display_name],
		"title": title,
		"body": body,
		"prompt": prompt,
		"choices": choices,
	}


static func exploration_event_outcome(
		result: Dictionary,
		session: ExplorationSession,
		state: ShelterState,
		continue_text: String
	) -> Dictionary:
	var event_id := String(result.get("event_id", ""))
	var headline := "队伍继续前进"
	var narration := ""
	var details: Array[String] = []
	match event_id:
		"shelf_search":
			if String(result.get("outcome", "")) == "skipped":
				headline = "队伍放弃了货架"
				narration = "领队决定保存当前的饱食状态，没有让队伍翻动沉重的杂物。"
				details.append("没有消耗饱食度，也没有获得食物")
			else:
				var food_gained := int(result.get("food_gained", 0))
				headline = "货架里找到了食物" if food_gained > 0 else "货架已经被搜空"
				narration = "队伍清理了压在货架前的杂物，并检查了每一处仍然封闭的包装。"
				details.append("搜索检定　d20（%d）%+d智力 %+d状态 %+d同行 ＝ %d / 难度 %d" % [
					result["die"], result["intelligence_modifier"], result["condition_modifier"],
					result["companion_modifier"], result["total"], result["difficulty"],
				])
				details.append("全体成员饱食 -5 · 公共食物 %+d" % food_gained)
		"danger_crossing":
			var outcome := String(result.get("outcome", ""))
			if outcome == "safe":
				headline = "队伍安全绕过危险区"
				narration = "领队选择了更远但稳定的路线。队伍花费了更多时间和食物储备，没有人受伤。"
				details.append("全体成员饱食 -4 · 无受伤判定")
			elif outcome == "escaped":
				headline = "冒险没有造成伤亡"
				narration = "队伍抓住坠物之间的空隙快速通过，最终无人受伤。"
				details.append("遇险检定　d20（%d）%+d力量 %+d状态 %+d同行 ＝ %d / 难度 %d" % [
					result["die"], result["strength_modifier"], result["condition_modifier"],
					result["companion_modifier"], result["total"], result["difficulty"],
				])
			else:
				var injured := state.character(String(result.get("injured_character_id", "")))
				headline = "%s在通道中受伤" % injured.display_name
				narration = "冒险穿越没有按计划进行。其他人将%s从坠落的杂物旁拖了出来。" % injured.display_name
				details.append("遇险检定　d20（%d）%+d力量 %+d状态 %+d同行 ＝ %d / 难度 %d" % [
					result["die"], result["strength_modifier"], result["condition_modifier"],
					result["companion_modifier"], result["total"], result["difficulty"],
				])
				details.append("%s：%s · 全队压力 +3" % [injured.display_name, result["injury_event"].get("label", "出现伤情")])
		"survivor_encounter":
			var survivor_name := String(result.get("survivor_name", "幸存者"))
			if bool(result.get("accepted", false)):
				headline = "%s将加入营地" % survivor_name
				narration = "领队同意接纳%s。对方跟随队伍返回，并从现在起成为营地居民。" % survivor_name
				details.append("新居民已加入 · 本时段已标记为行动结束")
			else:
				headline = "队伍没有接纳%s" % survivor_name
				narration = "领队拒绝将%s带回营地。短暂交谈后，双方在商店出口分开。" % survivor_name
				details.append("营地居民数量不变")
	return {
		"stage": "探索阶段 %d / %d · 结果" % [session.current_event_index, session.event_queue.size()],
		"kicker": "废弃商店 · 领队决定已执行",
		"headline": headline,
		"narration": narration,
		"whispers": details,
		"prompt": "阶段结果",
		"continue_text": continue_text,
	}


static func exploration_outcome(
		result: Dictionary,
		state: ShelterState,
		continue_text: String = "返回聚居地  →"
	) -> Dictionary:
	var leader := state.character(String(result["leader_id"]))
	var companion_id := String(result["companion_id"])
	var companion := state.character(companion_id) if not companion_id.is_empty() else null
	var grade := String(result["grade"])
	var group_name := "%s和%s" % [leader.display_name, companion.display_name] if companion else leader.display_name
	var headline: String = {
		"success": "%s顺利完成了探索" % group_name,
		"partial": "探索带来了收获与代价",
		"failure": "%s带着伤情返回" % group_name,
	}.get(grade, "探索结束")
	var details: Array[String] = [
		"固定事件顺序：货架搜索 → 遇险通道 → 幸存者遭遇",
		"公共食物 %d → %d（%+d）" % [result["food_before"], result["food_after"], result["food_gained"]],
	]
	for event_result in result.get("event_results", []):
		match String(event_result.get("event_id", "")):
			"shelf_search": details.append("货架：%s，获得 %d 份食物" % [String(event_result.get("outcome", "")), int(event_result.get("food_gained", 0))])
			"danger_crossing": details.append("遇险：%s" % String(event_result.get("outcome", "")))
			"survivor_encounter": details.append("幸存者：%s%s" % [String(event_result.get("survivor_name", "")), "加入营地" if bool(event_result.get("accepted", false)) else "未加入"])
	for delta in result["participant_deltas"]:
		var participant := state.character(String(delta["character_id"]))
		var delta_line := "%s　饱食 %+.0f　压力 %+.0f　声望 %+.0f" % [
			participant.display_name,
			float(delta["satiety"]) * 100.0,
			float(delta["stress"]) * 100.0,
			float(delta["reputation"]) * 100.0,
		]
		var injuries: Array = delta.get("injury_events", [])
		for injury_event in injuries:
			delta_line += "　身体：%s" % String(injury_event.get("label", "出现伤情"))
		details.append(delta_line)
	if companion:
		details.append("%s与%s的双向好感均变化 %+.0f" % [leader.display_name, companion.display_name, float(result["relation_delta"]) * 100.0])
	var survivor: Dictionary = result.get("survivor", {})
	var survivor_line := ""
	if bool(survivor.get("encountered", false)):
		survivor_line = "\n\n[color=#d1a862]%s%s。[/color]" % [
			String(survivor.get("display_name", "幸存者")),
			"已经作为新居民随队返回" if bool(survivor.get("accepted", false)) else "没有加入营地",
		]
	return {
		"stage": "%s · 外出结果" % ("玩家行动" if leader.id == state.player_id else "居民行动"),
		"kicker": "废弃商店 · %s" % _exploration_grade_label(grade),
		"headline": headline,
		"narration": "%s完成了全部三个探索阶段，共带回 [color=#d1a862]%d[/color] 份食物。%s\n\n[color=#a9a397]探索已经消耗出发成员在本时段的行动，但没有推进当前%s。[/color]" % [
			group_name, result["food_gained"], survivor_line, state.current_phase()["label"],
		],
		"whispers": details,
		"prompt": "探索总结",
		"continue_text": continue_text,
	}


static func incoming_conversation_scene(conversation: Dictionary, state: ShelterState) -> Dictionary:
	var initiator := state.character(String(conversation["initiator_id"]))
	var player := state.character(state.player_id)
	var intent_roll: Dictionary = conversation["intent_roll"]
	var action_roll: Dictionary = conversation["action_roll"]
	var target_roll: Dictionary = conversation["target_roll"]
	return {
		"presentation": "conversation",
		"stage": "居民行动 · 需要你的回应",
		"speaker_id": initiator.id,
		"title": "%s主动找到了%s" % [initiator.display_name, player.display_name],
		"speaker_caption": "%s · %s" % [initiator.personality_impression(state.seed_value), DialogueCatalogScript.intent_label(String(conversation["intent"]))],
		"opening": "[color=#bdb6aa]%s在自己的行动阶段选择了%s。[/color]\n\n[font_size=20]“%s”[/font_size]" % [
			initiator.display_name,
			player.display_name,
			DialogueCatalogScript.initiator_line(conversation, state),
		],
		"choices": DialogueCatalogScript.response_choices(),
		"insights": [
			"%s决定是否交谈　d20（%d）%+d倾向 ＝ %d / 10" % [initiator.display_name, action_roll["die"], action_roll["modifier"], action_roll["total"]],
			"目标选择了%s　d20（%d）%+d关系与记忆 ＝ %d" % [player.display_name, target_roll["die"], target_roll["modifier"], target_roll["total"]],
			"%s　d20（%d）%+d动机 ＝ %d" % [DialogueCatalogScript.intent_label(String(conversation["intent"])), intent_roll["die"], intent_roll["modifier"], intent_roll["total"]],
		],
	}


static func exchange_outcome(
		conversation: Dictionary,
		resolution: Dictionary,
		state: ShelterState,
		player_was_initiator: bool,
		continue_text: String
	) -> Dictionary:
	var initiator := state.character(String(conversation["initiator_id"]))
	var responder := state.character(String(conversation["target_id"]))
	var speaker := responder if player_was_initiator else initiator
	var initiator_words := DialogueCatalogScript.initiator_line(conversation, state)
	var responder_words := DialogueCatalogScript.response_line(String(resolution["response_id"]), responder, initiator)
	var dialogue := responder_words
	var exchange_text := ""
	if not player_was_initiator:
		dialogue = DialogueCatalogScript.initiator_reaction(String(resolution["response_id"]), initiator, String(resolution["grade"]))
		exchange_text = "%s\n“%s”\n\n%s\n“%s”" % [
			_character_heading(responder),
			responder_words,
			_character_heading(initiator),
			dialogue,
		]
	else:
		exchange_text = "%s\n“%s”\n\n%s\n“%s”" % [
			_character_heading(initiator),
			initiator_words,
			_character_heading(responder),
			responder_words,
		]
	var roll_line := "交流检定　d20（%d）%+d社交 %+d状态 %+d关系 %+d回应 ＝ %d / 难度 %d" % [
		resolution["die"],
		resolution["ability_modifier"],
		resolution["state_modifier"],
		resolution["relationship_modifier"],
		resolution["response_modifier"],
		resolution["total"],
		resolution["difficulty"],
	]
	var consequences: Array[String] = ["%s · %s" % [DialogueCatalogScript.grade_name(String(resolution["grade"])), roll_line]]
	if player_was_initiator:
		consequences.push_front("玩家选择的谈话意图：%s" % DialogueCatalogScript.intent_label(String(conversation["intent"])))
	for effect in resolution["effects"]:
		consequences.append(String(effect))
	consequences.append("%s→%s 好感 %+.0f；%s→%s 好感 %+.0f。" % [
		initiator.display_name,
		responder.display_name,
		float(resolution["initiator_favor_delta"]) * 100.0,
		responder.display_name,
		initiator.display_name,
		float(resolution["responder_favor_delta"]) * 100.0,
	])
	return {
		"presentation": "conversation",
		"stage": (
			"玩家行动 · %s" % DialogueCatalogScript.intent_label(String(conversation["intent"]))
			if player_was_initiator
			else "居民行动"
		),
		"speaker_id": speaker.id,
		"speaker_caption": "%s · %s" % [speaker.personality_impression(state.seed_value), speaker.ability_impression()],
		"headline": DialogueCatalogScript.grade_headline(String(resolution["grade"])),
		"dialogue": dialogue,
		"exchange_text": exchange_text,
		"narration": DialogueCatalogScript.exchange_narration(conversation, resolution, state),
		"whispers": consequences,
		"continue_text": continue_text,
	}


static func npc_phase_report(records: Array[Dictionary], state: ShelterState, auto_managed: bool) -> Dictionary:
	var paragraphs: Array[String] = []
	var details: Array[String] = []
	for record in records:
		var action: Dictionary = record["action"]
		var initiator := state.character(String(action["initiator_id"]))
		if String(action["kind"]) == "idle":
			paragraphs.append(DialogueCatalogScript.idle_description(initiator))
			var action_roll: Dictionary = action["action_roll"]
			details.append("%s没有发起对话　d20（%d）%+d倾向 ＝ %d / 10" % [initiator.display_name, action_roll["die"], action_roll["modifier"], action_roll["total"]])
			continue
		if String(action["kind"]) == "exploration":
			var exploration: Dictionary = record["resolution"]
			var companion_id := String(exploration.get("companion_id", ""))
			var companion := state.character(companion_id) if not companion_id.is_empty() else null
			paragraphs.append(
				"%s%s前往废弃商店，结果为“%s”，带回 %d 份食物。" % [
					initiator.display_name,
					"与%s一起" % companion.display_name if companion else "独自",
					_exploration_grade_label(String(exploration["grade"])),
					int(exploration["food_gained"]),
				]
			)
			var decision: Dictionary = action.get("action_roll", {})
			details.append("%s选择探索　d20（%d）%+d倾向 ＝ %d / %d；随后完成 %d 个探索事件" % [
				initiator.display_name,
				int(decision.get("die", 0)),
				int(decision.get("modifier", 0)),
				int(decision.get("total", 0)),
				int(decision.get("difficulty", 0)),
				exploration.get("event_results", []).size(),
			])
			continue
		var target := state.character(String(action["target_id"]))
		var resolution: Dictionary = record["resolution"]
		paragraphs.append("%s选择了%s，%s；%s选择%s。最终结果是“%s”。" % [
			initiator.display_name,
			target.display_name,
			DialogueCatalogScript.intent_label(String(action["intent"])),
			target.display_name,
			DialogueCatalogScript.response_label(String(resolution["response_id"])),
			DialogueCatalogScript.grade_name(String(resolution["grade"])),
		])
		details.append("%s→%s　交流检定 %d / 难度 %d" % [initiator.display_name, target.display_name, resolution["total"], resolution["difficulty"]])
	if paragraphs.is_empty():
		paragraphs.append("这个时间段没有留下额外的居民行动记录。")
	var player := state.character(state.player_id)
	var mode_text := (
		"这个时间段由系统完整托管：%s与其他居民没有使用不同规则。" % player.display_name
		if auto_managed
		else "所有非玩家居民都已经完成一次独立行动判定。"
	)
	return {
		"stage": "时间段结算",
		"kicker": "全员托管完成 · 最后一步" if auto_managed else "居民行动完成 · 最后一步",
		"headline": "所有人的行动都结束了" if auto_managed else "其他居民的行动已经结束",
		"narration": "%s\n\n%s\n\n[color=#a9a397]只有现在，时间才准备进入下一个阶段。[/color]" % [mode_text, "\n\n".join(paragraphs)],
		"dialogue": "",
		"whispers": details,
		"prompt": "本时段记录",
		"continue_text": "进入下一个时间段  →",
	}


static func _generate_character(
		state: ShelterState,
		generator: CharacterGenerator,
		index: int,
		used_names: Dictionary[String, bool]
	) -> ShelterCharacter:
	var character: ShelterCharacter
	for attempt in 8:
		var appearance_seed := _character_seed(state.seed_value, index, attempt)
		character = generator.generate_random_character(appearance_seed, "resident_%02d" % (index + 1))
		if not used_names.has(character.display_name):
			break
	if used_names.has(character.display_name):
		character.display_name = "%s·%d" % [character.display_name, index + 1]
	used_names[character.display_name] = true
	character.satiety = state.rng.randf_range(0.42, 0.82)
	character.stress = state.rng.randf_range(0.22, 0.72)
	return character


static func _character_seed(run_seed: int, index: int, attempt: int) -> int:
	var mixed := posmod(run_seed, 2147483647)
	mixed = posmod(mixed * 48271 + (index + 1) * 104729 + attempt * 15485863, 2147483647)
	return maxi(1, mixed)


static func _flow_insights(state: ShelterState, player_acted: bool) -> Array[String]:
	return [
		"① %s的玩家行动　%s" % [state.character(state.player_id).display_name, "已完成" if player_acted else "进行中"],
		"② 玩家明确结束时间段",
		"③ %s依次自主行动　→　④ 进入下一时段" % _resident_names(state.npc_characters()),
	]


static func _resident_names(residents: Array[ShelterCharacter]) -> String:
	var names: Array[String] = []
	for resident in residents:
		names.append(resident.display_name)
	return "、".join(names)


static func _character_heading(character: ShelterCharacter) -> String:
	return "[color=#%s]%s[/color]" % [character.color.to_html(false), character.display_name]


static func _favor_phrase(character: ShelterCharacter, target_id: String) -> String:
	return "的态度是“%s”" % character.relation_label(target_id)


static func _exploration_grade_label(grade: String) -> String:
	return {
		"success": "成功",
		"partial": "部分成功",
		"failure": "失败",
	}.get(grade, grade)


static func _event_choice(
		id: String,
		title: String,
		detail: String,
		tag: String,
		availability_by_id: Dictionary
	) -> Dictionary:
	var result := _choice(id, title, detail, tag)
	var availability: Dictionary = availability_by_id.get(id, {})
	result["enabled"] = bool(availability.get("enabled", true))
	result["disabled_reason"] = String(availability.get("disabled_reason", ""))
	return result


static func _choice(id: String, title: String, detail: String, tag: String) -> Dictionary:
	return {"id": id, "title": title, "detail": detail, "tag": tag}
