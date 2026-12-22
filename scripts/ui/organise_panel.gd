extends "res://scripts/ui/panel_base.gd"
## Party activities: scheduling reading groups and the postering chain
## (design, print, then pick an area on the map).

const StatIcon = preload("res://scripts/ui/stat_icon.gd")

signal pick_area_requested


func open_list() -> void:
	set_title("Organise")
	UiKit.clear(content)
	var cfg := Game.poster_cfg()
	var room := "unlimited room" if Game.has_unlimited_storage() else "room for %d" % Game.storage_capacity()
	content.add_child(UiKit.label("£%d in the treasury · %d posters in stock (%s) · %d up in the city" % [roundi(Game.money), Game.posters_in_stock(), room, Game.posters_up.size()], 22, UiKit.QUIET))

	_campaign_card()
	_actions_card()
	var rg := UiKit.card_column(content)
	rg.add_child(UiKit.label("Reading group", 26, UiKit.RED.lightened(0.3)))
	for g in Game.scheduled_groups:
		rg.add_child(UiKit.label("Booked: %s, %s" % [Data.books_by_id[g["book"]]["title"], Game.time_text(float(g["minute"]))], 20, UiKit.GOOD))
	if Game.members().is_empty():
		rg.add_child(UiKit.label("Recruit someone first.", 20, UiKit.QUIET))
	elif Game.player["books_read"].is_empty():
		rg.add_child(UiKit.label("Finish a book yourself first (Books menu).", 20, UiKit.QUIET))
	elif Game.reading_group_slots().is_empty():
		rg.add_child(UiKit.label("Already booked for today and tomorrow.", 20, UiKit.QUIET))
	else:
		rg.add_child(UiKit.button("Book a reading group", _choose_book))

	var po := UiKit.card_column(content)
	po.add_child(UiKit.label("Posters", 26, UiKit.RED.lightened(0.3)))
	if Game.members().is_empty():
		po.add_child(UiKit.label("You need a comrade to design posters.", 20, UiKit.QUIET))
	else:
		var ready := 0
		for d in Game.designers():
			if Game.is_ready(d["id"], "design"):
				ready += 1
		if ready == 0:
			po.add_child(UiKit.label("All your designers are resting after their last design. More designers means fresher posters.", 20, UiKit.QUIET))
		po.add_child(UiKit.button("Design a poster (%d hours, %d ready)" % [int(cfg["design_hours"]), ready], _choose_designer))
	if not Game.designs.is_empty():
		po.add_child(UiKit.button("Print posters (£%.2f each)" % (float(cfg["print_cost_each"]) * Game.effect_product("print_cost_multiplier")), _choose_print))
	if Game.posters_in_stock() > 0:
		var when := "It's dark, so the police are unlikely to see you." if Game.is_night() else "It's daytime: the police may fine you £%d. Postering after dark is safer." % int(cfg["police_fine"])
		po.add_child(UiKit.label(when, 20, UiKit.QUIET))
		var crew_names: Array = []
		for m in Game.crew():
			crew_names.append(m["name"].split(" ")[0])
		po.add_child(UiKit.label("Crew: you" + (", " + ", ".join(crew_names) if not crew_names.is_empty() else "") + ". Change the crew in Party > Roles.", 20, UiKit.QUIET))
		po.add_child(UiKit.button("Go postering: mark districts on the map", _pick_area))
	_growth_cards()
	open_panel()
	Growth.mark_seen("organise")


# ---------------------------------------------------------------- campaigns, office, rallies

