extends Node2D
## Draws the placeholder city from map data: districts, river, roads, landmarks.
## Real pixel-art tiles will replace this drawing later; the data stays the same.

const WalkGrid = preload("res://scripts/world/walk_grid.gd")

var map_data: Dictionary
var walk := WalkGrid.new()


var marked_ids: Array = []   # districts marked for postering
var _grain: ImageTexture     # speckle laid over the ground
var _roof: ImageTexture      # roof tiles for buildings
var _lawn: ImageTexture      # striped grass for the Backs
var _planks: ImageTexture    # bridge deck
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
		if _in_district(d, point):
			return d
	return {}


func district_poly(d: Dictionary) -> PackedVector2Array:
	## Districts are polygons that between them cover the whole map.
	if d.has("polygon"):
		return _points(d["polygon"])
	var r := _rect(d["rect"])
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


func _in_district(d: Dictionary, point: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(point, district_poly(d))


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
		if lm["name"] != "" and home.begins_with(lm["name"]):
			return door_of(lm)
	var area_d := district_by_id(resident["district"])
	var fallback := []
	for lm in map_data.get("landmarks", []):
		if lm.get("kind", "") != "housing":
			continue
		for street in lm.get("streets", []):
			if street in home:
				return door_of(lm)
		if _in_district(area_d, _rect(lm["rect"]).get_center()):
			fallback.append(door_of(lm))
	if not fallback.is_empty():
		return fallback[0]
	var doors := doors_for(district_by_id(resident["district"]))
	return doors[abs(hash(resident["id"])) % doors.size()]


func doors_for(district: Dictionary) -> Array:
	## Doors of the buildings in a district; the nearest building if it has none.
	var out := []
	for lm in map_data.get("landmarks", []):
		if lm.get("kind", "building") in ["building", "shop"] and _in_district(district, _rect(lm["rect"]).get_center()):
			out.append(door_of(lm))
	if out.is_empty():
		var best := Vector2.ZERO
		var best_d := INF
		var centre := district_centre(district.get("id", ""))
		for lm in map_data.get("landmarks", []):
			var d := _rect(lm["rect"]).get_center().distance_to(centre)
			if d < best_d:
				best_d = d
				best = door_of(lm)
		out.append(best)
	return out


func random_point_in(district: Dictionary, rng: RandomNumberGenerator) -> Vector2:
	var r := _rect(district["rect"]).grow(-40)
	for i in 30:
		var p := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
		if _in_district(district, p) and walk.inside_boundary(p):
			return p
	return district_centre(district.get("id", ""))


func _draw() -> void:
	if map_data.is_empty():
		return
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, map_size()), Color(map_data["ground_colour"]))
	draw_texture_rect(_grain, Rect2(Vector2.ZERO, map_size()), true, Color(1, 1, 1, 0.5))
	for d in map_data["districts"]:
		var poly := district_poly(d)
		draw_colored_polygon(poly, Color(d["colour"]))
		_draw_textured(poly, _grain, Color(1, 1, 1, 0.55))
		if d["id"] == "backs":
			_draw_textured(poly, _lawn, Color(1, 1, 1, 0.9))
		# Support turns a district red: faint at a foothold, strong once it's a red district.
		var share := clampf(Growth.support_of(d["id"]) / 50.0, 0.0, 1.0)
		if share > 0.0:
			draw_colored_polygon(poly, Color(0.78, 0.12, 0.1, 0.05 + 0.4 * share))
		_draw_outline(poly, Color(1, 1, 1, 0.07), 4.0)
		if Growth.support_of(d["id"]) >= 50.0:
			_draw_outline(_inset(poly, 5.0), Color(0.9, 0.2, 0.15, 0.7), 6.0)
	var river: Dictionary = map_data["river"]
	draw_polyline(_points(river["points"]), Color("#1c2a32"), float(river["width"]) + 14.0)
	draw_polyline(_points(river["points"]), Color(river["colour"]), float(river["width"]))
	_draw_ripples(_points(river["points"]), float(river["width"]))
	var half := float(map_data.get("walk", {}).get("road_half_width", 26))
	# Pavement, kerb and asphalt; round joints so junctions look solid.
	for road in map_data["roads"]:
		_draw_thick(_points(road["points"]), Color("#1d1c1a"), half * 2.0 + 10.0)
	for road in map_data["roads"]:
		_draw_thick(_points(road["points"]), Color("#77726a"), half * 2.0 + 2.0)
	for road in map_data["roads"]:
		_draw_kerb_stones(_points(road["points"]), half)
	for road in map_data["roads"]:
		_draw_thick(_points(road["points"]), Color("#4d4a44"), half * 2.0 - 10.0)
	for road in map_data["roads"]:
		_draw_dashes(_points(road["points"]))
	_draw_bridges(half)
	for t in map_data.get("trees", []):
		draw_circle(Vector2(t[0] + 5, t[1] + 6), t[2], Color(0, 0, 0, 0.3))
	for lm in map_data["landmarks"]:
		var r := _rect(lm["rect"])
		var kind: String = lm.get("kind", "building")
		var fill := Color("#5e5a52")
		var title: String = lm["name"]
		if kind == "house" or kind == "shop":
			_draw_small_building(lm, r, kind)
			continue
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
	for t in map_data.get("trees", []):
		var at := Vector2(t[0], t[1])
		var rad: float = t[2]
		draw_circle(at, rad, Color("#24401f"))
		draw_circle(at + Vector2(-rad * 0.2, -rad * 0.25), rad * 0.72, Color("#2f5428"))
		draw_circle(at + Vector2(-rad * 0.35, -rad * 0.4), rad * 0.35, Color("#3d6a32"))
	for p in Game.posters_up:
		var at := Vector2(p["x"], p["y"])
		draw_rect(Rect2(at - Vector2(7, 9), Vector2(14, 18)), Color("#c4302b"))
		draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 3)), Color("#f2ead8"))
	for d in map_data["districts"]:
		if d["id"] in marked_ids:
			var poly := district_poly(d)
			draw_colored_polygon(poly, Color(1.0, 0.81, 0.42, 0.18))
			_draw_outline(_inset(poly, 6.0), Color("#ffcf6b"), 10.0)
	for d in map_data["districts"]:
		var at := district_centre(d["id"]) + Vector2(-160, -20)
		draw_string(font, at + Vector2(2, 2), d["name"].to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 320, 26, Color(0, 0, 0, 0.5))
		draw_string(font, at, d["name"].to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 320, 26, Color(1, 1, 1, 0.45))
		var sup := Growth.support_of(d["id"])
		var tag := "%d%% support" % roundi(sup)
		var m := Growth.milestone_name(d["id"])
		if m != "":
			tag += " · " + m
		draw_string(font, at + Vector2(0, 30), tag, HORIZONTAL_ALIGNMENT_CENTER, 320, 22,
			Color(1.0, 0.55, 0.5, 0.75) if sup >= 10.0 else Color(1, 1, 1, 0.3))
	if not Growth.campaign.is_empty():
		var d := district_by_id(Growth.campaign["district"])
		if not d.is_empty():
			_draw_flag(district_centre(d["id"]) + Vector2(0, -90))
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
	var lawn := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for x in 32:
		for y in 32:
			var v := noise.get_noise_2d(x * 3.0, y * 3.0) * 0.5 + 0.5
			var stripe := 0.06 if (x / 8) % 2 == 0 else 0.0
			lawn.set_pixel(x, y, Color(0.2 + 0.08 * v + stripe, 0.32 + 0.12 * v + stripe, 0.16 + 0.05 * v, 0.5))
	_lawn = ImageTexture.create_from_image(lawn)
	var planks := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for x in 16:
		for y in 16:
			planks.set_pixel(x, y, Color(0, 0, 0, 0.35) if y % 8 == 0 else Color(1, 1, 1, 0.04 * float((x * 5 + y) % 3)))
	_planks = ImageTexture.create_from_image(planks)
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
	if d.is_empty():
		return Vector2.ZERO
	if d.has("site"):
		return Vector2(d["site"][0], d["site"][1])
	return _rect(d["rect"]).get_center()


