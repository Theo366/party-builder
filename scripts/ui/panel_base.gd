extends PanelContainer
## A full-width menu panel at the bottom of the screen. While any panel is open
## the game clock is paused, so the player is never rushed.

const UiKit = preload("res://scripts/ui/ui_kit.gd")

var content := VBoxContainer.new()
var _scroll := ScrollContainer.new()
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
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	_scroll.add_child(content)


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


func is_open() -> bool:
	return _is_open
