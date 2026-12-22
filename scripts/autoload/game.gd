extends Node
## The state of the current run: clock, money, the player and every resident.
## Other scripts read and change the game only through this autoload.

signal time_changed
signal money_changed
signal members_changed
signal player_changed
signal posters_changed
signal perk_choice_ready
signal skill_learned(node_id: String)
signal notice(text: String)
signal recruited(resident_id: String, by: String)   # by: "" when you recruited them

const SAVE_PATH := "user://save_slot_1.json"
const STAT_NAMES := {"charisma": "Charisma", "speaking": "Speaking", "organisation": "Organisation"}

var game_minutes: float = 0.0
var money: float = 0.0
var player: Dictionary = {}
var resident_state: Dictionary = {}   # resident id -> state (interest, member, stats, ...)
var control_mode: String = "tap"      # "tap" or "joystick"
var speed_index: int = 0
var has_started: bool = false
var designs: Array = []               # {topic, quality, designer, stock}
var posters_up: Array = []            # {x, y, topic, quality, day, district}
var scheduled_groups: Array = []      # {book, minute}
var assignments: Dictionary = {}      # task id -> [resident ids]
var counters: Dictionary = {}         # reading_groups, posters_put
var goals_done: Array = []
var pending_perk_choices: int = 0
var player_district: String = ""      # district the player is standing in, kept up to date by the map
var sleeping: bool = false
var walking_home: bool = false        # set by the map while you head home for the night            # true while the night fast-forwards

var _pause_requests: int = 0
var _last_month_index: int = 0
var _last_autosave_hour: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	if Data.config.is_empty():
		Data.load_all()
	if not load_game():
		reset_state("")


# ================================================================ run setup

func reset_state(starting_perk: String) -> void:
	var cfg: Dictionary = Data.config
	game_minutes = 0.0
	money = float(cfg.get("start_money", 0))
	player = {
		"name": "You",
		"stats": {"charisma": 1, "speaking": 1, "organisation": 1},
		"books_read": [],
		"perk": starting_perk,
		"perks": [starting_perk] if starting_perk != "" else [],          # your collection
		"active_perks": [starting_perk] if starting_perk != "" and not Data.perks.get(starting_perk, {}).get("one_off", false) else [],   # the ones in use
		"ready_day": {},
		"skills": ["start"],
		"skill_points": 0,
		"perk_points": 0,
		"perk_draft": [],
		"rerolls": 0,
		"reading": {},
		"reading_cooldown_until": -1.0,
		"fee": int(cfg.get("player_fee", 50)),
	}
	Growth.reset()
	Social.reset()
	resident_state = {}
	for r in Data.residents:
		add_resident_state(r)
	designs = []
	posters_up = []
	scheduled_groups = []
	assignments = {}
	counters = {"reading_groups": 0, "posters_put": 0}
	goals_done = []
	pending_perk_choices = 0
	sleeping = false
	if starting_perk == "savings":
		money += 400
	if starting_perk == "activist_past":
		player["skill_points"] = 3
	_apply_one_off_perk(starting_perk)
	if starting_perk == "well_read":
		_finish_book(Data.books_by_id["manifesto"], false)
	if starting_perk == "old_comrade":
		var friend := Growth.spawn_contact("market", "", 0.0)
		if not friend.is_empty():
			resident_state[friend["id"]]["interest"] = 80.0
	_last_month_index = _month_index()
	_last_autosave_hour = 0
	_emit_all()


func add_resident_state(r: Dictionary) -> void:
	resident_state[r["id"]] = {"interest": float(r["interest"]), "member": false, "last_talk_day": -1,
		"cooldown_until": -1.0, "refused_until": -1.0, "stats": r["stats"].duplicate(),
		"books_read": [], "task_xp": {}, "commitment": 0.0, "joined_day": -1, "stories_seen": [],
		"resting_until_day": -1}


func start_new_run(starting_perk: String) -> void:
	has_started = true
	reset_state(starting_perk)
	save_game()


# ================================================================ clock

func _process(delta: float) -> void:
	if not has_started or is_clock_paused():
		return
	advance_minutes(delta * minutes_per_second() * current_speed())


func minutes_per_second() -> float:
	return 1440.0 / float(Data.config.get("day_seconds", 144))


func current_speed() -> float:
	if sleeping:
		return float(Data.config["night"]["fast_forward_speed"])
	var speeds: Array = Data.config.get("debug_speeds", [1])
	return float(speeds[clampi(speed_index, 0, speeds.size() - 1)])


func cycle_speed() -> void:
	var speeds: Array = Data.config.get("debug_speeds", [1])
	speed_index = (speed_index + 1) % speeds.size()
	time_changed.emit()


func pause_clock(on: bool) -> void:
	## Menus and conversations call this so the clock never runs while the player reads.
	_pause_requests = maxi(0, _pause_requests + (1 if on else -1))


func is_clock_paused() -> bool:
	return _pause_requests > 0


func advance_minutes(minutes: float) -> void:
	var day_before := day_number()
	game_minutes += minutes
	for d in range(day_before + 1, day_number() + 1):
		_new_day(d)
	_progress_reading(minutes)
	_run_due_reading_groups()
	var month_index := _month_index()
	while _last_month_index < month_index:
		_last_month_index += 1
		_collect_fees()
	var hour := int(game_minutes / 60.0)
	if hour - _last_autosave_hour >= int(Data.config.get("autosave_every_game_hours", 1)):
		_last_autosave_hour = hour
		save_game()
	time_changed.emit()


func now() -> Dictionary:
	return datetime_at(game_minutes)


func datetime_at(minutes: float) -> Dictionary:
	var start_unix := Time.get_unix_time_from_datetime_dict(Data.config.get("start_date", {}))
	return Time.get_datetime_dict_from_unix_time(int(start_unix + minutes * 60.0))


func hour_of_day() -> float:
	var t := now()
	return float(t.hour) + float(t.minute) / 60.0