func _campaign_card() -> void:
	var c := Growth.campaign_data()
	if not Growth.is_unlocked("campaigns"):
		return
	var col := UiKit.card_column(content)
	if c.is_empty():
		col.add_child(UiKit.label("Campaigns", 26, UiKit.RED.lightened(0.3)))
		col.add_child(UiKit.label("No campaign right now. A new local fight will come up in a few days.", 20, UiKit.QUIET))
		return
	col.add_child(UiKit.label(("NEW · " if Growth.is_new("organise", "campaign") else "") + "Campaign: " + c["name"], 26, UiKit.RED.lightened(0.3)))
	col.add_child(UiKit.label(c["description"], 20))
	var target := float(c["target"])
	col.add_child(UiKit.label("You: %d / %d" % [roundi(float(Growth.campaign["pressure"])), roundi(target)], 20, UiKit.GOOD))
	col.add_child(UiKit.progress(float(Growth.campaign["pressure"]) / target, 16))
	col.add_child(UiKit.label("%s: %d / %d" % [String(c["rival"]).capitalize(), roundi(float(Growth.campaign["rival"])), roundi(target)], 20, UiKit.QUIET))
	var rb := UiKit.progress(float(Growth.campaign["rival"]) / target, 16)
	rb.add_theme_stylebox_override("fill", UiKit.box(Color("#8a8076"), Color("#8a8076"), 0, 0))
	col.add_child(rb)
	var d: Dictionary = Game._district(c["district"])
	col.add_child(UiKit.label("%d days left. Push it by talking to people in %s, posters on %s there, stalls and comrades living there." % [maxi(Growth.days_left(), 0), d.get("name", ""), Data.name_of(Data.topics, c["topic"])], 20, UiKit.QUIET))
	col.add_child(UiKit.button("Collect signatures (%d hours)" % int(Data.growth["campaigns"]["petition_hours"]), _petition))
	if Game.has_unlock("allies"):
		var why := Growth.action_block_reason("allies", "")
		var ab := UiKit.button("Call in allies (+%d pressure)" % int(Growth.act_cfg("allies")["pressure"]) if why == "" else why, _act.bind("allies"))
		ab.disabled = why != ""
		col.add_child(ab)


const ACTIONS := [
	["speech", "Give a street speech here (1 hour)"],
	["flyering", "Hand out flyers here (1 hour, £10)"],
	["canvass", "Knock on doors here (3 hours)"],
	["fundraiser", "Hold a fundraiser (3 hours)"],
]


func _actions_card() -> void:
	var any := false
	for a in ACTIONS:
		if Game.has_unlock(a[0]):
			any = true
	if not any:
		return
	var col := UiKit.card_column(content)
	col.add_child(UiKit.label("Actions", 26, UiKit.RED.lightened(0.3)))
	var d: Dictionary = Game._district(Game.player_district)
	col.add_child(UiKit.label("You're in %s." % d.get("name", "no district") if not d.is_empty() else "You're not in a district right now.", 20, UiKit.QUIET))
	for a in ACTIONS:
		if not Game.has_unlock(a[0]):
			continue
		var why := Growth.action_block_reason(a[0], Game.player_district)
		var b := UiKit.button(a[1] if why == "" else "%s: %s" % [a[1].split(" (")[0], why], _act.bind(a[0]))
		b.disabled = why != ""
		col.add_child(b)


func _act(id: String) -> void:
	var text := Growth.do_action(id, Game.player_district)
	Sfx.play("good")
	open_list()
	Game.notice.emit(text)


func _petition() -> void:
	var added := Growth.petition()
	open_list()
	Game.notice.emit("You collected signatures: +%d pressure." % roundi(added))


func _growth_cards() -> void:
	var office := Growth.unlock_by_id("office")
	if Growth.is_unlocked("office"):
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label(("NEW · " if Growth.is_new("organise", "office") else "") + office["name"], 26, UiKit.RED.lightened(0.3)))
		if Growth.has_office():
			col.add_child(UiKit.label("Your office is open near Sidney Street (red door on the map). Rent: £%d a month, due with fees." % int(office["monthly"]), 20, UiKit.GOOD))
			for line in ["Unlimited poster storage", "Printing 40% cheaper", "Reading groups bond people more", "Comrades' daily jobs work 25% better", "Campaigns get 20% more pressure", "New people walk in most days"]:
				col.add_child(UiKit.label("· " + line, 20))
		else:
			col.add_child(UiKit.label(office["description"], 20))
			var month := Game.monthly_income() + Growth.monthly_donations()
			col.add_child(UiKit.label("Your monthly income now: £%d (fees £%d, supporters £%d)." % [month, Game.monthly_income(), Growth.monthly_donations()], 20, UiKit.GOOD if month >= int(office["monthly"]) else UiKit.BAD))
			var b := UiKit.button("Rent it (£%d deposit, then £%d a month)" % [int(office["cost"]), int(office["monthly"])], _buy_office)
			b.disabled = Game.money < float(office["cost"])
			col.add_child(b)
	if Growth.is_unlocked("rally"):
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label(("NEW · " if Growth.is_new("organise", "rally") else "") + "Rally", 26, UiKit.RED.lightened(0.3)))
		var why := Growth.rally_block_reason()
		if why != "":
			col.add_child(UiKit.label(why + ".", 20, UiKit.QUIET))
		else:
			col.add_child(UiKit.button("Hold a rally (£%d, %d hours)" % [int(Data.growth["rally"]["cost"]), int(Data.growth["rally"]["hours"])], _choose_rally))
	var next := Growth.next_unlock()
	if not next.is_empty():
		content.add_child(UiKit.label("Next unlock: %s at %d members (you have %d)." % [next["name"], int(next.get("members", 0)), Game.members().size()], 20, UiKit.QUIET))


