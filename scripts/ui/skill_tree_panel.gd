extends "res://scripts/ui/panel_base.gd"
## The skill tree: drag to look around, tap a node, learn it with points (and
## money further out). Each branch has small steps, bigger notables and keystones
## that unlock new actions.

const TreeView = preload("res://scripts/ui/skill_tree_view.gd")

var _view: Control
var _detail: VBoxContainer
var _points: Label


func _init() -> void:
	super._init()
	anchor_top = 0.07


func open_tree() -> void:
	set_title("Skill tree")
	UiKit.clear(content)
	_points = UiKit.label("", 22, UiKit.QUIET)
	content.add_child(_points)
	_view = TreeView.new()
	_view.custom_minimum_size = Vector2(0, 640)
	_view.picked.connect(_show)
	content.add_child(_view)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 8)
	content.add_child(_detail)
	_refresh_points()
	_detail.add_child(UiKit.label("Drag to look around. Tap a circle to see what it does. You can learn anything next to what you have. Agitator (up) is about talking, Propagandist (right) posters, Organiser (down) comrades, Strategist (left) campaigns and support.", 20, UiKit.QUIET))
	open_panel()
	await get_tree().process_frame
	_view.centre_on("start")


func _refresh_points() -> void:
	var learned: int = Game.player["skills"].size() - 1
	_points.text = "%d skill point%s · £%d · %d of %d learned. You earn a point for each recruit." % [int(Game.player["skill_points"]), "" if int(Game.player["skill_points"]) == 1 else "s", roundi(Game.money), learned, Data.skill_tree.size() - 1]


func _show(n: Dictionary) -> void:
	UiKit.clear(_detail)
	var col := UiKit.card_column(_detail)
	var kind: String = {"start": "Start", "small": "Skill", "notable": "Notable skill", "keystone": "Keystone"}.get(n["kind"], "")
	col.add_child(UiKit.label("%s · %s" % [n["name"], kind], 26, Color(n.get("colour", "#ffffff"))))
	col.add_child(UiKit.label(n["description"], 22))
	if n["id"] in Game.player["skills"]:
		col.add_child(UiKit.label("Learned", 22, UiKit.GOOD))
		return
	var cost := Game.skill_cost(n)
	var price := "%d point%s" % [cost["points"], "" if int(cost["points"]) == 1 else "s"]
	if int(cost["money"]) > 0:
		price += " and £%d" % cost["money"]
	var why := Game.can_learn_skill(n)
	var b := UiKit.button("Learn (%s)" % price if why == "" else why, _learn.bind(n))
	b.disabled = why != ""
	col.add_child(b)


func _learn(n: Dictionary) -> void:
	Game.learn_skill(n)
	Sfx.play("good")
	_refresh_points()
	_view.queue_redraw()
	_show(n)
