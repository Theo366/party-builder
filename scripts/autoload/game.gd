extends Node
## The state of the current run: clock, money, the player and every resident.
## Other scripts read and change the game only through this autoload.

signal time_changed
signal money_changed
signal members_changed
signal player_changed
signal posters_changed
signal perk_choice_ready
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
var sleeping: bool = false            # true while the night fast-forwards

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
		"perks": [starting_perk] if starting_perk != "" else [],
		"skills": [],
		"skill_points": 0,
		"reading": {},
		"reading_cooldown_until": -1.0,
		"fee": int(cfg.get("player_fee", 50)),
	}
	Growth.reset()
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
	if starting_perk == "well_read":
		_finish_book(Data.books_by_id["manifesto"], false)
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
	for id in player.get("perks", []):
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
	for r in members():
		total += int(r["fee"])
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
	money_changed.emit()
	members_changed.emit()
	player_changed.emit()
	Growth.mark_new("party_comrades", resident_id)
	recruited.emit(resident_id, by)
	check_goals()
	Growth.check_unlocks()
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
		advance_minutes(float(book["read_hours"]) * 60.0 / effect_product("reading_speed") + 0.01)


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
	player["reading"]["minutes"] = float(player["reading"]["minutes"]) + awake * effect_product("reading_speed")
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
	var task: Dictionary = {}
	for t in Data.tasks:
		if t["id"] == task_id:
			task = t
	var list: Array = assignments.get(task_id, [])
	if resident_id in list:
		list.erase(resident_id)
	else:
		list.append(resident_id)
		while list.size() > int(task.get("max", 99)):
			list.pop_front()
	assignments[task_id] = list
	save_game()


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
	return minf(impact, float(c["max_impact"]))


func interest_after_answer(interest: float, quality: float) -> float:
	var c: Dictionary = Data.config["conversation"]
	var change := quality * answer_impact()
	if quality < 0.0:
		change *= float(c["bad_answer_multiplier"])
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


func roll_recruit(interest: float) -> bool:
	return _rng.randf() * 100.0 < interest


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


func design_quality(designer: Dictionary) -> float:
	var st := member_stats(designer["id"])
	var q := 1.0 + (int(st["charisma"]) + int(st["speaking"])) / 2.0 * 0.6
	if designer["skill"] == "poster_design":
		q += 1.0
	q += 0.25 * mini(task_xp(designer["id"], "poster_design"), 8)
	return clampf(q, 1.0, 5.0)


func design_poster(designer: Dictionary, topic_id: String) -> Dictionary:
	var design := {"topic": topic_id, "quality": design_quality(designer), "designer": designer["name"], "stock": 0}
	designs.append(design)
	_add_task_xp(designer["id"], "poster_design")
	advance_minutes(float(poster_cfg()["design_hours"]) * 60.0)
	save_game()
	return design


func print_cost(count: int) -> float:
	return count * float(poster_cfg()["print_cost_each"]) * effect_product("print_cost_multiplier")


func can_print(count: int) -> String:
	## Empty string when printing is possible, otherwise the reason it isn't.
	if money < print_cost(count):
		return "Not enough money"
	if posters_in_stock() + count > storage_capacity():
		return "Not enough storage"
	return ""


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
		+ float(cfg["tear_per_antagonist"]) * float(district.get("antagonist_share", 0.05))) * effect_product("tear_multiplier"), 0.0, 1.0)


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


func go_postering(districts: Array, pick_point: Callable) -> Dictionary:
	## Spreads the crew's posters evenly over the chosen districts.
	## pick_point(district) gives a spot on a street there. Returns a report.
	var cfg := poster_cfg()
	var placed := 0
	var base_chance := float(cfg["police_chance_night"] if is_night() else cfg["police_chance_day"])
	var police_chance := base_chance * effect_product("police_multiplier")
	var split := poster_split(districts.size())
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
				"topic": design["topic"], "quality": design["quality"],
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
			boosts[r["id"]] = float(boosts.get(r["id"], 0.0)) + float(cfg["interest_per_poster"]) * float(p["quality"]) * mult * float(d.get("traffic", 0.5))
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
		if g.get("reward_perk", false):
			pending_perk_choices += 1
			text += " Pick a new perk."
		notice.emit(text)
		money_changed.emit()
		if g.get("reward_perk", false):
			perk_choice_ready.emit()


func perk_options() -> Array:
	## Three perks the player doesn't have yet, picked at random.
	var pool := []
	for p in Data.perks.values():
		if p.get("kind", "") == "milestone" and not p["id"] in player["perks"]:
			pool.append(p)
	_shuffle(pool)
	return pool.slice(0, 3)


func take_perk(perk_id: String) -> void:
	if pending_perk_choices <= 0:
		return
	pending_perk_choices -= 1
	player["perks"].append(perk_id)
	var bonus := effect_sum_of(perk_id, "student_interest_bonus")
	if bonus != 0.0:
		var max_interest := float(Data.config["conversation"]["max_interest"])
		for r in Data.residents:
			if r["layer"] == "student" and not is_member(r["id"]):
				var st: Dictionary = resident_state[r["id"]]
				st["interest"] = minf(float(st["interest"]) + bonus, max_interest)
	player_changed.emit()
	save_game()


func effect_sum_of(perk_id: String, key: String) -> float:
	return float(Data.perks.get(perk_id, {}).get("effects", {}).get(key, 0.0))


func can_learn_skill(skill: Dictionary) -> String:
	if skill["id"] in player["skills"]:
		return "Learned"
	for req in skill.get("requires", []):
		if not req in player["skills"]:
			return "Needs " + Data.skill_tree_by_id[req]["name"]
	if int(player["skill_points"]) <= 0:
		return "No skill points"
	return ""


func learn_skill(skill: Dictionary) -> void:
	if can_learn_skill(skill) != "":
		return
	player["skill_points"] = int(player["skill_points"]) - 1
	player["skills"].append(skill["id"])
	player_changed.emit()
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
	control_mode = parsed.get("control_mode", "tap")
	speed_index = int(parsed.get("speed_index", 0))
	designs = parsed.get("designs", [])
	posters_up = parsed.get("posters_up", [])
	scheduled_groups = parsed.get("scheduled_groups", [])
	assignments = parsed.get("assignments", {})
	counters.merge(parsed.get("counters", {}), true)
	goals_done = parsed.get("goals_done", [])
	pending_perk_choices = int(parsed.get("pending_perk_choices", 0))
	Growth.from_save(parsed.get("growth", {}))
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