func _buy_office() -> void:
	var why := Growth.buy("office")
	if why == "":
		Sfx.play("unlock")
		get_parent().get_parent().fanfare("Office opened!", "Find it near Sidney Street")
	open_list()


func _choose_rally() -> void:
	set_title("Where?")
	UiKit.clear(content)
	content.add_child(UiKit.label("A rally gives a big boost where you hold it and a little everywhere else. Districts with more far-right support are more likely to see a counter-protest.", 20, UiKit.QUIET))
	for d in Data.city_map.get("districts", []):
		var district: Dictionary = d
		var tag := " (campaign)" if not Growth.campaign.is_empty() and Growth.campaign["district"] == district["id"] else ""
		content.add_child(UiKit.button("%s · %d%%%s" % [district["name"], roundi(Growth.support_of(district["id"])), tag], _rally.bind(district["id"])))
	content.add_child(UiKit.button("Back", open_list))


func _rally(district_id: String) -> void:
	var text := Growth.hold_rally(district_id)
	close_panel()
	get_parent().get_parent().fanfare("Rally!", text)


# ---------------------------------------------------------------- reading groups

func _choose_book() -> void:
	set_title("Reading group")
	UiKit.clear(content)
	content.add_child(UiKit.label("Which book will the group discuss? Comrades who have already read a book don't study it again.", 24))
	for b in Data.books:
		if Game.has_read(b["id"]):
			var book: Dictionary = b
			var fresh := Game.members_who_havent_read(book["id"])
			var btn := UiKit.button("%s · %d comrade%s haven't read it" % [book["title"], fresh, "" if fresh == 1 else "s"] if fresh > 0 else "%s · everyone has read it" % book["title"], _choose_slot.bind(book))
			btn.disabled = fresh == 0
			content.add_child(btn)
	content.add_child(UiKit.button("Back", open_list))


func _choose_slot(book: Dictionary) -> void:
	set_title("When? " + book["title"])
	UiKit.clear(content)
	content.add_child(UiKit.button("Back", _choose_book))
	content.add_child(UiKit.label("Comrades are busy most of the time: students are sometimes free at lunch and in the evening, workers only some evenings.", 20, UiKit.QUIET))
	for m in Game.reading_group_slots():
		var minute: float = m
		var preview := Game.reading_group_preview(book, minute)
		var coming := 0
		var gaining := 0
		for p in preview:
			if p["free"] and not p["changes"].is_empty():
				gaining += 1
		var b := UiKit.button("%s · %d can come" % [Game.time_text(minute), gaining], _show_preview.bind(book, minute))
		content.add_child(b)


func _show_preview(book: Dictionary, minute: float) -> void:
	set_title(Game.time_text(minute))
	UiKit.clear(content)
	content.add_child(UiKit.label(book["title"], 24, UiKit.QUIET))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	var book_it := UiKit.button("Book it", _book.bind(book, minute))
	var other := UiKit.button("Other time", _choose_slot.bind(book))
	for b in [book_it, other]:
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(b)
	content.add_child(buttons)
	for p in Game.reading_group_preview(book, minute):
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label(p["name"], 24, UiKit.INK if p["free"] else UiKit.QUIET))
		if not p["free"]:
			col.add_child(UiKit.label("Busy at this time", 20, UiKit.BAD))
		elif p["changes"].is_empty():
			col.add_child(UiKit.label("Already read this book, so won't take part", 20, UiKit.QUIET))
		else:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 24)
			for ch in p["changes"]:
				row.add_child(StatIcon.change_row(ch[0], ch[1], ch[2], 22))
			col.add_child(row)