func day_number() -> int:
	return int(game_minutes / 1440.0)


func clock_text() -> String:
	return time_text(game_minutes)


func time_text(minutes: float) -> String:
	var t := datetime_at(minutes)
	var days := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%s %d %s %02d:%02d" % [days[t.weekday], t.day, months[t.month - 1], t.hour, t.minute]


func minute_at(day: int, hour: float) -> float:
	## Game minutes for a given day number and hour. Days start at midnight
	## relative to the start date's midnight.
	var start: Dictionary = Data.config.get("start_date", {})
	var start_offset := float(start.get("hour", 0)) * 60.0 + float(start.get("minute", 0))
	return day * 1440.0 + hour * 60.0 - start_offset


func calendar_day() -> int:
	## Days since the first midnight, so a new day starts at 00:00.
	var start: Dictionary = Data.config.get("start_date", {})
	var start_offset := float(start.get("hour", 0)) * 60.0 + float(start.get("minute", 0))
	return int((game_minutes + start_offset) / 1440.0)


func _month_index() -> int:
	var t := now()
	return int(t.year) * 12 + int(t.month)


# ================================================================ effects (perks and skills)

func _effect_sources() -> Array:
	var out := []
	for id in player.get("active_perks", []):
		if Data.perks.has(id):
			out.append(Data.perks[id].get("effects", {}))
	for id in player.get("skills", []):
		if Data.skill_tree_by_id.has(id):
			out.append(Data.skill_tree_by_id[id].get("effects", {}))
	for u in Growth.purchased_unlocks():
		out.append(u.get("effects", {}))
	return out


func effect_sum(key: String) -> float:
	var total := 0.0
	for e in _effect_sources():
		total += float(e.get(key, 0.0))
	return total


func pct(key: String) -> float:
	## 1 + the sum of percentage effects with this key, never below zero.
	return maxf(0.0, 1.0 + effect_sum(key) / 100.0)


func has_unlock(action: String) -> bool:
	## Skills and perks can unlock new actions, e.g. effects {"unlock_speech": 1}.
	return effect_sum("unlock_" + action) > 0.0


func effect_product(key: String) -> float:
	var total := 1.0
	for e in _effect_sources():
		total *= float(e.get(key, 1.0))
	return total


# ================================================================ money and members

func members() -> Array:
	var out := []
	for r in Data.residents:
		if resident_state[r["id"]]["member"]:
			out.append(r)
	return out


func monthly_income() -> int:
	var total: int = int(player.get("fee", 0))
	var member_fees := 0
	for r in members():
		member_fees += int(r["fee"])
	total += roundi(member_fees * pct("fee_pct"))
	return total


func _collect_fees() -> void:
	var income := monthly_income()
	var donations := Growth.monthly_donations()
	var costs := Growth.monthly_costs()
	money += income + donations - costs
	var text := "New month: £%d in fees, £%d from supporters." % [income, donations]
	if costs > 0:
		text += " Rent: £%d." % costs
		if money < 0.0:
			text += " You couldn't pay the rent and lost the office."
			Growth.lose_office()
	money_changed.emit()
	notice.emit(text)
	Growth.add_report(text, "bad" if money < 0.0 else "")
	check_goals()


func is_member(resident_id: String) -> bool:
	return resident_state[resident_id]["member"]


func recruit(resident_id: String, by: String = "") -> void:
	## New comrades pay their first month up front; after that fees come each month.
	var r: Dictionary = Data.residents_by_id[resident_id]
	var st: Dictionary = resident_state[resident_id]
	st["member"] = true
	st["joined_day"] = day_number()
	var c: Dictionary = Data.growth["commitment"]
	st["commitment"] = float(c["start_if_recruited_by_comrade"] if by != "" else c["start"])
	money += float(r["fee"])
	player["skill_points"] = int(player["skill_points"]) + int(Data.config["skill_points"]["per_recruit"])
	Growth.mark_new("you", "skill")
	money_changed.emit()
	members_changed.emit()
	player_changed.emit()
	Growth.mark_new("party_comrades", resident_id)
	recruited.emit(resident_id, by)
	check_goals()
	Growth.check_unlocks()
	assign_specialists()
	save_game()


func leave_party(resident_id: String) -> void:
	var st: Dictionary = resident_state[resident_id]
	st["member"] = false
	st["interest"] = float(Data.growth["commitment"]["interest_after_leaving"])
	st["cooldown_until"] = game_minutes + 24.0 * 60.0 * 5.0
	for task_id in assignments:
		assignments[task_id].erase(resident_id)
	members_changed.emit()


# ================================================================ reading

func has_read(book_id: String) -> bool:
	return book_id in player["books_read"]


func can_read(book: Dictionary) -> bool:
	return reading_block_reason(book) == ""


func reading_block_reason(book: Dictionary) -> String:
	if has_read(book["id"]):
		return "Already read"
	for req in book.get("requires", []):
		if not has_read(req):
			return "First read: " + Data.books_by_id[req]["title"]
	if not player["reading"].is_empty():
		return "Finish your current book first"
	if is_reading_night(game_minutes):
		return "Too late to read: get some sleep"
	var wait := float(player.get("reading_cooldown_until", -1.0)) - game_minutes
	if wait > 0.0:
		return "Rest first: ready again at %s" % time_text(game_minutes + wait).substr(4)
	return ""


func start_reading(book: Dictionary) -> void:
	if can_read(book):
		player["reading"] = {"book": book["id"], "minutes": 0.0}
		player_changed.emit()
		save_game()


func reading_progress() -> float:
	## 0 to 1 for the book being read, or -1 when not reading.
	if player["reading"].is_empty():
		return -1.0
	var book: Dictionary = Data.books_by_id[player["reading"]["book"]]
	return clampf(float(player["reading"]["minutes"]) / (float(book["read_hours"]) * 60.0), 0.0, 1.0)


