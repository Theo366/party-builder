extends "res://scripts/ui/panel_base.gd"
## The first screen of a run: pick a starting perk.

signal perk_chosen(perk_id: String)


func open_choice() -> void:
	UiKit.clear(content)
	set_title("Cambridge, October 2026")
	show_close_button(false)
	content.add_child(UiKit.label("You are the only member of your party. Walk up to people, convince them, and build it from nothing.", 26))
	content.add_child(UiKit.label("Choose a starting perk:", 26, UiKit.QUIET))
	for p in Data.perks.values():
		if p.get("kind", "") != "starting":
			continue
		var perk: Dictionary = p
		content.add_child(UiKit.button("%s\n%s" % [perk["name"], perk["description"]], _choose.bind(perk["id"])))
	open_panel()


func _choose(perk_id: String) -> void:
	close_panel()
	perk_chosen.emit(perk_id)
