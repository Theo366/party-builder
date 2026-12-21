extends "res://scripts/ui/panel_base.gd"
## Shown while choosing where to poster: tap the map, then confirm.

signal confirmed(centre: Vector2, district: Dictionary)
signal cancelled

var centre = null
var district: Dictionary = {}
var _info: Label
var _confirm: Button


func _init() -> void:
	super._init()
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_top = 100
	offset_bottom = 350


func open_bar() -> void:
	centre = null
	district = {}
	UiKit.clear(content)
	content.add_child(UiKit.label("Tap where to put up posters.", 28))
	_info = UiKit.label("Busy streets mean more people see them, but more get torn down.", 22, UiKit.QUIET)
	content.add_child(_info)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_confirm = UiKit.button("Poster here", _on_confirm)
	_confirm.disabled = true
	_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cancel := UiKit.button("Cancel", _on_cancel)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_confirm)
	row.add_child(cancel)
	content.add_child(row)
	open_panel()


func set_area(point: Vector2, in_district: Dictionary) -> void:
	centre = point
	district = in_district
	if district.is_empty():
		_info.text = "Nobody lives out here. Pick a spot inside a district."
		_confirm.disabled = true
		return
	var busy := "very busy" if district["traffic"] >= 0.8 else ("busy" if district["traffic"] >= 0.5 else "quiet")
	var hostile := "many people hostile to us" if district["antagonist_share"] >= 0.08 else "few people hostile to us"
	_info.text = "%s: %s, %s. Your crew of %d can put up %d posters." % [district["name"], busy, hostile, Game.crew_size(), mini(Game.posters_in_stock(), Game.crew_size() * int(Game.poster_cfg()["posters_per_person"]))]
	_confirm.disabled = false


func _on_confirm() -> void:
	close_panel()
	confirmed.emit(centre, district)


func _on_cancel() -> void:
	close_panel()
	cancelled.emit()
