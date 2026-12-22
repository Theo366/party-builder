extends Node2D
## Draws the placeholder city from map data: districts, river, roads, landmarks.
## Real pixel-art tiles will replace this drawing later; the data stays the same.

const WalkGrid = preload("res://scripts/world/walk_grid.gd")

var map_data: Dictionary
var walk := WalkGrid.new()


var marked_ids: Array = []   # districts marked for postering
var _grain: ImageTexture     # speckle laid over the ground
var _roof: ImageTexture      # roof tiles for buildings
var _wisps: Array = []       # [position, radius] soft patches in the fog


func setup(data: Dictionary) -> void:
	map_data = data
	walk.build(data)
	_make_textures()
	Game.posters_changed.connect(queue_redraw)
	Growth.support_changed.connect(queue_redraw)
	Growth.campaign_changed.connect(queue_redraw)
	queue_redraw()


func show_marked(ids: Array) -> void:
	marked_ids = ids
	queue_redraw()


func map_size() -> Vector2:
	var s: Array = map_data.get("size", [2000, 2000])
	return Vector2(s[0], s[1])


func district_at(point: Vector2) -> Dictionary:
	for d in map_data.get("districts", []):
		if _rect(d["rect"]).has_point(point):
			return d
	return {}


func district_by_id(id: String) -> Dictionary:
	for d in map_data.get("districts", []):
		if d["id"] == id:
			return d
	return {}


func door_of(landmark: Dictionary) -> Vector2:
	## Every building's door sits in the middle of its bottom (south) wall.
	var r := _rect(landmark["rect"])
	return Vector2(r.position.x + r.size.x / 2.0, r.end.y)


func player_home_door() -> Vector2:
	for lm in map_data.get("landmarks", []):
		if lm.get("kind", "") == "player_home":
			return door_of(lm)
	return Vector2(map_data.get("player_start", [0, 0])[0], map_data.get("player_start", [0, 0])[1])


func home_door_of(resident: Dictionary) -> Vector2:
	## A resident's home: their college if it is on the map, otherwise housing in their district.
	var home: String = resident.get("home", "")
	for lm in map_data.get("landmarks", []):
		if home.begins_with(lm["name"]):
			return door_of(lm)
	var area := _rect(district_by_id(resident["district"])["rect"])
	var fallback := []
	for lm in map_data.get("landmarks", []):
		if lm.get("kind", "") != "housing":
			continue
		for street in lm.get("streets", []):
			if street in home:
				return door_of(lm)
		if area.has_point(_rect(lm["rect"]).get_center()):
			fallback.append(door_of(lm))
	if not fallback.is_empty():
		return fallback[0]
	var doors := doors_for(district_by_id(resident["district"]))
	return doors[abs(hash(resident["id"])) % doors.size()]


func doors_for(district: Dictionary) -> Array:
	## Doors of the buildings in a district; the nearest building if it has none.
	var area := _rect(district["rect"])
	var out := []
	for lm in map_data.get("landmarks", []):
		if lm.get("kind", "building") == "building" and area.has_point(_rect(lm["rect"]).get_center()):
			out.append(door_of(lm))
	if out.is_empty():
		var best := Vector2.ZERO
		var best_d := INF
		for lm in map_data.get("landmarks", []):
			var d := _rect(lm["rect"]).get_center().distance_to(area.get_center())
			if d < best_d:
				best_d = d
				best = door_of(lm)
		out.append(best)
	return out


func random_point_in(district: Dictionary, rng: RandomNumberGenerator) -> Vector2:
	var r := _rect(district["rect"]).grow(-40)
	return Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))


