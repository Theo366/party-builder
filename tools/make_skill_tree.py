"""Builds data/skill_tree.json: a web of small bonuses with bigger 'notable' nodes
and 'keystone' nodes that unlock new actions. Edit the BRANCHES table and run
`python3 tools/make_skill_tree.py`, or edit the JSON directly."""
import json, math

SPACING = 120
TEXT = {
    "impact_pct": "+{v}% how far good answers move people",
    "refusal_bonus": "{p}% fewer people refuse to talk",
    "ask_bonus": "+{v}% chance when you ask someone to join",
    "bad_answer_pct": "Bad answers hurt {n}% less",
    "extra_questions": "+{v} question in every conversation",
    "poster_interest_pct": "+{v}% interest from posters",
    "tear_pct": "{n}% fewer posters torn down",
    "print_pct": "Printing {n}% cheaper",
    "poster_quality": "+{v} poster quality",
    "posters_per_person_bonus": "Each person carries {v} more posters",
    "job_pct": "+{v}% from comrades' daily jobs",
    "drift_pct": "Commitment fades {n}% slower",
    "fee_pct": "+{v}% membership fees",
    "reading_pct": "Read {v}% faster",
    "reading_commitment_bonus": "+{v} commitment from each reading group",
    "pressure_pct": "+{v}% campaign pressure",
    "rival_pct": "Rival groups {n}% slower",
    "decay_pct": "Support fades {n}% slower",
    "donation_pct": "+{v}% donations from supporters",
    "support_pct": "+{v}% support gained",
    "police_pct": "{n}% less chance of a police fine",
    "contact_pct": "+{v}% new people turning up",
    "walk_pct": "Walk {v}% faster",
    "social_reach_pct": "Posts reach {v}% more people",
    "social_cooldown_pct": "Comrades are ready to make posts and designs {n}% sooner",
    "perk_slots": "+{v} active perk slot",
}
UNLOCK_TEXT = {
    "quick_ask": "Unlocks Quick ask: skip the questions and roll for a yes straight away",
    "speech": "Unlocks street speeches (Organise)",
    "flyering": "Unlocks flyering (Organise)",
    "canvass": "Unlocks door knocking (Organise)",
    "social_media": "Unlocks the party's social media (phone button, bottom left)",
    "night_crew": "Unlocks the night crew: your postering crew puts posters up by itself each night",
    "fundraiser": "Unlocks fundraisers (Organise), once a week",
    "allies": "Unlocks calling in allies once per campaign",
}


def describe(effects):
    out = []
    for k, v in effects.items():
        if k.startswith("unlock_"):
            out.append(UNLOCK_TEXT[k[7:]])
            continue
        t = TEXT[k]
        if k == "refusal_bonus":
            out.append(("%d%% fewer people refuse to talk" % round(-v * 100)) if v < 0 else ("%d%% more people refuse to talk" % round(v * 100)))
        elif "{n}" in t:
            out.append(t.format(n=round(-v)) if v < 0 else t.replace("less", "more").replace("fewer", "more").replace("cheaper", "dearer").replace("slower", "faster").format(n=round(v)))
        else:
            out.append(t.format(v=v if isinstance(v, int) or v != int(v) else int(v)) if v >= 0 else t.replace("+{v}", "{v}").format(v=v))
    return ". ".join(out) + "."


SMALL_NAMES = {
    "impact_pct": "Sharper arguments", "refusal_bonus": "Warm smile", "ask_bonus": "Good timing",
    "bad_answer_pct": "Composure", "poster_interest_pct": "Catchy slogans", "tear_pct": "Good spots",
    "print_pct": "Cheap paper", "poster_quality": "Steady hand", "job_pct": "Delegation",
    "drift_pct": "Check-ins", "fee_pct": "Dues reminders", "reading_pct": "Speed reading",
    "pressure_pct": "Persistence", "decay_pct": "Follow-ups", "donation_pct": "Collection tin",
    "support_pct": "Visibility",
}

