extends Node
## How the party grows beyond what you do yourself: support in each district,
## comrades working on their own, local campaigns, unlocks as the party grows,
## comrades' personal stories and new people turning up on the map.
## The numbers live in data/growth.json; the content in unlocks.json,
## campaigns.json, stories.json and names.json.

signal support_changed
signal campaign_changed
signal unlocked(unlock: Dictionary)
signal story_ready
signal resident_added(resident: Dictionary)
signal residents_removed
signal report_ready
signal unseen_changed

var support: Dictionary = {}          # district id -> 0..100
var milestones_hit: Dictionary = {}   # district id -> [milestone "at" values]
var unlocked_ids: Array = []
var purchased: Array = []             # ids of unlocks paid for (the office)
var campaign: Dictionary = {}         # the running campaign, or {}
var campaigns_done: Dictionary = {}   # campaign id -> "won" or "lost"
var next_campaign_day := 0
var story_queue: Array = []           # [{story, member}]
var extra_residents: Array = []       # people who turned up during the run
var report: Array = []                # [{text, tone}] shown in the morning
var report_support: Dictionary = {}   # district id -> change overnight
var last_rally_day := -99
var finale_seen := false
var unseen: Dictionary = {}           # menu key -> ids of things the player hasn't looked at yet
var _contact_counter := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func cfg(section: String) -> Dictionary:
	return Data.growth.get(section, {})


# ================================================================ run setup and saving

func reset() -> void:
	_remove_extra_residents()
	support = {}
	for d in Data.city_map.get("districts", []):
		support[d["id"]] = float(cfg("support").get("start", 1.0))
	milestones_hit = {}
	unlocked_ids = []
	purchased = []
	campaign = {}
	campaigns_done = {}
	next_campaign_day = int(cfg("campaigns").get("first_after_day", 3))
	story_queue = []
	report = []
	report_support = {}
	last_rally_day = -99
	finale_seen = false
	unseen = {}
	last_speech_day = -1
	last_fundraiser_day = -99
	_contact_counter = 0


func _remove_extra_residents() -> void:
	if extra_residents.is_empty():
		return
	var ids := {}
	for r in extra_residents:
		ids[r["id"]] = true
		Data.residents_by_id.erase(r["id"])
	var kept := []
	for r in Data.residents:
		if not ids.has(r["id"]):
			kept.append(r)
	Data.residents = kept
	extra_residents = []
	residents_removed.emit()


func to_save() -> Dictionary:
	return {"support": support, "milestones_hit": milestones_hit, "unlocked_ids": unlocked_ids,
		"purchased": purchased, "campaign": campaign, "campaigns_done": campaigns_done,
		"next_campaign_day": next_campaign_day, "extra_residents": extra_residents,
		"last_rally_day": last_rally_day, "finale_seen": finale_seen, "contact_counter": _contact_counter,
		"story_queue": story_queue, "unseen": unseen, "last_speech_day": last_speech_day,
		"last_fundraiser_day": last_fundraiser_day}


func from_save(d: Dictionary) -> void:
	## Called by Game.load_game after reset, before saved resident states are merged.
	support.merge(d.get("support", {}), true)
	milestones_hit = d.get("milestones_hit", {})
	unlocked_ids = d.get("unlocked_ids", [])
	purchased = d.get("purchased", [])
	campaign = d.get("campaign", {})
	campaigns_done = d.get("campaigns_done", {})
	next_campaign_day = int(d.get("next_campaign_day", next_campaign_day))
	last_rally_day = int(d.get("last_rally_day", -99))
	finale_seen = d.get("finale_seen", false)
	_contact_counter = int(d.get("contact_counter", 0))
	story_queue = d.get("story_queue", [])
	unseen = d.get("unseen", {})
	last_speech_day = int(d.get("last_speech_day", -1))
	last_fundraiser_day = int(d.get("last_fundraiser_day", -99))
	for r in d.get("extra_residents", []):
		# People saved before a price change keep a fee inside their layer's range.
		var fees: Array = Data.layers.get(r["layer"], {}).get("fee_range", [0, 0])
		r["fee"] = clampi(int(r["fee"]), int(fees[0]), int(fees[1]))
		_add_resident(r)


# ================================================================ support

func support_of(district_id: String) -> float:
	return float(support.get(district_id, 0.0))


func add_support(district_id: String, amount: float) -> void:
	if district_id == "" or not support.has(district_id):
		return
	if amount > 0.0:
		amount *= Game.pct("support_pct")
	var before := support_of(district_id)
	support[district_id] = clampf(before + amount, 0.0, 100.0)
	report_support[district_id] = float(report_support.get(district_id, 0.0)) + (support_of(district_id) - before)
	_check_milestones(district_id)
	support_changed.emit()


