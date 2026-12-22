extends "res://scripts/ui/panel_base.gd"
## Your own page: stats, skill tree, perks and party goals.

const StatIcon = preload("res://scripts/ui/stat_icon.gd")

var _tab := "stats"


func open_page() -> void:
	set_title("You")
	_render()
	open_panel()


func _render() -> void:
	UiKit.clear(content)
	var points := int(Game.player.get("skill_points", 0))
	var skills_label := "Skills (%d)" % points if points > 0 else "Skills"
	content.add_child(UiKit.tabs([["stats", "Stats"], ["skills", skills_label], ["perks", "Perks"], ["goals", "Goals"]], _tab, _switch))
	match _tab:
		"stats":
			_stats()
		"skills":
			_skills()
		"perks":
			_perks()
		"goals":
			_goals()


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
	content.add_child(UiKit.label("%d skill point%s to spend. You earn one for each recruit and each book you finish." % [points, "" if points == 1 else "s"], 22, UiKit.QUIET))
	for tier in [1, 2, 3]:
		content.add_child(UiKit.label("Tier %d" % tier, 22, UiKit.QUIET))
		for sk in Data.skill_tree:
			if int(sk["tier"]) != tier:
				continue
			var skill: Dictionary = sk
			var col := UiKit.card_column(content)
			var learned: bool = skill["id"] in Game.player["skills"]
			col.add_child(UiKit.label(skill["name"] + (" (learned)" if learned else ""), 24, UiKit.GOOD if learned else UiKit.INK))
			col.add_child(UiKit.label(skill["description"], 20, UiKit.QUIET))
			if not learned:
				var reason := Game.can_learn_skill(skill)
				var b := UiKit.button("Learn (1 point)" if reason == "" else reason, _learn.bind(skill))
				b.custom_minimum_size = Vector2(0, 64)
				b.disabled = reason != ""
				col.add_child(b)


func _learn(skill: Dictionary) -> void:
	Game.learn_skill(skill)
	_render()


func _perks() -> void:
	var perks: Array = Game.player.get("perks", [])
	if perks.is_empty():
		content.add_child(UiKit.label("No perks yet.", 24, UiKit.QUIET))
	for id in perks:
		if not Data.perks.has(id):
			continue
		var p: Dictionary = Data.perks[id]
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label(p["name"], 26, UiKit.RED.lightened(0.3)))
		col.add_child(UiKit.label(p["description"], 20))
		col.add_child(UiKit.label("Starting perk" if p.get("kind", "") == "starting" else "Earned from a party goal", 18, UiKit.QUIET))
	content.add_child(UiKit.label("Reach party goals (Goals tab) to pick more perks.", 20, UiKit.QUIET))


func _goals() -> void:
	content.add_child(UiKit.label("Growing the party", 26, UiKit.RED.lightened(0.3)))
	for u in Data.unlocks:
		var unlock: Dictionary = u
		var done := Growth.is_unlocked(unlock["id"])
		var col := UiKit.card_column(content)
		var need := "%d members" % int(unlock.get("members", 0))
		if int(unlock.get("red_districts", 0)) > 0:
			need += " and %d red districts" % int(unlock["red_districts"])
		col.add_child(UiKit.label(unlock["name"] + (" (unlocked)" if done else " · at " + need), 24, UiKit.GOOD if done else UiKit.INK))
		col.add_child(UiKit.label(unlock["description"], 20, UiKit.QUIET))
		if not done:
			col.add_child(UiKit.progress(minf(float(Game.members().size()) / maxf(1.0, float(unlock.get("members", 1))), 1.0), 14))
			break
	content.add_child(UiKit.label("Party goals", 26, UiKit.RED.lightened(0.3)))
	for g in Data.goals:
		var goal: Dictionary = g
		var done: bool = goal["id"] in Game.goals_done
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label(goal["name"] + (" (done)" if done else ""), 24, UiKit.GOOD if done else UiKit.INK))
		col.add_child(UiKit.label(goal["description"], 20, UiKit.QUIET))
		var reward: Array = []
		if float(goal.get("reward_money", 0)) > 0:
			reward.append("£%d" % int(goal["reward_money"]))
		if goal.get("reward_perk", false):
			reward.append("a perk")
		if not reward.is_empty():
			col.add_child(UiKit.label("Reward: " + " and ".join(reward), 20, UiKit.QUIET))
		if not done:
			var p := float(Game.goal_progress(goal)) / float(goal["target"])
			col.add_child(UiKit.progress(minf(p, 1.0), 18))
			col.add_child(UiKit.label("%d / %d" % [mini(Game.goal_progress(goal), int(goal["target"])), int(goal["target"])], 18, UiKit.QUIET))