# Each branch is mirror-symmetric around its own direction: a short stem, then a
# left arm, a right arm and a middle path. Small nodes are given as effect dicts,
# named nodes as (name, effects).
BRANCHES = [
    {"name": "Agitator", "angle": -90, "colour": "#e0574c",
     "s1": {"impact_pct": 3},
     "s2": ("Common ground", {"impact_pct": 8, "ask_bonus": 2}),
     "left": [{"refusal_bonus": -0.02}, ("Active listening", {"extra_questions": 1}), {"ask_bonus": 2}, ("Street speeches", {"unlock_speech": 1, "support_pct": 5})],
     "right": [{"bad_answer_pct": -4}, ("Thick skin", {"bad_answer_pct": -20, "refusal_bonus": -0.05}), {"impact_pct": 3}, ("Firebrand", {"impact_pct": 25, "refusal_bonus": 0.08})],
     "middle": [{"ask_bonus": 2}, {"impact_pct": 3}, ("Straight to the point", {"unlock_quick_ask": 1, "impact_pct": 5})]},
    {"name": "Propagandist", "angle": 0, "colour": "#e0b84c",
     "s1": {"poster_interest_pct": 4},
     "s2": ("Social media", {"unlock_social_media": 1}),
     "left": [{"tear_pct": -3}, ("Wheatpaste recipe", {"tear_pct": -15}), {"print_pct": -3}, ("Flyering", {"unlock_flyering": 1, "poster_interest_pct": 5})],
     "right": [{"print_pct": -3}, ("Bulk printing", {"print_pct": -15, "posters_per_person_bonus": 3}), {"poster_quality": 0.1}, ("Content machine", {"social_reach_pct": 30, "social_cooldown_pct": -25})],
     "middle": [{"poster_interest_pct": 4}, {"poster_quality": 0.1}, ("Bold design", {"poster_quality": 0.4, "poster_interest_pct": 10})]},
    {"name": "Organiser", "angle": 90, "colour": "#7ac46a",
     "s1": {"job_pct": 3},
     "s2": ("Rota", {"job_pct": 12}),
     "left": [{"drift_pct": -4}, ("Study circles", {"reading_commitment_bonus": 3, "reading_pct": 15}), {"job_pct": 3}, ("Night crew", {"unlock_night_crew": 1, "police_pct": -20})],
     "right": [{"fee_pct": 2}, ("Dues collector", {"fee_pct": 10}), {"reading_pct": 4}, ("Fundraisers", {"unlock_fundraiser": 1})],
     "middle": [{"job_pct": 3}, {"drift_pct": -4}, ("Many hands", {"perk_slots": 1, "drift_pct": -10})]},
    {"name": "Strategist", "angle": 180, "colour": "#6a9be0",
     "s1": {"pressure_pct": 3},
     "s2": ("Local press", {"support_pct": 10}),
     "left": [{"pressure_pct": 3}, ("Coalition building", {"rival_pct": -10}), {"decay_pct": -4}, ("Door knocking", {"unlock_canvass": 1, "contact_pct": 10})],
     "right": [{"donation_pct": 4}, ("Grassroots donors", {"donation_pct": 20}), {"support_pct": 2}, ("Old allies", {"unlock_allies": 1, "pressure_pct": 5})],
     "middle": [{"pressure_pct": 3}, {"support_pct": 2}, ("Long game", {"perk_slots": 1, "decay_pct": -15})]},
]
BRIDGES = [  # between branch i and i+1 (clockwise): inner and outer link nodes
    [{"impact_pct": 2, "poster_interest_pct": 2}, {"ask_bonus": 1, "print_pct": -2}],
    [{"poster_quality": 0.1, "job_pct": 2}, {"tear_pct": -2, "drift_pct": -2}],
    [{"job_pct": 2, "pressure_pct": 2}, {"fee_pct": 2, "donation_pct": 2}],
    [{"support_pct": 2, "impact_pct": 2}, {"decay_pct": -2, "refusal_bonus": -0.01}],
]

nodes = {}
def add(id, item, kind, branch, r, deg, colour):
    if isinstance(item, tuple):
        name, effects = item
    else:
        effects = item
        name = SMALL_NAMES[next(iter(effects))]
    t = math.radians(deg)
    nodes[id] = {"id": id, "name": name, "kind": kind, "branch": branch,
                 "x": round(math.cos(t) * r * SPACING), "y": round(math.sin(t) * r * SPACING),
                 "colour": colour, "effects": effects, "description": describe(effects) if effects else "Where you start.", "links": []}
def link(a, b):
    nodes[a]["links"].append(b)

nodes["start"] = {"id": "start", "name": "Party founder", "kind": "start", "branch": "", "x": 0, "y": 0,
                  "colour": "#f2ead8", "effects": {}, "description": "Where you start.", "links": []}
ARM = [(3.0, 15), (4.0, 19), (5.0, 21), (6.0, 21)]
MID = [3.3, 4.6, 5.9]
for b in BRANCHES:
    key = b["name"].lower(); a = b["angle"]; col = b["colour"]
    add(key + "_1", b["s1"], "small", b["name"], 1.15, a, col); link("start", key + "_1")
    add(key + "_2", b["s2"], "notable", b["name"], 2.1, a, col); link(key + "_1", key + "_2")
    for side, sign in (("left", -1), ("right", 1)):
        prev = key + "_2"
        for j, item in enumerate(b[side]):
            id = "%s_%s%d" % (key, side[0], j + 1)
            kind = "small" if not isinstance(item, tuple) else ("keystone" if j == 3 else "notable")
            add(id, item, kind, b["name"], ARM[j][0], a + sign * ARM[j][1], col)
            link(prev, id); prev = id
    prev = key + "_2"
    for j, item in enumerate(b["middle"]):
        id = "%s_m%d" % (key, j + 1)
        add(id, item, "notable" if isinstance(item, tuple) else "small", b["name"], MID[j], a, col)
        link(prev, id); prev = id

for i, b in enumerate(BRANCHES):
    nxt = BRANCHES[(i + 1) % 4]
    k1, k2 = b["name"].lower(), nxt["name"].lower()
    mid = b["angle"] + 45
    add("bridge_%d_in" % i, BRIDGES[i][0], "small", "Bridge", 4.15, mid, "#b9b0a0")
    link(k1 + "_r2", "bridge_%d_in" % i); link("bridge_%d_in" % i, k2 + "_l2")
    add("bridge_%d_out" % i, BRIDGES[i][1], "small", "Bridge", 5.7, mid, "#b9b0a0")
    link(k1 + "_r3", "bridge_%d_out" % i); link("bridge_%d_out" % i, k2 + "_l3")

out = {
    "_about": "The skill tree. Learn a node next to one you have. Points come from recruits (1 each). Nodes further from the start also cost money. Made by tools/make_skill_tree.py.",
    "points_by_kind": {"start": 0, "small": 1, "notable": 2, "keystone": 3},
    "money_by_depth": [0, 0, 0, 25, 50, 100, 150, 250, 400, 600, 800, 1000, 1200],
    "nodes": list(nodes.values()),
}
json.dump(out, open("data/skill_tree.json", "w"), indent=1, ensure_ascii=False)
pts = [(n["x"], n["y"]) for n in nodes.values()]
md = min(math.dist(a, b) for i, a in enumerate(pts) for b in pts[i + 1:])
print(len(nodes), "nodes; closest pair", round(md))