func _draw() -> void:
	if map_data.is_empty():
		return
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, map_size()), Color(map_data["ground_colour"]))
	draw_texture_rect(_grain, Rect2(Vector2.ZERO, map_size()), true, Color(1, 1, 1, 0.5))
	for d in map_data["districts"]:
		var r := _rect(d["rect"])
		draw_rect(r, Color(d["colour"]))
		draw_texture_rect(_grain, r, true, Color(1, 1, 1, 0.55))
		# Support turns a district red: faint at a foothold, strong once it's a red district.
		var share := clampf(Growth.support_of(d["id"]) / 50.0, 0.0, 1.0)
		if share > 0.0:
			draw_rect(r, Color(0.78, 0.12, 0.1, 0.05 + 0.4 * share))
		draw_rect(r, Color(1, 1, 1, 0.06), false, 4.0)
		if Growth.support_of(d["id"]) >= 50.0:
			draw_rect(r.grow(-4), Color(0.9, 0.2, 0.15, 0.7), false, 6.0)
	var river: Dictionary = map_data["river"]
	draw_polyline(_points(river["points"]), Color("#1c2a32"), float(river["width"]) + 14.0)
	draw_polyline(_points(river["points"]), Color(river["colour"]), float(river["width"]))
	_draw_ripples(_points(river["points"]), float(river["width"]))
	var half := float(map_data.get("walk", {}).get("road_half_width", 26))
	for road in map_data["roads"]:
		draw_polyline(_points(road["points"]), Color("#1d1c1a"), half * 2.0 + 10.0)
	for road in map_data["roads"]:
		draw_polyline(_points(road["points"]), Color("#6a665d"), half * 2.0 + 2.0)
	for road in map_data["roads"]:
		var pts := _points(road["points"])
		draw_polyline(pts, Color("#4d4a44"), half * 2.0 - 8.0)
		_draw_dashes(pts)
	for lm in map_data["landmarks"]:
		var r := _rect(lm["rect"])
		var kind: String = lm.get("kind", "building")
		var fill := Color("#5e5a52")
		var title: String = lm["name"]
		if kind == "housing":
			fill = Color("#4f4a44")
		elif kind == "player_home":
			fill = Color("#5a2a26")
		elif kind == "office":
			fill = Color("#7a201b") if Growth.has_office() else Color("#4a4640")
			title = lm.get("name_when_rented", title) if Growth.has_office() else title
		draw_rect(r.grow(6).intersection(Rect2(r.position + Vector2(6, 6), r.size)), Color(0, 0, 0, 0.35))
		draw_rect(r, fill)
		draw_texture_rect(_roof, r, true, Color(1, 1, 1, 0.35))
		draw_rect(r, Color("#1a1917"), false, 6.0)
		var door := door_of(lm)
		var frame := Color("#e05a4f") if kind == "player_home" or (kind == "office" and Growth.has_office()) else Color("#c9a45c")
		draw_rect(Rect2(door + Vector2(-14, -30), Vector2(28, 30)), frame)
		draw_rect(Rect2(door + Vector2(-10, -26), Vector2(20, 26)), Color("#3b2414"))
		draw_rect(Rect2(door + Vector2(-20, 0), Vector2(40, 6)), Color("#c9a45c"))
		draw_string(font, r.position + Vector2(8, r.size.y / 2 + 8), title, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16, 18, Color("#e8e0cf"))
	for p in Game.posters_up:
		var at := Vector2(p["x"], p["y"])
		draw_rect(Rect2(at - Vector2(7, 9), Vector2(14, 18)), Color("#c4302b"))
		draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 3)), Color("#f2ead8"))
	for d in map_data["districts"]:
		if d["id"] in marked_ids:
			var r := _rect(d["rect"])
			draw_rect(r, Color(1.0, 0.81, 0.42, 0.18))
			draw_rect(r.grow(-5), Color("#ffcf6b"), false, 10.0)
	for d in map_data["districts"]:
		var r := _rect(d["rect"])
		draw_string(font, r.position + Vector2(16, 40), d["name"].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 32, 26, Color(1, 1, 1, 0.35))
		var sup := Growth.support_of(d["id"])
		var tag := "%d%% support" % roundi(sup)
		var m := Growth.milestone_name(d["id"])
		if m != "":
			tag += " · " + m
		draw_string(font, r.position + Vector2(16, 70), tag, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 32, 22,
			Color(1.0, 0.55, 0.5, 0.75) if sup >= 10.0 else Color(1, 1, 1, 0.3))
	if not Growth.campaign.is_empty():
		var d := district_by_id(Growth.campaign["district"])
		if not d.is_empty():
			_draw_flag(_rect(d["rect"]).get_center())
	_draw_fog()


