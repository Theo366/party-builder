extends SceneTree
## Checks for perk slots, roles, rest days and social media. Run from the project folder:
##   godot --headless --path . -s tests/test_round9.gd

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
	var Social = root.get_node("Social")
	Game.delete_save()
	Game.start_new_run("savings")
	Game._rng.seed = 7
	Growth._rng.seed = 7
	Social._rng.seed = 7

	# ---- perks
	check(Game.perk_slots() == 3, "3 perk slots to start")
	check(Game.active_perks().is_empty(), "a one-off starting perk takes no slot")
	Game.player["skills"].append("propagandist_l4")   # Flyering keystone
	check(Game.perk_redundant(Data.perks["leftover_flyers"]), "Leftover flyers is pointless once you have flyering")
	var offered := false
	for i in 200:
		if "leftover_flyers" in Game._roll_draft():
			offered = true
	check(not offered, "perks for things you already have aren't offered")
	for id in ["wheatpaste", "print_coop", "lookout", "study_space"]:
		Game.player["perk_points"] = 1
		Game.take_perk(id)
	check(Game.active_perks().size() == 3 and "study_space" in Game.player["perks"] and not Game.is_perk_active("study_space"), "a 4th perk goes to the collection when slots are full")
	check(Game.set_perk_active("study_space", true) != "", "can't activate with all slots full")
	check(absf(Game.effect_sum("tear_pct") - (-30.0)) < 0.01, "active perks count")
	Game.set_perk_active("wheatpaste", false)
	check(absf(Game.effect_sum("tear_pct")) < 0.01, "put-away perks don't count")
	check(Game.set_perk_active("study_space", true) == "", "activate once a slot is free")
	Game.player["skills"].append("organiser_m3")
	check(Game.perk_slots() == 4, "Many hands adds a perk slot")
	check(Data.perks["wheatpaste"].get("drawback", "") != "" and float(Data.perks["wheatpaste"]["effects"].get("print_pct", 0)) > 0, "perks have drawbacks")

	# ---- roles
	Game.recruit("amara_okafor")        # poster designer
	check(Game.role_of("amara_okafor") == "poster_design", "a poster designer gets the design role straight away")
	Game.recruit("ellie_thompson")      # flyering: the stall role
	check(Growth.is_unlocked("stall"), "stalls unlock at 2 members")
	check(Game.role_of("ellie_thompson") == "stall", "a flyerer goes to the street stall once it's open")
	Game.recruit("chloe_patel")         # article writing: no job open yet
	check(Game.role_of("chloe_patel") == "", "no open job for their specialty: no role")
	Game.set_role("ellie_thompson", "")
	Game.assign_specialists()
	check(Game.role_of("ellie_thompson") == "", "someone you moved yourself stays where you put them")
	check(not Growth.is_unlocked("auto_assign"), "auto-assign is locked early")
	check(Game.best_role_for(Data.residents_by_id["chloe_patel"]) != "", "auto-assign finds a role for anyone")
	Game.auto_assign_all()
	check(Game.role_of("chloe_patel") != "", "auto-assign gives everyone without a role a job")
	Game.set_role("chloe_patel", "")
	Game.set_role("ellie_thompson", "")
	var before := 0
	for r in Growth.report:
		before += 1
	var helped := false
	for d in 10:
		Growth._comrades_work()
		for line in Growth.report:
			if "helped out" in str(line) or "helping out" in str(line):
				helped = true
	check(helped, "comrades without a role help out now and then")

	# ---- rest days
	var amara: Dictionary = Data.residents_by_id["amara_okafor"]
	var design: Dictionary = Game.design_poster(amara, Data.topics.keys()[0])
	check(not design.is_empty(), "designed a poster")
	var wait: int = Game.ready_day("amara_okafor", "design") - Game.day_number()
	check(wait >= 4 and wait <= 7, "a designer rests 4-7 days (%d)" % wait)
	check(Game.design_poster(amara, Data.topics.keys()[1]).is_empty(), "a resting designer can't design")

	# ---- social media
	var you := {"id": "you", "name": "You", "skill": ""}
	check(Social.block_reason(you) != "", "no social media before the skill")
	Game.player["skills"].append("propagandist_1")
	Game.player["skills"].append("propagandist_2")
	check(Social.is_unlocked(), "the Social media skill unlocks the phone")
	Game.game_minutes = Game.minute_at(Game.day_number(), 10.0)
	var post: Dictionary = Social.make_post("picture", Data.topics.keys()[0], you)
	check(not post.is_empty() and int(post["views"]) > 0, "you can post (%d views)" % int(post.get("views", 0)))
	check(Social.followers > 0, "posts bring followers (%d)" % Social.followers)
	check(Social.make_post("story", Data.topics.keys()[0], you).is_empty(), "you rest after a post too")
	var ben: Dictionary = Data.residents_by_id["hannah_lewis"]
	Game.recruit("hannah_lewis")
	check(Game.role_of("hannah_lewis") == "social_media", "a social media specialist joins the social media team")
	check(Social.quality_of(ben) > Social.quality_of(you), "specialists make better posts")
	Social.followers = 300
	for d in 6:
		Social.new_day()
	check(Social.messages.size() > 0, "followers send messages (%d)" % Social.messages.size())
	if Social.messages.size() > 0:
		var id: String = Social.messages[0]["resident_id"]
		Social.remove_message(id)
		var still := false
		for m in Social.messages:
			if m["resident_id"] == id:
				still = true
		check(not still, "answered messages go away")

	# ---- saving
	Game.save_game()
	var followers: int = Social.followers
	var active: Array = Game.active_perks().duplicate()
	Game.load_game()
	check(Social.followers == followers, "followers are saved")
	check(Game.active_perks() == active, "active perks are saved")
	check(Game.role_of("hannah_lewis") == "social_media", "roles are saved")
	check(Game.ready_day("amara_okafor", "design") > Game.day_number(), "rest days are saved")

	Game.delete_save()
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
