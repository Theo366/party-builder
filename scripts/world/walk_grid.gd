extends RefCounted
## Where people can walk. Buildings and the river are blocked; roads are walkable
## everywhere, so where a road crosses the river it acts as a bridge. Roads are
## also cheaper, so paths, and residents, prefer to follow the streets.

var cell := 20
var astar := AStarGrid2D.new()
var map_data: Dictionary
var _road_cells: Array[Vector2i] = []


func build(data: Dictionary) -> void:
	map_data = data
	var walk: Dictionary = data.get("walk", {})
	cell = int(walk.get("cell", 20))
	var size: Array = data["size"]
	astar.region = Rect2i(0, 0, int(size[0]) / cell, int(size[1]) / cell)
	astar.cell_size = Vector2(cell, cell)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	var road_half := float(walk.get("road_half_width", 16))
	var off_road := float(walk.get("off_road_cost", 3.0))
	var river: Dictionary = data["river"]
	var river_pts := _points(river["points"])
	var river_half := float(river["width"]) / 2.0 + 6.0
	var buildings: Array[Rect2] = []
	for lm in data["landmarks"]:
		var a: Array = lm["rect"]
		buildings.append(Rect2(a[0], a[1], a[2], a[3]).grow(-2))
	var roads: Array = []
	for road in data["roads"]:
		roads.append(_points(road["points"]))
	for x in astar.region.size.x:
		for y in astar.region.size.y:
			var id := Vector2i(x, y)
			var p := Vector2(x * cell + cell / 2.0, y * cell + cell / 2.0)
			var on_road := false
			for pts in roads:
				if _distance_to_polyline(p, pts) <= road_half:
					on_road = true
					break
			var blocked := false
			for b in buildings:
				if b.has_point(p):
					blocked = true
					break
			if not blocked and not on_road and _distance_to_polyline(p, river_pts) <= river_half:
				blocked = true
			if blocked:
				astar.set_point_solid(id, true)
			elif on_road:
				_road_cells.append(id)
			else:
				astar.set_point_weight_scale(id, off_road)


func to_cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x) / cell, 0, astar.region.size.x - 1), clampi(int(p.y) / cell, 0, astar.region.size.y - 1))


func to_world(c: Vector2i) -> Vector2:
	return Vector2(c.x * cell + cell / 2.0, c.y * cell + cell / 2.0)


func is_walkable(p: Vector2) -> bool:
	if not astar.region.has_point(Vector2i(int(p.x) / cell, int(p.y) / cell)) or p.x < 0 or p.y < 0:
		return false
	return not astar.is_point_solid(to_cell(p))


func nearest_walkable(p: Vector2) -> Vector2:
	if is_walkable(p):
		return p
	var c := to_cell(p)
	for r in range(1, 30):
		for dx in range(-r, r + 1):
			for dy in [-r, r]:
				for cand in [Vector2i(c.x + dx, c.y + dy), Vector2i(c.x + dy, c.y + dx)]:
					if astar.region.has_point(cand) and not astar.is_point_solid(cand):
						return to_world(cand)
	return p


func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	## World-space waypoints from one point to another, around obstacles.
	var a := to_cell(nearest_walkable(from))
	var b := to_cell(nearest_walkable(to))
	var cells := astar.get_id_path(a, b)
	var out := PackedVector2Array()
	for c in cells:
		out.append(to_world(c))
	if out.size() > 0 and is_walkable(to):
		out[out.size() - 1] = to
	return out


func random_street_point(area: Rect2, rng: RandomNumberGenerator) -> Vector2:
	## A random spot on a street inside an area, or any walkable spot there.
	var inside: Array[Vector2i] = []
	for c in _road_cells:
		if area.has_point(to_world(c)):
			inside.append(c)
	if not inside.is_empty():
		return to_world(inside[rng.randi() % inside.size()])
	for i in 40:
		var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		if is_walkable(p):
			return p
	return nearest_walkable(area.get_center())


static func _distance_to_polyline(p: Vector2, pts: PackedVector2Array) -> float:
	var best := INF
	for i in range(pts.size() - 1):
		var q := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
		best = minf(best, p.distance_to(q))
	return best


static func _points(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in arr:
		out.append(Vector2(p[0], p[1]))
	return out