func _make_textures() -> void:
	## Small generated textures so surfaces aren't flat. Swap for pixel art later.
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 0.35
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for x in 64:
		for y in 64:
			var v := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var speck := 1.0 if rng.randf() < 0.04 else 0.0
			img.set_pixel(x, y, Color(v * 0.25 + speck * 0.3, v * 0.24 + speck * 0.3, v * 0.2 + speck * 0.25, 0.12 + 0.18 * v + speck * 0.2))
	_grain = ImageTexture.create_from_image(img)
	var roof := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	for x in 24:
		for y in 24:
			var line := (y % 8 == 0) or ((x + (y / 8) * 6) % 12 == 0 and y % 8 != 0)
			roof.set_pixel(x, y, Color(0, 0, 0, 0.55) if line else Color(1, 1, 1, 0.05 * float((x * 7 + y * 3) % 5)))
	_roof = ImageTexture.create_from_image(roof)
	var pts := walk.boundary
	_wisps = []
	if pts.size() >= 3:
		var centre := _poly_centre(pts)
		for i in 90:
			var v: Vector2 = pts[rng.randi() % pts.size()]
			var dir := (v - centre).normalized()
			_wisps.append([v + dir * rng.randf_range(-20.0, 160.0) + dir.orthogonal() * rng.randf_range(-60.0, 60.0), rng.randf_range(50.0, 130.0)])


func _poly_centre(pts: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in pts:
		c += p
	return c / float(pts.size())


func _draw_dashes(pts: PackedVector2Array) -> void:
	## A faded centre line on each road.
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var length := a.distance_to(b)
		var dir := (b - a) / maxf(length, 0.001)
		var t := 10.0
		while t + 18.0 < length:
			draw_line(a + dir * t, a + dir * (t + 18.0), Color(0.85, 0.8, 0.6, 0.25), 3.0)
			t += 40.0


func _draw_ripples(pts: PackedVector2Array, width: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var dir := (b - a).normalized()
		var n := int(a.distance_to(b) / 26.0)
		for k in n:
			var at := a.lerp(b, float(k) / maxf(n, 1)) + dir.orthogonal() * rng.randf_range(-width * 0.35, width * 0.35)
			draw_line(at, at + dir * rng.randf_range(6.0, 14.0), Color(0.75, 0.85, 0.9, 0.22), 2.0)


func _draw_fog() -> void:
	## Past the edge of the playable area the city fades into fog.
	var pts := walk.boundary
	if pts.size() < 3:
		return
	var fog := Color(map_data.get("boundary", {}).get("fog_colour", "#15140f"))
	var clear := Color(fog, 0.0)
	var solid := Color(fog, 0.97)
	var centre := _poly_centre(pts)
	var n := pts.size()
	for i in n:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		var da := (a - centre).normalized()
		var db := (b - centre).normalized()
		var a0 := a - da * 50.0
		var b0 := b - db * 50.0
		var a1 := a + da * 170.0
		var b1 := b + db * 170.0
		draw_polygon(PackedVector2Array([a0, b0, b1, a1]), PackedColorArray([clear, clear, solid, solid]))
		draw_colored_polygon(PackedVector2Array([a1, b1, b1 + db * 4000.0, a1 + da * 4000.0]), solid)
	for w in _wisps:
		for k in 4:
			draw_circle(w[0], w[1] * (1.0 - k * 0.2), Color(fog.lightened(0.1), 0.06))


func _draw_flag(at: Vector2) -> void:
	## A red flag marks where the current campaign is being fought.
	draw_line(at + Vector2(0, 30), at + Vector2(0, -60), Color("#2a2420"), 6.0)
	draw_colored_polygon(PackedVector2Array([at + Vector2(3, -60), at + Vector2(60, -46), at + Vector2(3, -30)]), Color("#d4302a"))
	draw_circle(at + Vector2(0, 30), 10, Color("#2a2420"))
	draw_string(ThemeDB.fallback_font, at + Vector2(-80, 60), "CAMPAIGN", HORIZONTAL_ALIGNMENT_CENTER, 160, 22, Color("#ffd2c8"))


func district_centre(id: String) -> Vector2:
	var d := district_by_id(id)
	return _rect(d["rect"]).get_center() if not d.is_empty() else Vector2.ZERO


func _rect(a: Array) -> Rect2:
	return Rect2(a[0], a[1], a[2], a[3])


func _points(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in arr:
		out.append(Vector2(p[0], p[1]))
	return out
