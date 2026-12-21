extends PanelContainer
## A menu panel. Its title and close (X) button sit in a fixed header at the top,
## so a menu opened by mistake can be closed without scrolling. While any panel is
## open the game clock is paused, so the player is never rushed.

const UiKit = preload("res://scripts/ui/ui_kit.gd")

signal closed

var content := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _title := Label.new()
var _close_button := Button.new()
var _is_open := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	anchor_top = 0.38
	offset_left = 12
	offset_right = -12
	offset_bottom = -12
	offset_top = 0
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	_title.add_theme_font_size_override("font_size", 34)
	_title.add_theme_color_override("font_color", UiKit.INK)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(_title)
	_close_button.text = "X"
	_close_button.custom_minimum_size = Vector2(72, 72)
	_close_button.add_theme_font_size_override("font_size", 32)
	_close_button.add_theme_stylebox_override("normal", UiKit.box(Color("#7a1d19"), UiKit.RED))
	_close_button.add_theme_stylebox_override("hover", UiKit.box(Color("#9a2520"), UiKit.RED))
	_close_button.add_theme_stylebox_override("pressed", UiKit.box(Color("#5a1512"), UiKit.RED))
	_close_button.pressed.connect(_on_close_pressed)
	header.add_child(_close_button)

	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	_scroll.add_child(content)


func set_title(text: String) -> void:
	_title.text = text


func show_close_button(on: bool) -> void:
	_close_button.visible = on


func open_panel() -> void:
	if not _is_open:
		_is_open = true
		Game.pause_clock(true)
	visible = true
	_scroll.scroll_vertical = 0


func close_panel() -> void:
	if _is_open:
		_is_open = false
		Game.pause_clock(false)
	visible = false
	closed.emit()


func is_open() -> bool:
	return _is_open


func _on_close_pressed() -> void:
	## Panels can override this to tidy up first (the conversation does).
	close_panel()