func red_districts() -> int:
	var top := _top_milestone()
	var n := 0
	for id in support:
		if support_of(id) >= top:
			n += 1
	return n


func _top_milestone() -> float:
	var top := 0.0
	for m in cfg("support").get("milestones", []):
		top = maxf(top, float(m["at"]))
	return top


func milestone_name(district_id: String) -> String:
	var name := ""
	for m in cfg("support").get("milestones", []):
		if support_of(district_id) >= float(m["at"]):
			name = m["name"]
	return name


func _check_milestones(district_id: String) -> void:
	var hit: Array = milestones_hit.get(district_id, [])
	for m in cfg("support").get("milestones", []):
		var at := float(m["at"])
		if support_of(district_id) >= at and not at in hit:
			hit.append(at)
			Game.money += float(m.get("reward_money", 0))
			Game.money_changed.emit()
			var d: Dictionary = Game._district(district_id)
			var text := "%s: %s! +£%d" % [d.get("name", district_id), m["name"], int(m.get("reward_money", 0))]
			add_report(text, "big")
			Game.notice.emit(text)
			Sfx.play("unlock")
			if int(at) in cfg("perks").get("perk_point_at_support", []):
				Game.grant_perk_point("%s is %s" % [d.get("name", district_id), m["name"]])
	milestones_hit[district_id] = hit


func _members_in(district_id: String) -> int:
	var n := 0
	for m in Game.members():
		if m["district"] == district_id:
			n += 1
	return n


func _daily_support() -> void:
	var c := cfg("support")
	var posters := {}
	for p in Game.posters_up:
		posters[p["district"]] = float(posters.get(p["district"], 0.0)) + Game.poster_power(p)
	for id in support.keys():
		var gain := float(posters.get(id, 0.0)) * float(c["per_poster"]) + _members_in(id) * float(c["per_member_living_there"])
		add_support(id, gain)
		add_support(id, -support_of(id) * float(c["decay_share"]) * Game.pct("decay_pct"))
	# Districts that know the party warm up to it.
	var max_interest := float(Data.config["conversation"]["max_interest"])
	for r in Data.residents:
		var st: Dictionary = Game.resident_state[r["id"]]
		if st["member"]:
			continue
		var boost := minf(support_of(r["district"]) * float(c["interest_per_support_point"]), float(c["max_daily_interest_from_support"]))
		st["interest"] = minf(float(st["interest"]) + boost, max_interest)


func on_conversation(resident_id: String) -> void:
	## Called when you start talking to someone.
	var r: Dictionary = Data.residents_by_id[resident_id]
	add_support(r["district"], float(cfg("support")["per_conversation"]))
	if not campaign.is_empty() and campaign["district"] == r["district"]:
		var c := cfg("campaigns")
		var amount := float(c["pressure_per_conversation"])
		if campaign_data()["topic"] in r["topics"]:
			amount += float(c["pressure_bonus_if_they_care"])
		add_pressure(amount)


# ================================================================ comrades working alone

func is_unlocked(id: String) -> bool:
	return id in unlocked_ids


func task_available(task: Dictionary) -> bool:
	if task.get("requires_action", "") != "" and not Game.has_unlock(task["requires_action"]):
		return false
	return task.get("requires_unlock", "") == "" or is_unlocked(task["requires_unlock"])


func can_do_task(member: Dictionary, task: Dictionary) -> String:
	## "" if the comrade can take the job, else why not.
	if not task_available(task):
		return "Locked"
	var need := int(task.get("min_charisma", 0))
	if int(Game.member_stats(member["id"])["charisma"]) < need:
		return "Needs charisma %d" % need
	return ""


func _is_resting(member: Dictionary) -> bool:
	return int(Game.resident_state[member["id"]].get("resting_until_day", -1)) >= Game.day_number()


