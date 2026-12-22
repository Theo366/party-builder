extends Control
## Small drawn icons, so lists can show stats compactly:
## charisma = gold star, speaking = blue speech bubble, organisation = green blocks,
## up = green arrow (for "4 ↑ 5" changes).

var kind := "charisma"


static func make(icon_kind: String, px: int = 28) -> Control:
	var c: Control = load("res://scripts/ui/stat_icon.gd").new()
	c.kind = icon_kind
	c.custom_minimum_size = Vector2(px, px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func stat_row(stats: Dictionary, size: int = 24) -> HBoxContainer:
	## e.g. [star] 2   [bubble] 3   [blocks] 1
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for stat in ["charisma", "speaking", "organisation"]:
		row.add_child(make(stat, size + 4))
		var l := Label.new()
		l.text = "%d   " % int(stats.get(stat, 0))
		l.add_theme_font_size_override("font_size", size)
		row.add_child(l)
	return row


static func change_row(stat: String, from: int, to: int, size: int = 24) -> HBoxContainer:
	## e.g. [star] 4 [up] 5
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(make(stat, size + 4))
	for part in [str(from), "up", str(to)]:
		if part == "up":
			row.add_child(make("up", size))
		else:
			var l := Label.new()
			l.text = part
			l.add_theme_font_size_override("font_size", size)
			row.add_child(l)
	return row


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := Vector2(size.x / 2.0, size.y / 2.0)
	match kind:
		"charisma":
			var pts := PackedVector2Array()
			for i in 10:
				var r := s * (0.48 if i % 2 == 0 else 0.2)
				pts.append(c + Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * r)
			draw_colored_polygon(pts, Color("#e3b341"))
		"speaking":
			draw_rect(Rect2(s * 0.05, s * 0.12, s * 0.9, s * 0.58), Color("#6fa8dc"))
			draw_colored_polygon(PackedVector2Array([Vector2(s * 0.25, s * 0.68), Vector2(s * 0.5, s * 0.68), Vector2(s * 0.22, s * 0.95)]), Color("#6fa8dc"))
			for i in 3:
				draw_rect(Rect2(s * (0.22 + i * 0.22), s * 0.36, s * 0.12, s * 0.12), Color("#1f1d1b"))
		"organisation":
			for i in 3:
				draw_rect(Rect2(s * 0.08, s * (0.08 + i * 0.3), s * 0.84, s * 0.22), Color("#8fcf7a"))
		"traffic":
			for f in [[0.22, 0.12], [0.55, 0.42]]:
				draw_circle(Vector2(s * (f[0] + 0.12), s * (f[1] + 0.18)), s * 0.15, Color("#d8d0c0"))
				draw_circle(Vector2(s * (f[0] + 0.12), s * (f[1] + 0.42)), s * 0.08, Color("#d8d0c0"))
		"farright":
			draw_colored_polygon(PackedVector2Array([Vector2(c.x, s * 0.06), Vector2(s * 0.96, s * 0.92), Vector2(s * 0.04, s * 0.92)]), Color("#e0776f"))
			draw_rect(Rect2(s * 0.45, s * 0.34, s * 0.1, s * 0.32), Color("#1f1d1b"))
			draw_rect(Rect2(s * 0.45, s * 0.72, s * 0.1, s * 0.1), Color("#1f1d1b"))
		"torn":
			draw_colored_polygon(PackedVector2Array([Vector2(s * 0.15, s * 0.08), Vector2(s * 0.6, s * 0.08), Vector2(s * 0.45, s * 0.5), Vector2(s * 0.58, s * 0.92), Vector2(s * 0.15, s * 0.92)]), Color("#c4302b"))
			draw_colored_polygon(PackedVector2Array([Vector2(s * 0.72, s * 0.12), Vector2(s * 0.9, s * 0.12), Vector2(s * 0.9, s * 0.88), Vector2(s * 0.74, s * 0.88), Vector2(s * 0.62, s * 0.5)]), Color("#c4302b").darkened(0.3))
		"poster":
			draw_rect(Rect2(s * 0.18, s * 0.06, s * 0.64, s * 0.88), Color("#c4302b"))
			draw_rect(Rect2(s * 0.28, s * 0.2, s * 0.44, s * 0.1), Color("#f2ead8"))
			draw_rect(Rect2(s * 0.28, s * 0.4, s * 0.3, s * 0.08), Color("#f2ead8"))
		"support":
			draw_rect(Rect2(s * 0.14, s * 0.06, s * 0.08, s * 0.9), Color("#d8d0c0"))
			draw_colored_polygon(PackedVector2Array([Vector2(s * 0.22, s * 0.08), Vector2(s * 0.92, s * 0.26), Vector2(s * 0.22, s * 0.46)]), Color("#d4302a"))
		"phone":
			draw_rect(Rect2(s * 0.26, s * 0.04, s * 0.48, s * 0.92), Color("#d8d0c0"))
			draw_rect(Rect2(s * 0.31, s * 0.13, s * 0.38, s * 0.66), Color("#2a3a4a"))
			draw_rect(Rect2(s * 0.36, s * 0.2, s * 0.28, s * 0.12), Color("#e0574c"))
			draw_rect(Rect2(s * 0.36, s * 0.38, s * 0.28, s * 0.06), Color("#8aa0b4"))
			draw_rect(Rect2(s * 0.36, s * 0.5, s * 0.2, s * 0.06), Color("#8aa0b4"))
			draw_circle(Vector2(c.x, s * 0.87), s * 0.04, Color("#2a2420"))
		"heart":
			draw_circle(Vector2(s * 0.34, s * 0.36), s * 0.2, Color("#e0574c"))
			draw_circle(Vector2(s * 0.66, s * 0.36), s * 0.2, Color("#e0574c"))
			draw_colored_polygon(PackedVector2Array([Vector2(s * 0.15, s * 0.44), Vector2(s * 0.85, s * 0.44), Vector2(c.x, s * 0.9)]), Color("#e0574c"))
		"eye":
			draw_circle(c, s * 0.4, Color("#d8d0c0"))
			draw_circle(c, s * 0.2, Color("#4a7fb0"))
			draw_circle(c, s * 0.09, Color("#1a1917"))
		"up":
			draw_colored_polygon(PackedVector2Array([Vector2(c.x, s * 0.08), Vector2(s * 0.92, s * 0.55), Vector2(s * 0.08, s * 0.55)]), Color("#8fcf7a"))
			draw_rect(Rect2(s * 0.36, s * 0.5, s * 0.28, s * 0.42), Color("#8fcf7a"))
