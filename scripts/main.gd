extends Node2D

@onready var phase_label = $CanvasLayer/MarginContainer/VBoxContainer/PhaseLabel
@onready var log_label = $CanvasLayer/MarginContainer/VBoxContainer/PanelContainer/LogLabel
@onready var target_label = $CanvasLayer/MarginContainer/VBoxContainer/TargetLabel
@onready var talk_button = $CanvasLayer/MarginContainer/VBoxContainer/ButtonRow/TalkButton
@onready var give_food_button = $CanvasLayer/MarginContainer/VBoxContainer/ButtonRow/GiveFoodButton
@onready var bob_button = $CanvasLayer/MarginContainer/VBoxContainer/CharacterList/BobButton
@onready var carol_button = $CanvasLayer/MarginContainer/VBoxContainer/CharacterList/CarolButton
@onready var interaction_panel = $CanvasLayer/MarginContainer/VBoxContainer/InteractionPanel
@onready var interaction_title_label = $CanvasLayer/MarginContainer/VBoxContainer/InteractionPanel/InteractionTitleLabel
@onready var interaction_buttons = $CanvasLayer/MarginContainer/VBoxContainer/InteractionPanel/InteractionButtons

# =====================
# 实例化其他组成部分
# =====================

var game_state: GameState
var action_system: ActionSystem
var log_system: LogSystem
var interaction_rules: InteractionRules
var interaction_scene: InteractionScene
var npc_interaction_policy: NpcInteractionPolicy

# =====================
# 初始化函数
# =====================

func init_characters():
	var alice = CharacterData.new()
	alice.id = "10001"
	alice.display_name = "Alice"

	var bob = CharacterData.new()
	bob.id = "10002"
	bob.display_name = "Bob"

	var carol = CharacterData.new()
	carol.id = "10003"
	carol.display_name = "Carol"

	game_state.add_character(alice)
	game_state.add_character(bob)
	game_state.add_character(carol)

	# 设置当前玩家
	game_state.set_current_player("10001")

func init_relations():
	var all_ids = game_state.get_all_character_ids()

	for id in all_ids:
		var c = game_state.get_character(id)
		c.init_relations(all_ids)

# =====================
# 行动次数控制
# =====================

var max_actions_per_phase: int = 1
var actions_left: int = 0

## 各阶段最大行动次数
func get_max_actions_for_phase() -> int:
	match game_state.get_current_phase():
		"Morning":
			return 2
		"Night":
			return 1
	return 1

##重置行动次数
func reset_actions() -> void:
	max_actions_per_phase = get_max_actions_for_phase()
	actions_left = max_actions_per_phase
	
## 判断是否可以行动
func can_act() -> bool:
	return actions_left > 0

## 推进阶段
func advance_phase() -> void:
	game_state.next_phase()
	reset_actions()
	log_system.log_phase_advanced(get_phase_status_text())
	
	update_phase_ui()
	update_log_ui()

## 执行行动
func perform_action(action_type: String, actor_id: String, target_id: String = "") -> void:
	if not can_act():
		log_system.add_log("当前阶段已无行动次数")
		update_phase_ui()
		update_log_ui()
		return

	var result = action_system.execute_action(action_type, actor_id, target_id)

	log_system.log_action_result(result, Callable(self, "get_display_name"))

	if result["success"]:
		actions_left -= 1
		log_system.log_phase_status(get_phase_status_text())

		if actions_left <= 0:
			advance_phase()
			return

	update_phase_ui()
	update_log_ui()

# =====================
# UI相关
# =====================

## 更新阶段栏
func update_phase_ui():
	phase_label.text = get_phase_status_text()

## 更新日志栏
func update_log_ui():
	log_label.text = "\n".join(log_system.get_logs())

## 更新目标栏
func update_target_ui():
	target_label.text = get_target_text()

# =====================
# 工具函数
# =====================

func print_debug_info():
	print("Characters:", game_state.get_all_character_ids())
	

func get_display_name(id: String) -> String:
	var c = game_state.get_character(id)
	if c != null:
		return c.display_name
	return id

func get_phase_status_text() -> String:
	return "Day %d | %s | Actions %d/%d" % [
		game_state.day,
		game_state.get_current_phase(),
		actions_left,
		max_actions_per_phase
	]

func get_target_text() -> String:
	return "Target: " + get_display_name(selected_target_id)

# 快速检查函数
func debug_print_logs():
	print("===== LOG HISTORY =====")
	for log in log_system.get_logs():
		print(log)
	print("===== END =====")

# =====================
# 测试函数
# =====================

var selected_target_id: String = "10002"

func _on_talk_button_pressed() -> void:
	var result = interaction_scene.start_session(
		game_state.current_player_id,
		selected_target_id,
		"social",
		"closeness",
		2
	)

	if not result.get("success", false):
		log_system.add_log("无法开始互动：" + str(result.get("reason", "unknown")))
	else:
		log_system.add_log("开始互动：交流 / 亲近")
		log_system.add_log("当前阶段：" + str(result["state"]["stage"]))

	update_log_ui()
	update_interaction_ui()
	
	try_advance_npc_interaction_turn()

func _on_give_food_button_pressed() -> void:
	perform_action("give_food", game_state.current_player_id, selected_target_id)
	update_phase_ui()
	update_log_ui()
	