func _comrades_work() -> void:
	var c := cfg("comrades")
	var boost := Game.effect_product("job_multiplier") * Game.pct("job_pct")
	for t in Data.tasks:
		var task: Dictionary = t
		if not task["id"] in ["stall", "recruiting", "paper_sales"]:
			continue
		for m in Game.assigned(task["id"]):
			var member: Dictionary = m
			if can_do_task(member, task) != "" or _is_resting(member) or not Game.is_member(member["id"]):
				continue
			_do_job(member, task, boost, false)
	# Comrades without a role pitch in here and there, which keeps them involved.
	var helps := []
	for t in Data.tasks:
		if t["id"] in ["stall", "paper_sales"] and task_available(t):
			helps.append(t)
	for m in Game.members():
		if Game.role_of(m["id"]) != "" or _is_resting(m) or _rng.randf() >= float(c.get("helper_chance", 0.0)):
			continue
		if not helps.is_empty() and (_rng.randf() < 0.6 or Game.posters_in_stock() == 0 or not pick_poster_point.is_valid()):
			_do_job(m, helps[_rng.randi() % helps.size()], boost * float(c.get("helper_factor", 0.5)), true)
		elif Game.posters_in_stock() > 0 and pick_poster_point.is_valid():
			var put := 0
			for k in 3:
				if Game.place_one_poster(Game._district(m["district"]), pick_poster_point):
					put += 1
			if put > 0:
				add_report("%s helped out and put up %d posters near home." % [m["name"].split(" ")[0], put], "")
				_change_commitment(m["id"], float(c["commitment_per_day_worked"]))


func _do_job(member: Dictionary, task: Dictionary, boost: float, helping: bool) -> void:
	var c := cfg("comrades")
	var first: String = member["name"].split(" ")[0]
	var stats: Dictionary = Game.member_stats(member["id"])
	if helping and task["id"] == "stall":
		add_report("%s helped out at a street stall." % first, "")
	elif helping:
		first += " (helping out)"
	match task["id"]:
		"stall":
			add_support(member["district"], (float(c["stall_support_base"]) + float(c["stall_support_per_charisma"]) * int(stats["charisma"])) * boost)
			if not campaign.is_empty() and campaign["district"] == member["district"]:
				add_pressure(float(cfg("campaigns")["pressure_per_stall"]) * boost)
			if _rng.randf() < float(c["stall_contact_chance"]) * Game.pct("contact_pct"):
				var who := spawn_contact(member["district"], "", 10.0)
				if not who.is_empty():
					add_report("%s's stall got %s interested. They're out in %s." % [first, who["name"], Game._district(member["district"]).get("name", "")], "good")
		"recruiting":
			_comrade_recruits(member, first, stats, boost * Game.pct("comrade_recruit_pct"))
		"paper_sales":
			var earned := (float(c["paper_money_base"]) + float(c["paper_money_per_speaking"]) * int(stats["speaking"])) * boost
			Game.money += earned
			Game.money_changed.emit()
			add_support(member["district"], float(c["paper_support"]))
			add_report("%s sold papers for £%d." % [first, roundi(earned)], "good")
	if not helping:
		Game._add_task_xp(member["id"], task["id"])
	_change_commitment(member["id"], float(c["commitment_per_day_worked"]))


func _comrade_recruits(member: Dictionary, first: String, stats: Dictionary, boost: float = 1.0) -> void:
	var c := cfg("comrades")
	var targets := []
	var fallback := []
	for r in Data.residents:
		if Game.is_member(r["id"]) or float(Game.resident_state[r["id"]].get("cooldown_until", -1.0)) > Game.game_minutes:
			continue
		(targets if r["district"] == member["district"] else fallback).append(r)
	if targets.is_empty():
		targets = fallback
	if targets.is_empty():
		return
	var target: Dictionary = targets[_rng.randi() % targets.size()]
	var st: Dictionary = Game.resident_state[target["id"]]
	var gain := (float(c["recruit_interest_base"]) + float(c["recruit_interest_per_speaking"]) * int(stats["speaking"])) * boost
	st["interest"] = minf(float(st["interest"]) + gain, float(Data.config["conversation"]["max_interest"]))
	var chance := float(st["interest"]) / 100.0 * float(c["recruit_join_factor"]) * (float(stats["charisma"]) / 3.0)
	if _rng.randf() < chance:
		Game.recruit(target["id"], member["name"])
		add_report("%s recruited %s!" % [first, target["name"]], "big")
	else:
		add_report("%s talked to %s (interest now %d%%)." % [first, target["name"].split(" ")[0], roundi(float(st["interest"]))], "")
	if _rng.randf() < float(c["recruit_friend_chance"]):
		var friend := spawn_contact(member["district"], member["layer"], 15.0)
		if not friend.is_empty():
			add_report("%s brought along a friend, %s." % [first, friend["name"]], "good")


# ================================================================ commitment

func commitment_of(resident_id: String) -> float:
	return float(Game.resident_state[resident_id].get("commitment", 0.0))


func _change_commitment(resident_id: String, amount: float) -> void:
	var st: Dictionary = Game.resident_state[resident_id]
	st["commitment"] = clampf(float(st.get("commitment", 0.0)) + amount, 0.0, 100.0)