func _draw_textured(poly: PackedVector2Array, tex: Texture2D, tint: Color) -> void:
	## Fills a polygon with a tiling texture (UVs in world space, repeat on).
	var uvs := PackedVector2Array()
	var size := tex.get_size() * 2.0
	for p in poly:
		uvs.append(p / size)
	draw_colored_polygon(poly, tint, uvs, tex)


func _draw_outline(poly: PackedVector2Array, colour: Color, width: float) -> void:
	if poly.size() < 3:
		return
	var closed := poly.duplicate()
	closed.append(poly[0])
	draw_polyline(closed, colour, width)


func _inset(poly: PackedVector2Array, by: float) -> PackedVector2Array:
	var shrunk := Geometry2D.offset_polygon(poly, -by)
	return shrunk[0] if not shrunk.is_empty() else poly


func _draw_thick(pts: PackedVector2Array, colour: Color, width: float) -> void:
	draw_polyline(pts, colour, width)
	for p in pts:
		draw_circle(p, width / 2.0, colour)


func _draw_kerb_stones(pts: PackedVector2Array, half: float) -> void:
	## Paving slabs along both pavements.
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var length := a.distance_to(b)
		var dir := (b - a) / maxf(length, 0.001)
		var side := dir.orthogonal()
		var t := 0.0
		while t < length:
			for s in [-1.0, 1.0]:
				var at: Vector2 = a + dir * t + side * s * (half - 2.0)
				draw_line(at - side * 4.0, at + side * 4.0, Color(0, 0, 0, 0.22), 2.0)
			t += 22.0


