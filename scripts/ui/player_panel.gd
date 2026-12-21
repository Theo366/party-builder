extends "res://scripts/ui/panel_base.gd"
## Your own page, with tabs for stats, skills and perks.

var _tab := "stats"


func open_page() -> void:
	set_title("You")
	_render()
	open_panel()


func _render() -> void:
	UiKit.clear(content)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	for t in [["stats", "Stats"], ["skills", "Skills"], ["perks", "Perks"]]:
		var b := UiKit.button(t[1], _switch.bind(t[0]))
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.button_pressed = _tab == t[0]
		tabs.add_child(b)
	content.add_child(tabs)
	match _tab:
		"stats":
			_stats()
		"skills":
			_skills()
		"perks":
			_perks()


func _switch(tab: String) -> void:
	_tab = tab
	_render()


func _stats() -> void:
	var s: Dictionary = Game.player["stats"]
	for stat in Game.STAT_NAMES:
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label("%s: %d" % [Game.STAT_NAMES[stat], s[stat]], 28))
		col.add_child(UiKit.label(_stat_help(stat), 22, UiKit.QUIET))
	var read: Array = []
	for id in Game.player["books_read"]:
		read.append(Data.books_by_id[id]["title"])
	var col := UiKit.card_column(content)
	col.add_child(UiKit.label("Books read: %d" % read.size(), 28))
	col.add_child(UiKit.label(", ".join(read) if not read.is_empty() else "None yet. Open Books to start reading.", 22, UiKit.QUIET))
	content.add_child(UiKit.label("Your own fee: £%d a month" % Game.player["fee"], 22, UiKit.QUIET))


func _stat_help(stat: String) -> String:
	match stat:
		"charisma":
			return "Fewer people refuse to stop and talk, and you get more questions in a conversation."
		"speaking":
			return "Each good answer moves people further."
		"organisation":
			return "Will matter for running branches and appointing secretaries."
	return ""


func _skills() -> void:
	var rows := [
		["Questions per conversation", "%d" % Game.question_count()],
		["Effect of a perfect answer", "up to %d%% interest" % roundi(Game.answer_impact())],
		["Chance someone refuses to talk", "%d%%" % roundi(Game.refusal_chance() * 100.0)],
	]
	for r in rows:
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label(r[0], 24, UiKit.QUIET))
		col.add_child(UiKit.label(r[1], 28))
	content.add_child(UiKit.label("A skill tree for you and your comrades comes later.", 22, UiKit.QUIET))


func _perks() -> void:
	var perk_id: String = Game.player.get("perk", "")
	if perk_id == "" or not Data.perks.has(perk_id):
		content.add_child(UiKit.label("No perks yet.", 24, UiKit.QUIET))
		return
	var p: Dictionary = Data.perks[perk_id]
	var col := UiKit.card_column(content)
	col.add_child(UiKit.label(p["name"], 28, UiKit.RED.lightened(0.3)))
	col.add_child(UiKit.label(p["description"], 22))
	col.add_child(UiKit.label("Starting perk", 20, UiKit.QUIET))
	content.add_child(UiKit.label("More perks are picked at party milestones.", 22, UiKit.QUIET))
