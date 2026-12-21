extends "res://scripts/ui/panel_base.gd"
## Controls, test speed and starting over.

signal controls_changed
signal new_run_requested


func open_list() -> void:
	UiKit.clear(content)
	content.add_child(UiKit.label("Settings", 34))
	content.add_child(UiKit.label("Moving around", 26, UiKit.QUIET))
	var mode_text := "Tap to walk (change to joystick)" if Game.control_mode == "tap" else "Joystick (change to tap to walk)"
	content.add_child(UiKit.button(mode_text, _toggle_controls))
	content.add_child(UiKit.label("Test speed: the clock runs %dx faster. For playtesting only." % roundi(Game.current_speed()), 26, UiKit.QUIET))
	content.add_child(UiKit.button("Change test speed", _cycle_speed))
	content.add_child(UiKit.button("Start a new run", _confirm_new_run))
	content.add_child(UiKit.button("Close", close_panel))
	open_panel()


func _toggle_controls() -> void:
	Game.control_mode = "joystick" if Game.control_mode == "tap" else "tap"
	Game.save_game()
	controls_changed.emit()
	open_list()


func _cycle_speed() -> void:
	Game.cycle_speed()
	open_list()


func _confirm_new_run() -> void:
	UiKit.clear(content)
	content.add_child(UiKit.label("Start a new run? Your current party will be lost.", 30))
	content.add_child(UiKit.button("Yes, start again", _new_run))
	content.add_child(UiKit.button("No, go back", open_list))


func _new_run() -> void:
	close_panel()
	new_run_requested.emit()
