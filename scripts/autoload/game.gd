extends Node
## The state of the current run: clock, money, the player and every resident.
## Other scripts read and change the game only through this autoload.

signal time_changed
signal money_changed
signal members_changed
signal player_changed
signal notice(text: String)
signal posters_changed

const SAVE_PATH := "user://save_slot_1.json"
const STAT_NAMES := {"charisma": "Charisma", "speaking": "Speaking", "organisation": "Organisation"}

var game_minutes: float = 0.0
var money: float = 0.0
var player: Dictionary = {}
var resident_state: Dictionary = {}   # resident id -> {interest, member, last_talk_day}
var control_mode: String = "tap"      # "tap" or "joystick"
var speed_index: int = 0
var has_started: bool = false
var designs: Array = []        # {topic, quality, designer, stock}
var posters_up: Array = []     # {x, y, design, day, district}
var last_reading_group_day: int = -1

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


# ---------------------------------------------------------------- run setup

func reset_state(starting_perk: String) -> void:
	var cfg: Dictionary = Data.config
	game_minutes = 0.0
	money = float(cfg.get("start_money", 0))
	player = {
		"name": "You",
		"stats": {"charisma": 1, "speaking": 1, "organisation": 1},
		"books_read": [],
		"perk": starting_perk,
		"fee": int(cfg.get("player_fee", 5)),
	}
	if starting_perk == "savings":
		money += 60
	if starting_perk == "well_read":
		_finish_book(Data.books_by_id["manifesto"])
	resident_state = {}
	for r in Data.residents:
		resident_state[r["id"]] = {"interest": float(r["interest"]), "member": false, "last_talk_day": -1,
			"cooldown_until": -1.0, "refused_until": -1.0, "stats": r["stats"].duplicate(), "books_read": []}
	designs = []
	posters_up = []
	last_reading_group_day = -1
	_last_month_index = _month_index()
	_last_autosave_hour = 0
	_emit_all()


func start_new_run(starting_perk: String) -> void:
	has_started = true
	reset_state(starting_perk)
	save_game()


# ---------------------------------------------------------------- clock

func _process(delta: float) -> void:
	if not has_started or is_clock_paused():
		return
	advance_minutes(delta * minutes_per_second() * current_speed())


func minutes_per_second() -> float:
	return 1440.0 / float(Data.config.get("day_seconds", 144))


func current_speed() -> float:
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
	var start_unix := Time.get_unix_time_from_datetime_dict(Data.config.get("start_date", {}))
	return Time.get_datetime_dict_from_unix_time(int(start_unix + game_minutes * 60.0))


func day_number() -> int:
	return int(game_minutes / 1440.0)


func clock_text() -> String:
	var t := now()
	var days := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%s %d %s %02d:%02d" % [days[t.weekday], t.day, months[t.month - 1], t.hour, t.minute]


func _month_index() -> int:
	var t := now()
	return int(t.year) * 12 + int(t.month)


# ---------------------------------------------------------------- money and members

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
	money += income
	money_changed.emit()
	notice.emit("New month: members paid £%d in fees." % income)


func is_member(resident_id: String) -> bool:
	return resident_state[resident_id]["member"]


func recruit(resident_id: String) -> void:
	resident_state[resident_id]["member"] = true
	members_changed.emit()
	save_game()


# ---------------------------------------------------------------- reading

func has_read(book_id: String) -> bool:
	return book_id in player["books_read"]


func can_read(book: Dictionary) -> bool:
	if has_read(book["id"]):
		return false
	for req in book.get("requires", []):
		if not has_read(req):
			return false
	return true


func read_book(book: Dictionary) -> void:
	## Reading takes in-game hours, then the book's stat gains apply.
	if not can_read(book):
		return
	advance_minutes(float(book.get("read_hours", 1)) * 60.0)
	_finish_book(book)
	save_game()


func _finish_book(book: Dictionary) -> void:
	player["books_read"].append(book["id"])
	var gains: Dictionary = book.get("gains", {})
	for stat in gains:
		player["stats"][stat] = int(player["stats"].get(stat, 0)) + int(gains[stat])
	player_changed.emit()


# ---------------------------------------------------------------- conversations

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
	var chance := float(c["base"]) - float(c["per_charisma"]) * int(player["stats"]["charisma"])
	return clampf(chance, float(c["min"]), float(c["max"]))


func roll_refusal(resident_id: String) -> bool:
	## Some people just won't stop. More charisma, fewer refusals.
	if _rng.randf() < refusal_chance():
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
	var n := int(c["base_questions"]) + charisma / maxi(1, int(c["extra_question_every_charisma"]))
	return mini(n, int(c["max_questions"]))


func answer_impact() -> float:
	## How many percentage points a perfect answer moves someone.
	var c: Dictionary = Data.config["conversation"]
	var impact: float = float(c["base_impact"]) \
		+ float(c["impact_per_speaking"]) * int(player["stats"]["speaking"]) \
		+ float(c["impact_per_book"]) * player["books_read"].size()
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