func current_book() -> Dictionary:
	if player["reading"].is_empty():
		return {}
	return Data.books_by_id[player["reading"]["book"]]


func read_book(book: Dictionary) -> void:
	## Reads a whole book at once by letting its hours pass. Used by tests.
	start_reading(book)
	if current_book().get("id", "") == book["id"]:
		advance_minutes(float(book["read_hours"]) * 60.0 / reading_speed() + 0.01)


func reading_speed() -> float:
	return effect_product("reading_speed") * pct("reading_pct")


func buttons_locked() -> bool:
	## From 21:50, on the way home and overnight, menus stay closed.
	var h := hour_of_day()
	var night: Dictionary = Data.config["night"]
	return sleeping or walking_home or h >= float(night["go_home_hour"]) - 10.0 / 60.0 or h < float(night["wake_hour"])


func is_reading_night(minute: float) -> bool:
	## You don't read between going home (22:00) and waking up (07:00).
	var night: Dictionary = Data.config["night"]
	var h := float(datetime_at(minute).hour) + float(datetime_at(minute).minute) / 60.0
	return h >= float(night["go_home_hour"]) or h < float(night["wake_hour"])


func awake_minutes_between(a: float, b: float) -> float:
	var total := 0.0
	var t := a
	while t < b:
		var step := minf(10.0, b - t)
		if not is_reading_night(t):
			total += step
		t += step
	return total


func _progress_reading(minutes: float) -> void:
	if player["reading"].is_empty():
		return
	var awake := awake_minutes_between(game_minutes - minutes, game_minutes)
	if awake <= 0.0:
		return
	player["reading"]["minutes"] = float(player["reading"]["minutes"]) + awake * reading_speed()
	if reading_progress() >= 1.0:
		var book := current_book()
		player["reading"] = {}
		_finish_book(book, true)
		player["reading_cooldown_until"] = game_minutes + float(Data.config["reading"]["cooldown_hours"]) * 60.0
		notice.emit("You finished %s." % book["title"])
		save_game()
	player_changed.emit()


func _finish_book(book: Dictionary, earns_point: bool) -> void:
	player["books_read"].append(book["id"])
	var gains: Dictionary = book.get("gains", {})
	for stat in gains:
		player["stats"][stat] = int(player["stats"].get(stat, 0)) + int(gains[stat])
	if earns_point:
		player["skill_points"] = int(player["skill_points"]) + int(Data.config["skill_points"]["per_book"])
	player_changed.emit()
	check_goals()


# ================================================================ schedules and reading groups

func is_free(resident: Dictionary, minutes: float) -> bool:
	## Whether a resident is free at a given time, from their layer's weekly pattern.
	var layer: Dictionary = Data.layers.get(resident["layer"], {})
	var hours: Dictionary = resident.get("free_hours", layer.get("free_hours", {}))
	var t := datetime_at(minutes)
	var kind := "weekend" if int(t.weekday) == 0 or int(t.weekday) == 6 else "weekday"
	var h := float(t.hour) + float(t.minute) / 60.0
	var in_hours := false
	for span in hours.get(kind, []):
		if h >= float(span[0]) and h < float(span[1]):
			in_hours = true
	if not in_hours:
		return false
	# Even in free hours people have other plans; fixed per person and time slot.
	var roll := float(abs(hash("%s|%d|%d" % [resident["id"], calendar_day_of(minutes), int(t.hour)])) % 1000) / 1000.0
	return roll < float(resident.get("availability", layer.get("availability", 1.0)))


func reading_group_slots() -> Array:
	## Upcoming times a reading group can be held: today's remaining slots and tomorrow's.
	var out := []
	for day_offset in [0, 1]:
		for hour in Data.config.get("reading_group_slots", [18]):
			var m := minute_at(calendar_day() + day_offset, float(hour))
			if m > game_minutes and not _group_on_day(int(m / 1440.0 + 0.0001), m):
				out.append(m)
	return out


func _group_on_day(_day: int, minute: float) -> bool:
	var day_of := calendar_day_of(minute)
	for g in scheduled_groups:
		if calendar_day_of(float(g["minute"])) == day_of:
			return true
	return false


func calendar_day_of(minute: float) -> int:
	var start: Dictionary = Data.config.get("start_date", {})
	var start_offset := float(start.get("hour", 0)) * 60.0 + float(start.get("minute", 0))
	return int((minute + start_offset) / 1440.0)


func reading_group_preview(book: Dictionary, minute: float) -> Array:
	## Who would come at that time and what they would gain: [{name, free, changes: [[stat, from, to]]}].
	var out := []
	for m in members():
		var st: Dictionary = resident_state[m["id"]]
		var entry := {"name": m["name"], "id": m["id"], "free": is_free(m, minute), "changes": []}
		if not book["id"] in st["books_read"]:
			for stat in book.get("gains", {}):
				var cur := int(st["stats"][stat])
				entry["changes"].append([stat, cur, cur + int(book["gains"][stat])])
		out.append(entry)
	return out


func members_who_havent_read(book_id: String) -> int:
	var n := 0
	for m in members():
		if not book_id in resident_state[m["id"]]["books_read"]:
			n += 1
	return n


func schedule_reading_group(book: Dictionary, minute: float) -> void:
	scheduled_groups.append({"book": book["id"], "minute": minute})
	save_game()


func _run_due_reading_groups() -> void:
	var still := []
	for g in scheduled_groups:
		if float(g["minute"]) <= game_minutes:
			_hold_group(Data.books_by_id[g["book"]], float(g["minute"]))
		else:
			still.append(g)
	scheduled_groups = still


