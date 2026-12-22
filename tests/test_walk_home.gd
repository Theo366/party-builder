extends SceneTree
## Walks home from many spots on the map and checks nobody gets stuck.
##   godot --headless --path . -s tests/test_walk_home.gd
func _initialize() -> void:
	await process_frame
	var Data = root.get_node("Data")
	var Game = root.get_node("Game")
	Game.start_new_run("bike")
	var city = load("res://scripts/world/city_map.gd").new()
	city.map_data = Data.city_map
	city.walk.build(Data.city_map)
	var home: Vector2 = city.player_home_door()
	var P = load("res://scripts/world/player.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var stuck := 0
	var tries := 0
	for d in Data.city_map["districts"]:
		for k in 14:
			var start: Vector2 = city.walk.street_point_in(d, rng)
			start += Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30))
			if not city.walk.is_walkable(start, 12.0): continue
			tries += 1
			var p = P.new()
			p.walk = city.walk
			p.position = start
			p.go_home(home)
			var frames := 0
			while p.auto_pilot and frames < 60 * 90:
				p._process(1.0 / 60.0)
				frames += 1
			if p.auto_pilot:
				stuck += 1
				print("STUCK from ", start, " (", d["id"], ") at ", p.position, " path ", p._path)
			p.free()
	print("%s stuck %d of %d walks home" % ["PASS" if stuck == 0 else "FAIL", stuck, tries])
	print("%d failure(s)" % (1 if stuck > 0 else 0))
	quit(1 if stuck > 0 else 0)
