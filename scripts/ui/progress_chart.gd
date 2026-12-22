extends Control
## The party's progression as a left-to-right flowchart: goals and unlocks as boxes,
## lines from each step to the steps it opens up.

signal picked(node: Dictionary)

const UiKit = preload("res://scripts/ui/ui_kit.gd")
const BOX := Vector2(230, 140)
const GAP := Vector2(80, 30)
const DONE := Color("#8fcf7a")
const NEXT := Color("#ffcf6b")
const LOCKED := Color("#5a544c")

var nodes: Array = []          # {id, kind, name, after, column, row, state}
var _pos: Dictionary = {}      # id -> top-left position


func build() -> void:
	for c in get_children():
		c.queue_free()
	nodes = _collect()
	var by_id := {}
	for n in nodes:
		by_id[n["id"]] = n
	var memo := {}
	for n in nodes:
		n["column"] = _depth(n["id"], by_id, memo)
	var rows := {}
	var max_col := 0
	var max_row := 0
	for n in nodes:
		var col: int = n["column"]
		n["row"] = int(rows.get(col, 0))
		rows[col] = n["row"] + 1
		max_col = maxi(max_col, col)
		max_row = maxi(max_row, n["row"])
	for n in nodes:
		var done: bool = n["done"]
		var ready := true
		for a in n["after"]:
			if by_id.has(a) and not by_id[a]["done"]:
				ready = false
		n["state"] = "done" if done else ("next" if ready else "locked")
		_pos[n["id"]] = Vector2(20 + n["column"] * (BOX.x + GAP.x), 20 + n["row"] * (BOX.y + GAP.y))
		add_child(_box(n))
	custom_minimum_size = Vector2(40 + (max_col + 1) * (BOX.x + GAP.x) - GAP.x, 40 + (max_row + 1) * (BOX.y + GAP.y) - GAP.y)
	queue_redraw()


func first_open_x() -> float:
	var x := INF
	for n in nodes:
		if n["state"] == "next":
			x = minf(x, _pos[n["id"]].x)
	return 0.0 if x == INF else maxf(0.0, x - 40.0)


func _collect() -> Array:
	var out := []
	for g in Data.goals:
		out.append({"id": g["id"], "kind": "Goal", "name": g["name"], "after": g.get("after", []),
			"done": g["id"] in Game.goals_done, "data": g})
	for u in Data.unlocks:
		out.append({"id": u["id"], "kind": "Unlock", "name": u["name"], "after": u.get("after", []),
			"done": Growth.is_unlocked(u["id"]), "data": u})
	return out


func _depth(id: String, by_id: Dictionary, memo: Dictionary) -> int:
	if memo.has(id):
		return memo[id]
	memo[id] = 0
	var d := 0
	for a in by_id[id]["after"]:
		if by_id.has(a):
			d = maxi(d, _depth(a, by_id, memo) + 1)
	memo[id] = d
	return d


static func progress_of(n: Dictionary) -> Vector2:
	## (have, need) for a node.
	var d: Dictionary = n["data"]
	if n["kind"] == "Goal":
		return Vector2(Game.goal_progress(d), int(d["target"]))
	return Vector2(Game.members().size(), int(d.get("members", 0)))


func _box(n: Dictionary) -> Button:
	var b := Button.new()
	b.position = _pos[n["id"]]
	b.size = BOX
	b.custom_minimum_size = BOX
	var colour: Color = DONE if n["state"] == "done" else (NEXT if n["state"] == "next" else LOCKED)
	var bg := Color("#22301f") if n["state"] == "done" else (Color("#3a3020") if n["state"] == "next" else Color("#262321"))
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, UiKit.box(bg if st != "pressed" else bg.lightened(0.1), colour, 3, 12))
	b.pressed.connect(func(): picked.emit(n))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 12
	v.offset_right = -12
	v.offset_top = 8
	v.offset_bottom = -8
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var is_new := Growth.is_new("goals", n["id"])
	var tag := UiKit.label(("NEW · " if is_new else "") + n["kind"].to_upper(), 16, NEXT if is_new else UiKit.QUIET)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tag)
	var t := UiKit.label(n["name"], 22, UiKit.INK if n["state"] != "locked" else UiKit.QUIET)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(t)
	var p := progress_of(n)
	var status := "Done" if n["state"] == "done" else "%d / %d" % [mini(int(p.x), int(p.y)), int(p.y)]
	var s := UiKit.label(status, 18, colour)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(s)
	return b


func _draw() -> void:
	for n in nodes:
		for a in n["after"]:
			if not _pos.has(a):
				continue
			var from: Vector2 = _pos[a] + Vector2(BOX.x, BOX.y / 2.0)
			var to: Vector2 = _pos[n["id"]] + Vector2(0, BOX.y / 2.0)
			var colour := DONE if n["state"] == "done" else (NEXT if n["state"] == "next" else LOCKED)
			var mid := (from.x + to.x) / 2.0
			var pts := PackedVector2Array()
			for i in 17:
				var t := i / 16.0
				# Cubic curve: out horizontally, in horizontally.
				var p0 := from
				var p1 := Vector2(mid, from.y)
				var p2 := Vector2(mid, to.y)
				var p3 := to
				pts.append(p0.bezier_interpolate(p1, p2, p3, t))
			draw_polyline(pts, colour, 4.0, true)
			draw_colored_polygon(PackedVector2Array([to, to + Vector2(-12, -8), to + Vector2(-12, 8)]), colour)