func on_reading_group(resident_id: String) -> void:
	_change_commitment(resident_id, float(cfg("commitment")["per_reading_group"]) + Game.effect_sum("reading_commitment_bonus"))


func _daily_commitment() -> void:
	var c := cfg("commitment")
	for m in Game.members():
		_change_commitment(m["id"], -float(c["drift_per_day"]) * Game.pct("drift_pct"))
		if commitment_of(m["id"]) < float(c["leave_below"]):
			Game.leave_party(m["id"])
			add_report("%s has left the party." % m["name"], "bad")


# ================================================================ new people

func _add_resident(r: Dictionary) -> void:
	extra_residents.append(r)
	Data.residents.append(r)
	Data.residents_by_id[r["id"]] = r
	if not Game.resident_state.has(r["id"]):
		Game.add_resident_state(r)
	resident_added.emit(r)


func available_layers() -> Array:
	var out := []
	for u in Data.unlocks:
		if u.get("kind", "") == "layer" and is_unlocked(u["id"]):
			out.append(u["layer"])
	return out


func spawn_contact(district_id: String, layer: String = "", extra_interest: float = 0.0) -> Dictionary:
	## A new person in a district. Returns their data, or {} if the city is full.
	var c := cfg("contacts")
	if Data.residents.size() >= int(c["max_residents"]):
		return {}
	var d: Dictionary = Game._district(district_id)
	if d.is_empty():
		return {}
	if layer == "":
		var new_layers := available_layers()
		if not new_layers.is_empty() and _rng.randf() < float(c["new_layer_share"]):
			layer = new_layers[_rng.randi() % new_layers.size()]
		else:
			layer = "student" if _rng.randf() < float(d["layer_weights"].get("student", 0.5)) else "service"
	var layer_data: Dictionary = Data.layers.get(layer, {})
	_contact_counter += 1
	var n: Dictionary = Data.names
	var first: String = n["first"][_rng.randi() % n["first"].size()]
	var last: String = n["last"][_rng.randi() % n["last"].size()]
	var jobs: Array = n["jobs"].get(layer, ["Worker"])
	var topics := []
	var pool: Array = d.get("topic_lean", []) + layer_data.get("topics", [])
	if pool.is_empty():
		pool = Data.topics.keys()
	while topics.size() < 2:
		var t: String = pool[_rng.randi() % pool.size()]
		if not t in topics:
			topics.append(t)
		if pool.size() < 2:
			break
	var irange: Array = c["interest_range"]
	var interest := _rng.randf_range(float(irange[0]), float(irange[1])) + float(layer_data.get("start_interest_shift", 0)) \
		+ support_of(district_id) * float(c["interest_bonus_from_support"]) + extra_interest
	var fees: Array = layer_data.get("fee_range", [2, 5])
	var r := {
		"id": "contact_%d" % _contact_counter,
		"name": "%s %s" % [first, last],
		"layer": layer,
		"job": jobs[_rng.randi() % jobs.size()],
		"district": district_id,
		"home": _home_in(d, layer),
		"storage": _rng.randi_range(5, 15),
		"topics": topics,
		"interest": roundf(clampf(interest, 5.0, 80.0)),
		"skill": Data.skills.keys()[_rng.randi() % Data.skills.size()],
		"fee": _rng.randi_range(int(fees[0]), int(fees[1])),
		"stats": {"charisma": _rng.randi_range(1, 2), "speaking": _rng.randi_range(1, 2), "organisation": 1},
		"contact": true,
	}
	_add_resident(r)
	return r


func _home_in(d: Dictionary, layer: String) -> String:
	var area := Rect2(d["rect"][0], d["rect"][1], d["rect"][2], d["rect"][3])
	var poly := PackedVector2Array()
	for q in d.get("polygon", []):
		poly.append(Vector2(q[0], q[1]))
	var colleges := []
	var housing := []
	for lm in Data.city_map.get("landmarks", []):
		var r := Rect2(lm["rect"][0], lm["rect"][1], lm["rect"][2], lm["rect"][3])
		var inside := Geometry2D.is_point_in_polygon(r.get_center(), poly) if poly.size() >= 3 else area.has_point(r.get_center())
		if not inside:
			continue
		if lm.get("kind", "building") == "housing":
			housing.append(lm)
		elif "College" in lm["name"]:
			colleges.append(lm)
	if layer == "student" and not colleges.is_empty():
		return "%s, room %d" % [colleges[_rng.randi() % colleges.size()]["name"], _rng.randi_range(1, 60)]
	if not housing.is_empty():
		var lm: Dictionary = housing[_rng.randi() % housing.size()]
		var streets: Array = lm.get("streets", [])
		if not streets.is_empty():
			return "%d %s" % [_rng.randi_range(1, 80), streets[_rng.randi() % streets.size()]]
	return "A flat in " + d["name"]


