extends "res://scripts/ui/panel_base.gd"
## The morning report: what comrades did overnight, what changed in each district.

const TONES := {"good": UiKit.GOOD, "bad": UiKit.BAD, "big": Color("#ffcf6b"), "": UiKit.INK}


func open_report(report: Dictionary) -> void:
	set_title("Morning report")
	UiKit.clear(content)
	var lines: Array = report.get("lines", [])
	# Big news first.
	lines.sort_custom(func(a, b): return a["tone"] == "big" and b["tone"] != "big")
	for l in lines:
		var label := UiKit.label(l["text"], 24 if l["tone"] == "big" else 22, TONES.get(l["tone"], UiKit.INK))
		content.add_child(label)
	var changes: Dictionary = report.get("support", {})
	var shown := false
	for d in Data.city_map.get("districts", []):
		var delta := float(changes.get(d["id"], 0.0))
		if absf(delta) < 0.05:
			continue
		if not shown:
			content.add_child(UiKit.label("Support", 26, UiKit.RED.lightened(0.3)))
			shown = true
		var col := UiKit.card_column(content)
		var row := HBoxContainer.new()
		var name := UiKit.label(d["name"], 22)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name)
		var ch := UiKit.label("%d%%  (%+.1f)" % [roundi(Growth.support_of(d["id"])), delta], 22, UiKit.GOOD if delta > 0 else UiKit.BAD)
		ch.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(ch)
		col.add_child(row)
		col.add_child(UiKit.progress(Growth.support_of(d["id"]) / 100.0, 14))
	content.add_child(UiKit.button("Back to work", close_panel))
	open_panel()
