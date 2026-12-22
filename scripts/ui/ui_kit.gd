extends RefCounted
## Shared look for all menus: big readable text, dark panels, party red accents.

const INK := Color("#f2ead8")
const QUIET := Color("#b9b0a0")
const RED := Color("#c4302b")
const PANEL := Color("#1f1d1b")
const GOOD := Color("#8fcf7a")
const BAD := Color("#e0776f")


static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 28
	var normal := _box(Color("#35312c"), Color("#6a6258"))
	var hover := _box(Color("#433d36"), Color("#8a8076"))
	var pressed := _box(Color("#5a1e1b"), RED)
	var disabled := _box(Color("#2a2724"), Color("#3c3833"))
	theme.set_stylebox("normal", "Button", normal)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", pressed)
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_stylebox("disabled", "Button", disabled)
	theme.set_color("font_color", "Button", INK)
	theme.set_color("font_hover_color", "Button", INK)
	theme.set_color("font_pressed_color", "Button", INK)
	theme.set_color("font_disabled_color", "Button", Color("#6f675d"))
	theme.set_color("font_color", "Label", INK)
	theme.set_stylebox("panel", "PanelContainer", _box(PANEL, RED, 3, 12))
	return theme


static func box(bg: Color, border: Color, border_width: int = 2, margin: int = 16) -> StyleBoxFlat:
	return _box(bg, border, border_width, margin)


static func _box(bg: Color, border: Color, border_width: int = 2, margin: int = 16) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_width)
	s.set_content_margin_all(margin)
	return s


static func label(text: String, size: int = 28, colour: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	return l


static func button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 88)
	b.pressed.connect(func(): Sfx.play("click"))
	b.pressed.connect(on_press)
	return b


static func clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


static func card() -> PanelContainer:
	## A separated box for one item in a list, such as one comrade.
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", _box(Color("#2b2825"), Color("#4a443d"), 2, 16))
	return c


static func card_column(parent: Node) -> VBoxContainer:
	var c := card()
	parent.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	c.add_child(v)
	return v


static func tabs(items: Array, current: String, on_pick: Callable) -> HBoxContainer:
	## A row of tab buttons; items = [[id, label], ...].
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	for t in items:
		var b := button(t[1], on_pick.bind(t[0]))
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 72)
		b.add_theme_font_size_override("font_size", 24)
		if t[0] == current:
			b.add_theme_stylebox_override("normal", _box(Color("#5a1e1b"), RED))
		row.add_child(b)
	return row


static func progress(value: float, height: int = 22) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	bar.add_theme_stylebox_override("background", _box(Color("#2b2825"), Color("#4a443d"), 2, 0))
	bar.add_theme_stylebox_override("fill", _box(RED, RED, 0, 0))
	return bar
