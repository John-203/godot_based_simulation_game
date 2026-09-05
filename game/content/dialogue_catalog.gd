extends RefCounted
class_name DialogueCatalog

# 唯一事件“发起对话”的中文表达层。
# 这里只读取角色、意图、回应和结算语义，不推进时间，也不修改数值。


static func intent_choices() -> Array[Dictionary]:
	return [
		_choice("intent:share_feeling", "分享自己的感受", "说出最近的感受，不要求对方立刻给出解决办法。", "表达 · 拉近距离"),
		_choice("intent:seek_support", "向对方寻求支持", "坦白当前的压力，希望对方听见或给予帮助。", "求助 · 缓解压力"),
		_choice("intent:practical_talk", "认真谈谈现实问题", "围绕相处方式或眼前问题交换看法。", "讨论 · 寻找共识"),
		_choice("intent:confront_issue", "直接提出彼此的矛盾", "不再回避关系中的问题，要求把分歧说清楚。", "冲突 · 关系波动较大"),
	]


static func response_choices() -> Array[Dictionary]:
	return [
		_choice("respond_openly", "坦率回应", "不回避对方的来意，也说出自己的真实想法。", "直接 · 关系波动较大"),
		_choice("listen_carefully", "先让对方说完", "暂时不作承诺，把表达空间留给发起者。", "倾听 · 较为稳妥"),
		_choice("keep_distance", "说明现在不想谈", "划出清楚的界限，接受对方可能因此失望。", "边界 · 保护自己")
	]


static func intent_label(intent: String) -> String:
	return {
		"share_feeling": "想分享感受",
		"seek_support": "正在寻求支持",
		"practical_talk": "想认真谈谈",
		"confront_issue": "准备提出矛盾"
	}.get(intent, "想发起对话")


static func response_label(response_id: String) -> String:
	return {
		"respond_openly": "坦率回应",
		"listen_carefully": "先听下去",
		"keep_distance": "保持距离"
	}.get(response_id, response_id)


static func grade_name(grade: String) -> String:
	return {
		"critical_failure": "严重失败",
		"failure": "失败",
		"partial": "留下代价",
		"success": "顺利交流",
		"strong_success": "彼此理解",
		"critical_success": "难得的共鸣"
	}.get(grade, grade)


static func grade_headline(grade: String) -> String:
	return {
		"critical_failure": "一句话把距离推得更远",
		"failure": "双方都没有听见真正想说的部分",
		"partial": "话说出口了，尴尬也留了下来",
		"success": "这次谈话有了一个可以接受的落点",
		"strong_success": "他们比开始时更理解彼此",
		"critical_success": "避难所里出现了难得的共鸣"
	}.get(grade, "这次谈话结束了")


static func initiator_line(conversation: Dictionary, state: ShelterState) -> String:
	var initiator: ShelterCharacter = state.character(String(conversation["initiator_id"]))
	var target: ShelterCharacter = state.character(String(conversation["target_id"]))
	var intent := String(conversation["intent"])
	match intent:
		"share_feeling":
			if initiator.axis_band(initiator.extroversion) < 0:
				return "我不太擅长说这些。不过一直放着不管，好像也不会自己消失。"
			return "我想和你说说最近的感觉。不一定要得出结论，我只是不想一直憋着。"
		"seek_support":
			if initiator.axis_band(initiator.rationality) > 0:
				return "我的状态开始影响判断了。你不用替我解决问题，先听我把情况说清楚。"
			return "我今天有点撑不住。你不用做什么……让我在这里说一会儿就好。"
		"practical_talk":
			if initiator.get_favor(target.id) < -0.18:
				return "我们最近一直在避开彼此。这已经开始影响其他事情了，我想把它谈清楚。"
			return "我想确认一下我们最近相处的方式。不会耽误太久，你愿意听吗？"
		"confront_issue":
			if initiator.axis_band(initiator.altruism) > 0:
				return "我不是想指责你，但有件事继续不说，对我们都不会更好。"
			return "我们之间有件事不能再装作不存在。现在把话说清楚。"
	return "我想和你说几句话。"


static func response_line(response_id: String, responder: ShelterCharacter, initiator: ShelterCharacter) -> String:
	match response_id:
		"respond_openly":
			if responder.axis_band(responder.extroversion) < 0:
				return "……好。你既然来了，我也不想再用沉默敷衍你。"
			if responder.get_favor(initiator.id) > 0.18:
				return "当然可以。你慢慢说，我也会告诉你我真正怎么想。"
			return "可以。既然要谈，那我们都别只说一半。"
		"listen_carefully":
			if responder.axis_band(responder.rationality) > 0:
				return "你先从头说。我会听完，再决定该怎么回答。"
			return "嗯，我在听。你不用急着把每句话都说得很正确。"
		"keep_distance":
			if responder.axis_band(responder.altruism) > 0:
				return "对不起，我知道你是认真来的。但我现在没有余力接住这些。"
			return "现在不合适。我不想谈，也不想假装自己愿意谈。"
	return "我听见了。"


static func initiator_reaction(response_id: String, initiator: ShelterCharacter, grade: String) -> String:
	var failed := grade in ["failure", "critical_failure"]
	if failed:
		if initiator.axis_band(initiator.extroversion) < 0:
			return "……我明白了。先到这里吧。"
		return "好吧。看来现在说什么都只会让事情更糟。"
	if response_id == "keep_distance":
		if initiator.axis_band(initiator.rationality) > 0:
			return "好，我接受这条界限。等你愿意的时候再说。"
		return "……好。我会离开，但我可能还需要一点时间接受。"
	if response_id == "listen_carefully":
		return "谢谢。你先不用回答，让我把剩下的也说完。"
	return "我本来担心只有我一个人在认真。谢谢你愿意回答。"


static func exchange_narration(conversation: Dictionary, resolution: Dictionary, state: ShelterState) -> String:
	var initiator: ShelterCharacter = state.character(String(conversation["initiator_id"]))
	var responder: ShelterCharacter = state.character(String(conversation["target_id"]))
	var response_id := String(resolution["response_id"])
	var grade := String(resolution["grade"])
	var ending: String = {
		"critical_failure": "一次极端的坏运气让原本可以控制的分歧失去了分寸。",
		"failure": "这次交流没有建立理解，反而让双方更清楚地感到距离。",
		"partial": "他们至少把话放到了彼此面前，但还没有真正消化它。",
		"success": "表达和回应都被对方听见，关系因此产生了细小变化。",
		"strong_success": "双方没有停留在礼貌表面，而是真的理解了对方的处境。",
		"critical_success": "偶然、能力与当下状态同时站在了他们这一边。"
	}.get(grade, "对话结束了。")
	return "%s选择向%s%s；%s以“%s”回应。%s" % [
		initiator.display_name,
		responder.display_name,
		intent_label(String(conversation["intent"])),
		responder.display_name,
		response_label(response_id),
		ending
	]


static func idle_description(character: ShelterCharacter) -> String:
	if character.stress > 0.70:
		return "%s几次想靠近别人，最后还是独自留在原处。" % character.display_name
	if character.extroversion < -0.2:
		return "%s没有发起交谈，把这个时间段留给了自己。" % character.display_name
	return "%s观察了一会儿屋里的人，但这次没有找到开口的理由。" % character.display_name


static func _choice(id: String, title: String, detail: String, tag: String) -> Dictionary:
	return {"id": id, "title": title, "detail": detail, "tag": tag}
