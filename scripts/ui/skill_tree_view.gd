extends Control
## Draws the skill tree and lets you drag it around and tap nodes.

signal picked(node: Dictionary)

const SCALE := 0.62
const RADIUS := {"start": 30.0, "small": 17.0, "notable": 27.0, "keystone": 34.0}

var offset := Vector2.ZERO     # where the tree's centre sits in this control
var selected := ""
var _dragging := false
var _press_at := Vector2.ZERO
var _moved := 0.0


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(func():
		if offset == Vector2.ZERO:
			offset = size / 2.0
		queue_redraw())


func centre_on(node_id: String) -> void:
	var n: Dictionary = Data.skill_tree_by_id.get(node_id, {})
	if not n.is_empty():
		offset = size / 2.0 - Vector2(n["x"], n["y"]) * SCALE
	queue_redraw()


func _screen(n: Dictionary) -> Vector2:
	return offset + Vector2(n["x"], n["y"]) * SCALE


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = true
			_press_at = event.position
			_moved = 0.0
		else:
			_dragging = false
			if _moved < 14.0:
				_tap(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		offset += event.relative
		_moved += event.relative.length()
		queue_redraw()
		accept_event()


func _tap(at: Vector2) -> void:
	var best := {}
	var best_d := 44.0
	for n in Data.skill_tree:
		var d := _screen(n).distance_to(at)
		if d < best_d:
			best_d = d
			best = n
	if not best.is_empty():
		selected = best["id"]
		queue_redraw()
		picked.emit(best)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#171614"))
	var learned: Array = Game.player.get("skills", [])
	for n in Data.skill_tree:
		for other in n.get("links", []):
			if not Data.skill_tree_by_id.has(other):
				continue
			var o: Dictionary = Data.skill_tree_by_id[other]
			var both: bool = n["id"] in learned and other in learned
			var one: bool = n["id"] in learned or other in learned
			var c := Color("#ffcf6b") if both else (Color("#7a6f5e") if one else Color("#3a3631"))
			draw_line(_screen(n), _screen(o), c, 5.0 if both else 3.0, true)
	var font := ThemeDB.fallback_font
	for n in Data.skill_tree:
		var at := _screen(n)
		if at.x < -60 or at.y < -60 or at.x > size.x + 60 or at.y > size.y + 60:
			continue
		var r: float = RADIUS.get(n["kind"], 17.0)
		var colour := Color(n.get("colour", "#cccccc"))
		var is_learned: bool = n["id"] in learned
		var open := not is_learned and Game.skill_reachable(n)
		if n["id"] == selected:
			draw_circle(at, r + 10, Color(1, 1, 1, 0.18))
		if n["kind"] == "keystone":
			var pts := PackedVector2Array()
			for i in 6:
				pts.append(at + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * r)
			draw_colored_polygon(pts, colour if is_learned else Color("#2a2724"))
			pts.append(pts[0])
			draw_polyline(pts, colour if (is_learned or open) else colour.darkened(0.55), 4.0)
		else:
			draw_circle(at, r, colour if is_learned else Color("#2a2724"))
			draw_arc(at, r, 0, TAU, 32, colour if (is_learned or open) else colour.darkened(0.55), 4.0 if open else 3.0)
		if open:
			draw_arc(at, r + 6, 0, TAU, 32, Color(1, 0.9, 0.6, 0.5), 2.0)
		if n["kind"] in ["notable", "keystone", "start"]:
			draw_string(font, at + Vector2(-90, r + 22), n["name"], HORIZONTAL_ALIGNMENT_CENTER, 180, 17, Color("#e8e0cf") if (is_learned or open) else Color("#8a8276"))