func _hold_group(book: Dictionary, minute: float) -> void:
	var improved := []
	var came := 0
	for m in members():
		var st: Dictionary = resident_state[m["id"]]
		if not is_free(m, minute) or book["id"] in st["books_read"]:
			continue
		came += 1
		Growth.on_reading_group(m["id"])
		st["books_read"].append(book["id"])
		for stat in book.get("gains", {}):
			st["stats"][stat] = int(st["stats"].get(stat, 0)) + int(book["gains"][stat])
		improved.append(m["name"].split(" ")[0])
	counters["reading_groups"] = int(counters.get("reading_groups", 0)) + 1
	var text := "Reading group on %s: %d came." % [book["title"], came]
	if not improved.is_empty():
		text += " Improved: " + ", ".join(improved) + "."
	notice.emit(text)
	members_changed.emit()
	check_goals()


# ================================================================ tasks and favourites

func assigned(task_id: String) -> Array:
	var out := []
	for id in assignments.get(task_id, []):
		if resident_state.has(id) and is_member(id):
			out.append(Data.residents_by_id[id])
	return out


func toggle_assignment(task_id: String, resident_id: String) -> void:
	set_role(resident_id, "" if resident_id in assignments.get(task_id, []) else task_id)


func task_by_id(task_id: String) -> Dictionary:
	for t in Data.tasks:
		if t["id"] == task_id:
			return t
	return {}


func role_of(resident_id: String) -> String:
	## Each comrade has at most one role; "" means they help out wherever needed.
	for task_id in assignments:
		if resident_id in assignments[task_id]:
			return task_id
	return ""


func set_role(resident_id: String, task_id: String, manual: bool = true) -> void:
	for k in assignments:
		assignments[k].erase(resident_id)
	if task_id != "":
		var list: Array = assignments.get(task_id, [])
		list.append(resident_id)
		var task := task_by_id(task_id)
		while list.size() > int(task.get("max", 99)):
			list.pop_front()
		assignments[task_id] = list
	if manual and resident_state.has(resident_id):
		resident_state[resident_id]["manual_role"] = true
	members_changed.emit()
	save_game()


func role_has_room(task: Dictionary) -> bool:
	return assigned(task["id"]).size() < int(task.get("max", 99))


func is_specialist(member: Dictionary, task: Dictionary) -> bool:
	return member["skill"] == task.get("skill", "") or member["skill"] in task.get("also_skills", [])


func specialty_role(member: Dictionary) -> String:
	## The job matching someone's specialty, if it's open to them now.
	for t in Data.tasks:
		var task: Dictionary = t
		if is_specialist(member, task) and Growth.can_do_task(member, task) == "" and role_has_room(task):
			return task["id"]
	return ""


func assign_specialists() -> void:
	## Comrades with a specialty go straight to that job, unless you've moved them yourself.
	for m in members():
		if role_of(m["id"]) == "" and not resident_state[m["id"]].get("manual_role", false):
			var role := specialty_role(m)
			if role != "":
				set_role(m["id"], role, false)


func best_role_for(member: Dictionary) -> String:
	var role := specialty_role(member)
	if role != "":
		return role
	var st := member_stats(member["id"])
	var best := ""
	var best_score := -1.0
	for t in Data.tasks:
		var task: Dictionary = t
		if Growth.can_do_task(member, task) != "" or not role_has_room(task):
			continue
		var score := 0.0
		match task["id"]:
			"stall": score = int(st["charisma"]) * 1.2
			"recruiting": score = int(st["charisma"]) + int(st["speaking"])
			"paper_sales": score = int(st["speaking"]) * 1.3
			"postering": score = int(st["organisation"]) * 1.1
			"poster_design": score = (int(st["charisma"]) + int(st["speaking"])) * 0.5
			"social_media": score = int(st["charisma"]) * 1.1
		if score > best_score:
			best_score = score
			best = task["id"]
	return best


func auto_assign_all() -> int:
	var n := 0
	for m in members():
		if role_of(m["id"]) == "":
			var role := best_role_for(m)
			if role != "":
				set_role(m["id"], role, false)
				n += 1
	return n


func task_xp(resident_id: String, task_id: String) -> int:
	return int(resident_state[resident_id].get("task_xp", {}).get(task_id, 0))


func _add_task_xp(resident_id: String, task_id: String) -> void:
	var xp: Dictionary = resident_state[resident_id].get("task_xp", {})
	xp[task_id] = int(xp.get(task_id, 0)) + 1
	resident_state[resident_id]["task_xp"] = xp


# ================================================================ conversations

func can_talk_today(resident_id: String) -> bool:
	return talk_block_reason(resident_id) == ""


func talk_block_reason(resident_id: String) -> String:
	## Why a resident won't talk right now, as a key into refusal_lines.json; "" if they will.
	var st: Dictionary = resident_state[resident_id]
	if float(st.get("cooldown_until", -1.0)) > game_minutes:
		return "cooldown"
	if float(st.get("refused_until", -1.0)) > game_minutes:
		return "refused_recently"
	if st["last_talk_day"] == day_number():
		return "talked_today"
	return ""


func refusal_chance() -> float:
	var c: Dictionary = Data.config["refusal"]
	var chance := float(c["base"]) - float(c["per_charisma"]) * int(player["stats"]["charisma"]) + effect_sum("refusal_bonus")
	return clampf(chance, float(c["min"]), float(c["max"]))


func roll_refusal(resident_id: String) -> bool:
	## Some people just won't stop. More charisma, fewer refusals; districts that know
	## the party refuse less.
	var d: String = Data.residents_by_id[resident_id]["district"]
	var cut := Growth.support_of(d) / 100.0 * float(Data.growth["support"]["refusal_reduction_at_full_support"])
	if _rng.randf() < refusal_chance() * (1.0 - cut):
		resident_state[resident_id]["refused_until"] = game_minutes + float(Data.config["refusal"]["retry_after_hours"]) * 60.0
		return true
	return false


func start_cooldown(resident_id: String) -> void:
	## After turning down an invitation, a resident won't be asked again for a day.
	resident_state[resident_id]["cooldown_until"] = game_minutes + float(Data.config.get("failed_ask_cooldown_hours", 24)) * 60.0


func mark_talked(resident_id: String) -> void:
	resident_state[resident_id]["last_talk_day"] = day_number()


