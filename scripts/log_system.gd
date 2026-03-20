extends Node
class_name LogSystem

# =====================
# 数据
# =====================

var logs: Array[String] = []

# =====================
# 基础接口
# =====================

## 添加日志（统一入口）
func add_log(text: String) -> void:
	logs.append(text)
	print(text) # 保留控制台输出（调试用）

## 获取全部日志
func get_logs() -> Array[String]:
	return logs

## 获取最近 N 条日志
func get_recent_logs(count: int) -> Array[String]:
	return logs.slice(max(0, logs.size() - count), logs.size())

## 清空日志
func clear() -> void:
	logs.clear()

# =====================
# 行为日志
# =====================

func log_action_result(result: Dictionary, get_name_func: Callable) -> void:
	if not result.get("success", false):
		add_log("行动失败：" + str(result.get("reason", "unknown")))
		return

	for change in result.get("changes", []):
		match change["type"]:

			"group_food":
				add_log("食物变化：" + str(change["value"]))

			"satiety":
				add_log("%s 的饱食度变化：%s" % [
					get_name_func.call(change["id"]),
					str(change["value"])
				])

			"favor":
				add_log("%s 对 %s 的好感变化：%s" % [
					get_name_func.call(change["from"]),
					get_name_func.call(change["to"]),
					str(change["value"])
				])

			"stress":
				add_log("%s 的压力变化：%s" % [
					get_name_func.call(change["id"]),
					str(change["value"])
				])

# =====================
# 阶段日志
# =====================

func log_phase_status(text: String) -> void:
	add_log("状态：" + text)

func log_phase_advanced(text: String) -> void:
	add_log("进入新阶段：" + text)
