extends ExplorationView
class_name MealView

## Dedicated production-facing communal meal scene. It reuses the proven
## participant rail and character inspector shell, while replacing every
## exploration-specific role, metric, header, and background concern.


func _ready() -> void:
	super._ready()
	location_label.text = "公共食堂\n定时配给"
	participant_heading.text = "本次用餐 · 0 人"


func _build_store_silhouette() -> void:
	var wall := ColorRect.new()
	wall.anchor_top = 0.13
	wall.anchor_right = 1.0
	wall.anchor_bottom = 1.0
	wall.color = Color("302a22")
	wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wall)

	var sign := Label.new()
	sign.position = Vector2(785, 105)
	sign.text = "M E S S   H A L L"
	sign.add_theme_font_size_override("font_size", 36)
	sign.add_theme_color_override("font_color", Color("b89b6655"))
	sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sign)

	for y in [315.0, 500.0, 685.0]:
		var table := ColorRect.new()
		table.position = Vector2(345, y)
		table.size = Vector2(820, 28)
		table.color = Color("171714")
		table.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(table)
	for x in [420.0, 650.0, 880.0, 1110.0]:
		var chair := ColorRect.new()
		chair.position = Vector2(x, 345)
		chair.size = Vector2(58, 230)
		chair.color = Color("1d1b17")
		chair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(chair)


func _update_header(state: ShelterState, stage: String) -> void:
	time_label.text = "第 %02d 天 · %s\n%s" % [state.day, state.current_phase()["time"], stage]
	resource_label.text = "公共食物  %d\n进食结算不推进时间" % state.food


func _participant_heading_text(count: int) -> String:
	return "本次用餐 · %d 人" % count


func _participant_role_text(character: ShelterCharacter, state: ShelterState) -> String:
	return "用餐者 · 当前由你扮演" if character.id == state.player_id else "用餐者"


func _participant_metrics_text(character: ShelterCharacter) -> String:
	return "饱食 %d\n身心 %s\n压力 %d" % [
		roundi(character.satiety * 100.0),
		character.health_state.summary(),
		roundi(character.stress * 100.0),
	]


func _details_return_text() -> String:
	return "返回进食场景"
