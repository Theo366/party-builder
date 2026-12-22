extends "res://scripts/ui/panel_base.gd"
## Talking to a resident: a few questions, each answered by picking an argument.
## Answers move their interest; at the end you ask them to join and the game rolls.
## The red X in the header ends the conversation at any point.

signal finished

var resident: Node2D = null
var _data: Dictionary = {}
var _chat := false          # true when answering a social media message
var _opener := ""
var questions: Array = []
var index := 0
var interest := 0.0


func open_for(resident_node: Node2D) -> void:
	resident = resident_node
	resident.frozen = true
	_data = resident.data
	_chat = false
	var data: Dictionary = _data
	set_title(data["name"])
	if Game.is_member(data["id"]):
		_show_member_card()
	else:
		interest = float(Game.resident_state[data["id"]]["interest"])
		_show_intro()
	open_panel()


func open_chat(data: Dictionary, opener: String) -> void:
	## The same conversation, by message: someone who found the party online.
	resident = null
	_data = data
	_chat = true
	_opener = opener
	set_title(data["name"] + " (message)")
	interest = float(Game.resident_state[data["id"]]["interest"])
	_show_intro()
	open_panel()


func _header() -> void:
	UiKit.clear(content)
	var d: Dictionary = _data
	var topics: Array = []
	for t in d["topics"]:
		topics.append(Data.name_of(Data.topics, t))
	content.add_child(UiKit.label("%s · %s" % [Data.name_of(Data.layers, d["layer"]), d["job"]], 22, UiKit.QUIET))
	content.add_child(UiKit.label("Cares about: " + ", ".join(topics), 22, UiKit.QUIET))


func _interest_label() -> Label:
	return UiKit.label("Interest in joining: %d%%" % roundi(interest), 26, UiKit.RED.lightened(0.3))


func _show_intro() -> void:
	## Shows how open someone is before committing, so you can walk away for free.
	_header()
	if _chat:
		content.add_child(UiKit.label("“%s”" % _opener, 28))
	content.add_child(_interest_label())
	var hint := "Very unlikely to join right now. Posters on their topics can soften them up first." if interest < 20.0 \
		else ("Might be persuaded." if interest < 50.0 else "Seems open to the idea.")
	content.add_child(UiKit.label(hint, 24, UiKit.QUIET))
	content.add_child(UiKit.button("Reply" if _chat else "Start talking", _start_conversation))
	if Game.has_unlock("quick_ask"):
		content.add_child(UiKit.button("Quick ask: skip the questions", _quick_ask))


func _quick_ask() -> void:
	## Plays the questions automatically with good (not perfect) answers, then asks.
	var id: String = _data["id"]
	Game.mark_talked(id)
	Growth.on_conversation(id)
	var before := interest
	var quality := float(Data.config["conversation"].get("quick_ask_answer_quality", 0.75))
	for q in Game.pick_questions(_data):
		interest = Game.interest_after_answer(interest, quality)
	Game.set_interest(id, interest)
	_header()
	content.add_child(UiKit.label("You keep it short and make your case.", 24, UiKit.QUIET))
	content.add_child(UiKit.label("Interest %d%% → %d%%" % [roundi(before), roundi(interest)], 26, UiKit.GOOD))
	content.add_child(UiKit.button("Ask them to join (%d%% chance)" % roundi(Game.join_chance(interest)), _ask_to_join))


func _start_conversation() -> void:
	questions = Game.pick_questions(_data)
	index = 0
	Game.mark_talked(_data["id"])
	Growth.on_conversation(_data["id"])
	_show_question()


func _show_question() -> void:
	_header()
	content.add_child(_interest_label())
	var q: Dictionary = questions[index]
	content.add_child(UiKit.label("Question %d of %d" % [index + 1, questions.size()], 20, UiKit.QUIET))
	content.add_child(UiKit.label("“%s”" % q["text"], 30))
	for a in Game.answers_for(q):
		var answer: Dictionary = a
		content.add_child(UiKit.button(answer["text"], _on_answer.bind(answer)))


func _on_answer(answer: Dictionary) -> void:
	var before := interest
	interest = Game.interest_after_answer(interest, float(answer["quality"]))
	Game.set_interest(_data["id"], interest)
	_header()
	content.add_child(_interest_label())
	content.add_child(UiKit.label("“%s”" % answer.get("reaction", "..."), 30))
	var change := roundi(interest - before)
	var colour := UiKit.GOOD if change >= 0 else UiKit.BAD
	var pop := UiKit.label("%+d%% interest" % change, 34, colour)
	content.add_child(pop)
	pop.pivot_offset = Vector2(120, 20)
	pop.scale = Vector2(1.4, 1.4)
	create_tween().tween_property(pop, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	Sfx.play("good" if change >= 0 else "bad")
	index += 1
	if index < questions.size():
		content.add_child(UiKit.button("Continue", _show_question))
	else:
		content.add_child(UiKit.button("Ask them to join (%d%% chance)" % roundi(Game.join_chance(interest)), _ask_to_join))


func _ask_to_join() -> void:
	var d: Dictionary = _data
	_header()
	if _chat:
		Social.remove_message(d["id"])
	if Game.roll_recruit(interest):
		if _chat:
			Game.advance_minutes(float(Data.growth["social"]["meet_minutes"]))
		Game.recruit(d["id"])
		if resident:
			resident.refresh()
		if _chat:
			content.add_child(UiKit.label("You met %s from social media for a coffee (1 hour), and they joined the party!" % d["name"].split(" ")[0], 30, UiKit.GOOD))
		else:
			content.add_child(UiKit.label("%s joins the party!" % d["name"], 32, UiKit.GOOD))
		content.add_child(UiKit.label("Skill: %s. Monthly fee: £%d. Lives at %s." % [Data.name_of(Data.skills, d["skill"]), d["fee"], d["home"]], 24))
	else:
		Game.start_cooldown(d["id"])
		Sfx.play("fail")
		content.add_child(UiKit.label("%s isn't ready to join yet." % d["name"], 32, UiKit.BAD))
		if _chat:
			content.add_child(UiKit.label("They're out in %s if you want to find them later." % Game._district(d["district"]).get("name", "town"), 22, UiKit.QUIET))
		content.add_child(UiKit.label("Their interest stays at %d%%. They won't want to be asked again for a day." % roundi(interest), 24, UiKit.QUIET))


func _show_member_card() -> void:
	var d: Dictionary = _data
	_header()
	content.add_child(UiKit.label("Comrade", 26, UiKit.GOOD))
	content.add_child(UiKit.label("Skill: " + Data.name_of(Data.skills, d["skill"]), 26))
	content.add_child(UiKit.label("Monthly fee: £%d" % d["fee"], 26))
	content.add_child(UiKit.label("Commitment: %d%%" % roundi(Growth.commitment_of(d["id"])), 26, UiKit.GOOD if Growth.commitment_of(d["id"]) >= 25 else UiKit.BAD))
	content.add_child(UiKit.label("Home: %s (stores %d items)" % [d["home"], d["storage"]], 26))
	var s: Dictionary = Game.member_stats(d["id"])
	content.add_child(UiKit.label("Charisma %d · Speaking %d · Organisation %d" % [s["charisma"], s["speaking"], s["organisation"]], 26))


func _on_close_pressed() -> void:
	if resident:
		resident.frozen = false
	close_panel()
	finished.emit()
