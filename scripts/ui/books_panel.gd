extends "res://scripts/ui/panel_base.gd"
## Your bookshelf. Reading takes in-game hours and raises your stats,
## and unlocks new arguments in conversations.


func open_list() -> void:
	UiKit.clear(content)
	content.add_child(UiKit.label("Books", 34))
	content.add_child(UiKit.label("Reading takes time but makes you a better organiser. New arguments unlock in conversations.", 22, UiKit.QUIET))
	for b in Data.books:
		var book: Dictionary = b
		content.add_child(UiKit.label("%s (%d)" % [book["title"], book["year"]], 28))
		var gains: Array = []
		for stat in book.get("gains", {}):
			gains.append("+%d %s" % [book["gains"][stat], Game.STAT_NAMES.get(stat, stat)])
		content.add_child(UiKit.label("%s · %d hours · %s" % [book["author"], book["read_hours"], ", ".join(gains)], 22, UiKit.QUIET))
		if Game.has_read(book["id"]):
			content.add_child(UiKit.button("Read. Show summary", _show_summary.bind(book)))
		elif Game.can_read(book):
			content.add_child(UiKit.button("Read it (%d hours)" % book["read_hours"], _read.bind(book)))
		else:
			var needs: Array = []
			for req in book.get("requires", []):
				needs.append(Data.books_by_id[req]["title"])
			var locked := UiKit.button("First read: " + ", ".join(needs), func(): pass)
			locked.disabled = true
			content.add_child(locked)
	content.add_child(UiKit.button("Close", close_panel))
	open_panel()


func _read(book: Dictionary) -> void:
	Game.read_book(book)
	_show_summary(book)


func _show_summary(book: Dictionary) -> void:
	UiKit.clear(content)
	content.add_child(UiKit.label(book["title"], 32))
	content.add_child(UiKit.label(book["author"], 22, UiKit.QUIET))
	for line in book.get("summary", []):
		content.add_child(UiKit.label("• " + line, 26))
	content.add_child(UiKit.button("Back to books", open_list))
	content.add_child(UiKit.button("Close", close_panel))
