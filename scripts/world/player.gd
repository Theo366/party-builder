extends "res://scripts/world/person.gd"
## The player's character. Moves like someone on a bike: speeds up gradually,
## slows down faster, and can't pass through buildings or water. Tapping walks
## along a path around obstacles; the joystick steers directly.

signal arrived_at_resident(resident: Node2D)
signal arrived_home

var walk: RefCounted              # the city's walking grid
var target_resident: Node2D = null
var joystick_vector := Vector2.ZERO
var velocity := Vector2.ZERO
var auto_pilot := false           # true while walking home at night
var _path := PackedVector2Array()


func _ready() -> void:
	body_colour = Color("#b3261e")
	label_text = "You"


func max_speed() -> float:
	var s := float(Data.config.get("player_speed", 140))
	if "bike" in Game.player.get("perks", []):
		s *= float(Data.config.get("bike_speed_multiplier", 3))
	return s * Game.pct("walk_pct")


func walk_to(point: Vector2) -> void:
	if auto_pilot:
		return
	target_resident = null
	_path = walk.find_path(position, point, false)


func walk_to_resident(resident: Node2D) -> void:
	if auto_pilot:
		return
	target_resident = resident
	_path = walk.find_path(position, resident.position, false)


func go_home(door: Vector2) -> void:
	auto_pilot = true
	target_resident = null
	_path = walk.find_path(position, door, false)


func stop() -> void:
	_path = PackedVector2Array()
	target_resident = null


func _process(delta: float) -> void:
	if Game.is_clock_paused() or not visible:
		return
	var desired := Vector2.ZERO
	var talk_distance := float(Data.config.get("talk_distance", 70))
	if joystick_vector.length() > 0.1 and not auto_pilot:
		stop()
		desired = joystick_vector.limit_length(1.0) * max_speed()
	elif target_resident != null:
		if not target_resident.can_be_tapped():
			stop()
		elif position.distance_to(target_resident.position) <= talk_distance:
			var r := target_resident
			stop()
			velocity = Vector2.ZERO
			arrived_at_resident.emit(r)
		else:
			# Residents move, so re-plan the path now and then.
			if _path.is_empty() or _path[_path.size() - 1].distance_to(target_resident.position) > 60.0:
				_path = walk.find_path(position, target_resident.position, false)
			desired = _steer()
	elif not _path.is_empty():
		desired = _steer()
		if _path.is_empty() and auto_pilot:
			auto_pilot = false
			velocity = Vector2.ZERO
			arrived_home.emit()
			return
	_apply_velocity(desired, delta)


func _steer() -> Vector2:
	## Head for the next waypoint, slowing down before the last one.
	while _path.size() > 0 and position.distance_to(_path[0]) < (24.0 if _path.size() > 1 else 10.0):
		_path.remove_at(0)
	if _path.is_empty():
		return Vector2.ZERO
	var to := _path[0] - position
	var speed := max_speed()
	if _path.size() == 1 and Data.config["movement"].get("ramping", false):
		var decel := float(Data.config["movement"]["deceleration"])
		speed = minf(speed, sqrt(2.0 * decel * to.length()) + 20.0)
	return to.normalized() * speed


func _apply_velocity(desired: Vector2, delta: float) -> void:
	var m: Dictionary = Data.config["movement"]
	if not m.get("ramping", false):
		velocity = desired
		if _path.size() == 1:
			velocity = velocity.limit_length(position.distance_to(_path[0]) / maxf(delta, 0.001))
	var rate := float(m["acceleration"]) if desired.length() > velocity.length() else float(m["deceleration"])
	if m.get("ramping", false):
		velocity = velocity.move_toward(desired, rate * delta)
	if velocity.length() < 1.0:
		velocity = Vector2.ZERO
		return
	var step := velocity * delta
	var r := float(Data.config["walk"]["body_radius"])
	var next := position + step
	if walk.is_walkable(next, r):
		position = next
		return
	# Blocked: slide along the edge instead of stopping dead.
	for dir in [Vector2(step.x, 0), Vector2(0, step.y), step.rotated(0.6), step.rotated(-0.6)]:
		if dir.length() > 0.01 and walk.is_walkable(position + dir, r):
			position += dir
			velocity = velocity.project(dir.normalized()) if dir.length() > 0.0 else Vector2.ZERO
			return
	velocity = Vector2.ZERO