func _new_faces() -> void:
	var chance_per := float(cfg("contacts")["new_face_chance_per_support_point"]) * Game.pct("contact_pct")
	for id in support:
		if _rng.randf() < support_of(id) * chance_per:
			var who := spawn_contact(id)
			if not who.is_empty():
				add_report("%s in %s has heard about the party." % [who["name"], Game._district(id).get("name", "")], "good")


# ================================================================ campaigns

func campaign_data() -> Dictionary:
	if campaign.is_empty():
		return {}
	for c in Data.campaigns:
		if c["id"] == campaign["id"]:
			return c
	return {}


func days_left() -> int:
	return int(campaign.get("deadline_day", 0)) - Game.day_number()


func _maybe_start_campaign(day: int) -> void:
	if not campaign.is_empty() or not is_unlocked("campaigns") or day < next_campaign_day:
		return
	var pool := []
	for c in Data.campaigns:
		if not campaigns_done.has(c["id"]):
			pool.append(c)
	if pool.is_empty():
		campaigns_done = {}
		pool = Data.campaigns.duplicate()
	start_campaign(pool[_rng.randi() % pool.size()])


func start_campaign(c: Dictionary) -> void:
	campaign = {"id": c["id"], "district": c["district"], "pressure": 0.0, "rival": 0.0, "allies_used": false,
		"start_day": Game.day_number(), "deadline_day": Game.day_number() + int(c["days"])}
	mark_new("organise", "campaign")
	var text := "New campaign: %s. Win it before %s does." % [c["name"], c["rival"]]
	add_report(text, "big")
	Game.notice.emit(text)
	campaign_changed.emit()


func start_campaign_on(topic: String, district_id: String) -> bool:
	## From a comrade's story: pick a campaign on that topic, ideally in their district.
	if not campaign.is_empty():
		return false
	var best := {}
	for c in Data.campaigns:
		if c["topic"] == topic and (best.is_empty() or c["district"] == district_id):
			best = c
	if best.is_empty():
		return false
	start_campaign(best)
	return true


func add_pressure(amount: float) -> void:
	if campaign.is_empty():
		return
	campaign["pressure"] = float(campaign["pressure"]) + amount * Game.effect_product("pressure_multiplier") * Game.pct("pressure_pct")
	campaign_changed.emit()
	if float(campaign["pressure"]) >= float(campaign_data()["target"]):
		_end_campaign(true)


func petition() -> float:
	## You spend a couple of hours collecting signatures. Returns pressure added.
	var c := cfg("campaigns")
	var amount := float(c["petition_pressure_base"]) + float(c["petition_pressure_per_charisma"]) * int(Game.player["stats"]["charisma"])
	Game.advance_minutes(float(c["petition_hours"]) * 60.0)
	add_pressure(amount)
	return amount


func _campaign_day() -> void:
	if campaign.is_empty():
		return
	var data := campaign_data()
	var c := cfg("campaigns")
	var amount := _members_in(campaign["district"]) * float(c["pressure_per_member_living_there"])
	for p in Game.posters_up:
		if p["district"] == campaign["district"]:
			amount += Game.poster_power(p) * float(c["pressure_per_poster_on_topic"] if p["topic"] == data["topic"] else c["pressure_per_poster_off_topic"])
	add_pressure(amount)
	if campaign.is_empty():
		return
	# The rival group keeps a steady pace that just reaches the target by the deadline.
	campaign["rival"] = float(campaign["rival"]) + float(data["target"]) / float(data["days"]) * _rng.randf_range(0.75, 1.05) * Game.pct("rival_pct")
	if float(campaign["rival"]) >= float(data["target"]) or days_left() < 0:
		_end_campaign(false)
	campaign_changed.emit()


func _end_campaign(won: bool) -> void:
	var data := campaign_data()
	var district: String = campaign["district"]
	campaigns_done[data["id"]] = "won" if won else "lost"
	campaign = {}
	next_campaign_day = Game.day_number() + int(cfg("campaigns")["days_between"])
	if won:
		add_support(district, float(data["win_support"]))
		Game.money += float(data.get("reward_money", 0))
		Game.money_changed.emit()
		for r in Data.residents:
			if r["district"] == district and not Game.is_member(r["id"]):
				var st: Dictionary = Game.resident_state[r["id"]]
				st["interest"] = minf(float(st["interest"]) + float(data["win_interest"]), float(Data.config["conversation"]["max_interest"]))
		var text: String = "Campaign won! " + data["win_text"]
		add_report(text, "big")
		Game.notice.emit(text)
		Sfx.play("unlock")
		if cfg("perks").get("perk_point_per_campaign_win", false):
			Game.grant_perk_point("Campaign won")
	else:
		add_support(district, -float(data["lose_support"]))
		var text: String = "Campaign lost. " + String(data["lose_text"]).format({"rival": data["rival"]})
		add_report(text, "bad")
		Game.notice.emit(text)
		Sfx.play("fail")
	campaign_changed.emit()