func question_count() -> int:
	var c: Dictionary = Data.config["conversation"]
	var charisma := int(player["stats"]["charisma"])
	var n := int(c["base_questions"]) + charisma / maxi(1, int(c["extra_question_every_charisma"])) + int(effect_sum("extra_questions"))
	return mini(n, int(c["max_questions"]))


func answer_impact() -> float:
	## How many percentage points a perfect answer moves someone.
	var c: Dictionary = Data.config["conversation"]
	var impact: float = float(c["base_impact"]) \
		+ float(c["impact_per_speaking"]) * int(player["stats"]["speaking"]) \
		+ float(c["impact_per_book"]) * player["books_read"].size() \
		+ effect_sum("impact_bonus")
	return minf(impact * pct("impact_pct"), float(c["max_impact"]))


func interest_after_answer(interest: float, quality: float) -> float:
	var c: Dictionary = Data.config["conversation"]
	var change := quality * answer_impact()
	if quality < 0.0:
		change *= float(c["bad_answer_multiplier"]) * pct("bad_answer_pct")
	return clampf(interest + change, float(c["min_interest"]), float(c["max_interest"]))


func pick_questions(resident: Dictionary) -> Array:
	## Questions on the resident's own topics come first, then general ones.
	var on_topic := []
	var general := []
	for q in Data.questions:
		var layers_ok: bool = q["layers"].is_empty() or resident["layer"] in q["layers"]
		if not layers_ok:
			continue
		var matches := false
		for t in q["topics"]:
			if t in resident["topics"]:
				matches = true
		if matches:
			on_topic.append(q)
		elif q["topics"].is_empty():
			general.append(q)
	_shuffle(on_topic)
	_shuffle(general)
	var picked := on_topic + general
	return picked.slice(0, question_count())


func answers_for(question: Dictionary) -> Array:
	## Answers needing a book only appear once the player has read it.
	var out := []
	for a in question["answers"]:
		var book: String = a.get("requires_book", "")
		if book == "" or has_read(book):
			out.append(a)
	_shuffle(out)
	return out


func join_chance(interest: float) -> float:
	## The chance, in percent, that someone says yes when asked to join.
	return clampf(interest + effect_sum("ask_bonus"), 0.0, 100.0)


func roll_recruit(interest: float) -> bool:
	return _rng.randf() * 100.0 < join_chance(interest)


func set_interest(resident_id: String, value: float) -> void:
	resident_state[resident_id]["interest"] = value


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


# ================================================================ posters

func poster_cfg() -> Dictionary:
	return Data.config["posters"]


func member_stats(resident_id: String) -> Dictionary:
	return resident_state[resident_id]["stats"]


func has_unlimited_storage() -> bool:
	return effect_sum("unlimited_storage") > 0.0


func storage_capacity() -> int:
	if has_unlimited_storage():
		return 1000000
	var total := int(Data.config.get("player_storage", 10))
	for m in members():
		total += int(m["storage"])
	return total + int(effect_sum("storage_bonus"))


func posters_in_stock() -> int:
	var n := 0
	for d in designs:
		n += int(d["stock"])
	return n


func designers() -> Array:
	## Any comrade can design. Favourites first, then those with the skill.
	var fav := assigned("poster_design")
	var out := fav.duplicate()
	for m in members():
		if m["skill"] == "poster_design" and not m in out:
			out.append(m)
	for m in members():
		if not m in out:
			out.append(m)
	return out


func ready_day(person_id: String, kind: String) -> int:
	## The day someone can design again ("design") or make a post again ("post").
	var table: Dictionary = player.get("ready_day", {}) if person_id == "you" else resident_state.get(person_id, {}).get("ready_day", {})
	return int(table.get(kind, -1))


func is_ready(person_id: String, kind: String) -> bool:
	return day_number() >= ready_day(person_id, kind)


func rest_text(person_id: String, kind: String) -> String:
	var days := ready_day(person_id, kind) - day_number()
	if days <= 0:
		return "ready"
	return "ready tomorrow" if days == 1 else "ready in %d days" % days


func start_rest(person_id: String, kind: String) -> void:
	## After a design or a post, a comrade needs 4-7 days before the next one.
	var r: Array = Data.growth["social"]["cooldown_days"]
	var days := maxi(1, roundi(_rng.randi_range(int(r[0]), int(r[1])) * pct("social_cooldown_pct")))
	var table: Dictionary
	if person_id == "you":
		table = player.get("ready_day", {})
		player["ready_day"] = table
	else:
		table = resident_state[person_id].get("ready_day", {})
		resident_state[person_id]["ready_day"] = table
	table[kind] = day_number() + days


func design_quality(designer: Dictionary) -> float:
	var st := member_stats(designer["id"])
	var q := 1.0 + (int(st["charisma"]) + int(st["speaking"])) / 2.0 * 0.6
	if designer["skill"] == "poster_design":
		q += 1.0
	q += 0.25 * mini(task_xp(designer["id"], "poster_design"), 8)
	q += effect_sum("poster_quality")
	return clampf(q, 1.0, 5.0)


func relevance(made_day: int) -> float:
	## Posters lose relevance as they age, so fresh designs matter.
	var cfg := poster_cfg()
	return clampf(1.0 - float(cfg.get("relevance_loss_per_day", 0.0)) * (day_number() - made_day), float(cfg.get("min_relevance", 1.0)), 1.0)


func effective_quality(design: Dictionary) -> float:
	return float(design["quality"]) * relevance(int(design.get("day", day_number())))


func poster_power(p: Dictionary) -> float:
	return float(p["quality"]) * relevance(int(p.get("made", p.get("day", day_number()))))


func current_design(topic_id: String) -> Dictionary:
	for d in designs:
		if d["topic"] == topic_id and d.get("current", true):
			return d
	return {}


func current_designs() -> Array:
	var out := []
	for d in designs:
		if d.get("current", true):
			out.append(d)
	return out


