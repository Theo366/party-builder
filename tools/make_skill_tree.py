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
}
UNLOCK_TEXT = {
    "speech": "Unlocks street speeches (Organise)",
    "flyering": "Unlocks flyering (Organise)",
    "canvass": "Unlocks door knocking (Organise)",
    "social_media": "Unlocks social media: support grows a little everywhere each day",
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


# name, angle (degrees, 0 = right, 90 = down), colour, small-node cycle,
# spine notables (at steps 3 and 5), spine keystone (step 7),
# side A (from step 2, ends in a notable), side B (from step 4, ends in a keystone)
BRANCHES = [
    ("Agitator", -90, "#e0574c",
     [{"impact_pct": 3}, {"refusal_bonus": -0.02}, {"ask_bonus": 2}, {"bad_answer_pct": -4}],
     [("Active listening", {"extra_questions": 1}), ("Common ground", {"impact_pct": 10, "ask_bonus": 3})],
     ("Street speeches", {"unlock_speech": 1, "support_pct": 5}),
     ("Thick skin", {"bad_answer_pct": -20, "refusal_bonus": -0.05}),
     ("Firebrand", {"impact_pct": 25, "refusal_bonus": 0.08})),
    ("Propagandist", 0, "#e0b84c",
     [{"poster_interest_pct": 4}, {"tear_pct": -3}, {"print_pct": -3}, {"poster_quality": 0.1}],
     [("Bold design", {"poster_quality": 0.5}), ("Wheatpaste recipe", {"tear_pct": -15})],
     ("Flyering", {"unlock_flyering": 1, "poster_interest_pct": 5}),
     ("Bulk printing", {"print_pct": -15, "posters_per_person_bonus": 3}),
     ("Social media", {"unlock_social_media": 1})),
    ("Organiser", 90, "#7ac46a",
     [{"job_pct": 3}, {"drift_pct": -4}, {"fee_pct": 2}, {"reading_pct": 4}],
     [("Rota", {"job_pct": 12}), ("Study circles", {"reading_commitment_bonus": 3, "reading_pct": 15})],
     ("Night crew", {"unlock_night_crew": 1, "police_pct": -20}),
     ("Dues collector", {"fee_pct": 10}),
     ("Fundraisers", {"unlock_fundraiser": 1})),
    ("Strategist", 180, "#6a9be0",
     [{"pressure_pct": 3}, {"decay_pct": -4}, {"donation_pct": 4}, {"support_pct": 2}],
     [("Coalition building", {"rival_pct": -10}), ("Local press", {"support_pct": 10})],
     ("Door knocking", {"unlock_canvass": 1, "contact_pct": 10}),
     ("Grassroots donors", {"donation_pct": 20}),
     ("Old allies", {"unlock_allies": 1, "pressure_pct": 5})),
]
BRIDGES = [  # between branch i and i+1, two nodes each
    [{"impact_pct": 2, "poster_interest_pct": 2}, {"ask_bonus": 1, "print_pct": -2}],
    [{"poster_quality": 0.1, "job_pct": 2}, {"tear_pct": -2, "drift_pct": -2}],
    [{"job_pct": 2, "pressure_pct": 2}, {"fee_pct": 2, "donation_pct": 2}],
    [{"support_pct": 2, "impact_pct": 2}, {"decay_pct": -2, "refusal_bonus": -0.01}],
]

SMALL_NAMES = {
    "impact_pct": "Sharper arguments", "refusal_bonus": "Warm smile", "ask_bonus": "Good timing",
    "bad_answer_pct": "Composure", "poster_interest_pct": "Catchy slogans", "tear_pct": "Good spots",
    "print_pct": "Cheap paper", "poster_quality": "Steady hand", "job_pct": "Delegation",
    "drift_pct": "Check-ins", "fee_pct": "Dues reminders", "reading_pct": "Speed reading",
    "pressure_pct": "Persistence", "decay_pct": "Follow-ups", "donation_pct": "Collection tin",
    "support_pct": "Visibility",
}

nodes = {}
def add(id, name, kind, branch, pos, effects, colour):
    nodes[id] = {"id": id, "name": name, "kind": kind, "branch": branch, "x": round(pos[0]), "y": round(pos[1]),
                 "colour": colour, "effects": effects, "description": describe(effects) if effects else "Where you start.", "links": []}
def link(a, b):
    nodes[a]["links"].append(b)

add("start", "Party founder", "start", "", (0, 0), {}, "#f2ead8")
spines = []
for bi, (bname, ang, col, smalls, notables, keystone, side_a, side_b) in enumerate(BRANCHES):
    u = (math.cos(math.radians(ang)), math.sin(math.radians(ang)))
    v = (-u[1], u[0])
    key = bname.lower()
    prev = "start"
    si = 0
    spine = []
    for k in range(1, 8):
        pos = (u[0] * SPACING * k, u[1] * SPACING * k)
        id = "%s_%d" % (key, k)
        if k in (3, 5):
            n, e = notables[0 if k == 3 else 1]
            add(id, n, "notable", bname, pos, e, col)
        elif k == 7:
            add(id, keystone[0], "keystone", bname, pos, keystone[1], col)
        else:
            e = smalls[si % len(smalls)]; si += 1
            add(id, SMALL_NAMES[next(iter(e))], "small", bname, pos, e, col)
        link(prev, id); prev = id; spine.append(id)
    spines.append(spine)
    for side, start_k, sign, end in (("a", 2, 1, side_a), ("b", 4, -1, side_b)):
        base = (u[0] * SPACING * start_k, u[1] * SPACING * start_k)
        prev = spine[start_k - 1]
        for j in range(1, 4):
            pos = (base[0] + sign * v[0] * SPACING * j, base[1] + sign * v[1] * SPACING * j)
            id = "%s_%s%d" % (key, side, j)
            if j == 3:
                add(id, end[0], "notable" if side == "a" else "keystone", bname, pos, end[1], col)
            else:
                e = smalls[si % len(smalls)]; si += 1
                add(id, SMALL_NAMES[next(iter(e))], "small", bname, pos, e, col)
            link(prev, id); prev = id

R = SPACING * 6
for bi in range(4):
    a_ang = BRANCHES[bi][1]
    b_ang = a_ang + 90
    prev = spines[bi][5]
    for j, e in enumerate(BRIDGES[bi]):
        t = math.radians(a_ang + 30 * (j + 1))
        id = "bridge_%d_%d" % (bi, j)
        add(id, "Crossroads", "small", "Bridge", (math.cos(t) * R, math.sin(t) * R), e, "#b9b0a0")
        link(prev, id); prev = id
    link(prev, spines[(bi + 1) % 4][5])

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
