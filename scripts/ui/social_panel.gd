extends "res://scripts/ui/panel_base.gd"
## The party's social media, on your phone: a profile with followers and views,
## new posts (story, picture or video, made by you or a comrade), and messages
## from people who found you online.

const StatIcon = preload("res://scripts/ui/stat_icon.gd")

signal chat_requested(resident_id: String, text: String)

var _tab := "profile"
var _type := ""
var _topic := ""


func open_phone() -> void:
	set_title("Party socials")
	_type = ""
	_topic = ""
	_render()
	open_panel()


func _render() -> void:
	UiKit.clear(content)
	if not Social.is_unlocked():
		content.add_child(UiKit.label("The party has no social media yet.", 28))
		content.add_child(UiKit.label("Learn \"Social media\" in the skill tree (Propagandist, the second skill on the right). Then you and your comrades can post stories, pictures and videos, and people will message you.", 22, UiKit.QUIET))
		return
	var chats := "Messages (%d)" % Social.messages.size() if not Social.messages.is_empty() else "Messages"
	content.add_child(UiKit.tabs([["profile", "Profile"], ["post", "New post"], ["chats", chats]], _tab, _switch))
	match _tab:
		"profile":
			_profile()
		"post":
			_new_post()
		"chats":
			_chats()
			Growth.mark_seen("social")


func _switch(tab: String) -> void:
	_tab = tab
	_type = ""
	_topic = ""
	_render()


func _stat_card(icon: String, value: String, what: String) -> Control:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.add_child(StatIcon.make(icon, 34))
	var v := UiKit.label(value, 34)
	v.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(v)
	col.add_child(row)
	var l := UiKit.label(what, 18, UiKit.QUIET)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	return col


func _profile() -> void:
	var card := UiKit.card_column(content)
	card.add_child(UiKit.label("@cambridge_reds", 28, UiKit.RED.lightened(0.3)))
	var row := HBoxContainer.new()
	row.add_child(_stat_card("heart", _short(Social.followers), "followers"))
	row.add_child(_stat_card("eye", _short(Social.views_this_week()), "views this week"))
	row.add_child(_stat_card("phone", str(Social.posts.size()), "posts"))
	card.add_child(row)
	content.add_child(UiKit.label("Followers spread support a little every day and some will message you. Posts warm up people who care about the topic.", 20, UiKit.QUIET))
	content.add_child(UiKit.button("Make a new post", _switch.bind("post")))
	if Social.posts.is_empty():
		content.add_child(UiKit.label("No posts yet.", 22, UiKit.QUIET))
	for p in Social.posts:
		var col := UiKit.card_column(content)
		var t: Dictionary = Social.cfg()["types"][p["type"]]
		var ago := int(Game.day_number() - int(p["day"]))
		col.add_child(UiKit.label("%s on %s" % [t["name"], Data.name_of(Data.topics, p["topic"])], 24))
		col.add_child(UiKit.label("by %s · %s · quality %.1f" % [p["by"], "today" if ago == 0 else ("yesterday" if ago == 1 else "%d days ago" % ago), float(p["quality"])], 18, UiKit.QUIET))
		var stats := HBoxContainer.new()
		stats.add_theme_constant_override("separation", 8)
		stats.add_child(StatIcon.make("eye", 24))
		stats.add_child(UiKit.label("%s views   " % _short(int(p["views"])), 20))
		stats.add_child(StatIcon.make("heart", 24))
		stats.add_child(UiKit.label("+%d followers" % int(p["new_followers"]), 20, UiKit.GOOD))
		for l in stats.get_children():
			if l is Label:
				l.autowrap_mode = TextServer.AUTOWRAP_OFF
		col.add_child(stats)


