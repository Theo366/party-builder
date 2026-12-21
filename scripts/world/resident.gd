extends "res://scripts/world/person.gd"
## A resident wandering around their home district.

var data: Dictionary
var district: Dictionary
var city: Node2D
var _target := Vector2.ZERO
var _wait := 0.0
var _rng := RandomNumberGenerator.new()
var frozen := false


func setup(resident_data: Dictionary, home_district: Dictionary, city_map: Node2D) -> void:
	data = resident_data
	district = home_district
	city = city_map
	_rng.seed = hash(data["id"])
	position = city.random_point_in(district, _rng)
	_target = position
	label_text = data["name"].split(" ")[0]
	body_colour = Color(Data.layers.get(data["layer"], {}).get("colour", "#cccccc"))
	refresh()


func refresh() -> void:
	accent = Color("#d4302a") if Game.is_member(data["id"]) else Color.TRANSPARENT
	queue_redraw()


func _process(delta: float) -> void:
	if frozen or Game.is_clock_paused():
		return
	if _wait > 0.0:
		_wait -= delta
		return
	var to := _target - position
	if to.length() < 4.0:
		_target = city.random_point_in(district, _rng)
		_wait = _rng.randf_range(1.0, 4.0)
	else:
		position += to.normalized() * minf(40.0 * delta, to.length())
