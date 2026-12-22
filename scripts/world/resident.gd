extends "res://scripts/world/person.gd"
## A resident with a daily routine. They leave home in the morning, stand outside
## for a while, walk the streets of their district, sometimes visit a building,
## and head home between 18:00 and 22:30. They only appear or vanish at doors.

enum State { INSIDE, WALKING, LINGER }
enum Goal { LINGER, ENTER, HOME }

var data: Dictionary
var district: Dictionary
var city: Node2D
var frozen := false
var state := State.LINGER
var home_door := Vector2.ZERO
var _inside_door := Vector2.ZERO
var _until := 0.0                 # game minute when the current state ends
var _path := PackedVector2Array()
var _goal := Goal.LINGER
var _target_door := Vector2.ZERO
var _wake_hour := 8.0
var _bed_hour := 20.0
var _rng := RandomNumberGenerator.new()
var _last_minutes := 0.0


func setup(resident_data: Dictionary, home_district: Dictionary, city_map: Node2D) -> void:
	data = resident_data
	district = home_district
	city = city_map
	_rng.seed = hash(data["id"])
	add_to_group("residents")
	label_text = data["name"].split(" ")[0]
	body_colour = Color(Data.layers.get(data["layer"], {}).get("colour", "#cccccc"))
	home_door = city.home_door_of(data)
	_last_minutes = Game.game_minutes
	var night: Dictionary = Data.config["night"]
	var wake: Array = night["residents_wake_between"]
	_wake_hour = _rng.randf_range(float(wake[0]), float(wake[1]))
	# Leave enough time to walk home before the "home by" time.
	_bed_hour = _rng.randf_range(_hours(night["residents_home_from"]), _hours(night["residents_home_by"]) - 0.75)
	if _is_bedtime() or _rng.randf() < 0.4:
		_enter(home_door, Game.game_minutes + _rng.randf_range(0.0, 120.0))
	else:
		position = city.walk.street_point_in(district, _rng)
		_linger()
	refresh()


func refresh() -> void:
	accent = Color("#d4302a") if Game.is_member(data["id"]) else Color.TRANSPARENT
	queue_redraw()


func can_be_tapped() -> bool:
	return state != State.INSIDE


func _hours(text: String) -> float:
	var parts := text.split(":")
	return float(parts[0]) + float(parts[1]) / 60.0


func _area() -> Rect2:
	var a: Array = district["rect"]
	return Rect2(a[0], a[1], a[2], a[3]).grow(-30)


func _cfg() -> Dictionary:
	return Data.config["residents"]


func _range_minutes(key: String) -> float:
	var r: Array = _cfg()[key]
	return _rng.randf_range(float(r[0]), float(r[1])) * 60.0


func _is_bedtime() -> bool:
	var h := Game.hour_of_day()
	return h >= _bed_hour or h < _wake_hour


func _enter(door: Vector2, until: float) -> void:
	state = State.INSIDE
	_inside_door = door
	position = door
	_until = until
	visible = false


func _leave_building() -> void:
	position = city.walk.nearest_walkable(_inside_door + Vector2(0, 14))
	visible = true
	_linger()


func _linger() -> void:
	state = State.LINGER
	_until = Game.game_minutes + _range_minutes("linger_hours")


func _walk_to(point: Vector2, goal: Goal) -> void:
	_goal = goal
	_target_door = point
	_path = city.walk.find_path(position, point)
	state = State.WALKING


func _spread(delta: float) -> void:
	## People keep a little distance instead of standing on top of each other.
	var push := Vector2.ZERO
	for other in get_tree().get_nodes_in_group("residents"):
		if other == self or other.state == State.INSIDE:
			continue
		var away: Vector2 = position - other.position
		var d := away.length()
		if d < 30.0:
			push += (away / maxf(d, 0.1) if d > 0.1 else Vector2.from_angle(_rng.randf() * TAU)) * (30.0 - d)
	if push == Vector2.ZERO:
		return
	var step := push.limit_length(40.0) * delta * 3.0
	if city.walk.is_walkable(position + step, 6.0):
		position += step


func _process(delta: float) -> void:
	if frozen or Game.is_clock_paused():
		return
	if state != State.INSIDE:
		_spread(delta)
	var bedtime := _is_bedtime()
	var jumped := Game.game_minutes - _last_minutes > 120.0
	_last_minutes = Game.game_minutes
	if jumped and bedtime and not (state == State.INSIDE and _inside_door == home_door):
		# Hours passed at once (reading, postering): they are already home.
		_enter(home_door, Game.game_minutes)
		return
	match state:
		State.INSIDE:
			if bedtime:
				if _inside_door != home_door:
					_leave_building()
					_walk_to(home_door, Goal.HOME)
			elif Game.game_minutes >= _until:
				_leave_building()
		State.LINGER:
			if bedtime:
				_walk_to(home_door, Goal.HOME)
			elif Game.game_minutes >= _until:
				var doors: Array = city.doors_for(district)
				if _rng.randf() < float(_cfg()["visit_building_chance"]) and not doors.is_empty():
					_walk_to(doors[_rng.randi() % doors.size()], Goal.ENTER)
				else:
					_walk_to(city.walk.street_point_in(district, _rng), Goal.LINGER)
		State.WALKING:
			if bedtime and _goal != Goal.HOME:
				_walk_to(home_door, Goal.HOME)
				return
			if _follow_path(delta):
				match _goal:
					Goal.HOME:
						_enter(home_door, Game.game_minutes)
					Goal.ENTER:
						_enter(_target_door, Game.game_minutes + _range_minutes("inside_hours"))
					Goal.LINGER:
						_linger()


func _follow_path(delta: float) -> bool:
	## Walks along the path; returns true on arrival. Faster when the clock runs faster.
	var step := float(_cfg()["walk_speed"]) * Game.current_speed() * delta
	while step > 0.0 and _path.size() > 0:
		var to := _path[0] - position
		if to.length() <= step:
			position = _path[0]
			step -= to.length()
			_path.remove_at(0)
		else:
			position += to.normalized() * step
			step = 0.0
	return _path.is_empty()