func _book(book: Dictionary, minute: float) -> void:
	Game.schedule_reading_group(book, minute)
	open_list()


# ---------------------------------------------------------------- posters

func _choose_designer() -> void:
	set_title("Design a poster")
	UiKit.clear(content)
	content.add_child(UiKit.label("Who designs it? Quality comes from their stats, the poster design skill and practice. After a design they need 4-7 days before the next.", 22, UiKit.QUIET))
	for d in Game.designers():
		var designer: Dictionary = d
		var ready := Game.is_ready(designer["id"], "design")
		var text := "%s · quality %.1f%s" % [designer["name"], Game.design_quality(designer), " · skilled" if designer["skill"] == "poster_design" else ""]
		if not ready:
			text = "%s · %s" % [designer["name"], Game.rest_text(designer["id"], "design")]
		var b := UiKit.button(text, _choose_topic.bind(designer))
		b.disabled = not ready
		content.add_child(b)
	content.add_child(UiKit.button("Back", open_list))


func _choose_topic(designer: Dictionary) -> void:
	set_title("Design a poster")
	UiKit.clear(content)
	content.add_child(UiKit.label("What is it about? People respond much more to posters on topics they care about.", 22, UiKit.QUIET))
	for t in Data.topics.values():
		var topic: Dictionary = t
		content.add_child(UiKit.button(topic["name"], _design.bind(designer, topic["id"])))
	content.add_child(UiKit.button("Back", open_list))


func _design(designer: Dictionary, topic_id: String) -> void:
	var design: Dictionary = Game.design_poster(designer, topic_id)
	UiKit.clear(content)
	if design.is_empty():
		content.add_child(UiKit.label("%s is %s." % [designer["name"], Game.rest_text(designer["id"], "design")], 26, UiKit.BAD))
		content.add_child(UiKit.button("Back", open_list))
		return
	content.add_child(UiKit.label("%s designed a poster on %s." % [designer["name"], Data.name_of(Data.topics, topic_id)], 26))
	content.add_child(UiKit.label("Quality %.1f out of 5" % design["quality"], 24, UiKit.GOOD))
	content.add_child(UiKit.button("Print some", _choose_print))
	content.add_child(UiKit.button("Back", open_list))


func _choose_print() -> void:
	set_title("Print posters")
	UiKit.clear(content)
	content.add_child(UiKit.label("Designs lose relevance as they age (-%d%% a day). Design a fresh one on a topic to replace the old one." % roundi(float(Game.poster_cfg()["relevance_loss_per_day"]) * 100.0), 20, UiKit.QUIET))
	for d in Game.current_designs():
		var design: Dictionary = d
		var col := UiKit.card_column(content)
		var rel := Game.relevance(int(design.get("day", Game.day_number())))
		col.add_child(UiKit.label("%s · quality %.1f (%d%% relevant) · %d in stock" % [Data.name_of(Data.topics, design["topic"]), Game.effective_quality(design), roundi(rel * 100.0), design["stock"]], 22, UiKit.INK if rel > 0.7 else UiKit.BAD))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		for n in Game.poster_cfg()["print_batches"]:
			var count := int(n)
			var b := UiKit.button("%d for £%.0f" % [count, Game.print_cost(count)], _print.bind(design, count))
			b.alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.add_theme_font_size_override("font_size", 22)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.disabled = Game.can_print(count) != ""
			row.add_child(b)
		col.add_child(row)
	var old := 0
	for d in Game.designs:
		if not d.get("current", true):
			old += int(d["stock"])
	if old > 0:
		content.add_child(UiKit.label("%d posters from older designs are still in stock; they go up after the fresh ones." % old, 20, UiKit.QUIET))
	content.add_child(UiKit.button("Back", open_list))


func _print(design: Dictionary, count: int) -> void:
	Game.print_posters(design, count)
	_choose_print()


func _pick_area() -> void:
	close_panel()
	pick_area_requested.emit()