func design_poster(designer: Dictionary, topic_id: String) -> Dictionary:
	## One design per topic: a new design replaces the old one. Posters already
	## printed from the old design stay in stock until they're used.
	if not is_ready(designer["id"], "design"):
		return {}
	var design := {"topic": topic_id, "quality": design_quality(designer), "designer": designer["name"], "stock": 0,
		"day": day_number(), "current": true}
	var old := current_design(topic_id)
	if not old.is_empty():
		old["current"] = false
	designs.append(design)
	_tidy_designs()
	_add_task_xp(designer["id"], "poster_design")
	start_rest(designer["id"], "design")
	advance_minutes(float(poster_cfg()["design_hours"]) * 60.0)
	save_game()
	return design


func print_cost(count: int) -> float:
	return count * print_cost_each()


func print_cost_each() -> float:
	return float(poster_cfg()["print_cost_each"]) * effect_product("print_cost_multiplier") * pct("print_pct")


func can_print(count: int) -> String:
	## Empty string when printing is possible, otherwise the reason it isn't.
	if money < print_cost(count):
		return "Not enough money"
	if posters_in_stock() + count > storage_capacity():
		return "Not enough storage"
	return ""


func _tidy_designs() -> void:
	var kept := []
	for d in designs:
		if d.get("current", true) or int(d["stock"]) > 0:
			kept.append(d)
	designs = kept
	# Freshest, best posters go up first.
	designs.sort_custom(func(a, b): return effective_quality(a) > effective_quality(b))


func print_posters(design: Dictionary, count: int) -> void:
	if can_print(count) != "":
		return
	money -= print_cost(count)
	design["stock"] = int(design["stock"]) + count
	money_changed.emit()
	save_game()


func is_night() -> bool:
	var h := int(now().hour)
	var cfg := poster_cfg()
	return h >= int(cfg["night_starts_hour"]) or h < int(cfg["night_ends_hour"])


func crew() -> Array:
	## The postering crew: picked favourites, or everyone if none are picked.
	var picked := assigned("postering")
	return picked if not picked.is_empty() else members()


func crew_size() -> int:
	return crew().size() + 1


func crew_capacity() -> int:
	var per := int(poster_cfg()["posters_per_person"]) + int(effect_sum("posters_per_person_bonus"))
	var total := per
	for m in crew():
		total += per + mini(task_xp(m["id"], "postering") / 2, 5)
	return total


func tear_chance(district: Dictionary) -> float:
	## Chance per night that one poster in this district is torn down (after its first day).
	var cfg := poster_cfg()
	return clampf((float(cfg["tear_base"]) + float(cfg["tear_per_traffic"]) * float(district.get("traffic", 0.5)) \
		+ float(cfg["tear_per_antagonist"]) * float(district.get("antagonist_share", 0.05))) * effect_product("tear_multiplier") * pct("tear_pct"), 0.0, 1.0)


func police_chance_now(base_chance: float) -> float:
	return base_chance * effect_product("police_multiplier") * pct("police_pct")


func posters_in(district_id: String) -> int:
	var n := 0
	for p in posters_up:
		if p["district"] == district_id:
			n += 1
	return n


func poster_split(count: int) -> Array:
	## How many posters each of `count` districts gets: as equal as possible.
	var total := mini(posters_in_stock(), crew_capacity())
	var out := []
	for i in count:
		out.append(total / count + (1 if i < total % count else 0))
	return out


func postering_hours(district_count: int) -> float:
	return float(poster_cfg()["postering_hours"]) + float(poster_cfg().get("hours_per_extra_district", 0.5)) * maxi(0, district_count - 1)


func place_one_poster(district: Dictionary, pick_point: Callable) -> bool:
	## One poster from stock into a district (used by the night crew).
	for design in designs:
		if int(design["stock"]) > 0:
			design["stock"] = int(design["stock"]) - 1
			var at: Vector2 = pick_point.call(district)
			posters_up.append({"x": at.x, "y": at.y, "topic": design["topic"], "quality": design["quality"],
				"made": int(design.get("day", day_number())), "day": day_number(), "district": district.get("id", "")})
			counters["posters_put"] = int(counters.get("posters_put", 0)) + 1
			posters_changed.emit()
			return true
	return false


func go_postering(districts: Array, pick_point: Callable) -> Dictionary:
	## Spreads the crew's posters evenly over the chosen districts.
	## pick_point(district) gives a spot on a street there. Returns a report.
	var cfg := poster_cfg()
	var placed := 0
	var base_chance := float(cfg["police_chance_night"] if is_night() else cfg["police_chance_day"])
	var police_chance := police_chance_now(base_chance)
	var split := poster_split(districts.size())
	_tidy_designs()
	var queue := []
	for i in districts.size():
		for k in split[i]:
			queue.append(districts[i])
	for design in designs:
		while int(design["stock"]) > 0 and placed < queue.size():
			design["stock"] = int(design["stock"]) - 1
			var district: Dictionary = queue[placed]
			var at: Vector2 = pick_point.call(district)
			posters_up.append({"x": at.x, "y": at.y,
				"topic": design["topic"], "quality": design["quality"], "made": int(design.get("day", day_number())),
				"day": day_number(), "district": district.get("id", "")})
			placed += 1
	for m in crew():
		_add_task_xp(m["id"], "postering")
	var fined := placed > 0 and _rng.randf() < police_chance
	if fined:
		money -= float(cfg["police_fine"])
		money_changed.emit()
	counters["posters_put"] = int(counters.get("posters_put", 0)) + placed
	advance_minutes(postering_hours(districts.size()) * 60.0)
	posters_changed.emit()
	check_goals()
	save_game()
	return {"placed": placed, "fined": fined}


func _new_day(day: int) -> void:
	_posters_overnight(day)
	Growth.new_day(day)


