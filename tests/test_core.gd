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

	Game.recruit(r["id"])
	var money: float = Game.money
	Game.advance_minutes(31 * 1440)
	check(Game.money == money + 5 + r["fee"], "monthly fees collected: £%d" % (Game.money - money))

	# Reading group: the recruit studies the Manifesto and gains its stats.
	var ch: int = Game.member_stats(r["id"])["charisma"]
	check(Game.can_run_reading_group(), "reading group available with a member")
	var learned: Array = Game.run_reading_group(Data.books_by_id["manifesto"])
	check(learned.size() == 1 and Game.member_stats(r["id"])["charisma"] == ch + 1, "reading group raised a comrade's stats")
	check(not Game.can_run_reading_group(), "only one reading group a day")

	# Postering: needs a designer, money, storage; posters decay over days.
	var designer: Dictionary = {}
	for x in Data.residents:
		if x["skill"] == "poster_design" and x["id"] != r["id"]:
			designer = x
			break
	Game.recruit(designer["id"])
	check(Game.designers().size() >= 1, "a poster designer joined")
	var design: Dictionary = Game.design_poster(designer, "tuition")
	check(design["quality"] >= 1.0 and design["quality"] <= 5.0, "design quality %.1f" % design["quality"])
	Game.money = 100.0
	check(Game.can_print(10) == "", "can print 10")
	Game.print_posters(design, 10)
	check(Game.posters_in_stock() == 10 and absf(Game.money - 95.0) < 0.01, "printing 10 cost £5")
	check(Game.can_print(1000) != "", "can't print beyond storage or money")
	var district: Dictionary = Data.city_map["districts"][0]
	var report: Dictionary = Game.go_postering(Vector2(400, 300), district)
	check(report["placed"] == 10 and Game.posters_up.size() == 10, "10 posters up")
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
	Game.delete_save()
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