# ---------------------------------------------------------------- saving

func save_game() -> void:
	var data := {
		"version": 2,
		"designs": designs,
		"posters_up": posters_up,
		"last_reading_group_day": last_reading_group_day,
		"has_started": has_started,
		"game_minutes": game_minutes,
		"money": money,
		"player": player,
		"resident_state": resident_state,
		"control_mode": control_mode,
		"speed_index": speed_index,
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
	player = parsed.get("player", player)
	control_mode = parsed.get("control_mode", "tap")
	speed_index = int(parsed.get("speed_index", 0))
	designs = parsed.get("designs", [])
	posters_up = parsed.get("posters_up", [])
	last_reading_group_day = int(parsed.get("last_reading_group_day", -1))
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


# ---------------------------------------------------------------- reading groups

func member_stats(resident_id: String) -> Dictionary:
	return resident_state[resident_id]["stats"]


func can_run_reading_group() -> bool:
	return not members().is_empty() and last_reading_group_day != day_number()


func run_reading_group(book: Dictionary) -> Array:
	## Every member who hasn't studied this book gains its stats. Returns their names.
	var learned := []
	if not can_run_reading_group() or not has_read(book["id"]):
		return learned
	last_reading_group_day = day_number()
	advance_minutes(float(Data.config.get("reading_group_hours", 2)) * 60.0)
	for m in members():
		var st: Dictionary = resident_state[m["id"]]
		if book["id"] in st["books_read"]:
			continue
		st["books_read"].append(book["id"])
		var gains: Dictionary = book.get("gains", {})
		for stat in gains:
			st["stats"][stat] = int(st["stats"].get(stat, 0)) + int(gains[stat])
		learned.append(m["name"])
	members_changed.emit()
	save_game()
	return learned


# ---------------------------------------------------------------- posters

func poster_cfg() -> Dictionary:
	return Data.config["posters"]


func storage_capacity() -> int:
	var total := int(Data.config.get("player_storage", 10))
	for m in members():
		total += int(m["storage"])
	return total


func posters_in_stock() -> int:
	var n := 0
	for d in designs:
		n += int(d["stock"])
	return n


func designers() -> Array:
	var out := []
	for m in members():
		if m["skill"] == "poster_design":
			out.append(m)
	return out


func design_poster(designer: Dictionary, topic_id: String) -> Dictionary:
	## Quality 1 to 5 comes from the designer's charisma and speaking.
	var st := member_stats(designer["id"])
	var quality := clampf(1.0 + (int(st["charisma"]) + int(st["speaking"])) / 2.0, 1.0, 5.0)
	var design := {"topic": topic_id, "quality": quality, "designer": designer["name"], "stock": 0}
	designs.append(design)
	advance_minutes(float(poster_cfg()["design_hours"]) * 60.0)
	save_game()
	return design


func print_cost(count: int) -> float:
	return count * float(poster_cfg()["print_cost_each"])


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


func crew_size() -> int:
	return members().size() + 1


func go_postering(centre: Vector2, district: Dictionary) -> Dictionary:
	## Puts up as many posters as the crew can carry around centre. Returns a report.
	var cfg := poster_cfg()
	var capacity := crew_size() * int(cfg["posters_per_person"])
	var placed := 0
	var radius := float(cfg["area_radius"])
	var police_chance := float(cfg["police_chance_night"] if is_night() else cfg["police_chance_day"])
	for design in designs:
		while int(design["stock"]) > 0 and placed < capacity:
			design["stock"] = int(design["stock"]) - 1
			var offset := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * radius
			posters_up.append({"x": centre.x + offset.x, "y": centre.y + offset.y,
				"topic": design["topic"], "quality": design["quality"],
				"day": day_number(), "district": district.get("id", "")})
			placed += 1
	var fined := placed > 0 and _rng.randf() < police_chance
	if fined:
		money -= float(cfg["police_fine"])
		money_changed.emit()
	advance_minutes(float(cfg["postering_hours"]) * 60.0)
	posters_changed.emit()
	save_game()
	return {"placed": placed, "fined": fined}


func _new_day(day: int) -> void:
	## Overnight: posters older than a day may be torn down; the rest win people over.
	if posters_up.is_empty():
		return
	var cfg := poster_cfg()
	var kept := []
	var torn := 0
	for p in posters_up:
		var d: Dictionary = _district(p["district"])
		var chance := float(cfg["tear_base"]) + float(cfg["tear_per_traffic"]) * float(d.get("traffic", 0.5)) \
			+ float(cfg["tear_per_antagonist"]) * float(d.get("antagonist_share", 0.05))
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
		notice.emit("Overnight, %d of your posters were torn down. %d still up." % [torn, posters_up.size()])
	posters_changed.emit()


func _district(id: String) -> Dictionary:
	for d in Data.city_map.get("districts", []):
		if d["id"] == id:
			return d
	return {}


func _emit_all() -> void:
	time_changed.emit()
	money_changed.emit()
	members_changed.emit()
	player_changed.emit()
	posters_changed.emit()