func _posters_overnight(day: int) -> void:
	## Overnight: posters older than a day may be torn down; the rest win people over.
	if posters_up.is_empty():
		return
	var cfg := poster_cfg()
	var kept := []
	var torn := 0
	for p in posters_up:
		var chance := tear_chance(_district(p["district"]))
		if day - int(p["day"]) >= 1 and _rng.randf() < chance:
			torn += 1
		else:
			kept.append(p)
	posters_up = kept
	var boosts := {}
	for p in posters_up:
		var d: Dictionary = _district(p["district"])
		for r in Data.residents:
			if r["district"] != p["district"] or is_member(r["id"]):
				continue
			var mult := float(cfg["topic_match_multiplier"] if p["topic"] in r["topics"] else cfg["off_topic_multiplier"])
			boosts[r["id"]] = float(boosts.get(r["id"], 0.0)) + float(cfg["interest_per_poster"]) * pct("poster_interest_pct") * poster_power(p) * mult * float(d.get("traffic", 0.5))
	var max_interest := float(Data.config["conversation"]["max_interest"])
	for id in boosts:
		var st: Dictionary = resident_state[id]
		st["interest"] = minf(float(st["interest"]) + minf(boosts[id], float(cfg["max_daily_boost"])), max_interest)
	if torn > 0:
		Growth.add_report("%d of your posters were torn down. %d still up." % [torn, posters_up.size()], "bad")
	posters_changed.emit()


func _district(id: String) -> Dictionary:
	for d in Data.city_map.get("districts", []):
		if d["id"] == id:
			return d
	return {}


# ================================================================ goals, perks, skills

func goal_progress(goal: Dictionary) -> int:
	match goal["type"]:
		"members":
			return members().size()
		"books":
			return player["books_read"].size()
		"reading_groups":
			return int(counters.get("reading_groups", 0))
		"posters_put":
			return int(counters.get("posters_put", 0))
		"money":
			return int(money)
	return 0


func check_goals() -> void:
	for g in Data.goals:
		if g["id"] in goals_done or goal_progress(g) < int(g["target"]):
			continue
		goals_done.append(g["id"])
		Growth.mark_new("goals", g["id"])
		money += float(g.get("reward_money", 0))
		var text := "Goal reached: %s!" % g["name"]
		if float(g.get("reward_money", 0)) > 0:
			text += " +£%d" % int(g["reward_money"])
		notice.emit(text)
		money_changed.emit()
		if g.get("reward_perk", false):
			grant_perk_point("Goal reached: " + g["name"])


func grant_perk_point(reason: String) -> void:
	player["perk_points"] = int(player.get("perk_points", 0)) + 1
	pending_perk_choices = int(player["perk_points"])
	Growth.mark_new("you", "perk")
	notice.emit("%s: you earned a perk point." % reason)
	player_changed.emit()
	perk_choice_ready.emit()


func perk_draft() -> Array:
	## The perks on offer for the next perk point. It stays the same until you pick or reroll.
	if int(player.get("perk_points", 0)) <= 0:
		return []
	var ids: Array = player.get("perk_draft", [])
	var valid := []
	for id in ids:
		if Data.perks.has(id) and not id in player["perks"] and not perk_redundant(Data.perks[id]):
			valid.append(id)
	if valid.is_empty():
		valid = _roll_draft()
		player["perk_draft"] = valid
	var out := []
	for id in valid:
		out.append(Data.perks[id])
	return out


func _roll_draft() -> Array:
	var cfg: Dictionary = Data.growth["perks"]
	var weights: Dictionary = cfg["rarity_weights"]
	var pool := []
	for p in Data.perks.values():
		if p.get("kind", "") == "draft" and not p["id"] in player["perks"] and not perk_redundant(p):
			pool.append(p)
	var picked := []
	while picked.size() < int(cfg["draft_size"]) and not pool.is_empty():
		var total := 0.0
		for p in pool:
			total += float(weights.get(p.get("rarity", "common"), 1))
		var roll := _rng.randf() * total
		for p in pool:
			roll -= float(weights.get(p.get("rarity", "common"), 1))
			if roll <= 0.0:
				picked.append(p["id"])
				pool.erase(p)
				break
	return picked


func reroll_cost() -> int:
	return int(Data.growth["perks"]["reroll_cost"]) * int(pow(2, int(player.get("rerolls", 0))))


func reroll_draft() -> String:
	var cost := reroll_cost()
	if money < cost:
		return "Not enough money"
	money -= cost
	player["rerolls"] = int(player.get("rerolls", 0)) + 1
	player["perk_draft"] = _roll_draft()
	money_changed.emit()
	save_game()
	return ""


func starting_options() -> Array:
	## Three random starting perks for a new run.
	var pool := []
	for p in Data.perks.values():
		if p.get("kind", "") == "starting":
			pool.append(p)
	_shuffle(pool)
	return pool.slice(0, 3)


func take_perk(perk_id: String) -> void:
	if int(player.get("perk_points", 0)) <= 0:
		return
	player["perk_points"] = int(player["perk_points"]) - 1
	pending_perk_choices = int(player["perk_points"])
	player["perks"].append(perk_id)
	if active_perks().size() < perk_slots() and not Data.perks[perk_id].get("one_off", false):
		player["active_perks"].append(perk_id)
	player["perk_draft"] = []
	player["rerolls"] = 0
	_apply_one_off_perk(perk_id)
	player_changed.emit()
	save_game()


func _apply_one_off_perk(perk_id: String) -> void:
	var max_interest := float(Data.config["conversation"]["max_interest"])
	for pair in [["student_interest_bonus", "student"], ["service_interest_bonus", "service"]]:
		var bonus := effect_sum_of(perk_id, pair[0])
		if bonus == 0.0:
			continue
		for r in Data.residents:
			if r["layer"] == pair[1] and not is_member(r["id"]):
				var st: Dictionary = resident_state[r["id"]]
				st["interest"] = minf(float(st["interest"]) + bonus, max_interest)


