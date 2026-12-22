extends "res://scripts/ui/panel_base.gd"
## Choosing where to poster: a table of every district with its numbers. Tick
## rows (or tap districts on the map), then go. Posters are shared out evenly.

const StatIcon = preload("res://scripts/ui/stat_icon.gd")

signal confirmed(districts: Array)
signal cancelled
signal marks_changed(ids: Array)

var marked: Array = []        # district dictionaries
var _summary: Label
var _confirm: Button
var _table: VBoxContainer


func _init() -> void:
	super._init()
	anchor_top = 0.3


func open_bar() -> void:
	marked = []
	UiKit.clear(content)
	set_title("Where to poster?")
	_summary = UiKit.label("", 20, UiKit.QUIET)
	content.add_child(_summary)
	_confirm = UiKit.button("Go", _on_confirm)
	_confirm.alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_confirm)
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 4)
	for pair in [["traffic", "people"], ["farright", "far right"], ["torn", "torn/night"], ["poster", "up"], ["support", "support"]]:
		legend.add_child(StatIcon.make(pair[0], 20))
		var l := UiKit.label(pair[1] + " ", 16, UiKit.QUIET)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		legend.add_child(l)
	content.add_child(legend)
	_table = VBoxContainer.new()
	_table.add_theme_constant_override("separation", 6)
	content.add_child(_table)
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
	_update()


func _is_marked(id: String) -> bool:
	for m in marked:
		if m["id"] == id:
			return true
	return false


func _update() -> void:
	var ids: Array = []
	var split := Game.poster_split(maxi(marked.size(), 1))
	var share := {}
	for i in marked.size():
		ids.append(marked[i]["id"])
		share[marked[i]["id"]] = split[i]
	var total := mini(Game.posters_in_stock(), Game.crew_capacity())
	_summary.text = "Your crew of %d can put up %d posters. Tick districts here or tap them on the map." % [Game.crew_size(), total]
	_confirm.disabled = marked.is_empty()
	_confirm.text = "Go postering in %d district%s (%.1f hours)" % [marked.size(), "" if marked.size() == 1 else "s", Game.postering_hours(marked.size())] if not marked.is_empty() else "Tick at least one district"
	UiKit.clear(_table)
	for d in Data.city_map.get("districts", []):
		_table.add_child(_row(d, _is_marked(d["id"]), int(share.get(d["id"], 0))))
	marks_changed.emit(ids)


func _row(d: Dictionary, on: bool, count: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 76)
	b.add_theme_stylebox_override("normal", UiKit.box(Color("#4a1d1a") if on else Color("#2b2825"), UiKit.RED if on else Color("#4a443d"), 2, 8))
	b.add_theme_stylebox_override("hover", UiKit.box(Color("#4a1d1a") if on else Color("#35312c"), UiKit.RED if on else Color("#6a6258"), 2, 8))
	b.pressed.connect(toggle.bind(d))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 12
	v.offset_right = -12
	v.offset_top = 6
	v.offset_bottom = -6
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var top := UiKit.label(("[x] " if on else "[  ] ") + d["name"] + ("  · %d posters" % count if on else ""), 20, UiKit.INK)
	top.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var values := [
		["traffic", "%d%%" % roundi(float(d["traffic"]) * 100.0)],
		["farright", "%d%%" % roundi(float(d["antagonist_share"]) * 100.0)],
		["torn", "%d%%" % roundi(Game.tear_chance(d) * 100.0)],
		["poster", str(Game.posters_in(d["id"]))],
		["support", "%d%%" % roundi(Growth.support_of(d["id"]))],
	]
	for pair in values:
		row.add_child(StatIcon.make(pair[0], 20))
		var l := UiKit.label(pair[1] + "   ", 18, UiKit.QUIET)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(l)
	if not Growth.campaign.is_empty() and Growth.campaign["district"] == d["id"]:
		var flag := UiKit.label("campaign", 16, Color("#ffcf6b"))
		flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(flag)
	v.add_child(row)
	return b


func _on_confirm() -> void:
	var chosen := marked.duplicate()
	close_panel()
	confirmed.emit(chosen)


func _on_close_pressed() -> void:
	close_panel()
	cancelled.emit()
