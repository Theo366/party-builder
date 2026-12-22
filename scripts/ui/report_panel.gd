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
	content.add_child(UiKit.button("Back to work", close_panel))
	open_panel()
