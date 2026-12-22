extends "res://scripts/ui/panel_base.gd"
## The party: comrades as compact cards with stat icons, and a Tasks tab where
## favourites are assigned to jobs.

const StatIcon = preload("res://scripts/ui/stat_icon.gd")

var _tab := "comrades"


func open_list() -> void:
	set_title("Your party")
	_render()
	open_panel()


func _render() -> void:
	UiKit.clear(content)
	content.add_child(UiKit.tabs([["comrades", "Comrades"], ["tasks", "Tasks"]], _tab, _switch))
	if _tab == "comrades":
		_comrades()
	else:
		_tasks()


func _switch(tab: String) -> void:
	_tab = tab
	_render()


func _comrades() -> void:
	var members := Game.members()
	content.add_child(UiKit.label("%d members including you · £%d a month · £%d in the treasury" % [members.size() + 1, Game.monthly_income(), roundi(Game.money)], 22, UiKit.QUIET))
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 6)
	for pair in [["charisma", "Charisma"], ["speaking", "Speaking"], ["organisation", "Organisation"]]:
		legend.add_child(StatIcon.make(pair[0], 22))
		var l := UiKit.label(pair[1] + "  ", 18, UiKit.QUIET)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		legend.add_child(l)
	content.add_child(legend)
	if members.is_empty():
		content.add_child(UiKit.label("No comrades yet. Tap a resident on the map to talk to them. Students are the easiest to win over.", 24, UiKit.QUIET))
	for m in members:
		var col := UiKit.card_column(content)
		var top := HBoxContainer.new()
		var name := UiKit.label(m["name"], 26, UiKit.RED.lightened(0.3))
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name)
		var fee := UiKit.label("£%d a month" % m["fee"], 22, UiKit.GOOD)
		fee.autowrap_mode = TextServer.AUTOWRAP_OFF
		top.add_child(fee)
		col.add_child(top)
		col.add_child(UiKit.label("%s · %s" % [Data.name_of(Data.skills, m["skill"]), m["job"]], 20, UiKit.QUIET))
		col.add_child(StatIcon.stat_row(Game.member_stats(m["id"]), 22))


func _tasks() -> void:
	content.add_child(UiKit.label("Pick favourites for each job, so you don't have to choose every time. Doing a job again and again makes a comrade better at it.", 22, UiKit.QUIET))
	if Game.members().is_empty():
		content.add_child(UiKit.label("Recruit someone first.", 24, UiKit.QUIET))
		return
	for t in Data.tasks:
		var task: Dictionary = t
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label(task["name"], 26, UiKit.RED.lightened(0.3)))
		col.add_child(UiKit.label(task["description"], 20, UiKit.QUIET))
		var picked: Array = Game.assignments.get(task["id"], [])
		for m in Game.members():
			var member: Dictionary = m
			var on: bool = member["id"] in picked
			var skilled: bool = member["skill"] == task["skill"]
			var text := "%s%s%s · done %d times" % ["[x] " if on else "[  ] ", member["name"], " (skilled)" if skilled else "", Game.task_xp(member["id"], task["id"])]
			var b := UiKit.button(text, _toggle.bind(task["id"], member["id"]))
			b.custom_minimum_size = Vector2(0, 64)
			b.add_theme_font_size_override("font_size", 22)
			if on:
				b.add_theme_stylebox_override("normal", UiKit.box(Color("#4a1d1a"), UiKit.RED))
			col.add_child(b)


func _toggle(task_id: String, resident_id: String) -> void:
	Game.toggle_assignment(task_id, resident_id)
	_render()
