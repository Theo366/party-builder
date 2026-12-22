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
		_spawn_resident(r)
	Growth.resident_added.connect(_spawn_resident)
	Growth.residents_removed.connect(_remove_missing_residents)

	player = Player.new()
	add_child(player)
	player.walk = city.walk
	_place_player_at_start()
	player.arrived_at_resident.connect(_on_arrived_at_resident)
	player.arrived_home.connect(_on_arrived_home)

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
	hud.area_bar.marks_changed.connect(func(ids): city.show_marked(ids))
	Game.recruited.connect(_on_recruited)
	var poster_rng := RandomNumberGenerator.new()
	poster_rng.randomize()
	Growth.pick_poster_point = func(d: Dictionary) -> Vector2:
		return city.walk.street_point_in(d, poster_rng) + Vector2(poster_rng.randf_range(-14, 14), poster_rng.randf_range(-14, 14))
	hud.report_shown.connect(_support_pops)

	if not Game.has_started:
		hud.start.open_choice()


func _process(_delta: float) -> void:
	## Night routine: head home at 22:00, fast-forward the night, wake at 07:00.
	if not Game.has_started:
		return
	Game.player_district = city.district_at(player.position).get("id", "")
	if hud.any_panel_open():
		return
	var night: Dictionary = Data.config["night"]
	var h := Game.hour_of_day()
	var is_night := h >= float(night["go_home_hour"]) or h < float(night["wake_hour"])
	if is_night and not Game.sleeping and not player.auto_pilot:
		hud.show_notice("It's late. You head home for the night.")
		Game.walking_home = true
		hud.close_menus()
		player.go_home(city.player_home_door())
	elif not is_night and Game.sleeping:
		Game.sleeping = false
		Game.walking_home = false
		player.visible = true
		player.position = city.walk.nearest_walkable(city.player_home_door() + Vector2(0, 20))
		hud.show_notice("Good morning. " + Game.clock_text())



func _on_arrived_home() -> void:
	Game.walking_home = false
	player.visible = false
	Game.sleeping = true
	hud.show_notice("Home. The night passes quickly...")


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if hud.any_panel_open() or Game.sleeping or player.auto_pilot or Game.buttons_locked():
		return
	var point := get_global_mouse_position()
	if hud.area_bar.is_open():
		hud.area_bar.toggle(city.district_at(point))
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
		if not r.can_be_tapped():
			continue
		var d: float = (r.position + Vector2(0, -12)).distance_to(point)
		if d < best_distance:
			best_distance = d
			best = r
	return best


func _on_arrived_at_resident(resident: Node2D) -> void:
	if hud.any_panel_open():
		return
	var id: String = resident.data["id"]
	if not Game.is_member(id):
		var reason := Game.talk_block_reason(id)
		if reason != "":
			float_text(resident, Data.random_line(reason))
			return
		if Game.roll_refusal(id):
			float_text(resident, Data.random_line("refuse"))
			return
	hud.conversation.open_for(resident)


func float_text(over: Node2D, text: String) -> void:
	## A short line that rises above someone and fades away.
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", Color("#f2ead8"))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(320, 0)
	label.position = over.position + Vector2(-160, -96)
	label.z_index = 10
	add_child(label)
	var tween := create_tween()
	tween.tween_property(label, "position:y", label.position.y - 50.0, 1.8)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 1.8).set_delay(0.6)
	tween.tween_callback(label.queue_free)


func _spawn_resident(r: Dictionary) -> void:
	var node: Node2D = Resident.new()
	add_child(node)
	node.setup(r, city.district_by_id(r["district"]), city)
	residents.append(node)
	if player:
		move_child(player, -1)


func _remove_missing_residents() -> void:
	var kept := []
	for r in residents:
		if Data.residents_by_id.has(r.data["id"]):
			kept.append(r)
		else:
			r.queue_free()
	residents = kept


func _on_recruited(resident_id: String, by: String) -> void:
	## Celebrate the people you win over yourself; comrades' recruits go in the morning report.
	for r in residents:
		if r.data["id"] == resident_id:
			r.refresh()
			if by == "":
				_confetti(r.position + Vector2(0, -20))
	if by == "":
		hud.fanfare("New comrade!", Data.residents_by_id[resident_id]["name"] + " joins the party", "recruit")
		var cam: Camera2D = player.get_child(0)
		var t := create_tween()
		t.tween_property(cam, "zoom", Vector2(1.12, 1.12), 0.12)
		t.tween_property(cam, "zoom", Vector2.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _confetti(at: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.position = at
	p.amount = 60
	p.lifetime = 1.4
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector2(0, -1)
	p.spread = 70.0
	p.initial_velocity_min = 180.0
	p.initial_velocity_max = 380.0
	p.gravity = Vector2(0, 520)
	p.scale_amount_min = 4.0
	p.scale_amount_max = 8.0
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	var g := Gradient.new()
	g.set_color(0, Color("#d4302a"))
	g.add_point(0.5, Color("#ffcf6b"))
	g.set_color(g.get_point_count() - 1, Color("#f2ead8"))
	p.color_initial_ramp = g
	p.z_index = 20
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


func _support_pops(changes: Dictionary) -> void:
	## Overnight support changes float up over each district.
	for id in changes:
		var delta := float(changes[id])
		if absf(delta) < 0.1:
			continue
		var at: Vector2 = city.district_centre(id)
		float_text_at(at, "%+.1f%% support" % delta, Color("#ff8a7a") if delta > 0 else Color("#9a9a9a"))


func float_text_at(at: Vector2, text: String, colour: Color = Color("#f2ead8")) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(320, 0)
	label.position = at + Vector2(-160, -20)
	label.z_index = 10
	add_child(label)
	var tween := create_tween()
	tween.tween_property(label, "position:y", label.position.y - 80.0, 3.0)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 3.0).set_delay(1.5)
	tween.tween_callback(label.queue_free)


func _start_picking_area() -> void:
	player.stop()
	hud.area_bar.open_bar()


func _stop_picking_area() -> void:
	city.show_marked([])


func _on_area_confirmed(districts: Array) -> void:
	_stop_picking_area()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var pick := func(d: Dictionary) -> Vector2:
		return city.walk.street_point_in(d, rng)
	var report: Dictionary = Game.go_postering(districts, pick)
	var names: Array = []
	for d in districts:
		names.append(d["name"])
	var text := "Your crew put up %d posters in %s." % [report["placed"], ", ".join(names)]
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
	Game.walking_home = false
	player.position = city.walk.nearest_walkable(city.player_home_door() + Vector2(0, 20))
	player.visible = true
	player.auto_pilot = false
	Game.sleeping = false
	player.stop()


func _refresh_residents() -> void:
	for r in residents:
		r.refresh()
