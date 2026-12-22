extends Node
## The party's social media: followers, posts and messages.
## Posts are made by you or a comrade (who then rests for 4-7 days). Views bring
## followers; followers bring a little support each day and send messages, which
## you answer with the same questions as on the street.

signal changed

var followers: int = 0
var total_views: int = 0
var posts: Array = []      # {type, topic, by, day, views, new_followers, quality}
var messages: Array = []   # {resident_id, text, day}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func cfg() -> Dictionary:
	return Data.growth["social"]


func is_unlocked() -> bool:
	return Game.has_unlock("social_media")


func reset() -> void:
	followers = 0
	total_views = 0
	posts = []
	messages = []


func to_save() -> Dictionary:
	return {"followers": followers, "total_views": total_views, "posts": posts, "messages": messages}


func from_save(d: Dictionary) -> void:
	reset()
	followers = int(d.get("followers", 0))
	total_views = int(d.get("total_views", 0))
	posts = d.get("posts", [])
	messages = []
	for m in d.get("messages", []):
		if Data.residents_by_id.has(m.get("resident_id", "")):
			messages.append(m)


# ---------------------------------------------------------------- posting

func creators() -> Array:
	## You first, then the social media team, then specialists, then everyone else.
	var out: Array = [{"id": "you", "name": "You", "skill": ""}]
	var team := Game.assigned("social_media")
	for m in team:
		out.append(m)
	for m in Game.members():
		if m["skill"] == "social_media" and not m in out:
			out.append(m)
	for m in Game.members():
		if not m in out:
			out.append(m)
	return out


func quality_of(person: Dictionary) -> float:
	## 1 to 5, like poster designs: stats, the social media skill and practice.
	var st: Dictionary = Game.player["stats"] if person["id"] == "you" else Game.member_stats(person["id"])
	var q := 1.0 + (int(st["charisma"]) + int(st["speaking"])) / 2.0 * 0.6
	if person.get("skill", "") == "social_media":
		q += 1.0
	if person["id"] != "you":
		q += 0.25 * mini(Game.task_xp(person["id"], "social_media"), 8)
	return clampf(q, 1.0, 5.0)


func expected_views(type_id: String, person: Dictionary) -> int:
	var t: Dictionary = cfg()["types"][type_id]
	var luck: Array = t["luck"]
	var mid := (float(luck[0]) + float(luck[1])) / 2.0
	return roundi(_raw_views(t, quality_of(person)) * mid)


func _raw_views(t: Dictionary, quality: float) -> float:
	return (float(t["base_views"]) + followers * float(t["reach"])) * (quality / 3.0) * Game.pct("social_reach_pct")


func block_reason(person: Dictionary) -> String:
	if not is_unlocked():
		return "Learn Social media in the skill tree first"
	if Game.buttons_locked():
		return "It's late. Post tomorrow."
	if not Game.is_ready(person["id"], "post"):
		return "%s: %s" % [person["name"].split(" ")[0], Game.rest_text(person["id"], "post")]
	return ""


func make_post(type_id: String, topic_id: String, person: Dictionary) -> Dictionary:
	## Posts right away. Returns the post with its views and new followers.
	if block_reason(person) != "":
		return {}
	var t: Dictionary = cfg()["types"][type_id]
	var quality := quality_of(person)
	var luck: Array = t["luck"]
	var views := roundi(_raw_views(t, quality) * _rng.randf_range(float(luck[0]), float(luck[1])))
	var gained := roundi(views * float(t["follow_rate"]) * _rng.randf_range(0.7, 1.3))
	followers += gained
	total_views += views
	var post := {"type": type_id, "topic": topic_id, "by": person["name"], "day": Game.day_number(),
		"views": views, "new_followers": gained, "quality": quality}
	posts.push_front(post)
	if posts.size() > 30:
		posts.resize(30)
	# Views turn into a little support (more where students live) and warm up
	# people who care about the topic.
	var sup := views / 100.0 * float(cfg()["support_per_100_views"])
	for d in Data.city_map.get("districts", []):
		var share := 0.5 + float(d.get("layer_weights", {}).get("student", 0.5))
		Growth.add_support(d["id"], sup * share)
	var lift := float(t["interest"]) * clampf(views / 300.0, 0.2, 2.0)
	var max_interest := float(Data.config["conversation"]["max_interest"])
	for r in Data.residents:
		if topic_id in r["topics"] and not Game.is_member(r["id"]):
			var st: Dictionary = Game.resident_state[r["id"]]
			st["interest"] = minf(float(st["interest"]) + lift, max_interest)
	if person["id"] != "you":
		Game._add_task_xp(person["id"], "social_media")
		Growth._change_commitment(person["id"], 2.0)
	Game.start_rest(person["id"], "post")
	Game.advance_minutes(float(t["minutes"]))
	changed.emit()
	Game.save_game()
	return post


func views_this_week() -> int:
	var n := 0
	for p in posts:
		if Game.day_number() - int(p["day"]) < 7:
			n += int(p["views"])
	return n


# ---------------------------------------------------------------- messages

func new_day() -> void:
	if not is_unlocked():
		return
	var c := cfg()
	# Followers keep the party in people's feeds: a little support everywhere.
	if followers > 0:
		for d in Data.city_map.get("districts", []):
			Growth.add_support(d["id"], followers / 100.0 * float(c["daily_support_per_100_followers"]))
	# Old messages go unanswered and drop off.
	var kept := []
	for m in messages:
		if Game.day_number() - int(m["day"]) < int(c["message_days"]) and not Game.is_member(m["resident_id"]):
			kept.append(m)
	messages = kept
	var chance := minf(followers * float(c["message_chance_per_follower"]), float(c["max_message_chance"]))
	var tries := 1 + followers / 400
	for i in tries:
		if _rng.randf() < chance:
			_new_message()
	changed.emit()


func _new_message() -> void:
	var c := cfg()
	var ds: Array = Data.city_map.get("districts", [])
	var d: Dictionary = ds[_rng.randi() % ds.size()]
	var who := Growth.spawn_contact(d["id"], "", float(c["message_extra_interest"]))
	if who.is_empty():
		# The city is full: someone already on the map gets in touch instead.
		var pool := []
		for r in Data.residents:
			if not Game.is_member(r["id"]) and not _has_message(r["id"]):
				pool.append(r)
		if pool.is_empty():
			return
		who = pool[_rng.randi() % pool.size()]
	if _has_message(who["id"]):
		return
	var openers: Array = c.get("openers", ["Hi! Saw your post. What's the party about?"])
	var topic: String = Data.name_of(Data.topics, who["topics"][0]).to_lower() if not who["topics"].is_empty() else "politics"
	messages.append({"resident_id": who["id"], "text": String(openers[_rng.randi() % openers.size()]).replace("{topic}", topic), "day": Game.day_number()})
	Growth.mark_new("social", who["id"])
	Growth.add_report("%s sent the party a message on social media." % who["name"], "good")


func _has_message(resident_id: String) -> bool:
	for m in messages:
		if m["resident_id"] == resident_id:
			return true
	return false


func remove_message(resident_id: String) -> void:
	for m in messages.duplicate():
		if m["resident_id"] == resident_id:
			messages.erase(m)
	changed.emit()
