extends "res://scripts/ui/panel_base.gd"
## A moment in a comrade's life that needs your answer. How you respond changes
## how committed they are; comrades who drift too far leave the party.

var _entry: Dictionary = {}


func _init() -> void:
	super()
	show_close_button(false)


func open_next() -> bool:
	if Growth.story_queue.is_empty():
		return false
	_entry = Growth.story_queue[0]
	var member: Dictionary = Data.residents_by_id.get(_entry["member"], {})
	var story := Growth.story_by_id(_entry["story"])
	if member.is_empty() or story.is_empty() or not Game.is_member(member["id"]):
		Growth.story_queue.erase(_entry)
		return false
	UiKit.clear(content)
	set_title(Growth.fill(story["title"], member))
	content.add_child(UiKit.label("%s · %s · commitment %d%%" % [member["name"], member["job"], roundi(Growth.commitment_of(member["id"]))], 20, UiKit.QUIET))
	content.add_child(UiKit.label(Growth.fill(story["text"], member), 26))
	for c in story["choices"]:
		var choice: Dictionary = c
		var reason := Growth.choice_block_reason(choice)
		var b := UiKit.button(choice["label"] if reason == "" else "%s (%s)" % [choice["label"], reason], _choose.bind(choice))
		b.disabled = reason != ""
		content.add_child(b)
	Sfx.play("page")
	open_panel()
	return true


func show_message(title: String, text: String) -> void:
	UiKit.clear(content)
	set_title(title)
	content.add_child(UiKit.label(text, 26))
	content.add_child(UiKit.button("OK", close_panel))
	open_panel()


func _choose(choice: Dictionary) -> void:
	var result := Growth.resolve_story(_entry, choice)
	UiKit.clear(content)
	var tone := UiKit.GOOD if float(choice.get("commitment", 0)) >= 0 else UiKit.BAD
	content.add_child(UiKit.label(result, 26, tone))
	var c := float(choice.get("commitment", 0))
	if c != 0.0:
		content.add_child(UiKit.label("Commitment %+d" % roundi(c), 22, tone))
		Sfx.play("good" if c > 0 else "bad")
	content.add_child(UiKit.button("OK", close_panel))
