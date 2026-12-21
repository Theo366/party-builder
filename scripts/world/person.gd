extends Node2D
## A chunky placeholder figure: used for the player and for residents.

var body_colour := Color.WHITE
var accent := Color.TRANSPARENT     # red band for party members
var label_text := ""
var show_label := true


func _draw() -> void:
	# Shadow, body, head: blocky so it reads like the pixel art to come.
	draw_rect(Rect2(-12, 10, 24, 6), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(-10, -18, 20, 28), body_colour)
	draw_rect(Rect2(-8, -34, 16, 16), Color("#e2c3a0"))
	if accent.a > 0.0:
		draw_rect(Rect2(-10, -10, 20, 6), accent)
	if show_label and label_text != "":
		draw_string(ThemeDB.fallback_font, Vector2(-90, -44), label_text, HORIZONTAL_ALIGNMENT_CENTER, 180, 18, Color("#f2ead8"))
