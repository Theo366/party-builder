extends CanvasLayer
## Everything drawn on top of the map: clock, money, members, menu buttons,
## the joystick and the menu panels.

const UiKit = preload("res://scripts/ui/ui_kit.gd")

signal joystick_moved(vector: Vector2)
signal report_shown(support_changes: Dictionary)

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
var report: PanelContainer
var story: PanelContainer
var campaign_chip: Button
var campaign_label: Label
var campaign_you: ProgressBar
var campaign_rival: ProgressBar
var _banner: PanelContainer
var _banner_title: Label
var _banner_text: Label
var _banner_tween: Tween
var _last_money := 0.0
var _banner_queue: Array = []
var _menu_buttons: Array = []
var goals: PanelContainer
var skill_tree: PanelContainer
var social: PanelContainer
var phone_button: Button
const StatIconScript = preload("res://scripts/ui/stat_icon.gd")
var _perk_offer := false
var _badges: Dictionary = {}   # menu prefix -> badge label


func _ready() -> void:
	root.theme = UiKit.make_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_top_bar()
	_build_menu_buttons()
	_build_corner_buttons()
	_build_phone_button()
	_build_reading_bar()
	_build_notice()
	_build_campaign_chip()
	_build_banner()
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
	report = _add_panel("res://scripts/ui/report_panel.gd")
	story = _add_panel("res://scripts/ui/story_panel.gd")
	goals = _add_panel("res://scripts/ui/goals_panel.gd")
	skill_tree = _add_panel("res://scripts/ui/skill_tree_panel.gd")
	social = _add_panel("res://scripts/ui/social_panel.gd")
	social.chat_requested.connect(func(id, text): conversation.open_chat(Data.residents_by_id[id], text))
	Game.perk_choice_ready.connect(func(): _perk_offer = true)
	Growth.unseen_changed.connect(_refresh_badges)
	Game.player_changed.connect(_refresh_badges)
	_refresh_badges()
	root.move_child(_banner, -1)
	Game.money_changed.connect(_money_pop)
	Growth.campaign_changed.connect(_refresh_campaign)
	Growth.unlocked.connect(func(u): fanfare("Unlocked: " + u["name"], u["description"]))
	_last_money = Game.money
	settings.controls_changed.connect(refresh_controls)
	Game.time_changed.connect(_refresh)
	Game.money_changed.connect(_refresh)
	Game.members_changed.connect(_refresh)
	Game.notice.connect(show_notice)
	Game.player_changed.connect(_refresh)
	refresh_controls()
	_refresh()
	_refresh_campaign()


func any_panel_open() -> bool:
	for p in [conversation, books, party, settings, start, organise, you, perk_choice, report, story, goals, skill_tree, social]:
		if p.is_open():
			return true
	return false


func close_menus() -> void:
	## Shuts optional menus (used when you head home for the night).
	for p in [books, party, settings, organise, you, goals, skill_tree, social]:
		if p.is_open():
			p.close_panel()
	if area_bar.is_open():
		area_bar._on_close_pressed()


func refresh_controls() -> void:
	joystick.visible = Game.control_mode == "joystick"
	joystick.position = Vector2(40, get_viewport().get_visible_rect().size.y - 400)


func show_notice(text: String) -> void:
	notice_label.text = text
	notice_label.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(3.0)
	tween.tween_property(notice_label, "modulate:a", 0.0, 1.0)


func _refresh() -> void:
	var dim := 0.45 if Game.buttons_locked() else 1.0
	for b in _menu_buttons:
		b.modulate.a = dim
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
	## Offer a perk choice, then comrades' stories, as soon as nothing else is on screen.
	if not Game.has_started or any_panel_open() or area_bar.is_open():
		return
	if _perk_offer and int(Game.player.get("perk_points", 0)) > 0:
		# Offer the draft once when a point is earned; after "Decide later" it waits on the You page.
		_perk_offer = false
		perk_choice.open_choice()
	elif not Game.sleeping and Growth.has_report():
		# Support changes float over the map; the report only lists what happened.
		var r := Growth.take_report()
		if not r["lines"].is_empty():
			report.open_report(r)
		report_shown.emit(r["support"])
	elif not Game.sleeping and not Growth.story_queue.is_empty():
		story.open_next()
	elif Growth.finale_ready():
		Growth.finale_seen = true
		Sfx.play("unlock")
		story.show_message("Cambridge is red", "You've built a party of %d with %d red districts. Cambridge is a stronghold.\n\nFounding a branch in a new city comes in a later version. Until then, keep growing: see how far you can push support." % [Game.members().size() + 1, Growth.red_districts()])


func fanfare(title: String, text: String = "", sound: String = "unlock") -> void:
	## A big banner near the top of the screen for moments that matter. Several in a
	## row wait their turn.
	if _banner.visible:
		_banner_queue.append([title, text, sound])
		return
	_banner_title.text = title
	_banner_text.text = text
	_banner_text.visible = text != ""
	_banner.visible = true
	_banner.pivot_offset = _banner.size / 2.0
	_banner.scale = Vector2(0.6, 0.6)
	_banner.modulate.a = 0.0
	if _banner_tween:
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.parallel().tween_property(_banner, "modulate:a", 1.0, 0.2)
	_banner_tween.tween_interval(1.6)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.4)
	_banner_tween.tween_callback(_banner_done)
	Sfx.play(sound)


func _banner_done() -> void:
	_banner.visible = false
	if not _banner_queue.is_empty():
		var next: Array = _banner_queue.pop_front()
		fanfare(next[0], next[1], next[2])


