extends "res://scripts/ui/panel_base.gd"
## Spending a perk point: pick one of three perks, reroll for money, or decide later.

const RARITY := {"common": Color("#d8d0c0"), "rare": Color("#6aa8ff"), "legendary": Color("#ffb347")}


func open_choice() -> void:
	set_title("Choose a perk")
	UiKit.clear(content)
	var points := int(Game.player.get("perk_points", 0))
	if points <= 0:
		content.add_child(UiKit.label("No perk points right now. You earn them from party goals, district milestones and won campaigns.", 24, UiKit.QUIET))
		content.add_child(UiKit.button("OK", close_panel))
		open_panel()
		return
	content.add_child(UiKit.label("%d perk point%s. Choose one:" % [points, "" if points == 1 else "s"], 24, UiKit.QUIET))
	var free := Game.perk_slots() - Game.active_perks().size()
	content.add_child(UiKit.label("It goes straight into a free slot (%d of %d free)." % [free, Game.perk_slots()] if free > 0 else "All %d slots are full, so it goes into your collection. Swap perks in on the You page." % Game.perk_slots(), 20, UiKit.QUIET))
	var draft := Game.perk_draft()
	if draft.is_empty():
		content.add_child(UiKit.label("No perks left to offer: you have them all, or your skills already give what they would.", 24))
	for p in draft:
		var perk: Dictionary = p
		var col := UiKit.card_column(content)
		var rarity: String = perk.get("rarity", "common")
		col.add_child(UiKit.label(rarity.to_upper(), 18, RARITY.get(rarity, UiKit.QUIET)))
		col.add_child(UiKit.label(perk["name"], 28, RARITY.get(rarity, UiKit.INK)))
		col.add_child(UiKit.label(perk["description"], 22))
		if perk.get("drawback", "") != "":
			col.add_child(UiKit.label("But: " + perk["drawback"], 20, UiKit.BAD))
		col.add_child(UiKit.button("Take it", _take.bind(perk["id"])))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var reroll := UiKit.button("Reroll (£%d)" % Game.reroll_cost(), _reroll)
	reroll.disabled = Game.money < Game.reroll_cost()
	var later := UiKit.button("Decide later", close_panel)
	for b in [reroll, later]:
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	content.add_child(row)
	open_panel()


func _reroll() -> void:
	if Game.reroll_draft() == "":
		Sfx.play("page")
	open_choice()


func _take(perk_id: String) -> void:
	Game.take_perk(perk_id)
	Sfx.play("unlock")
	if int(Game.player.get("perk_points", 0)) > 0:
		open_choice()
	else:
		close_panel()