func _new_post() -> void:
	if _type == "":
		content.add_child(UiKit.label("What kind of post?", 26))
		var types: Dictionary = Social.cfg()["types"]
		var notes := {"story": "Quick and steady. Gone in a day.", "picture": "A proper post: more views and followers.", "video": "Takes longest. Can flop or go viral."}
		for id in types:
			var t: Dictionary = types[id]
			var col := UiKit.card_column(content)
			col.add_child(UiKit.button("%s (%d min)" % [t["name"], int(t["minutes"])], _pick_type.bind(id)))
			col.add_child(UiKit.label(notes.get(id, ""), 20, UiKit.QUIET))
		return
	if _topic == "":
		content.add_child(UiKit.label("%s about what?" % Social.cfg()["types"][_type]["name"], 26))
		for t in Data.topics.values():
			content.add_child(UiKit.button(t["name"], _pick_topic.bind(t["id"])))
		return
	content.add_child(UiKit.label("Who makes it? Each person needs 4-7 days before their next post, so a bigger team posts more.", 22, UiKit.QUIET))
	for p in Social.creators():
		var person: Dictionary = p
		var why := Social.block_reason(person)
		var skilled := " · social media skill" if person.get("skill", "") == "social_media" else ""
		var text := "%s · quality %.1f%s · about %s views" % [person["name"], Social.quality_of(person), skilled, _short(Social.expected_views(_type, person))]
		if why != "":
			text = "%s · %s" % [person["name"], Game.rest_text(person["id"], "post")]
		var b := UiKit.button(text, _post.bind(person))
		b.disabled = why != ""
		b.add_theme_font_size_override("font_size", 22)
		content.add_child(b)
	content.add_child(UiKit.button("Back", _switch.bind("post")))


func _pick_type(id: String) -> void:
	_type = id
	_render()


func _pick_topic(id: String) -> void:
	_topic = id
	_render()


func _post(person: Dictionary) -> void:
	var post := Social.make_post(_type, _topic, person)
	UiKit.clear(content)
	if post.is_empty():
		content.add_child(UiKit.label(Social.block_reason(person), 24, UiKit.BAD))
		return
	var t: Dictionary = Social.cfg()["types"][post["type"]]
	content.add_child(UiKit.label("%s posted a %s on %s." % [person["name"], String(t["name"]).to_lower(), Data.name_of(Data.topics, post["topic"])], 26))
	content.add_child(UiKit.label("%s views · +%d followers" % [_short(int(post["views"])), int(post["new_followers"])], 34, UiKit.GOOD))
	if int(post["views"]) > Social.expected_views(post["type"], person) * 2:
		content.add_child(UiKit.label("It's taking off!", 28, Color("#ffcf6b")))
	Sfx.play("good")
	content.add_child(UiKit.button("Back to the profile", _switch.bind("profile")))


func _chats() -> void:
	if Social.messages.is_empty():
		content.add_child(UiKit.label("No messages. The more followers you have, the more people get in touch.", 22, UiKit.QUIET))
		return
	content.add_child(UiKit.label("Reply and you'll get the same questions as on the street. Win them over and you'll meet up, and they join. Messages go unanswered after %d days." % int(Social.cfg()["message_days"]), 20, UiKit.QUIET))
	for m in Social.messages:
		var msg: Dictionary = m
		var r: Dictionary = Data.residents_by_id[msg["resident_id"]]
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label(("NEW · " if Growth.is_new("social", r["id"]) else "") + r["name"], 24, UiKit.RED.lightened(0.3)))
		col.add_child(UiKit.label("“%s”" % msg["text"], 22))
		col.add_child(UiKit.label("%s · interest %d%%" % [Data.name_of(Data.layers, r["layer"]), roundi(float(Game.resident_state[r["id"]]["interest"]))], 18, UiKit.QUIET))
		col.add_child(UiKit.button("Reply", _reply.bind(msg)))


func _reply(msg: Dictionary) -> void:
	close_panel()
	chat_requested.emit(msg["resident_id"], msg["text"])


func _short(n: int) -> String:
	if n >= 10000:
		return "%.1fk" % (n / 1000.0)
	return str(n)
