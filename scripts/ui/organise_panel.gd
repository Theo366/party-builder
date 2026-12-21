extends "res://scripts/ui/panel_base.gd"
## Party activities: reading groups and the postering chain
## (design, print, then pick an area on the map).

signal pick_area_requested


func open_list() -> void:
	UiKit.clear(content)
	set_title("Organise")
	var cfg := Game.poster_cfg()
	content.add_child(UiKit.label("£%d in the treasury · %d posters in stock (room for %d) · %d posters up in the city" % [roundi(Game.money), Game.posters_in_stock(), Game.storage_capacity(), Game.posters_up.size()], 22, UiKit.QUIET))

	content.add_child(UiKit.label("Reading group", 28, UiKit.RED.lightened(0.3)))
	if Game.members().is_empty():
		content.add_child(UiKit.label("Recruit someone first.", 22, UiKit.QUIET))
	elif not Game.can_run_reading_group():
		content.add_child(UiKit.label("You've already held one today.", 22, UiKit.QUIET))
	else:
		content.add_child(UiKit.button("Hold a reading group (%d hours)" % int(Data.config.get("reading_group_hours", 2)), _choose_book))

	content.add_child(UiKit.label("Posters", 28, UiKit.RED.lightened(0.3)))
	if Game.designers().is_empty():
		content.add_child(UiKit.label("You need a comrade with the poster design skill to make posters.", 22, UiKit.QUIET))
	else:
		content.add_child(UiKit.button("Design a poster (%d hours)" % int(cfg["design_hours"]), _choose_designer))
	if not Game.designs.is_empty():
		content.add_child(UiKit.button("Print posters (£%.2f each)" % float(cfg["print_cost_each"]), _choose_print))
	if Game.posters_in_stock() > 0:
		var when := "It's dark, so the police are unlikely to see you." if Game.is_night() else "It's daytime: the police may fine you £%d. Postering after dark is safer." % int(cfg["police_fine"])
		content.add_child(UiKit.label(when, 22, UiKit.QUIET))
		content.add_child(UiKit.button("Go postering: pick an area on the map", _pick_area))
	open_panel()


func _choose_book() -> void:
	UiKit.clear(content)
	set_title("Reading group")
	content.add_child(UiKit.label("Which book will the group discuss?", 28))
	content.add_child(UiKit.label("Comrades who haven't studied it gain its stats.", 22, UiKit.QUIET))
	for b in Data.books:
		if Game.has_read(b["id"]):
			var book: Dictionary = b
			content.add_child(UiKit.button(book["title"], _hold_group.bind(book)))
	if Game.player["books_read"].is_empty():
		content.add_child(UiKit.label("You need to read a book yourself first (Books menu).", 24, UiKit.BAD))
	content.add_child(UiKit.button("Back", open_list))


func _hold_group(book: Dictionary) -> void:
	var learned: Array = Game.run_reading_group(book)
	UiKit.clear(content)
	set_title("Reading group: " + book["title"])
	if learned.is_empty():
		content.add_child(UiKit.label("Everyone had already studied this book. Try another one next time.", 24, UiKit.QUIET))
	else:
		content.add_child(UiKit.label("Studied it and got better: " + ", ".join(learned), 24, UiKit.GOOD))
	content.add_child(UiKit.button("Back", open_list))


func _choose_designer() -> void:
	UiKit.clear(content)
	set_title("Design a poster")
	content.add_child(UiKit.label("Who designs it?", 28))
	for d in Game.designers():
		var designer: Dictionary = d
		content.add_child(UiKit.button(designer["name"], _choose_topic.bind(designer)))
	content.add_child(UiKit.button("Back", open_list))


func _choose_topic(designer: Dictionary) -> void:
	UiKit.clear(content)
	set_title("Design a poster")
	content.add_child(UiKit.label("What is the poster about?", 28))
	content.add_child(UiKit.label("People respond much more to posters on topics they care about.", 22, UiKit.QUIET))
	for t in Data.topics.values():
		var topic: Dictionary = t
		content.add_child(UiKit.button(topic["name"], _design.bind(designer, topic["id"])))
	content.add_child(UiKit.button("Back", open_list))


func _design(designer: Dictionary, topic_id: String) -> void:
	var design: Dictionary = Game.design_poster(designer, topic_id)
	UiKit.clear(content)
	content.add_child(UiKit.label("%s designed a poster on %s." % [designer["name"], Data.name_of(Data.topics, topic_id)], 28))
	content.add_child(UiKit.label("Quality %.1f out of 5" % design["quality"], 24, UiKit.GOOD))
	content.add_child(UiKit.button("Print some", _choose_print))
	content.add_child(UiKit.button("Back", open_list))


func _choose_print() -> void:
	UiKit.clear(content)
	set_title("Print posters")
	content.add_child(UiKit.label("Print which design?", 28))
	for d in Game.designs:
		var design: Dictionary = d
		content.add_child(UiKit.label("%s · quality %.1f · %d in stock" % [Data.name_of(Data.topics, design["topic"]), design["quality"], design["stock"]], 24))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		for n in Game.poster_cfg()["print_batches"]:
			var count := int(n)
			var b := UiKit.button("%d for £%.0f" % [count, Game.print_cost(count)], _print.bind(design, count))
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.disabled = Game.can_print(count) != ""
			b.tooltip_text = Game.can_print(count)
			row.add_child(b)
		content.add_child(row)
	content.add_child(UiKit.button("Back", open_list))


func _print(design: Dictionary, count: int) -> void:
	Game.print_posters(design, count)
	_choose_print()


func _pick_area() -> void:
	close_panel()
	pick_area_requested.emit()
