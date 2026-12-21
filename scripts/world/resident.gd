extends "res://scripts/world/person.gd"
## A resident who wanders their district and goes in and out of its buildings.
## They only ever vanish or appear at a building's door, never in the open street.

signal went_inside

enum State { OUTSIDE, GOING_IN, INSIDE }

var data: Dictionary
var district: Dictionary
var city: Node2D
var frozen := false
var state := State.OUTSIDE
var _target := Vector2.ZERO
var _wait := 0.0
var _timer := 0.0
var _door := Vector2.ZERO
var _rng := RandomNumberGenerator.new()


func setup(resident_data: Dictionary, home_district: Dictionary, city_map: Node2D) -> void:
	data = resident_data
	district = home_district
	city = city_map
	_rng.seed = hash(data["id"])
	label_text = data["name"].split(" ")[0]
	body_colour = Color(Data.layers.get(data["layer"], {}).get("colour", "#cccccc"))
	_door = _pick_door()
	if _rng.randf() < float(_cfg()["start_inside_share"]):
		position = _door
		_go_inside()
	else:
		position = city.random_point_in(district, _rng)
		_start_outside()
	refresh()


func refresh() -> void:
	accent = Color("#d4302a") if Game.is_member(data["id"]) else Color.TRANSPARENT
	queue_redraw()


func can_be_tapped() -> bool:
	return state != State.INSIDE


func _cfg() -> Dictionary:
	return Data.config["indoors"]


func _range(key: String) -> float:
	var r: Array = _cfg()[key]
	return _rng.randf_range(float(r[0]), float(r[1]))


func _pick_door() -> Vector2:
	var doors: Array = city.doors_for(district)
	return doors[_rng.randi() % doors.size()]


func _start_outside() -> void:
	state = State.OUTSIDE
	visible = true
	_timer = _range("outside_seconds")
	_target = position


func _go_inside() -> void:
	state = State.INSIDE
	visible = false
	_timer = _range("inside_seconds")
	went_inside.emit()


func _process(delta: float) -> void:
	if frozen or Game.is_clock_paused():
		return
	match state:
		State.INSIDE:
			_timer -= delta
			if _timer <= 0.0:
				position = _door + Vector2(0, 12)
				_start_outside()
		State.GOING_IN:
			if _walk_towards(_door, delta):
				_go_inside()
		State.OUTSIDE:
			_timer -= delta
			if _timer <= 0.0:
				_door = _pick_door()
				state = State.GOING_IN
				return
			if _wait > 0.0:
				_wait -= delta
			elif _walk_towards(_target, delta):
				_target = city.random_point_in(district, _rng)
				_wait = _rng.randf_range(1.0, 4.0)


func _walk_towards(point: Vector2, delta: float) -> bool:
	## Returns true on arrival.
	var to := point - position
	if to.length() < 4.0:
		return true
	position += to.normalized() * minf(50.0 * delta, to.length())
	return false