func _draw_bridges(half: float) -> void:
	## Where a road crosses the river: a wide plank deck with railings.
	var river := _points(map_data["river"]["points"])
	var river_w := float(map_data["river"]["width"])
	var deck_half := half + float(map_data.get("walk", {}).get("bridge_extra_half_width", 16))
	for road in map_data["roads"]:
		var pts := _points(road["points"])
		for i in pts.size() - 1:
			for j in river.size() - 1:
				var hit = Geometry2D.segment_intersects_segment(pts[i], pts[i + 1], river[j], river[j + 1])
				if hit == null:
					continue
				var dir: Vector2 = (pts[i + 1] - pts[i]).normalized()
				var side := dir.orthogonal()
				var reach := river_w / 2.0 + 34.0
				var a: Vector2 = hit - dir * reach
				var b: Vector2 = hit + dir * reach
				var deck := PackedVector2Array([a - side * deck_half, b - side * deck_half, b + side * deck_half, a + side * deck_half])
				draw_colored_polygon(PackedVector2Array([deck[0] + Vector2(6, 8), deck[1] + Vector2(6, 8), deck[2] + Vector2(6, 8), deck[3] + Vector2(6, 8)]), Color(0, 0, 0, 0.35))
				draw_colored_polygon(deck, Color("#6b5a44"))
				var uvs := PackedVector2Array()
				for k in 4:
					var rel: Vector2 = deck[k] - hit
					uvs.append(Vector2(rel.dot(side), rel.dot(dir)) / 32.0)
				draw_colored_polygon(deck, Color(1, 1, 1, 1), uvs, _planks)
				for s in [-1.0, 1.0]:
					var r0: Vector2 = a + side * s * (deck_half - 3.0)
					var r1: Vector2 = b + side * s * (deck_half - 3.0)
					draw_line(r0, r1, Color("#2a231b"), 8.0)
					draw_line(r0, r1, Color("#b09a74"), 4.0)
					for k in 7:
						draw_circle(r0.lerp(r1, k / 6.0), 5.0, Color("#3a3026"))


func _draw_small_building(lm: Dictionary, r: Rect2, kind: String) -> void:
	## Plain houses and shops: you walk round them, you don't visit them.
	var seed := absi(hash(str(lm["rect"])))
	var house_roofs := [Color("#5b4136"), Color("#4f4a45"), Color("#5f4b3b"), Color("#44403b")]
	var fill: Color = house_roofs[seed % house_roofs.size()]
	if kind == "shop":
		fill = Color("#4d5552") if seed % 2 == 0 else Color("#55504a")
	draw_rect(Rect2(r.position + Vector2(6, 6), r.size), Color(0, 0, 0, 0.35))
	draw_rect(r, fill)
	draw_texture_rect(_roof, r, true, Color(1, 1, 1, 0.3))
	# A ridge line along the long side.
	if r.size.x >= r.size.y:
		draw_line(Vector2(r.position.x + 6, r.get_center().y), Vector2(r.end.x - 6, r.get_center().y), Color(0, 0, 0, 0.35), 3.0)
	else:
		draw_line(Vector2(r.get_center().x, r.position.y + 6), Vector2(r.get_center().x, r.end.y - 6), Color(0, 0, 0, 0.35), 3.0)
	draw_rect(r, Color("#1a1917"), false, 4.0)
	if kind == "shop":
		# A striped awning over the shop front.
		var aw := Rect2(r.position.x + 8, r.end.y - 12, r.size.x - 16, 12)
		var colours := [Color("#a8433a"), Color("#e8dfcc")] if seed % 3 != 0 else [Color("#3f6f5a"), Color("#e8dfcc")]
		var x := aw.position.x
		var k := 0
		while x < aw.end.x:
			draw_rect(Rect2(x, aw.position.y, minf(10.0, aw.end.x - x), aw.size.y), colours[k % 2])
			x += 10.0
			k += 1
	else:
		var door := door_of(lm)
		draw_rect(Rect2(door + Vector2(-8, -16), Vector2(16, 16)), Color("#2d241c"))


func _rect(a: Array) -> Rect2:
	return Rect2(a[0], a[1], a[2], a[3])


func _points(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in arr:
		out.append(Vector2(p[0], p[1]))
	return out
