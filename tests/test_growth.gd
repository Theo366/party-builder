extends SceneTree
## Checks for the growth systems: support, comrades working alone, campaigns,
## unlocks, stories, commitment and new people. Run from the project folder:
##   godot --headless --path . -s tests/test_growth.gd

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
	var Growth = root.get_node("Growth")
	Game.delete_save()
	Game.start_new_run("savings")
	Growth._rng.seed = 12345
	check(Growth.support_of("market") > 0.0, "districts start with a little support")
	check(not Growth.is_unlocked("stall"), "stalls locked at the start")

	Game.recruit("amara_okafor")
	Game.recruit("rhys_morgan")
	check(Growth.is_unlocked("stall"), "stalls unlock at 2 members")
	check(Growth.commitment_of("amara_okafor") == 60.0, "new comrade starts at 60% commitment")
	var amara: Dictionary = Data.residents_by_id["amara_okafor"]
	var before: float = Growth.support_of(amara["district"])
	Game.toggle_assignment("stall", "amara_okafor")
	Growth._comrades_work()
	check(Growth.support_of(amara["district"]) > before, "a stall raises support in the comrade's district")

	# Recruiting needs charisma 2 and the unlock.
	Game.recruit("ben_hughes")
	check(Growth.is_unlocked("recruiting"), "comrade recruiting unlocks at 3 members")
	Game.resident_state["ben_hughes"]["stats"]["charisma"] = 4
	Game.resident_state["ben_hughes"]["stats"]["speaking"] = 4
	Game.toggle_assignment("recruiting", "ben_hughes")
	var start_members: int = Game.members().size()
	for i in 60:
		Growth._comrades_work()
	print("  members after Ben recruits for 60 days: ", Game.members().size())
	check(Game.members().size() > start_members, "a trained comrade recruits people on their own")

	# Contacts.
	var count: int = Data.residents.size()
	var c: Dictionary = Growth.spawn_contact("market")
	check(not c.is_empty() and Data.residents.size() == count + 1, "a new person can turn up")
	check(Game.resident_state.has(c["id"]), "new person has a state")
	check(Data.residents_by_id.has(c["id"]), "new person is indexed")

	# Campaigns.
	Growth.unlocked_ids.append("campaigns")
	Growth.start_campaign(Data.campaigns[0])
	check(not Growth.campaign.is_empty(), "campaign started")
	var d: String = Growth.campaign["district"]
	var sup_before: float = Growth.support_of(d)
	Growth.add_pressure(1000.0)
	check(Growth.campaign.is_empty() and Growth.campaigns_done[Data.campaigns[0]["id"]] == "won", "enough pressure wins the campaign")
	check(Growth.support_of(d) > sup_before, "winning raises support")
	Growth.start_campaign(Data.campaigns[1])
	for i in 12:
		Growth._campaign_day()
	check(Growth.campaigns_done.get(Data.campaigns[1]["id"], "") == "lost", "doing nothing loses the campaign to the rival")

	# Stories and commitment.
	Game.resident_state["rhys_morgan"]["joined_day"] = -10
	Game.resident_state["rhys_morgan"]["commitment"] = 10.0
	Growth.story_queue = []
	for id in ["amara_okafor", "ben_hughes"]:
		Game.resident_state[id]["last_story_day"] = 999
	Growth._maybe_story(Game.day_number())
	check(Growth.story_queue.size() == 1 and Growth.story_queue[0]["story"] == "drifting", "a drifting comrade gets a warning story")
	var entry: Dictionary = Growth.story_queue[0]
	var story: Dictionary = Growth.story_by_id("drifting")
	Growth.resolve_story(entry, story["choices"][0])
	check(Growth.commitment_of("rhys_morgan") >= 40.0, "visiting them wins them back")
	Game.resident_state["rhys_morgan"]["commitment"] = 2.0
	Growth._daily_commitment()
	check(not Game.is_member("rhys_morgan"), "a comrade with no commitment leaves")

	# Milestones.
	var money: float = Game.money
	Growth.add_support("sidgwick", 30.0)
	check(Game.money > money, "reaching support milestones pays out")
	check(Growth.milestone_name("sidgwick") == "Known locally", "milestone names")

	# Office.
	for id in ["jas_kaur", "chloe_bennett", "dev_patel", "tom_fletcher"]:
		if Data.residents_by_id.has(id) and not Game.is_member(id):
			Game.recruit(id)
	while Game.members().size() < 10:
		var x: Dictionary = Growth.spawn_contact("market")
		Game.recruit(x["id"])
	check(Growth.is_unlocked("office"), "office unlocks at 10 members")
	Game.money = 100.0
	check(Growth.buy("office") != "", "can't rent the office without the deposit")
	Game.money = 3000.0
	check(Growth.buy("office") == "", "office can be rented")
	check(Game.has_unlimited_storage(), "office gives unlimited storage")
	check(Growth.monthly_costs() == 2500, "office rent counted")
	check(Game.print_cost(10) < 10 * 2.0, "office printing is cheaper")
	Game.money = 0.0
	Game._collect_fees()
	print("  money after a month with the office: ", Game.money)
	if Game.money <= 0.0:
		check(not Growth.has_office(), "unpaid rent loses the office")
		Game.money = 3000.0
		Growth.buy("office")

	# Actions unlocked by skills and perks.
	check(Growth.action_block_reason("speech", "market") == "Locked", "speeches locked at first")
	Game.player["active_perks"].append("loudhailer")
	check(Growth.action_block_reason("speech", "market") == "", "a perk unlocks speeches")
	var sup: float = Growth.support_of("market")
	Growth.do_action("speech", "market")
	check(Growth.support_of("market") > sup, "a speech raises support")
	check(Growth.action_block_reason("speech", "market") != "", "one speech a day")
	Game.player["active_perks"].append("bucket")
	var m0: float = Game.money
	Growth.do_action("fundraiser", "")
	check(Game.money > m0, "a fundraiser raises money")
	Game.player["active_perks"].append("insomniacs")
	Game.designs.append({"topic": "housing", "quality": 2.0, "designer": "", "stock": 20})
	Growth.pick_poster_point = func(d: Dictionary) -> Vector2: return Vector2(d["rect"][0] + 10, d["rect"][1] + 10)
	var crew_member: Dictionary = Game.members()[0]
	if not crew_member["id"] in Game.assignments.get("postering", []):
		Game.toggle_assignment("postering", crew_member["id"])
	var up: int = Game.posters_up.size()
	Growth._passive_actions()
	check(Game.posters_up.size() > up, "the night crew puts posters up on its own")

	# Save and load keeps new people and growth.
	var extra_id: String = c["id"]
	Game.save_game()
	Game.reset_state("")
	check(not Data.residents_by_id.has(extra_id), "new run removes new people")
	Game.load_game()
	check(Data.residents_by_id.has(extra_id), "loading brings new people back")
	check("office" in Growth.purchased, "loading keeps the office")
	check(Growth.support_of("sidgwick") > 25.0, "loading keeps support")

	# A short simulated month with comrades on all jobs, to see growth compounds.
	Game.delete_save()
	Game.start_new_run("savings")
	Growth._rng.seed = 777
	for id in ["amara_okafor", "rhys_morgan", "ben_hughes"]:
		Game.recruit(id)
		Game.resident_state[id]["stats"]["charisma"] = 2
		Game.toggle_assignment("stall", id)
		Game.toggle_assignment("recruiting", id)
	for day in range(1, 31):
		Game.advance_minutes(1440.0)
		Growth.story_queue = []
	var top := 0.0
	for id in Growth.support:
		top = maxf(top, Growth.support_of(id))
	print("  after a month: %d members, %d people on the map, best district %.1f%%, money £%d" % [Game.members().size(), Data.residents.size(), top, Game.money])
	check(Game.members().size() >= 4, "a month of comrade work grows the party")
	Game.delete_save()
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
