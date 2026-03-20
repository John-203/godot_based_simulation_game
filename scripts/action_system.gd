extends Node
class_name ActionSystem

# ==================================================
# ActionSystem
# --------------------------------------------------
# 负责处理所有“会改变游戏状态”的角色行动。
#
# 当前包含：
# - talk      : 对话
# - give_food : 分配食物
#
# 设计原则：
# 1. ActionSystem 只负责“行为逻辑”
# 2. 不负责日志显示与 UI 表现
# 3. 所有行为统一返回 Dictionary 结果
# 4. 返回结果中使用 changes[] 描述状态变化
# ==================================================

# 对当前游戏状态的引用。
# 由 Main 在初始化时通过 setup() 注入。
var game_state: GameState


# ==================================================
# 初始化
# ==================================================

## 将 GameState 注入到 ActionSystem 中
## 这样本系统执行行为时，就能直接修改同一个世界状态。
func setup(gs: GameState) -> void:
	if gs == null:
		push_error("ActionSystem.setup(): GameState is null.")
		return

	game_state = gs


# ==================================================
# 公共接口
# ==================================================

## 统一行动入口
##
## 参数：
## - action_type : 行动类型，例如 "talk" / "give_food"
## - actor_id    : 行动发起者 id
## - target_id   : 行动目标 id（如果有）
##
## 返回：
## {
##     "success": bool,
##     "type": String,
##     "reason": String,
##     "changes": Array
## }
func execute_action(action_type: String, actor_id: String, target_id: String = "") -> Dictionary:
	if game_state == null:
		return _make_failure_result(action_type, "game_state_not_initialized")

	match action_type:
		"talk":
			return talk(actor_id, target_id)
		"give_food":
			return give_food(actor_id, target_id)
		_:
			return _make_failure_result(action_type, "unknown_action_type")


# ==================================================
# 行动：对话
# ==================================================

## 对话行为
##
## 规则（v0.1）：
## - 禁止角色对自己行动
## - 发起者对接收者好感 +0.05
## - 接收者对发起者好感 +0.10
## - 发起者压力 -0.05
## - 接收者压力 -0.10
func talk(actor_id: String, target_id: String) -> Dictionary:
	if actor_id == target_id:
		return _make_failure_result("talk", "same_actor_and_target")

	var actor_c = game_state.get_character(actor_id)
	var target_c = game_state.get_character(target_id)

	if actor_c == null or target_c == null:
		return _make_failure_result("talk", "invalid_character_id")

	# ===== 执行行为 =====

	actor_c.add_favor(target_id, 0.05)
	target_c.add_favor(actor_id, 0.10)

	actor_c.stress -= 0.05
	target_c.stress -= 0.10

	actor_c.clamp_values()
	target_c.clamp_values()

	# ===== 返回结构化结果 =====

	return {
		"success": true,
		"type": "talk",
		"reason": "",
		"actor": actor_id,
		"target": target_id,
		"changes": [
			{
				"type": "favor",
				"from": actor_id,
				"to": target_id,
				"value": 0.05
			},
			{
				"type": "favor",
				"from": target_id,
				"to": actor_id,
				"value": 0.10
			},
			{
				"type": "stress",
				"id": actor_id,
				"value": -0.05
			},
			{
				"type": "stress",
				"id": target_id,
				"value": -0.10
			}
		]
	}


# ==================================================
# 行动：给予食物
# ==================================================

## 分配食物行为
##
## 规则（v0.1）：
## - 禁止角色对自己行动
## - 需要消耗 1 点群体 food
## - 接收者饱食度 +0.10
## - 发起者对接收者好感 +0.05
## - 接收者对发起者好感 +0.10
## - 发起者压力 -0.05
## - 接收者压力 -0.10
func give_food(actor_id: String, target_id: String) -> Dictionary:
	if actor_id == target_id:
		return _make_failure_result("give_food", "same_actor_and_target")

	var actor_c = game_state.get_character(actor_id)
	var target_c = game_state.get_character(target_id)

	if actor_c == null or target_c == null:
		return _make_failure_result("give_food", "invalid_character_id")

	if game_state.food < 1:
		return _make_failure_result("give_food", "no_food")

	# ===== 执行行为 =====

	game_state.food -= 1

	target_c.satiety += 0.10

	actor_c.add_favor(target_id, 0.05)
	target_c.add_favor(actor_id, 0.10)

	actor_c.stress -= 0.05
	target_c.stress -= 0.10

	actor_c.clamp_values()
	target_c.clamp_values()
	game_state.clamp_values()

	# ===== 返回结构化结果 =====

	return {
		"success": true,
		"type": "give_food",
		"reason": "",
		"actor": actor_id,
		"target": target_id,
		"changes": [
			{
				"type": "group_food",
				"value": -1
			},
			{
				"type": "satiety",
				"id": target_id,
				"value": 0.10
			},
			{
				"type": "favor",
				"from": actor_id,
				"to": target_id,
				"value": 0.05
			},
			{
				"type": "favor",
				"from": target_id,
				"to": actor_id,
				"value": 0.10
			},
			{
				"type": "stress",
				"id": actor_id,
				"value": -0.05
			},
			{
				"type": "stress",
				"id": target_id,
				"value": -0.10
			}
		]
	}


# ==================================================
# 辅助函数
# ==================================================

## 统一生成失败结果
##
## 这样可以保证所有失败返回结构一致，
## 便于日志系统、UI 系统和调试代码统一处理。
func _make_failure_result(action_type: String, reason: String) -> Dictionary:
	return {
		"success": false,
		"type": action_type,
		"reason": reason,
		"changes": []
	}
