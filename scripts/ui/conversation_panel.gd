extends "res://scripts/ui/panel_base.gd"
## Talking to a resident: a few questions, each answered by picking an argument.
## Answers move their interest; at the end you ask them to join and the game rolls.

signal finished

var resident: Node2D
var questions: Array = []
var index := 0
var interest := 0.0


func open_for(resident_node: Node2D) -> void:
	resident = resident_node
	resident.frozen = true
	var data: Dictionary = resident.data
	if Game.is_member(data["id"]):
		_show_member_card()
	elif not Game.can_talk_today(data["id"]):
		_show_message("%s has already talked to you today. Try again tomorrow." % data["name"])
	else:
		interest = float(Game.resident_state[data["id"]]["interest"])
		_show_intro()
	open_panel()


func _show_intro() -> void:
	## Shows how open someone is before committing, so you can walk away for free.
	_header()
	content.add_child(_interest_label())
	var hint := "Very unlikely to join right now. Posters on their topics can soften them up first." if interest < 20.0 \
		else ("Might be persuaded." if interest < 50.0 else "Seems open to the idea.")
	content.add_child(UiKit.label(hint, 24, UiKit.QUIET))
	content.add_child(UiKit.button("Start talking", _start_conversation))
	content.add_child(UiKit.button("Walk away", _close))


func _start_conversation() -> void:
	questions = Game.pick_questions(resident.data)
	index = 0
	Game.mark_talked(resident.data["id"])
	_show_question()


func _header() -> void:
	UiKit.clear(content)
	var d: Dictionary = resident.data
	content.add_child(UiKit.label(d["name"], 34))
	var topics: Array = []
	for t in d["topics"]:
		topics.append(Data.name_of(Data.topics, t))
	content.add_child(UiKit.label("%s · %s" % [Data.name_of(Data.layers, d["layer"]), d["job"]], 22, UiKit.QUIET))
	content.add_child(UiKit.label("Cares about: " + ", ".join(topics), 22, UiKit.QUIET))


func _interest_label() -> Label:
	return UiKit.label("Interest in joining: %d%%" % roundi(interest), 26, UiKit.RED.lightened(0.3))


func _show_question() -> void:
	_header()
	content.add_child(_interest_label())
	var q: Dictionary = questions[index]
	content.add_child(UiKit.label("Question %d of %d" % [index + 1, questions.size()], 20, UiKit.QUIET))
	content.add_child(UiKit.label("“%s”" % q["text"], 30))
	for a in Game.answers_for(q):
		var answer: Dictionary = a
		content.add_child(UiKit.button(answer["text"], _on_answer.bind(answer)))
	content.add_child(UiKit.button("End the conversation", _close))


func _on_answer(answer: Dictionary) -> void:
	var before := interest
	interest = Game.interest_after_answer(interest, float(answer["quality"]))
	Game.set_interest(resident.data["id"], interest)
	_header()
	content.add_child(_interest_label())
	content.add_child(UiKit.label("“%s”" % answer.get("reaction", "..."), 30))
	var change := roundi(interest - before)
	var colour := UiKit.GOOD if change >= 0 else UiKit.BAD
	content.add_child(UiKit.label("%+d%% interest" % change, 26, colour))
	index += 1
	if index < questions.size():
		content.add_child(UiKit.button("Continue", _show_question))
		content.add_child(UiKit.button("End the conversation", _close))
	else:
		content.add_child(UiKit.button("Ask them to join (%d%% chance)" % roundi(interest), _ask_to_join))
		content.add_child(UiKit.button("Leave it for today", _close))


func _ask_to_join() -> void:
	var d: Dictionary = resident.data
	_header()
	if Game.roll_recruit(interest):
		Game.recruit(d["id"])
		resident.refresh()
		content.add_child(UiKit.label("%s joins the party!" % d["name"], 32, UiKit.GOOD))
		content.add_child(UiKit.label("Skill: %s. Monthly fee: £%d. Lives at %s." % [Data.name_of(Data.skills, d["skill"]), d["fee"], d["home"]], 24))
	else:
		content.add_child(UiKit.label("%s isn't ready to join yet." % d["name"], 32, UiKit.BAD))
		content.add_child(UiKit.label("Their interest stays at %d%%. Talk to them again another day." % roundi(interest), 24, UiKit.QUIET))
	content.add_child(UiKit.button("Close", _close))


func _show_member_card() -> void:
	var d: Dictionary = resident.data
	_header()
	content.add_child(UiKit.label("Comrade", 26, UiKit.GOOD))
	content.add_child(UiKit.label("Skill: " + Data.name_of(Data.skills, d["skill"]), 26))
	content.add_child(UiKit.label("Monthly fee: £%d" % d["fee"], 26))
	content.add_child(UiKit.label("Home: %s (stores %d items)" % [d["home"], d["storage"]], 26))
	var s: Dictionary = Game.member_stats(d["id"])
	content.add_child(UiKit.label("Charisma %d · Speaking %d · Organisation %d" % [s["charisma"], s["speaking"], s["organisation"]], 26))
	content.add_child(UiKit.button("Close", _close))


func _show_message(text: String) -> void:
	_header()
	content.add_child(UiKit.label(text, 28))
	content.add_child(UiKit.button("Close", _close))


func _close() -> void:
	if resident:
		resident.frozen = false
	close_panel()
	finished.emit()
