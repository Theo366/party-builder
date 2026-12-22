extends RefCounted
## Where people can walk. Buildings and the river are blocked; roads are walkable
## everywhere, so where a road crosses the river it acts as a bridge. Roads are
## also cheaper, so paths, and residents, prefer to follow the streets.

var cell := 20
var astar := AStarGrid2D.new()        # prefers roads: used by residents
var astar_direct := AStarGrid2D.new() # no road preference: used by the player
var map_data: Dictionary
var _road_cells: Array[Vector2i] = []
var _buildings: Array[Rect2] = []
var _roads: Array = []
var _river := PackedVector2Array()
var _river_half := 23.0
var _road_half := 16.0
var _size := Vector2.ZERO
var boundary := PackedVector2Array()        # edge of the playable area
var _boundary_inner := PackedVector2Array() # a little inside it, for the body and the grid


func build(data: Dictionary) -> void:
	map_data = data
	var walk: Dictionary = data.get("walk", {})
	cell = int(walk.get("cell", 20))
	var size: Array = data["size"]
	_size = Vector2(size[0], size[1])
	for g in [astar, astar_direct]:
		g.region = Rect2i(0, 0, int(size[0]) / cell, int(size[1]) / cell)
		g.cell_size = Vector2(cell, cell)
		g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		g.update()
	var road_half := float(walk.get("road_half_width", 16))
	var off_road := float(walk.get("off_road_cost", 3.0))
	var river: Dictionary = data["river"]
	var river_pts := _points(river["points"])
	_road_half = road_half
	_river = river_pts
	_river_half = float(river["width"]) / 2.0
	# The grid is a little more cautious than the exact shapes, so paths stay clear.
	var river_half := _river_half + 14.0
	var buildings: Array[Rect2] = []
	for lm in data["landmarks"]:
		var a: Array = lm["rect"]
		_buildings.append(Rect2(a[0], a[1], a[2], a[3]))
		buildings.append(Rect2(a[0], a[1], a[2], a[3]).grow(6))
	var roads: Array = []
	for road in data["roads"]:
		roads.append(_points(road["points"]))
	_roads = roads
	boundary = _points(data.get("boundary", {}).get("points", []))
	if boundary.size() >= 3:
		var shrunk := Geometry2D.offset_polygon(boundary, -14.0)
		_boundary_inner = shrunk[0] if not shrunk.is_empty() else boundary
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
			if not blocked and not inside_boundary(p):
				blocked = true
			if blocked:
				astar.set_point_solid(id, true)
				astar_direct.set_point_solid(id, true)
			elif on_road:
				_road_cells.append(id)
			else:
				astar.set_point_weight_scale(id, off_road)


func to_cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x) / cell, 0, astar.region.size.x - 1), clampi(int(p.y) / cell, 0, astar.region.size.y - 1))


func to_world(c: Vector2i) -> Vector2:
	return Vector2(c.x * cell + cell / 2.0, c.y * cell + cell / 2.0)


func inside_boundary(p: Vector2) -> bool:
	if _boundary_inner.size() < 3:
		return true
	return Geometry2D.is_point_in_polygon(p, _boundary_inner)


func is_walkable(p: Vector2, radius: float = 0.0) -> bool:
	## Exact test against the real shapes: smooth edges, no staircase.
	if p.x < radius or p.y < radius or p.x > _size.x - radius or p.y > _size.y - radius:
		return false
	if not inside_boundary(p):
		return false
	for b in _buildings:
		if b.grow(radius).has_point(p):
			return false
	if _distance_to_polyline(p, _river) <= _river_half + radius:
		for pts in _roads:
			if _distance_to_polyline(p, pts) <= _road_half:
				return true
		return false
	return true


func _cell_open(c: Vector2i) -> bool:
	return astar.region.has_point(c) and not astar.is_point_solid(c)


func nearest_walkable(p: Vector2) -> Vector2:
	if _cell_open(to_cell(p)) and is_walkable(p, 8.0):
		return p
	var c := to_cell(p)
	for r in range(1, 30):
		for dx in range(-r, r + 1):
			for dy in [-r, r]:
				for cand in [Vector2i(c.x + dx, c.y + dy), Vector2i(c.x + dy, c.y + dx)]:
					if _cell_open(cand):
						return to_world(cand)
	return p


func find_path(from: Vector2, to: Vector2, prefer_roads: bool = true) -> PackedVector2Array:
	## World-space waypoints around obstacles, smoothed so the walk goes in straight
	## lines wherever it can instead of cell by cell.
	var grid := astar if prefer_roads else astar_direct
	var goal := nearest_walkable(to)
	var cells := grid.get_id_path(to_cell(nearest_walkable(from)), to_cell(goal))
	var raw := PackedVector2Array()
	for c in cells:
		raw.append(to_world(c))
	if raw.size() > 0:
		raw[raw.size() - 1] = goal
	if prefer_roads:
		return raw
	return _smooth(from, raw)


func _smooth(from: Vector2, raw: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var current := from
	var i := 0
	while i < raw.size():
		var far := i
		for j in range(raw.size() - 1, i, -1):
			if clear_line(current, raw[j]):
				far = j
				break
		out.append(raw[far])
		current = raw[far]
		i = far + 1
	return out


func clear_line(a: Vector2, b: Vector2, radius: float = 10.0) -> bool:
	var steps := int(a.distance_to(b) / 10.0) + 1
	for k in range(1, steps + 1):
		if not is_walkable(a.lerp(b, float(k) / steps), radius):
			return false
	return true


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