func _money_pop() -> void:
	## Money changes float up from the treasury so every gain and loss is felt.
	var diff := Game.money - _last_money
	_last_money = Game.money
	if absf(diff) < 0.5 or not Game.has_started:
		return
	var l := UiKit.label(("+£%d" if diff > 0 else "-£%d") % roundi(absf(diff)), 28, UiKit.GOOD if diff > 0 else UiKit.BAD)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	l.global_position = money_label.global_position + Vector2(0, 50)
	var t := create_tween()
	t.tween_property(l, "global_position:y", l.global_position.y + 60.0, 1.2)
	t.parallel().tween_property(l, "modulate:a", 0.0, 1.2).set_delay(0.5)
	t.tween_callback(l.queue_free)
	money_label.pivot_offset = money_label.size / 2.0
	var punch := create_tween()
	punch.tween_property(money_label, "scale", Vector2(1.25, 1.25), 0.08)
	punch.tween_property(money_label, "scale", Vector2.ONE, 0.15)
	if diff > 0:
		Sfx.play("coin")


func _refresh_campaign() -> void:
	var c := Growth.campaign_data()
	campaign_chip.visible = not c.is_empty()
	if c.is_empty():
		return
	var target := float(c["target"])
	campaign_label.text = "%s · %d day%s left" % [c["name"], maxi(Growth.days_left(), 0), "" if Growth.days_left() == 1 else "s"]
	campaign_you.value = float(Growth.campaign["pressure"]) / target
	campaign_rival.value = float(Growth.campaign["rival"]) / target


func _build_campaign_chip() -> void:
	## The running campaign, always visible: your progress (red) against the rival's (grey).
	campaign_chip = Button.new()
	campaign_chip.set_anchors_preset(Control.PRESET_TOP_WIDE)
	campaign_chip.offset_left = 180
	campaign_chip.offset_right = -180
	campaign_chip.offset_top = 150
	campaign_chip.offset_bottom = 236
	campaign_chip.pressed.connect(_guarded(func(): organise.open_list()))
	root.add_child(campaign_chip)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 10
	box.offset_right = -10
	box.offset_top = 6
	box.offset_bottom = -6
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	campaign_chip.add_child(box)
	campaign_label = UiKit.label("", 16)
	campaign_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	campaign_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	campaign_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(campaign_label)
	campaign_you = UiKit.progress(0.0, 12)
	campaign_you.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(campaign_you)
	campaign_rival = UiKit.progress(0.0, 12)
	campaign_rival.mouse_filter = Control.MOUSE_FILTER_IGNORE
	campaign_rival.add_theme_stylebox_override("fill", UiKit.box(Color("#8a8076"), Color("#8a8076"), 0, 0))
	box.add_child(campaign_rival)


func _add_badge(button: Button, prefix: String) -> void:
	## A small gold dot on a menu button when something new is waiting inside.
	var dot := Label.new()
	dot.text = "!"
	dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dot.add_theme_font_size_override("font_size", 24)
	dot.add_theme_color_override("font_color", Color("#1f1d1b"))
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#ffcf6b")
	bg.set_corner_radius_all(18)
	dot.add_theme_stylebox_override("normal", bg)
	dot.custom_minimum_size = Vector2(36, 36)
	dot.size = Vector2(36, 36)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.position = Vector2(button.custom_minimum_size.x - 26, -10)
	dot.visible = false
	button.add_child(dot)
	_badges[prefix] = dot


func _refresh_badges() -> void:
	for prefix in _badges:
		_badges[prefix].visible = Growth.has_new(prefix)


func _build_banner() -> void:
	_banner = PanelContainer.new()
	_banner.add_theme_stylebox_override("panel", UiKit.box(Color("#3a1210"), Color("#ffcf6b"), 4, 24))
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -320
	_banner.offset_right = 320
	_banner.offset_top = 250
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	root.add_child(_banner)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(v)
	_banner_title = UiKit.label("", 38, Color("#ffcf6b"))
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_banner_title)
	_banner_text = UiKit.label("", 24)
	_banner_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_banner_text)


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
		_menu_buttons.append(b)
		if entry[0] == "Organise":
			_add_badge(b, "organise")


func _guarded(action: Callable) -> Callable:
	## Menu buttons do nothing while a choice that must be made is on screen.
	return func():
		if Game.buttons_locked():
			show_notice("It's late. Time to head home.")
			return
		if perk_choice.is_open() or start.is_open() or conversation.is_open() or story.is_open() or report.is_open() or area_bar.is_open():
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
	_menu_buttons.append(you_button)
	_add_badge(you_button, "you")
	var goals_button := UiKit.button("Goals", _guarded(func(): goals.open_chart()))
	goals_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	goals_button.custom_minimum_size = Vector2(150, 80)
	goals_button.position = Vector2(16, 188)
	root.add_child(goals_button)
	_menu_buttons.append(goals_button)
	_add_badge(goals_button, "goals")
	var party_button := UiKit.button("Party", _guarded(func(): party.open_list()))
	party_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	party_button.custom_minimum_size = Vector2(150, 80)
	party_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	party_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	party_button.offset_right = -16
	party_button.offset_left = -166
	party_button.offset_top = 96
	root.add_child(party_button)
	_menu_buttons.append(party_button)
	_add_badge(party_button, "party")


func _build_phone_button() -> void:
	## Bottom left: the party's social media.
	var b := UiKit.button("", _guarded(func(): social.open_phone()))
	b.custom_minimum_size = Vector2(96, 96)
	b.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	b.grow_vertical = Control.GROW_DIRECTION_BEGIN
	b.offset_left = 16
	b.offset_right = 112
	b.offset_top = -112
	b.offset_bottom = -16
	var icon := StatIconScript.make("phone", 64)
	icon.position = Vector2(16, 16)
	b.add_child(icon)
	root.add_child(b)
	_menu_buttons.append(b)
	_add_badge(b, "social")
	phone_button = b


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
