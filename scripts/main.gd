extends Node2D

@onready var phase_label = $CanvasLayer/MarginContainer/VBoxContainer/PhaseLabel
@onready var log_label = $CanvasLayer/MarginContainer/VBoxContainer/PanelContainer/LogLabel
@onready var target_label = $CanvasLayer/MarginContainer/VBoxContainer/TargetLabel
@onready var talk_button = $CanvasLayer/MarginContainer/VBoxContainer/ButtonRow/TalkButton
@onready var give_food_button = $CanvasLayer/MarginContainer/VBoxContainer/ButtonRow/GiveFoodButton
@onready var bob_button = $CanvasLayer/MarginContainer/VBoxContainer/CharacterList/BobButton
@onready var carol_button = $CanvasLayer/MarginContainer/VBoxContainer/CharacterList/CarolButton

# =====================
# 实例化其他组成部分
# =====================

var game_state: GameState
var action_system: ActionSystem
var log_system: LogSystem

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
	perform_action("talk", game_state.current_player_id, selected_target_id)
	update_phase_ui()
	update_log_ui()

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

# =====================
# 主函数
# =====================

func _ready():
	game_state = GameState.new()
	add_child(game_state)
	
	action_system = ActionSystem.new()
	add_child(action_system)
	action_system.setup(game_state)
	
	log_system = LogSystem.new()
	add_child(log_system)

	init_characters()
	init_relations()
	reset_actions()
	
	#update_phase_ui()
	#update_log_ui()
	
	game_state.get_character("10001").stress = 0.5
	game_state.get_character("10002").stress = 0.5

	talk_button.pressed.connect(_on_talk_button_pressed)
	give_food_button.pressed.connect(_on_give_food_button_pressed)
	bob_button.pressed.connect(_on_bob_button_pressed)
	carol_button.pressed.connect(_on_carol_button_pressed)
	
	print_debug_info()
	#log_system.log_phase_status(get_phase_status_text())

	update_phase_ui()
	update_log_ui()
	update_target_ui()
	
	## 检查日志
	#debug_print_logs()
	
