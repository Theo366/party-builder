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
	var tabs := []
	for t in [["comrades", "Comrades"], ["tasks", "Roles"], ["districts", "Districts"]]:
		tabs.append([t[0], t[1] + (" !" if Growth.has_new("party_" + t[0]) and t[0] != _tab else "")])
	content.add_child(UiKit.tabs(tabs, _tab, _switch))
	match _tab:
		"comrades":
			_comrades()
		"tasks":
			_tasks()
		"districts":
			_districts()
	Growth.mark_seen("party_" + _tab)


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
		var name := UiKit.label(("NEW · " if Growth.is_new("party_comrades", m["id"]) else "") + m["name"], 26, UiKit.RED.lightened(0.3))
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name)
		var fee := UiKit.label("£%d a month" % m["fee"], 22, UiKit.GOOD)
		fee.autowrap_mode = TextServer.AUTOWRAP_OFF
		top.add_child(fee)
		col.add_child(top)
		var role := Game.role_of(m["id"])
		col.add_child(UiKit.label("%s · %s · %s" % [Data.name_of(Data.skills, m["skill"]), m["job"], Game.task_by_id(role)["name"] if role != "" else "no role"], 20, UiKit.QUIET))
		col.add_child(StatIcon.stat_row(Game.member_stats(m["id"]), 22))
		var c := Growth.commitment_of(m["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var cl := UiKit.label("Commitment %d%%" % roundi(c), 18, UiKit.QUIET if c >= 25 else UiKit.BAD)
		cl.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(cl)
		var bar := UiKit.progress(c / 100.0, 12)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if c < 25:
			bar.add_theme_stylebox_override("fill", UiKit.box(UiKit.BAD, UiKit.BAD, 0, 0))
		row.add_child(bar)
		col.add_child(row)


func _tasks() -> void:
	content.add_child(UiKit.label("Each comrade has one role. Specialists go to their own job when it opens. Comrades without a role help out here and there. Doing a job again and again makes a comrade better at it.", 20, UiKit.QUIET))
	if Game.members().is_empty():
		content.add_child(UiKit.label("Recruit someone first.", 24, UiKit.QUIET))
		return
	if Growth.is_unlocked("auto_assign"):
		content.add_child(UiKit.button("Auto-assign everyone without a role", _auto))
	else:
		content.add_child(UiKit.label("Auto-assign unlocks at %d members." % int(Growth.unlock_by_id("auto_assign").get("members", 20)), 20, UiKit.QUIET))
	var summary := UiKit.card_column(content)
	for t in Data.tasks:
		var task: Dictionary = t
		var line := "%s%s: %d of %d" % ["NEW · " if Growth.is_new("party_tasks", task["id"]) else "", task["name"], Game.assigned(task["id"]).size(), int(task.get("max", 99))]
		if not Growth.task_available(task):
			line = "%s: %s" % [task["name"], _locked_text(task)]
		summary.add_child(UiKit.label(line, 20, UiKit.INK if Growth.task_available(task) else UiKit.QUIET))
	for m in Game.members():
		var member: Dictionary = m
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label("%s · %s" % [member["name"], Data.name_of(Data.skills, member["skill"])], 24, UiKit.RED.lightened(0.3)))
		var role := Game.role_of(member["id"])
		var text: String = "Role: " + (Game.task_by_id(role)["name"] if role != "" else "none (helps out)")
		if role != "":
			text += " · done %d times" % Game.task_xp(member["id"], role)
		var b := UiKit.button(text, _pick_role.bind(member))
		b.add_theme_font_size_override("font_size", 22)
		if role != "":
			b.add_theme_stylebox_override("normal", UiKit.box(Color("#4a1d1a"), UiKit.RED))
		col.add_child(b)


func _locked_text(task: Dictionary) -> String:
	if task.get("requires_action", "") != "" and not Game.has_unlock(task["requires_action"]):
		return "learn it in the skill tree"
	var u := Growth.unlock_by_id(task.get("requires_unlock", ""))
	return "unlocks at %d members" % int(u.get("members", 0))


func _pick_role(member: Dictionary) -> void:
	UiKit.clear(content)
	content.add_child(UiKit.label("Role for %s" % member["name"], 28))
	content.add_child(UiKit.label("Specialty: %s" % Data.name_of(Data.skills, member["skill"]), 22, UiKit.QUIET))
	var current := Game.role_of(member["id"])
	var none := UiKit.button(("[x] " if current == "" else "") + "No role: helps out here and there", _set_role.bind(member["id"], ""))
	content.add_child(none)
	for t in Data.tasks:
		var task: Dictionary = t
		var why := Growth.can_do_task(member, task)
		if why == "Locked":
			why = _locked_text(task).capitalize()
		var full: bool = not Game.role_has_room(task) and current != task["id"]
		var text := "%s%s · %d of %d%s" % ["[x] " if current == task["id"] else "", task["name"], Game.assigned(task["id"]).size(), int(task.get("max", 99)), " · their specialty" if Game.is_specialist(member, task) else ""]
		if why != "":
			text = "%s · %s" % [task["name"], why]
		elif full:
			text += " (full: replaces the longest-serving)"
		var b := UiKit.button(text, _set_role.bind(member["id"], task["id"]))
		b.disabled = why != ""
		b.add_theme_font_size_override("font_size", 22)
		content.add_child(b)
	content.add_child(UiKit.button("Back", _render))


func _set_role(resident_id: String, task_id: String) -> void:
	Game.set_role(resident_id, task_id)
	_render()


func _auto() -> void:
	var n := Game.auto_assign_all()
	Game.notice.emit("Gave %d comrade%s a role." % [n, "" if n == 1 else "s"] if n > 0 else "Everyone who can take a role has one.")
	_render()


func _districts() -> void:
	content.add_child(UiKit.label("Support is the share of people in a district who back the party. It grows with posters, stalls, conversations, comrades living there and campaigns, and slowly fades if you stop. Higher support makes people warmer and new people turn up.", 20, UiKit.QUIET))
	var marks: Array = Data.growth["support"]["milestones"]
	var names: Array = []
	for m in marks:
		names.append("%s at %d%%" % [m["name"], int(m["at"])])
	content.add_child(UiKit.label("Milestones: " + ", ".join(names) + ". Supporters donate £%d a month for each support point, in every district (now £%d a month)." % [int(Data.growth["support"]["donation_per_support_point"]), Growth.monthly_donations()], 20, UiKit.QUIET))
	for u in Data.unlocks:
		if u.get("kind", "") == "layer" and Growth.is_new("party_districts", u["id"]):
			content.add_child(UiKit.label("NEW · %s: %s" % [u["name"], u["description"]], 22, Color("#ffcf6b")))
	var ds: Array = Data.city_map.get("districts", []).duplicate()
	ds.sort_custom(func(a, b): return Growth.support_of(a["id"]) > Growth.support_of(b["id"]))
	for d in ds:
		var col := UiKit.card_column(content)
		var top := HBoxContainer.new()
		var name := UiKit.label(d["name"], 24)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name)
		var sup := Growth.support_of(d["id"])
		var pct := UiKit.label("%d%%" % roundi(sup), 24, UiKit.RED.lightened(0.3) if sup >= 10 else UiKit.QUIET)
		pct.autowrap_mode = TextServer.AUTOWRAP_OFF
		top.add_child(pct)
		col.add_child(top)
		col.add_child(UiKit.progress(sup / 100.0, 14))
		var bits: Array = []
		var m := Growth.milestone_name(d["id"])
		if m != "":
			bits.append(m)
		var living := 0
		for mem in Game.members():
			if mem["district"] == d["id"]:
				living += 1
		bits.append("1 comrade lives here" if living == 1 else "%d comrades live here" % living)
		if not Growth.campaign.is_empty() and Growth.campaign["district"] == d["id"]:
			bits.append("campaign running")
		col.add_child(UiKit.label(" · ".join(bits), 18, UiKit.QUIET))
