extends "res://scripts/ui/panel_base.gd"
## Shown while choosing where to poster: tap districts on the map to mark them,
## read their numbers, then confirm. Posters are shared out evenly between them.

signal confirmed(districts: Array)
signal cancelled
signal marks_changed(ids: Array)

var marked: Array = []        # district dictionaries
var _info: VBoxContainer
var _summary: Label
var _confirm: Button


func _init() -> void:
	super._init()
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_top = 100
	offset_bottom = 560


func open_bar() -> void:
	marked = []
	UiKit.clear(content)
	set_title("Tap districts to poster")
	_summary = UiKit.label("", 22, UiKit.QUIET)
	content.add_child(_summary)
	_confirm = UiKit.button("Go", _on_confirm)
	_confirm.alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_confirm)
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 4)
	content.add_child(_info)
	_info.add_child(UiKit.label("Tap a district once to mark it and see its numbers. Tap it again to unmark it.", 20, UiKit.QUIET))
	_update()
	open_panel()


func toggle(district: Dictionary) -> void:
	if district.is_empty():
		return
	var found := -1
	for i in marked.size():
		if marked[i]["id"] == district["id"]:
			found = i
	if found >= 0:
		marked.remove_at(found)
	else:
		marked.append(district)
	_show_stats(district, found < 0)
	_update()


func _update() -> void:
	var ids: Array = []
	var names: Array = []
	var split := Game.poster_split(maxi(marked.size(), 1))
	for i in marked.size():
		ids.append(marked[i]["id"])
		names.append("%s (%d)" % [marked[i]["name"], split[i]])
	var total := mini(Game.posters_in_stock(), Game.crew_capacity())
	if marked.is_empty():
		_summary.text = "Your crew of %d can put up %d posters. None marked yet." % [Game.crew_size(), total]
	else:
		_summary.text = "Marked: " + ", ".join(names)
	_confirm.disabled = marked.is_empty()
	_confirm.text = "Go postering (%.1f hours)" % Game.postering_hours(marked.size()) if not marked.is_empty() else "Mark at least one district"
	marks_changed.emit(ids)


func _show_stats(d: Dictionary, now_marked: bool) -> void:
	UiKit.clear(_info)
	var col := UiKit.card_column(_info)
	col.add_child(UiKit.label(d["name"] + ("  (marked)" if now_marked else "  (unmarked)"), 24, UiKit.RED.lightened(0.3)))
	var topics: Array = []
	for t in d.get("topic_lean", []):
		topics.append(Data.name_of(Data.topics, t))
	var living := 0
	for m in Game.members():
		if m["district"] == d["id"]:
			living += 1
	var lines := [
		"Foot traffic: %d%%  (more people see posters)" % roundi(float(d["traffic"]) * 100.0),
		"Far-right vote: %d%%" % roundi(float(d["antagonist_share"]) * 100.0),
		"Torn down each night: %d%% of posters" % roundi(Game.tear_chance(d) * 100.0),
		"Posters up now: %d · Support: %d%%" % [Game.posters_in(d["id"]), roundi(Growth.support_of(d["id"]))],
		"People here care about: " + ", ".join(topics),
	]
	if not Growth.campaign.is_empty() and Growth.campaign["district"] == d["id"]:
		lines.append("Campaign here: posters on %s add pressure" % Data.name_of(Data.topics, Growth.campaign_data()["topic"]))
	for l in lines:
		col.add_child(UiKit.label(l, 20))


func _on_confirm() -> void:
	var chosen := marked.duplicate()
	close_panel()
	confirmed.emit(chosen)


func _on_close_pressed() -> void:
	close_panel()
	cancelled.emit()
