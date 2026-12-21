extends Node2D
## Builds the game world from data and connects the map, the player and the menus.

const CityMap = preload("res://scripts/world/city_map.gd")
const Player = preload("res://scripts/world/player.gd")
const Resident = preload("res://scripts/world/resident.gd")
const Hud = preload("res://scripts/ui/hud.gd")

const TAP_RADIUS := 50.0

var city: Node2D
var player: Node2D
var hud: CanvasLayer
var residents: Array = []


func _ready() -> void:
	city = CityMap.new()
	add_child(city)
	city.setup(Data.city_map)

	for r in Data.residents:
		var node: Node2D = Resident.new()
		add_child(node)
		node.setup(r, city.district_by_id(r["district"]), city)
		residents.append(node)

	player = Player.new()
	add_child(player)
	player.bounds = Rect2(Vector2.ZERO, city.map_size())
	_place_player_at_start()
	player.arrived_at_resident.connect(_on_arrived_at_resident)

	var camera := Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(city.map_size().x)
	camera.limit_bottom = int(city.map_size().y)
	player.add_child(camera)

	hud = Hud.new()
	add_child(hud)
	hud.joystick_moved.connect(func(v): player.joystick_vector = v)
	hud.settings.new_run_requested.connect(_on_new_run_requested)
	hud.start.perk_chosen.connect(_on_perk_chosen)
	Game.members_changed.connect(_refresh_residents)
	hud.organise.pick_area_requested.connect(_start_picking_area)
	hud.area_bar.confirmed.connect(_on_area_confirmed)
	hud.area_bar.cancelled.connect(_stop_picking_area)

	if not Game.has_started:
		hud.start.open_choice()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if hud.any_panel_open():
		return
	var point := get_global_mouse_position()
	if hud.area_bar.is_open():
		hud.area_bar.set_area(point, city.district_at(point))
		city.show_area(point, float(Game.poster_cfg()["area_radius"]))
		return
	var tapped := _resident_near(point)
	if tapped:
		player.walk_to_resident(tapped)
	elif Game.control_mode == "tap":
		player.walk_to(point)


func _resident_near(point: Vector2) -> Node2D:
	var best: Node2D = null
	var best_distance := TAP_RADIUS
	for r in residents:
		var d: float = (r.position + Vector2(0, -12)).distance_to(point)
		if d < best_distance:
			best_distance = d
			best = r
	return best


func _on_arrived_at_resident(resident: Node2D) -> void:
	if not hud.any_panel_open():
		hud.conversation.open_for(resident)


func _start_picking_area() -> void:
	player.stop()
	hud.area_bar.open_bar()


func _stop_picking_area() -> void:
	city.show_area(null, 0.0)


func _on_area_confirmed(centre: Vector2, district: Dictionary) -> void:
	_stop_picking_area()
	var report: Dictionary = Game.go_postering(centre, district)
	var text := "Your crew put up %d posters in %s." % [report["placed"], district["name"]]
	if report["fined"]:
		text += " The police caught you and fined the party £%d." % int(Game.poster_cfg()["police_fine"])
	hud.show_notice(text)


func _on_new_run_requested() -> void:
	Game.delete_save()
	Game.has_started = false
	Game.reset_state("")
	hud.start.open_choice()


func _on_perk_chosen(perk_id: String) -> void:
	Game.start_new_run(perk_id)
	_place_player_at_start()
	_refresh_residents()


func _place_player_at_start() -> void:
	var start: Array = Data.city_map.get("player_start", [0, 0])
	player.position = Vector2(start[0], start[1])
	player.stop()


func _refresh_residents() -> void:
	for r in residents:
		r.refresh()