# ================================================================ unlocks

func check_unlocks() -> void:
	var count := Game.members().size()
	for u in Data.unlocks:
		if u["id"] in unlocked_ids:
			continue
		if count < int(u.get("members", 0)) or red_districts() < int(u.get("red_districts", 0)):
			continue
		unlocked_ids.append(u["id"])
		if u.get("kind", "") == "feature" and u["id"] == "campaigns":
			next_campaign_day = mini(next_campaign_day, Game.day_number() + 1)
		mark_new("goals", u["id"])
		match u.get("kind", ""):
			"task":
				for t in Data.tasks:
					if t.get("requires_unlock", "") == u["id"]:
						mark_new("party_tasks", t["id"])
			"feature", "purchase":
				mark_new("organise", u["id"])
			"layer":
				mark_new("party_districts", u["id"])
		unlocked.emit(u)


func next_unlock() -> Dictionary:
	for u in Data.unlocks:
		if not u["id"] in unlocked_ids:
			return u
	return {}


func unlock_by_id(id: String) -> Dictionary:
	for u in Data.unlocks:
		if u["id"] == id:
			return u
	return {}


func purchased_unlocks() -> Array:
	var out := []
	for id in purchased:
		var u := unlock_by_id(id)
		if not u.is_empty():
			out.append(u)
	return out


func monthly_costs() -> int:
	var total := 0
	for u in purchased_unlocks():
		total += int(u.get("monthly", 0))
	return total


func monthly_donations() -> int:
	var total := 0.0
	for id in support:
		total += support_of(id)
	return roundi(total * float(cfg("support").get("donation_per_support_point", 0)) * Game.pct("donation_pct"))


func has_office() -> bool:
	return "office" in purchased


func lose_office() -> void:
	purchased.erase("office")
	Game.money = maxf(Game.money, 0.0)
	support_changed.emit()


func buy(id: String) -> String:
	var u := unlock_by_id(id)
	if not is_unlocked(id) or id in purchased:
		return "Not available"
	if Game.money < float(u.get("cost", 0)):
		return "Not enough money"
	Game.money -= float(u.get("cost", 0))
	purchased.append(id)
	Game.money_changed.emit()
	support_changed.emit()
	Game.save_game()
	return ""


# ================================================================ rallies

func rally_block_reason() -> String:
	var r := cfg("rally")
	if not is_unlocked("rally"):
		return "Locked"
	if Game.day_number() - last_rally_day < int(r["cooldown_days"]):
		return "Next rally possible in %d days" % (int(r["cooldown_days"]) - (Game.day_number() - last_rally_day))
	if Game.money < float(r["cost"]):
		return "A rally costs £%d" % int(r["cost"])
	return ""


func hold_rally(district_id: String) -> String:
	var r := cfg("rally")
	Game.money -= float(r["cost"])
	Game.money_changed.emit()
	last_rally_day = Game.day_number()
	var d: Dictionary = Game._district(district_id)
	var keep := 1.0
	var text := "Your rally in %s went well." % d.get("name", "")
	if _rng.randf() < float(d.get("antagonist_share", 0.05)) * float(r["counter_protest_chance_per_antagonist_share"]):
		keep = float(r["counter_protest_keeps"])
		text = "A counter-protest turned up at your rally in %s and drowned you out a bit." % d.get("name", "")
	for id in support:
		add_support(id, (float(r["support_in_district"]) if id == district_id else float(r["support_elsewhere"])) * keep)
	if not campaign.is_empty() and campaign["district"] == district_id:
		add_pressure(float(cfg("campaigns")["rally_pressure"]) * keep)
	Game.advance_minutes(float(r["hours"]) * 60.0)
	Game.save_game()
	return text


# ================================================================ stories

