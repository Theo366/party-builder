extends CanvasLayer
## Everything drawn on top of the map: clock, money, members, menu buttons,
## the joystick and the menu panels.

const UiKit = preload("res://scripts/ui/ui_kit.gd")

signal joystick_moved(vector: Vector2)

var root := Control.new()
var clock_label: Label
var money_label: Label
var members_label: Label
var notice_label: Label
var joystick: Control
var conversation: PanelContainer
var books: PanelContainer
var party: PanelContainer
var settings: PanelContainer
var start: PanelContainer
var organise: PanelContainer
var you: PanelContainer
var perk_choice: PanelContainer
var reading_bar: ProgressBar
var reading_label: Label
var area_bar: PanelContainer


func _ready() -> void:
	root.theme = UiKit.make_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_top_bar()
	_build_menu_buttons()
	_build_corner_buttons()
	_build_reading_bar()
	_build_notice()
	joystick = preload("res://scripts/ui/joystick.gd").new()
	joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joystick.position = Vector2(40, -300)
	joystick.moved.connect(func(v): joystick_moved.emit(v))
	root.add_child(joystick)
	conversation = _add_panel("res://scripts/ui/conversation_panel.gd")
	books = _add_panel("res://scripts/ui/books_panel.gd")
	party = _add_panel("res://scripts/ui/party_panel.gd")
	settings = _add_panel("res://scripts/ui/settings_panel.gd")
	start = _add_panel("res://scripts/ui/start_panel.gd")
	organise = _add_panel("res://scripts/ui/organise_panel.gd")
	you = _add_panel("res://scripts/ui/player_panel.gd")
	perk_choice = _add_panel("res://scripts/ui/perk_panel.gd")
	area_bar = _add_panel("res://scripts/ui/area_bar.gd")
	settings.controls_changed.connect(refresh_controls)
	Game.time_changed.connect(_refresh)
	Game.money_changed.connect(_refresh)
	Game.members_changed.connect(_refresh)
	Game.notice.connect(show_notice)
	Game.player_changed.connect(_refresh)
	refresh_controls()
	_refresh()


func any_panel_open() -> bool:
	for p in [conversation, books, party, settings, start, organise, you, perk_choice]:
		if p.is_open():
			return true
	return false


func refresh_controls() -> void:
	joystick.visible = Game.control_mode == "joystick"
	joystick.position = Vector2(40, get_viewport().get_visible_rect().size.y - 300)


func show_notice(text: String) -> void:
	notice_label.text = text
	notice_label.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(3.0)
	tween.tween_property(notice_label, "modulate:a", 0.0, 1.0)


func _refresh() -> void:
	var speed := Game.current_speed()
	clock_label.text = Game.clock_text() + ("" if speed == 1.0 else "  (%dx)" % roundi(speed))
	money_label.text = "£%d" % roundi(Game.money)
	members_label.text = "%d in party" % (Game.members().size() + 1)
	var p := Game.reading_progress()
	reading_bar.visible = p >= 0.0
	reading_label.visible = p >= 0.0
	if p >= 0.0:
		reading_bar.value = p
		reading_label.text = "Reading %s: %d%%" % [Game.current_book()["title"], roundi(p * 100.0)]


func _process(_delta: float) -> void:
	## Offer a perk choice as soon as nothing else is on screen.
	if Game.pending_perk_choices > 0 and not any_panel_open() and Game.has_started:
		perk_choice.open_choice()


func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 12
	bar.offset_right = -12
	bar.offset_top = 12
	root.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	bar.add_child(row)
	clock_label = UiKit.label("", 26)
	clock_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	clock_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	money_label = UiKit.label("", 26, UiKit.GOOD)
	members_label = UiKit.label("", 26, UiKit.RED.lightened(0.3))
	for l in [clock_label, money_label, members_label]:
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(l)


func _build_menu_buttons() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	column.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	column.offset_right = -16
	column.offset_bottom = -16
	column.add_theme_constant_override("separation", 12)
	root.add_child(column)
	for entry in [["Organise", func(): organise.open_list()], ["Books", func(): books.open_list()], ["Settings", func(): settings.open_list()]]:
		var b := UiKit.button(entry[0], _guarded(entry[1]))
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(190, 88)
		column.add_child(b)


func _guarded(action: Callable) -> Callable:
	## Menu buttons do nothing while a choice that must be made is on screen.
	return func():
		if perk_choice.is_open() or start.is_open() or conversation.is_open():
			return
		action.call()


func _build_reading_bar() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	box.offset_left = 180
	box.offset_right = -180
	box.offset_top = 100
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	reading_label = UiKit.label("", 18)
	reading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reading_label.add_theme_color_override("font_outline_color", Color.BLACK)
	reading_label.add_theme_constant_override("outline_size", 6)
	box.add_child(reading_label)
	reading_bar = UiKit.progress(0.0, 14)
	reading_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(reading_bar)


func _build_corner_buttons() -> void:
	## "You" top left, "Party" top right, just under the top bar.
	var you_button := UiKit.button("You", _guarded(func(): you.open_page()))
	you_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	you_button.custom_minimum_size = Vector2(150, 80)
	you_button.position = Vector2(16, 96)
	root.add_child(you_button)
	var party_button := UiKit.button("Party", _guarded(func(): party.open_list()))
	party_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	party_button.custom_minimum_size = Vector2(150, 80)
	party_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	party_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	party_button.offset_right = -16
	party_button.offset_left = -166
	party_button.offset_top = 96
	root.add_child(party_button)


func _build_notice() -> void:
	notice_label = UiKit.label("", 26)
	notice_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	notice_label.offset_top = 420
	notice_label.offset_left = 24
	notice_label.offset_right = -24
	notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice_label.modulate.a = 0.0
	notice_label.add_theme_color_override("font_outline_color", Color.BLACK)
	notice_label.add_theme_constant_override("outline_size", 10)
	root.add_child(notice_label)


func _add_panel(path: String) -> PanelContainer:
	var panel: PanelContainer = load(path).new()
	root.add_child(panel)
	return panel