func perk_redundant(perk: Dictionary) -> bool:
	## A perk whose only point is unlocking things you already have is left out of drafts.
	var unlocks := 0
	var had := 0
	for k in perk.get("effects", {}):
		if String(k).begins_with("unlock_"):
			unlocks += 1
			if has_unlock(String(k).substr(7)):
				had += 1
	return unlocks > 0 and had == unlocks


func perk_slots() -> int:
	## 3 to start; some skill-tree nodes add one each.
	var n := int(Data.growth["perks"].get("base_slots", 3))
	for id in player.get("skills", []):
		n += int(Data.skill_tree_by_id.get(id, {}).get("effects", {}).get("perk_slots", 0))
	return n


func active_perks() -> Array:
	return player.get("active_perks", [])


func is_perk_active(perk_id: String) -> bool:
	return perk_id in active_perks()


func set_perk_active(perk_id: String, on: bool) -> String:
	## Perks in your collection can be switched in and out of the active slots.
	if not perk_id in player.get("perks", []):
		return "You don't have that perk"
	if Data.perks.get(perk_id, {}).get("one_off", false):
		return "That perk did its job when you took it"
	var act: Array = player.get("active_perks", [])
	if on and not perk_id in act:
		if act.size() >= perk_slots():
			return "All %d perk slots are full. Put one away first." % perk_slots()
		act.append(perk_id)
	elif not on:
		act.erase(perk_id)
	player["active_perks"] = act
	player_changed.emit()
	save_game()
	return ""


func effect_sum_of(perk_id: String, key: String) -> float:
	return float(Data.perks.get(perk_id, {}).get("effects", {}).get(key, 0.0))


# ---------------------------------------------------------------- skill tree

func skill_cost(node: Dictionary) -> Dictionary:
	var rules: Dictionary = Data.skill_tree_rules
	var depth := int(Data.skill_depth.get(node["id"], 0))
	var money_list: Array = rules.get("money_by_depth", [0])
	return {"points": int(rules.get("points_by_kind", {}).get(node["kind"], 1)),
		"money": int(money_list[mini(depth, money_list.size() - 1)])}


func skill_reachable(node: Dictionary) -> bool:
	for other in Data.skill_links.get(node["id"], []):
		if other in player["skills"]:
			return true
	return false


func can_learn_skill(node: Dictionary) -> String:
	if node["id"] in player["skills"]:
		return "Learned"
	if not skill_reachable(node):
		return "Learn a skill next to it first"
	var cost := skill_cost(node)
	if int(player["skill_points"]) < int(cost["points"]):
		return "Needs %d skill point%s" % [cost["points"], "" if int(cost["points"]) == 1 else "s"]
	if money < float(cost["money"]):
		return "Needs £%d" % cost["money"]
	return ""


func learn_skill(node: Dictionary) -> void:
	if can_learn_skill(node) != "":
		return
	var cost := skill_cost(node)
	player["skill_points"] = int(player["skill_points"]) - int(cost["points"])
	money -= float(cost["money"])
	player["skills"].append(node["id"])
	assign_specialists()
	money_changed.emit()
	player_changed.emit()
	skill_learned.emit(node["id"])
	save_game()


# ================================================================ saving

func save_game() -> void:
	var data := {
		"version": 4,
		"has_started": has_started,
		"game_minutes": game_minutes,
		"money": money,
		"player": player,
		"resident_state": resident_state,
		"control_mode": control_mode,
		"speed_index": speed_index,
		"designs": designs,
		"posters_up": posters_up,
		"scheduled_groups": scheduled_groups,
		"assignments": assignments,
		"counters": counters,
		"goals_done": goals_done,
		"pending_perk_choices": pending_perk_choices,
		"growth": Growth.to_save(),
		"social": Social.to_save(),
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "\t"))


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not parsed is Dictionary:
		return false
	reset_state("")
	has_started = parsed.get("has_started", false)
	game_minutes = float(parsed.get("game_minutes", 0.0))
	money = float(parsed.get("money", money))
	player.merge(parsed.get("player", {}), true)
	player["fee"] = int(Data.config.get("player_fee", 50))
	var known := ["start"]
	for id in player.get("skills", []):
		if Data.skill_tree_by_id.has(id) and not id in known:
			known.append(id)
	player["skills"] = known
	var perks := []
	for id in player.get("perks", []):
		if Data.perks.has(id):
			perks.append(id)
	player["perks"] = perks
	if not parsed.get("player", {}).has("active_perks"):
		player["active_perks"] = perks.filter(func(id): return not Data.perks[id].get("one_off", false)).slice(0, perk_slots())
	var act := []
	for id in player.get("active_perks", []):
		if id in perks and not id in act:
			act.append(id)
	player["active_perks"] = act.slice(0, maxi(perk_slots(), 1))
	if not player.has("ready_day"):
		player["ready_day"] = {}
	control_mode = parsed.get("control_mode", "tap")
	speed_index = int(parsed.get("speed_index", 0))
	designs = parsed.get("designs", [])
	for d in designs:
		if not d.has("day"):
			d["day"] = day_number()
	posters_up = parsed.get("posters_up", [])
	scheduled_groups = parsed.get("scheduled_groups", [])
	assignments = parsed.get("assignments", {})
	counters.merge(parsed.get("counters", {}), true)
	goals_done = parsed.get("goals_done", [])
	pending_perk_choices = int(player.get("perk_points", 0))
	Growth.from_save(parsed.get("growth", {}))
	Social.from_save(parsed.get("social", {}))
	var saved: Dictionary = parsed.get("resident_state", {})
	for id in saved:
		if resident_state.has(id):
			resident_state[id].merge(saved[id], true)
	_last_month_index = _month_index()
	_last_autosave_hour = int(game_minutes / 60.0)
	_emit_all()
	return true


func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if has_started:
			save_game()


func _emit_all() -> void:
	time_changed.emit()
	money_changed.emit()
	members_changed.emit()
	player_changed.emit()
	posters_changed.emit()
