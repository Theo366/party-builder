extends "res://scripts/ui/panel_base.gd"
## The party at a glance: you, your comrades, their skills, fees and homes.


func open_list() -> void:
	UiKit.clear(content)
	var members := Game.members()
	content.add_child(UiKit.label("Your party", 34))
	content.add_child(UiKit.label("%d members including you · £%d a month in fees · £%d in the treasury" % [members.size() + 1, Game.monthly_income(), roundi(Game.money)], 22, UiKit.QUIET))
	var s: Dictionary = Game.player["stats"]
	content.add_child(UiKit.label("You", 28, UiKit.RED.lightened(0.3)))
	content.add_child(UiKit.label("Charisma %d · Speaking %d · Organisation %d · %d books read" % [s["charisma"], s["speaking"], s["organisation"], Game.player["books_read"].size()], 22))
	if members.is_empty():
		content.add_child(UiKit.label("No comrades yet. Tap a resident on the map to talk to them. Students are the easiest to win over.", 24, UiKit.QUIET))
	for m in members:
		content.add_child(UiKit.label(m["name"], 28))
		content.add_child(UiKit.label("%s · %s · £%d a month" % [m["job"], Data.name_of(Data.skills, m["skill"]), m["fee"]], 22, UiKit.QUIET))
		var ms: Dictionary = Game.member_stats(m["id"])
		content.add_child(UiKit.label("Charisma %d · Speaking %d · Organisation %d · %d books studied" % [ms["charisma"], ms["speaking"], ms["organisation"], Game.resident_state[m["id"]]["books_read"].size()], 22))
		content.add_child(UiKit.label("Home: %s (stores %d items)" % [m["home"], m["storage"]], 22, UiKit.QUIET))
	content.add_child(UiKit.button("Close", close_panel))
	open_panel()
