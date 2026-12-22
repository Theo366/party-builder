extends "res://scripts/ui/panel_base.gd"
## Party progress as a flowchart you scroll sideways. Tap a box for details.

const Chart = preload("res://scripts/ui/progress_chart.gd")

var _chart: Control
var _scroll_h: ScrollContainer
var _detail: VBoxContainer


func _init() -> void:
	super._init()
	anchor_top = 0.07


func open_chart() -> void:
	set_title("Party progress")
	UiKit.clear(content)
	content.add_child(UiKit.label("Green is done, gold is what you can work on now. Scroll sideways; tap a box for details.", 20, UiKit.QUIET))
	_scroll_h = ScrollContainer.new()
	_scroll_h.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll_h.custom_minimum_size = Vector2(0, 560)
	content.add_child(_scroll_h)
	_chart = Chart.new()
	_chart.picked.connect(_show_detail)
	_scroll_h.add_child(_chart)
	_chart.build()
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 8)
	content.add_child(_detail)
	var first := {}
	for n in _chart.nodes:
		if n["state"] == "next" and first.is_empty():
			first = n
	if not first.is_empty():
		_show_detail(first)
	open_panel()
	await get_tree().process_frame
	_scroll_h.scroll_horizontal = int(_chart.first_open_x())
	Growth.mark_seen("goals")


func _show_detail(n: Dictionary) -> void:
	UiKit.clear(_detail)
	var d: Dictionary = n["data"]
	var col := UiKit.card_column(_detail)
	col.add_child(UiKit.label("%s: %s" % [n["kind"], n["name"]], 26, UiKit.RED.lightened(0.3)))
	col.add_child(UiKit.label(d["description"], 22))
	var p := Chart.progress_of(n)
	if n["state"] == "done":
		col.add_child(UiKit.label("Done.", 22, UiKit.GOOD))
	else:
		var need := "Needs %d members" % int(p.y) if n["kind"] == "Unlock" else "Progress"
		if int(d.get("red_districts", 0)) > 0:
			need += " and %d red districts (you have %d)" % [int(d["red_districts"]), Growth.red_districts()]
		col.add_child(UiKit.label("%s: %d / %d" % [need, mini(int(p.x), int(p.y)), int(p.y)], 20, UiKit.QUIET))
		col.add_child(UiKit.progress(minf(p.x / maxf(p.y, 1.0), 1.0), 16))
		if n["state"] == "locked":
			var names: Array = []
			for a in n["after"]:
				for m in _chart.nodes:
					if m["id"] == a and not m["done"]:
						names.append(m["name"])
			col.add_child(UiKit.label("First: " + ", ".join(names), 20, UiKit.QUIET))
	var reward: Array = []
	if float(d.get("reward_money", 0)) > 0:
		reward.append("£%d" % int(d["reward_money"]))
	if d.get("reward_perk", false):
		reward.append("a perk")
	if not reward.is_empty():
		col.add_child(UiKit.label("Reward: " + " and ".join(reward), 20, UiKit.QUIET))
