extends "res://scripts/ui/panel_base.gd"
## Your bookshelf. You read one book at a time: it fills a progress bar as
## in-game time passes, then you rest before starting the next one.


func open_list() -> void:
	set_title("Books")
	UiKit.clear(content)
	var current := Game.current_book()
	if not current.is_empty():
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label("Reading now: " + current["title"], 26, UiKit.RED.lightened(0.3)))
		col.add_child(UiKit.progress(Game.reading_progress(), 26))
		col.add_child(UiKit.label("%d%% read. It keeps going as time passes." % roundi(Game.reading_progress() * 100.0), 20, UiKit.QUIET))
	else:
		content.add_child(UiKit.label("Pick a book. Reading takes in-game time and raises your stats when you finish; it also unlocks new arguments.", 22, UiKit.QUIET))
	for b in Data.books:
		var book: Dictionary = b
		var col := UiKit.card_column(content)
		col.add_child(UiKit.label("%s (%d)" % [book["title"], book["year"]], 26))
		var gains: Array = []
		for stat in book.get("gains", {}):
			gains.append("+%d %s" % [book["gains"][stat], Game.STAT_NAMES.get(stat, stat)])
		col.add_child(UiKit.label("%s · %d hours · %s" % [book["author"], book["read_hours"], ", ".join(gains)], 20, UiKit.QUIET))
		if Game.has_read(book["id"]):
			col.add_child(UiKit.button("Read. Show summary", _show_summary.bind(book)))
		elif current.get("id", "") == book["id"]:
			pass
		elif Game.can_read(book):
			col.add_child(UiKit.button("Start reading", _start.bind(book)))
		else:
			var locked := UiKit.button(Game.reading_block_reason(book), func(): pass)
			locked.disabled = true
			col.add_child(locked)
	open_panel()


func _start(book: Dictionary) -> void:
	Game.start_reading(book)
	open_list()


func _show_summary(book: Dictionary) -> void:
	UiKit.clear(content)
	set_title(book["title"])
	content.add_child(UiKit.label(book["author"], 22, UiKit.QUIET))
	for line in book.get("summary", []):
		content.add_child(UiKit.label("• " + line, 26))
	content.add_child(UiKit.button("Back to books", open_list))
