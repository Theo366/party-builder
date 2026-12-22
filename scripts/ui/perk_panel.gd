extends "res://scripts/ui/panel_base.gd"
## Choosing a perk after reaching a party goal.


func open_choice() -> void:
	set_title("Pick a perk")
	show_close_button(false)
	UiKit.clear(content)
	content.add_child(UiKit.label("You reached a party goal. Choose one:", 24, UiKit.QUIET))
	for p in Game.perk_options():
		var perk: Dictionary = p
		var b := UiKit.button("%s\n%s" % [perk["name"], perk["description"]], _take.bind(perk["id"]))
		content.add_child(b)
	if Game.perk_options().is_empty():
		Game.pending_perk_choices = 0
		content.add_child(UiKit.label("You already have every perk.", 24))
		show_close_button(true)
	open_panel()


func _take(perk_id: String) -> void:
	Game.take_perk(perk_id)
	close_panel()
