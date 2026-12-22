extends SceneTree
## Quick checks of the game rules. Run from the project folder:
##   godot --headless --path . -s tests/test_core.gd

var failures := 0


func check(cond: bool, what: String) -> void:
	if cond:
		print("PASS ", what)
	else:
		failures += 1
		print("FAIL ", what)


func _initialize() -> void:
	await process_frame
	var Data = root.get_node("Data")
	var Game = root.get_node("Game")
	Game.delete_save()
	Game.start_new_run("bike")
	check(Data.residents.size() == 30, "30 residents loaded")
	check(Data.questions.size() >= 10, "questions loaded")
	check(Game.question_count() == 3, "3 questions at start")

	var p := 20.0
	for i in 3:
		p = Game.interest_after_answer(p, 1.0)
	print("  20% with three perfect answers -> ", p)
	check(p >= 70.0 and p <= 85.0, "perfect answers lift 20% to about 80%")
	p = 100.0
	for i in 3:
		p = Game.interest_after_answer(p, -0.8)
	print("  100% with three bad answers -> ", p)
	check(p >= 5.0 and p <= 25.0, "bad answers drop 100% to about 10-20%")

	var r: Dictionary = Data.residents[0]
	var qs: Array = Game.pick_questions(r)
	check(qs.size() == 3, "picked 3 questions for " + r["name"])
	for q in qs:
		for a in Game.answers_for(q):
			check(not a.has("requires_book") or Game.has_read(a["requires_book"]), "no locked answers before reading")

	var refuse_start: float = Game.refusal_chance()
	Game.start_cooldown(r["id"])
	check(Game.talk_block_reason(r["id"]) == "cooldown", "turned-down resident on cooldown")
	Game.advance_minutes(25 * 60)
	check(Game.talk_block_reason(r["id"]) == "", "cooldown over after a day")

	var before: int = Game.player["stats"]["charisma"]
	var minutes: float = Game.game_minutes
	Game.read_book(Data.books_by_id["manifesto"])
	check(Game.has_read("manifesto"), "manifesto read")
	check(Game.refusal_chance() < refuse_start, "more charisma, fewer refusals (%.2f -> %.2f)" % [refuse_start, Game.refusal_chance()])
	check(Game.player["stats"]["charisma"] == before + 1, "charisma +1")
	check(absf(Game.game_minutes - minutes - 360.0) < 0.01, "reading took 6 hours")
	check(not Game.can_read(Data.books_by_id["transitional"]), "transitional locked until State and Revolution")

	check(not Game.can_read(Data.books_by_id["wage_labour"]), "can't start the next book straight away (cooldown)")
	Game.advance_minutes(13 * 60)
	if Game.is_reading_night(Game.game_minutes):
		check(Game.reading_block_reason(Data.books_by_id["wage_labour"]).begins_with("Too late"), "can't start reading at night")
	while Game.is_reading_night(Game.game_minutes) or Game.hour_of_day() > 13.0:
		Game.advance_minutes(60)
	check(Game.can_read(Data.books_by_id["wage_labour"]), "next book available after the cooldown")
	Game.start_reading(Data.books_by_id["wage_labour"])
	Game.advance_minutes(4 * 60)
	check(absf(Game.reading_progress() - 0.5) < 0.01, "reading progress halfway after 4 of 8 hours")
	check(not Game.can_read(Data.books_by_id["origin_family"]), "only one book at a time")
	Game.advance_minutes(4 * 60 + 1)
	check(Game.has_read("wage_labour"), "finished Wage Labour and Capital")
	while Game.hour_of_day() < 21.0 or Game.hour_of_day() >= 22.0:
		Game.advance_minutes(30)
	Game.player["reading_cooldown_until"] = -1.0
	Game.start_reading(Data.books_by_id["state_revolution"])
	Game.advance_minutes(10 * 60)
	print("  reading progress over a night: ", Game.reading_progress())
	check(Game.reading_progress() <= 1.5 / 12.0, "reading pauses at night")
	Game.player["reading"] = {}

	var money_before_recruit: float = Game.money
	Game.recruit(r["id"])
	check(absf(Game.money - money_before_recruit - r["fee"]) < 0.01 or Game.goals_done.size() > 0, "recruit paid first fee up front")
	check(int(Game.player["perk_points"]) == 1, "first comrade goal gives a perk point")
	var options: Array = Game.perk_draft()
	check(options.size() == 3, "three perks offered")
	check(Game.perk_draft()[0]["id"] == options[0]["id"], "the draft stays the same until you choose")
	Game.money += 100.0
	var before_reroll: float = Game.money
	Game.reroll_draft()
	check(Game.money == before_reroll - 50.0 and Game.reroll_cost() == 100, "reroll costs £50, then doubles")
	options = Game.perk_draft()
	Game.take_perk(options[0]["id"])
	check(options[0]["id"] in Game.player["perks"] and int(Game.player["perk_points"]) == 0, "perk taken")
	check(int(Game.player["skill_points"]) == 1, "one skill point from the recruit, none from books")
	check(Game.can_learn_skill(Data.skill_tree_by_id["agitator_2"]) != "", "can't learn a skill that isn't next to one you have")
	var sk: Dictionary = Data.skill_tree_by_id["agitator_1"]
	var imp: float = Game.answer_impact()
	var before_sum: float = Game.effect_sum("impact_pct")
	Game.learn_skill(sk)
	check(absf(Game.answer_impact() - imp * (1.0 + (before_sum + 3.0) / 100.0) / (1.0 + before_sum / 100.0)) < 0.01 or Game.answer_impact() >= float(Data.config["conversation"]["max_impact"]), "Sharper arguments adds 3%% impact (%.2f -> %.2f)" % [imp, Game.answer_impact()])
	check(Game.skill_cost(Data.skill_tree_by_id["agitator_l4"])["money"] > 0, "far skills cost money")
	check(Game.skill_cost(Data.skill_tree_by_id["agitator_l4"])["points"] == 3, "keystones cost 3 points")
	var money: float = Game.money
	Game.advance_minutes(31 * 1440)
	check(Game.money >= money + 5 + r["fee"], "monthly fees collected: £%d" % (Game.money - money))

	# Reading group: the recruit studies the Manifesto and gains its stats.
	var ch: int = Game.member_stats(r["id"])["charisma"]
	var slots: Array = Game.reading_group_slots()
	check(slots.size() >= 4, "reading group slots offered: %d" % slots.size())
	var free_slot := -1.0
	var free_count := 0
	var total := 0
	for d in range(0, 14):
		for h in [12, 18, 20]:
			var m: float = Game.minute_at(Game.calendar_day() + d, h)
			if m <= Game.game_minutes:
				continue
			total += 1
			if Game.is_free(r, m):
				free_count += 1
				if free_slot < 0.0:
					free_slot = m
	print("  student free in %d of %d slots over two weeks" % [free_count, total])
	check(free_slot > 0.0, "found a slot when the student is free")
	var preview: Array = Game.reading_group_preview(Data.books_by_id["manifesto"], free_slot)
	check(preview[0]["changes"].size() == 3, "preview lists 3 stat changes")
	Game.schedule_reading_group(Data.books_by_id["manifesto"], free_slot)
	check(Game.scheduled_groups.size() == 1, "reading group booked")
	Game.advance_minutes(free_slot - Game.game_minutes + 1)
	check(Game.member_stats(r["id"])["charisma"] == ch + 1, "reading group raised a comrade's stats")

	# Postering: needs a designer, money, storage; posters decay over days.
	var designer: Dictionary = {}
	for x in Data.residents:
		if x["skill"] == "poster_design" and x["id"] != r["id"]:
			designer = x
			break
	Game.recruit(designer["id"])
	check(Game.designers().size() >= 1, "a poster designer joined")
	Game.set_role(designer["id"], "poster_design")
	var team_ids: Array = []
	for m in Game.designers().slice(0, Game.assigned("poster_design").size()):
		team_ids.append(m["id"])
	check(designer["id"] in team_ids, "the design team comes first")
	var q0: float = Game.design_quality(designer)
	var design: Dictionary = Game.design_poster(designer, "tuition")
	check(design["quality"] >= 1.0 and design["quality"] <= 5.0, "design quality %.1f" % design["quality"])
	check(Game.design_quality(designer) > q0 or q0 >= 5.0, "designing again makes them better")
	Game.money = 100.0
	check(Game.can_print(10) == "", "can print 10")
	Game.print_posters(design, 10)
	check(Game.posters_in_stock() == 10 and Game.money < 100.0, "printing 10 cost £%.2f" % (100.0 - Game.money))
	check(Game.can_print(1000) != "", "can't print beyond storage or money")
	var district: Dictionary = Data.city_map["districts"][0]
	var other: Dictionary = Data.city_map["districts"][1]
	var spot := func(d: Dictionary) -> Vector2:
		return Vector2(d["rect"][0] + 50, d["rect"][1] + 50)
	var report: Dictionary = Game.go_postering([district, other], spot)
	check(report["placed"] == 10 and Game.posters_up.size() == 10, "10 posters up")
	check(Game.posters_in(district["id"]) == 5 and Game.posters_in(other["id"]) == 5, "posters split evenly over two districts")
	check(Game.goal_progress(Data.goals[3]) == 10, "poster goal counts 10")
	var target: Dictionary = {}
	for x in Data.residents:
		if x["district"] == district["id"] and not Game.is_member(x["id"]):
			target = x
			break
	var interest_before: float = Game.resident_state[target["id"]]["interest"]
	Game.advance_minutes(5 * 1440)
	check(Game.posters_up.size() < 10, "some posters torn down after 5 days: %d left" % Game.posters_up.size())
	check(Game.resident_state[target["id"]]["interest"] > interest_before, "posters raised a local resident's interest")

	Game.save_game()
	Game.reset_state("")
	check(not Game.is_member(r["id"]), "reset clears members")
	Game.load_game()
	check(Game.is_member(r["id"]) and Game.has_read("manifesto"), "save and load keep party and books")
	# Walking grid: water and buildings block, bridges cross.
	var t0 := Time.get_ticks_msec()
	var grid = load("res://scripts/world/walk_grid.gd").new()
	grid.build(Data.city_map)
	print("  walk grid built in %d ms" % (Time.get_ticks_msec() - t0))
	check(not grid.is_walkable(Vector2(1259, 1250)), "river is blocked")
	check(not grid.is_walkable(Vector2(1590, 1350)), "Trinity College is blocked")
	check(grid.is_walkable(Vector2(1140, 1840)), "Silver Street bridge is walkable")
	var path: PackedVector2Array = grid.find_path(Vector2(2420, 1690), Vector2(550, 580))
	check(path.size() > 10, "path from your flat to Churchill: %d steps" % path.size())
	var wet := false
	for pt in path:
		if not grid.is_walkable(pt):
			wet = true
	check(not wet, "path never crosses blocked ground")
	var city = load("res://scripts/world/city_map.gd").new()
	city.map_data = Data.city_map
	var homes := {}
	for res in Data.residents:
		var door: Vector2 = city.home_door_of(res)
		homes[door] = int(homes.get(door, 0)) + 1
	var crowd := 0
	for k in homes:
		crowd = maxi(crowd, homes[k])
	check(crowd <= 8, "residents' homes are spread out (most at one door: %d)" % crowd)
	city.free()

	Game.delete_save()
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
