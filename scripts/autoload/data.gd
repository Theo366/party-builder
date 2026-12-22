extends Node
## Loads all game content from the JSON files in res://data/.
## Everything a designer may want to change (books, residents, dialogue, map,
## numbers) lives in those files, so no code needs touching to edit content.

const DATA_DIR := "res://data/"

var config: Dictionary = {}
var layers: Dictionary = {}     # id -> layer
var topics: Dictionary = {}     # id -> topic
var skills: Dictionary = {}     # id -> skill
var perks: Dictionary = {}      # id -> perk
var books: Array = []           # in reading order
var books_by_id: Dictionary = {}
var questions: Array = []
var residents: Array = []
var residents_by_id: Dictionary = {}
var city_map: Dictionary = {}
var lines: Dictionary = {}
var goals: Array = []
var skill_tree: Array = []            # nodes
var skill_tree_by_id: Dictionary = {}
var skill_tree_rules: Dictionary = {}
var skill_links: Dictionary = {}       # node id -> [neighbour ids], both directions
var skill_depth: Dictionary = {}       # node id -> steps from the start
var tasks: Array = []
var growth: Dictionary = {}
var unlocks: Array = []
var campaigns: Array = []
var stories: Array = []
var names: Dictionary = {}


func _ready() -> void:
	load_all()


func load_all() -> void:
	config = _load("config.json")
	layers = _index(_load("layers.json"))
	topics = _index(_load("topics.json"))
	skills = _index(_load("skills.json"))
	perks = _index(_load("perks.json"))
	books = _load("books.json")
	books_by_id = _index(books)
	questions = _load("questions.json")
	residents = _load("residents.json")
	residents_by_id = _index(residents)
	city_map = _load("map_cambridge.json")
	lines = _load("refusal_lines.json")
	goals = _load("goals.json")
	skill_tree_rules = _load("skill_tree.json")
	skill_tree = skill_tree_rules.get("nodes", [])
	skill_tree_by_id = _index(skill_tree)
	_build_skill_graph()
	tasks = _load("tasks.json")
	growth = _load("growth.json")
	unlocks = _load("unlocks.json")
	campaigns = _load("campaigns.json")
	stories = _load("stories.json")
	names = _load("names.json")


func _build_skill_graph() -> void:
	skill_links = {}
	for n in skill_tree:
		skill_links[n["id"]] = []
	for n in skill_tree:
		for other in n.get("links", []):
			if skill_links.has(other):
				skill_links[n["id"]].append(other)
				skill_links[other].append(n["id"])
	skill_depth = {"start": 0}
	var queue := ["start"]
	while not queue.is_empty():
		var id: String = queue.pop_front()
		for other in skill_links.get(id, []):
			if not skill_depth.has(other):
				skill_depth[other] = int(skill_depth[id]) + 1
				queue.append(other)


func name_of(table: Dictionary, id: String) -> String:
	## Display name for an id in layers, topics, skills or perks.
	if table.has(id):
		return table[id].get("name", id)
	return id


func random_line(kind: String) -> String:
	var options: Array = lines.get(kind, ["..."])
	return options[randi() % options.size()]


func _load(file_name: String) -> Variant:
	var path := DATA_DIR + file_name
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Missing data file: " + path)
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		push_error("%s line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	return json.data


func _index(items: Variant) -> Dictionary:
	var by_id := {}
	if items is Array:
		for item in items:
			by_id[item["id"]] = item
	return by_id