func _maybe_story(day: int) -> void:
	var c := cfg("stories")
	var members := Game.members()
	if members.is_empty() or story_queue.size() >= 2:
		return
	var drifting := []
	var ready := []
	for m in members:
		var st: Dictionary = Game.resident_state[m["id"]]
		if day - int(st.get("joined_day", day)) < int(c["min_days_as_member"]):
			continue
		if day - int(st.get("last_story_day", -99)) < int(c["days_between_for_one_comrade"]):
			continue
		if commitment_of(m["id"]) < float(cfg("commitment")["warn_below"]):
			drifting.append(m)
		else:
			ready.append(m)
	var member: Dictionary = {}
	var want_drifting := false
	if not drifting.is_empty():
		member = drifting[_rng.randi() % drifting.size()]
		want_drifting = true
	elif not ready.is_empty() and _rng.randf() < float(c["chance_per_day"]):
		member = ready[_rng.randi() % ready.size()]
	if member.is_empty():
		return
	var st: Dictionary = Game.resident_state[member["id"]]
	var options := []
	for s in Data.stories:
		if s.get("drifting", false) != want_drifting:
			continue
		if s.has("layer") and s["layer"] != member["layer"]:
			continue
		if s["id"] in st.get("stories_seen", []) and not want_drifting:
			continue
		options.append(s)
	if options.is_empty():
		return
	var story: Dictionary = options[_rng.randi() % options.size()]
	st["last_story_day"] = day
	var seen: Array = st.get("stories_seen", [])
	seen.append(story["id"])
	st["stories_seen"] = seen
	story_queue.append({"story": story["id"], "member": member["id"]})
	story_ready.emit()


func story_by_id(id: String) -> Dictionary:
	for s in Data.stories:
		if s["id"] == id:
			return s
	return {}


func fill(text: String, member: Dictionary) -> String:
	return text.format({"first": member["name"].split(" ")[0], "name": member["name"],
		"job": member["job"], "district": Game._district(member["district"]).get("name", "")})


func choice_block_reason(choice: Dictionary) -> String:
	if float(choice.get("money", 0)) < 0 and Game.money < -float(choice["money"]):
		return "Not enough money"
	return ""


func resolve_story(entry: Dictionary, choice: Dictionary) -> String:
	## Applies a story choice and returns what happened.
	story_queue.erase(entry)
	var member: Dictionary = Data.residents_by_id.get(entry["member"], {})
	if member.is_empty() or not Game.is_member(member["id"]):
		return "They're no longer in the party."
	var st: Dictionary = Game.resident_state[member["id"]]
	Game.money += float(choice.get("money", 0))
	Game.money_changed.emit()
	_change_commitment(member["id"], float(choice.get("commitment", 0)))
	add_support(member["district"], float(choice.get("support", 0)))
	for stat in choice.get("stats", {}):
		st["stats"][stat] = int(st["stats"].get(stat, 0)) + int(choice["stats"][stat])
	if choice.has("rest_days"):
		st["resting_until_day"] = Game.day_number() + int(choice["rest_days"])
	var text := fill(choice.get("result", ""), member)
	if choice.has("campaign_topic"):
		if not start_campaign_on(choice["campaign_topic"], member["district"]):
			add_pressure(15.0)
			text += " It adds to the campaign you're already running."
	if choice.get("contact", false):
		spawn_contact(member["district"], member["layer"], 25.0)
	if float(choice.get("hours", 0)) > 0:
		Game.advance_minutes(float(choice["hours"]) * 60.0)
	Game.members_changed.emit()
	Game.save_game()
	return text


# ================================================================ the night

func add_report(text: String, tone: String = "") -> void:
	report.append({"text": text, "tone": tone})


func has_report() -> bool:
	if not report.is_empty():
		return true
	for id in report_support:
		if absf(float(report_support[id])) >= 0.05:
			return true
	return false


func take_report() -> Dictionary:
	var out := {"lines": report, "support": report_support}
	report = []
	report_support = {}
	return out


func _walk_ins() -> void:
	## With an office, curious people drop in.
	if _rng.randf() < Game.effect_sum("walk_in_chance"):
		var who := spawn_contact("market", "", 15.0)
		if not who.is_empty():
			add_report("%s walked into the office to ask about the party." % who["name"], "good")


# ================================================================ actions from skills and perks

var last_speech_day := -1
var last_fundraiser_day := -99


func act_cfg(id: String) -> Dictionary:
	return cfg("actions").get(id, {})


func _boost_interest_in(district_id: String, amount: float) -> int:
	var n := 0
	var max_interest := float(Data.config["conversation"]["max_interest"])
	for r in Data.residents:
		if r["district"] == district_id and not Game.is_member(r["id"]):
			var st: Dictionary = Game.resident_state[r["id"]]
			st["interest"] = minf(float(st["interest"]) + amount, max_interest)
			n += 1
	return n


