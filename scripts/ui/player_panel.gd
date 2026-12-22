extends "res://scripts/ui/panel_base.gd"
## Your own page: stats, skill tree, perks and party goals.

const StatIcon = preload("res://scripts/ui/stat_icon.gd")

var _tab := "stats"


func open_page() -> void:
	set_title("You")
	_render()
	open_panel()
	Growth.mark_seen("you")


func _render() -> void:
	UiKit.clear(content)
	var points := int(Game.player.get("skill_points", 0))
	var skills_label := "Skills (%d)" % points if points > 0 else "Skills"
	var pp := int(Game.player.get("perk_points", 0))
	var perks_label := "Perks (%d)" % pp if pp > 0 else "Perks"
	content.add_child(UiKit.tabs([["stats", "Stats"], ["skills", skills_label], ["perks", perks_label]], _tab, _switch))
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
	var help := {
		"charisma": "Fewer people refuse to talk; more questions per conversation.",
		"speaking": "Each good answer moves people further.",
		"organisation": "Will matter for running branches and appointing secretaries.",
	}
	for stat in Game.STAT_NAMES:
		var col := UiKit.card_column(content)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.add_child(StatIcon.make(stat, 30))
		var l := UiKit.label("%s: %d" % [Game.STAT_NAMES[stat], s[stat]], 26)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(l)
		col.add_child(row)
		col.add_child(UiKit.label(help[stat], 20, UiKit.QUIET))
	var col := UiKit.card_column(content)
	col.add_child(UiKit.label("Right now", 24, UiKit.RED.lightened(0.3)))
	col.add_child(UiKit.label("%d questions per conversation · perfect answers move people up to %d%% · %d%% of people refuse to talk" % [Game.question_count(), roundi(Game.answer_impact()), roundi(Game.refusal_chance() * 100.0)], 20))
	content.add_child(UiKit.label("Books read: %d · Your fee: £%d a month" % [Game.player["books_read"].size(), Game.player["fee"]], 20, UiKit.QUIET))


func _skills() -> void:
	var points := int(Game.player.get("skill_points", 0))
	content.add_child(UiKit.label("%d skill point%s to spend. You earn one for each recruit. Skills further from the centre also cost money." % [points, "" if points == 1 else "s"], 22, UiKit.QUIET))
	content.add_child(UiKit.button("Open the skill tree", func(): get_parent().get_parent().skill_tree.open_tree()))
	var learned: Array = Game.player.get("skills", [])
	if learned.size() <= 1:
		content.add_child(UiKit.label("Nothing learned yet.", 22, UiKit.QUIET))
	for id in learned:
		if id == "start" or not Data.skill_tree_by_id.has(id):
			continue
		var n: Dictionary = Data.skill_tree_by_id[id]
		if n["kind"] == "small":
			continue
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label(n["name"], 24, Color(n.get("colour", "#ffffff"))))
		col.add_child(UiKit.label(n["description"], 20))
	var small := 0
	for id in learned:
		if Data.skill_tree_by_id.has(id) and Data.skill_tree_by_id[id]["kind"] == "small":
			small += 1
	if small > 0:
		content.add_child(UiKit.label("Plus %d small skill%s." % [small, "" if small == 1 else "s"], 20, UiKit.QUIET))


func _perks() -> void:
	var perks: Array = Game.player.get("perks", [])
	var pp := int(Game.player.get("perk_points", 0))
	if pp > 0:
		content.add_child(UiKit.button("Choose a perk (%d point%s waiting)" % [pp, "" if pp == 1 else "s"], func(): close_panel(); get_parent().get_parent().perk_choice.open_choice()))
	content.add_child(UiKit.label("Active perks: %d of %d slots. Only active perks count. Switch them any time; skill-tree nodes Many hands and Long game add a slot each." % [Game.active_perks().size(), Game.perk_slots()], 22, UiKit.QUIET))
	if perks.is_empty():
		content.add_child(UiKit.label("No perks yet.", 24, UiKit.QUIET))
	var ordered: Array = []
	for id in perks:
		if Game.is_perk_active(id):
			ordered.append(id)
	for id in perks:
		if not id in ordered:
			ordered.append(id)
	var shown_header := ""
	for id in ordered:
		if not Data.perks.has(id):
			continue
		var on := Game.is_perk_active(id)
		var header := "Active" if on else "Collection"
		if header != shown_header:
			content.add_child(UiKit.label(header, 24, UiKit.INK))
			shown_header = header
		var p: Dictionary = Data.perks[id]
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label(p["name"], 26, UiKit.RED.lightened(0.3) if on else UiKit.QUIET))
		col.add_child(UiKit.label(p["description"], 20))
		if p.get("drawback", "") != "":
			col.add_child(UiKit.label("But: " + p["drawback"], 18, UiKit.BAD))
		col.add_child(UiKit.label("Starting perk" if p.get("kind", "") == "starting" else String(p.get("rarity", "common")).capitalize() + " perk", 18, UiKit.QUIET))
		if p.get("one_off", false):
			col.add_child(UiKit.label("One-off: already done, needs no slot.", 18, UiKit.QUIET))
		else:
			var b := UiKit.button("Put away" if on else "Make active", _toggle_perk.bind(id, not on))
			b.disabled = not on and Game.active_perks().size() >= Game.perk_slots()
			col.add_child(b)
	content.add_child(UiKit.label("You earn perk points from party goals, district milestones (25% and 50%) and won campaigns.", 20, UiKit.QUIET))


func _toggle_perk(id: String, on: bool) -> void:
	var why := Game.set_perk_active(id, on)
	if why != "":
		Game.notice.emit(why)
	_switch("perks")
