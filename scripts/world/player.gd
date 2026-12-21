extends "res://scripts/world/person.gd"
## The player's character: walks to a tapped point or follows the joystick.

signal arrived_at_resident(resident: Node2D)

var target_point = null           # Vector2 or null
var target_resident: Node2D = null
var joystick_vector := Vector2.ZERO
var bounds := Rect2(0, 0, 2000, 2000)


func _ready() -> void:
	body_colour = Color("#b3261e")
	label_text = "You"


func speed() -> float:
	var s := float(Data.config.get("player_speed", 200))
	if Game.player.get("perk", "") == "bike":
		s *= float(Data.config.get("bike_speed_multiplier", 5))
	return s


func walk_to(point: Vector2) -> void:
	target_resident = null
	target_point = point


func walk_to_resident(resident: Node2D) -> void:
	target_resident = resident
	target_point = null


func stop() -> void:
	target_point = null
	target_resident = null


func _process(delta: float) -> void:
	if Game.is_clock_paused():
		return
	var talk_distance := float(Data.config.get("talk_distance", 70))
	var move := Vector2.ZERO
	if joystick_vector.length() > 0.1:
		stop()
		move = joystick_vector
	elif target_resident != null and not target_resident.can_be_tapped():
		stop()
	elif target_resident != null:
		var to := target_resident.position - position
		if to.length() <= talk_distance:
			var r := target_resident
			stop()
			arrived_at_resident.emit(r)
		else:
			move = to.normalized()
	elif target_point != null:
		var to: Vector2 = target_point - position
		if to.length() < 6.0:
			stop()
		else:
			move = to.normalized()
	if move != Vector2.ZERO:
		var step := move * speed() * delta
		if target_point != null and step.length() > position.distance_to(target_point):
			position = target_point
		else:
			position += step
		position = position.clamp(bounds.position, bounds.end)