func action_block_reason(id: String, district_id: String) -> String:
	if not Game.has_unlock(id):
		return "Locked"
	if district_id == "" and id in ["speech", "flyering", "canvass"]:
		return "Stand inside a district first"
	match id:
		"speech":
			if last_speech_day == Game.day_number():
				return "One speech a day"
		"flyering":
			if Game.money < float(act_cfg("flyering")["cost"]):
				return "Flyers cost £%d" % int(act_cfg("flyering")["cost"])
		"fundraiser":
			var wait := int(act_cfg("fundraiser")["cooldown_days"]) - (Game.day_number() - last_fundraiser_day)
			if wait > 0:
				return "Next fundraiser in %d day%s" % [wait, "" if wait == 1 else "s"]
		"allies":
			if campaign.is_empty():
				return "Only during a campaign"
			if campaign.get("allies_used", false):
				return "Already called in for this campaign"
	return ""


func do_action(id: String, district_id: String) -> String:
	## Runs an unlocked action and returns what happened.
	if action_block_reason(id, district_id) != "":
		return action_block_reason(id, district_id)
	var a := act_cfg(id)
	var d: Dictionary = Game._district(district_id)
	var text := ""
	match id:
		"speech":
			last_speech_day = Game.day_number()
			var amount := float(a["support_base"]) + float(a["support_per_speaking"]) * int(Game.player["stats"]["speaking"])
			add_support(district_id, amount)
			var n := _boost_interest_in(district_id, float(a["interest"]))
			if not campaign.is_empty() and campaign["district"] == district_id:
				add_pressure(float(a["pressure"]))
			text = "You gave a speech in %s. %d people listened." % [d.get("name", ""), n]
		"flyering":
			Game.money -= float(a["cost"])
			Game.money_changed.emit()
			add_support(district_id, float(a["support"]))
			_boost_interest_in(district_id, float(a["interest"]) * Game.pct("poster_interest_pct"))
			text = "You handed out flyers in %s." % d.get("name", "")
			if _rng.randf() < float(a["contact_chance"]) * Game.pct("contact_pct"):
				var who := spawn_contact(district_id, "", 10.0)
				if not who.is_empty():
					text += " %s took one and wants to talk." % who["name"]
		"canvass":
			add_support(district_id, float(a["support"]))
			var n := _boost_interest_in(district_id, float(a["interest"]))
			if not campaign.is_empty() and campaign["district"] == district_id:
				add_pressure(float(a["pressure"]))
			text = "You knocked on doors in %s and spoke to %d people." % [d.get("name", ""), n]
		"fundraiser":
			last_fundraiser_day = Game.day_number()
			var total := 0.0
			for sid in support:
				total += support_of(sid)
			var raised := float(a["per_member"]) * (Game.members().size() + 1) + float(a["per_support_point"]) * total
			Game.money += raised
			Game.money_changed.emit()
			text = "Your fundraiser raised £%d." % roundi(raised)
		"allies":
			campaign["allies_used"] = true
			add_pressure(float(a["pressure"]))
			text = "Your allies joined the campaign."
	if a.has("hours"):
		Game.advance_minutes(float(a["hours"]) * 60.0)
	Game.save_game()
	return text


var pick_poster_point: Callable   # set by the map: a street spot in a district


func _passive_actions() -> void:
	if Game.has_unlock("night_crew") and Game.posters_in_stock() > 0 and pick_poster_point.is_valid():
		var put := 0
		for m in Game.assigned("postering"):
			var d: Dictionary = Game._district(m["district"])
			for k in int(act_cfg("night_crew")["posters_each"]):
				if not Game.place_one_poster(d, pick_poster_point):
					break
				put += 1
		if put > 0:
			add_report("Your night crew put up %d posters." % put, "good")


func new_day(day: int) -> void:
	Game.assign_specialists()
	_passive_actions()
	Social.new_day()
	_comrades_work()
	_walk_ins()
	_daily_support()
	_new_faces()
	_maybe_start_campaign(day)
	_campaign_day()
	_daily_commitment()
	_maybe_story(day)
	check_unlocks()
	if not report.is_empty():
		report_ready.emit()


func finale_ready() -> bool:
	return is_unlocked("new_city") and not finale_seen


# ================================================================ "new" badges

func mark_new(key: String, id: String) -> void:
	var list: Array = unseen.get(key, [])
	if not id in list:
		list.append(id)
	unseen[key] = list
	unseen_changed.emit()


func is_new(key: String, id: String) -> bool:
	return id in unseen.get(key, [])


func has_new(prefix: String) -> bool:
	for key in unseen:
		if String(key).begins_with(prefix) and not unseen[key].is_empty():
			return true
	return false


func mark_seen(key: String) -> void:
	if unseen.has(key):
		unseen.erase(key)
		unseen_changed.emit()
