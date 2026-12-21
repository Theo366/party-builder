extends "res://scripts/ui/panel_base.gd"
## The party at a glance: each comrade in their own card.


func open_list() -> void:
	UiKit.clear(content)
	var members := Game.members()
	set_title("Your party")
	content.add_child(UiKit.label("%d members including you · £%d a month in fees · £%d in the treasury" % [members.size() + 1, Game.monthly_income(), roundi(Game.money)], 22, UiKit.QUIET))
	if members.is_empty():
		content.add_child(UiKit.label("No comrades yet. Tap a resident on the map to talk to them. Students are the easiest to win over.", 24, UiKit.QUIET))
	for m in members:
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label(m["name"], 28, UiKit.RED.lightened(0.3)))
		col.add_child(UiKit.label("%s · %s" % [Data.name_of(Data.layers, m["layer"]), m["job"]], 22, UiKit.QUIET))
		col.add_child(UiKit.label("Skill: %s · Fee: £%d a month" % [Data.name_of(Data.skills, m["skill"]), m["fee"]], 22))
		var ms: Dictionary = Game.member_stats(m["id"])
		col.add_child(UiKit.label("Charisma %d · Speaking %d · Organisation %d · %d books studied" % [ms["charisma"], ms["speaking"], ms["organisation"], Game.resident_state[m["id"]]["books_read"].size()], 22))
		col.add_child(UiKit.label("Home: %s (stores %d items)" % [m["home"], m["storage"]], 22, UiKit.QUIET))
	open_panel()