func _on_bob_button_pressed() -> void:
	selected_target_id = "10002"
	update_target_ui()
	
func _on_carol_button_pressed() -> void:
	selected_target_id = "10003"
	update_target_ui()

func test_start_interaction():
	var result = interaction_scene.start_session(
		game_state.current_player_id,
		selected_target_id,
		"social",
		"closeness",
		4
	)
	print(result)

func test_next_interaction_step():
	if interaction_scene.is_waiting_for_input():
		var result = interaction_scene.submit_move("approach", "player chose approach")
		print(result)

func clear_interaction_buttons() -> void:
	for child in interaction_buttons.get_children():
		child.queue_free()

func update_interaction_ui() -> void:
	clear_interaction_buttons()

	if interaction_scene == null or not interaction_scene.is_active:
		interaction_panel.visible = false
		return

	interaction_panel.visible = true

	var state = interaction_scene.get_session_state()
	var moves = interaction_scene.get_available_moves()

	interaction_title_label.text = "Interaction | %s | %s" % [
		state.get("stage", ""),
		get_display_name(state.get("current_actor_id", ""))
	]

	for move in moves:
		var btn := Button.new()
		btn.text = interaction_rules.get_move_label(move)
		btn.pressed.connect(_on_interaction_move_pressed.bind(move))
		interaction_buttons.add_child(btn)

func _on_interaction_move_pressed(move: String) -> void:
	var result = interaction_scene.submit_move(move, "player selected %s" % move)

	if not result.get("success", false):
		log_system.add_log("互动失败：" + str(result.get("reason", "unknown")))
		update_log_ui()
		update_interaction_ui()
		return

	log_system.add_log("你选择了：%s" % interaction_rules.get_move_label(move))

	if result.get("type", "") == "interaction_session_ended":
		log_system.add_log("互动结束")
		log_system.add_log("历史步数：" + str(result.get("history", []).size()))
		update_log_ui()
		update_interaction_ui()
		return

	update_log_ui()
	update_interaction_ui()

	# 玩家行动后，如果轮到 NPC，就自动继续
	try_advance_npc_interaction_turn()

func try_advance_npc_interaction_turn() -> void:
	if interaction_scene == null:
		return

	if not interaction_scene.is_active:
		return

	# 如果当前轮到玩家，就停下等待输入
	if interaction_scene.should_wait_for_player(game_state.current_player_id):
		update_interaction_ui()
		return

	# 否则说明当前轮到 NPC
	var state = interaction_scene.get_session_state()
	var moves = interaction_scene.get_available_moves()

	if moves.is_empty():
		var result = interaction_scene.force_end("no_available_moves")
		log_system.add_log("互动结束：无可用动作")
		update_log_ui()
		update_interaction_ui()
		return

	var chosen_move = npc_interaction_policy.choose_move(state, moves)
	var label = interaction_rules.get_move_label(chosen_move)

	var result = interaction_scene.submit_move(chosen_move, "npc selected %s" % chosen_move)
	
	log_system.add_log("NPC回合 | actor=%s | move=%s | next_actor=%s" % [
		get_display_name(state.get("current_actor_id", "")),
		label,
		get_display_name(interaction_scene.get_session_state().get("current_actor_id", ""))
	])

	if result.get("success", false):
		log_system.add_log("%s 选择了：%s" % [
			get_display_name(state.get("current_actor_id", "")),
			label
		])
	else:
		log_system.add_log("NPC互动推进失败：" + str(result.get("reason", "unknown")))

	update_log_ui()
	update_interaction_ui()

	var new_state = interaction_scene.get_session_state()

	# 如果已经进入 closing，就先不要递归自动推进
	if String(new_state.get("stage", "")) == "closing":
		return

	if interaction_scene.is_active and not interaction_scene.should_wait_for_player(game_state.current_player_id):
		try_advance_npc_interaction_turn()

# =====================
# 主函数
# =====================

func _ready():
	game_state = GameState.new()
	add_child(game_state)
	
	action_system = ActionSystem.new()
	add_child(action_system)
	action_system.setup(game_state)
	
	interaction_rules = InteractionRules.new()
	add_child(interaction_rules)

	interaction_scene = InteractionScene.new()
	add_child(interaction_scene)
	interaction_scene.setup(interaction_rules)
	
	npc_interaction_policy = NpcInteractionPolicy.new()
	add_child(npc_interaction_policy)
	npc_interaction_policy.setup(interaction_rules, game_state)
	
	log_system = LogSystem.new()
	add_child(log_system)

	init_characters()
	init_relations()
	reset_actions()
	
	#update_phase_ui()
	#update_log_ui()
	interaction_panel.visible = false
	update_interaction_ui()
	
	game_state.get_character("10001").stress = 0.5
	game_state.get_character("10002").stress = 0.5

	talk_button.pressed.connect(_on_talk_button_pressed)
	give_food_button.pressed.connect(_on_give_food_button_pressed)
	bob_button.pressed.connect(_on_bob_button_pressed)
	carol_button.pressed.connect(_on_carol_button_pressed)
	
	#test_start_interaction()
	#test_next_interaction_step()
	
	print_debug_info()
	#log_system.log_phase_status(get_phase_status_text())

	update_phase_ui()
	update_log_ui()
	update_target_ui()
	
	## 检查日志
	#debug_print_logs()
	
