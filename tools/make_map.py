"""Rebuilds data/map_cambridge.json's layout: the road network, district shapes
(they cover the whole map), building positions clear of roads and water, extra
houses and shops between the roads, and trees. Run: python3 tools/make_map.py
It keeps the river, the boundary and every named building's name and kind."""
import json, math, random

PATH = "data/map_cambridge.json"
m = json.load(open(PATH))
W, H = m["size"]
HALF = 26
rng = random.Random(7)

ROADS = [
    ("Madingley Road", [[60, 900], [880, 905], [1180, 960]]),
    ("Northampton Street", [[1180, 960], [1380, 720]]),
    ("Huntingdon Road", [[250, 120], [700, 400], [1150, 630], [1380, 720]]),
    ("Histon Road", [[1380, 720], [1400, 380], [1420, 60]]),
    ("Bridge Street", [[1380, 720], [1570, 700], [1620, 980]]),
    ("Chesterton Road", [[1570, 700], [1990, 560], [2860, 470]]),
    ("Storey's Way", [[700, 400], [680, 902]]),
    ("Queen's Road", [[1180, 960], [1100, 1400], [1010, 1850], [880, 2300], [860, 2400]]),
    ("Grange Road", [[880, 905], [850, 1500], [800, 2000], [775, 2410]]),
    ("Barton Road", [[860, 2400], [775, 2410], [100, 2520]]),
    ("West Road and Sidgwick Avenue", [[1100, 1440], [850, 1500], [100, 1580]]),
    ("Garret Hostel Lane", [[1093, 1480], [1725, 1480]]),
    ("Silver Street", [[1020, 1810], [1685, 1810]]),
    ("Sidney Street and Hills Road", [[1620, 980], [2080, 1060], [2150, 1450], [2220, 1950], [2320, 3060]]),
    ("Trinity Street and King's Parade", [[1620, 980], [1760, 1250], [1700, 1650], [1685, 1810]]),
    ("Trumpington Street", [[1685, 1810], [1650, 2250], [1590, 3060]]),
    ("Market Street", [[1745, 1350], [2132, 1350]]),
    ("Downing Street", [[1672, 1990], [1950, 2000], [2223, 1990]]),
    ("Lensfield Road", [[1640, 2380], [2256, 2380]]),
    ("East Road", [[2120, 1250], [2860, 1300]]),
    ("Mill Road", [[2190, 1750], [2860, 1860]]),
]
NEW_DISTRICTS = [
    {"id": "chesterton", "name": "Chesterton", "site": [2250, 330], "colour": "#36342f", "layer_weights": {"student": 0.2, "service": 0.8}, "traffic": 0.4, "antagonist_share": 0.1, "topic_lean": ["housing", "nhs"]},
    {"id": "petersfield", "name": "Petersfield and Mill Road", "site": [2600, 1800], "colour": "#3c3732", "layer_weights": {"student": 0.3, "service": 0.7}, "traffic": 0.7, "antagonist_share": 0.07, "topic_lean": ["housing", "wages"]},
    {"id": "trumpington", "name": "Trumpington Road", "site": [1950, 2780], "colour": "#38362f", "layer_weights": {"student": 0.4, "service": 0.6}, "traffic": 0.5, "antagonist_share": 0.08, "topic_lean": ["nhs", "housing"]},
]
NEW_HOUSING = [
    {"name": "Chesterton Road houses", "kind": "housing", "rect": [2150, 330, 200, 90], "streets": ["Chesterton Road", "De Freville Avenue"]},
    {"name": "Mill Road terraces", "kind": "housing", "rect": [2500, 1950, 220, 90], "streets": ["Mill Road", "Gwydir Street"]},
    {"name": "Brookside flats", "kind": "housing", "rect": [1900, 2600, 180, 100], "streets": ["Brookside", "Bateman Street"]},
]
# Rough centres for the named buildings; each goes to the nearest spot that fits.
TARGETS = {
    "St John's College": (1490, 1110), "Trinity College": (1520, 1330), "King's College Chapel": (1540, 1600),
    "University Library": (990, 1250), "Market Square": (1880, 1460), "Lion Yard": (1880, 1650),
    "Green Street flats": (1850, 1220), "Sidney Sussex": (1960, 1180), "New Museums Site": (1800, 1900),
    "Downing Site": (1860, 2120), "Downing College": (1960, 2290), "Fitzwilliam Museum": (1500, 2150),
    "Sidgwick Site": (650, 1700), "Newnham College": (560, 2050), "Robinson College": (560, 1200),
    "Churchill College": (480, 520), "Fitzwilliam College": (900, 520), "Murray Edwards College": (1000, 780),
    "Castle Mound": (1220, 470), "Shelly Row houses": (1560, 460), "Magdalene College": (1460, 600),
    "Your flat": (2420, 1580), "Hobson Street flats": (2400, 1170), "Office to let": (2450, 980),
    "Eltisley Avenue houses": (560, 2560), "Chesterton Road houses": (2250, 360),
    "Mill Road terraces": (2560, 2000), "Brookside flats": (1950, 2600),
}
SITES = {"hill": [700, 560], "castle": [1180, 380], "johns": [1700, 830], "west": [560, 1150], "backs": [1180, 1450],
         "centre": [1500, 1450], "market": [2050, 1250], "sidgwick": [600, 1800], "newnham": [700, 2450], "downing": [1900, 2150]}


def seg_pts(pts, step=6):
    out = []
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        n = int(math.hypot(b[0] - a[0], b[1] - a[1]) / step) + 1
        for k in range(n + 1):
            out.append((a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n))
    return out


def in_poly(p, poly):
    x, y = p
    inside = False
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, yi = poly[i]; xj, yj = poly[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi + 1e-9) + xi:
            inside = not inside
        j = i
    return inside


def shrink(poly, d):
    cx = sum(p[0] for p in poly) / len(poly); cy = sum(p[1] for p in poly) / len(poly)
    out = []
    for x, y in poly:
        L = math.hypot(x - cx, y - cy)
        out.append((x - (x - cx) / L * d, y - (y - cy) / L * d))
    return out


m["roads"] = [{"name": n, "points": p} for n, p in ROADS]
road_samples = [seg_pts(p) for _, p in ROADS]
river_samples = seg_pts(m["river"]["points"])
RIVER_HALF = m["river"]["width"] / 2
boundary = [tuple(p) for p in m["boundary"]["points"]]
inner = shrink(boundary, 60)


def dist_rect(rect, p):
    x, y, w, h = rect
    dx = max(x - p[0], 0, p[0] - (x + w)); dy = max(y - p[1], 0, p[1] - (y + h))
    return math.hypot(dx, dy)


def min_dist(rect, samples):
    return min(dist_rect(rect, p) for p in samples)


def rect_ok(rect, others, road_gap, river_gap, gap):
    x, y, w, h = rect
    for c in [(x, y), (x + w, y), (x, y + h + 40), (x + w, y + h + 40)]:
        if not in_poly(c, inner):
            return False
    if any(min_dist(rect, s) < HALF + road_gap for s in road_samples):
        return False
    if min_dist(rect, river_samples) < RIVER_HALF + river_gap:
        return False
    for o in others:
        X, Y, Wd, Hd = o
        # keep a walking gap all round and room in front of each door (south side)
        if x < X + Wd + gap and X < x + w + gap and y < Y + Hd + gap + 30 and Y < y + h + gap + 30:
            return False
    return True


# 1. districts: add the new ones, then Voronoi cells that cover the whole map
for d in NEW_DISTRICTS:
    if not any(x["id"] == d["id"] for x in m["districts"]):
        m["districts"].append({k: v for k, v in d.items() if k != "site"})
sites = dict(SITES)
for d in NEW_DISTRICTS:
    sites[d["id"]] = d["site"]


def clip(poly, a, b, c):
    # keep the side where a*x + b*y <= c
    out = []
    for i in range(len(poly)):
        p, q = poly[i], poly[(i + 1) % len(poly)]
        fp = a * p[0] + b * p[1] - c; fq = a * q[0] + b * q[1] - c
        if fp <= 0:
            out.append(p)
        if (fp < 0) != (fq < 0):
            t = fp / (fp - fq)
            out.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return out


for d in m["districts"]:
    s = sites[d["id"]]
    poly = [(0, 0), (W, 0), (W, H), (0, H)]
    for o, t in sites.items():
        if o == d["id"]:
            continue
        a, b = t[0] - s[0], t[1] - s[1]
        c = (t[0] ** 2 + t[1] ** 2 - s[0] ** 2 - s[1] ** 2) / 2
        poly = clip(poly, a, b, c)
    d["polygon"] = [[round(x), round(y)] for x, y in poly]
    xs = [p[0] for p in poly]; ys = [p[1] for p in poly]
    d["rect"] = [round(min(xs)), round(min(ys)), round(max(xs) - min(xs)), round(max(ys) - min(ys))]
    d["site"] = s


def district_of(p):
    for d in m["districts"]:
        if in_poly(p, d["polygon"]):
            return d["id"]
    return ""


# 2. named buildings: keep each where it is if it fits, else the nearest spot that does
named = [l for l in m["landmarks"] if l.get("kind") not in ("house", "shop")]
for h in NEW_HOUSING:
    if not any(l["name"] == h["name"] for l in named):
        named.append(h)
placed = []
named.sort(key=lambda l: -l["rect"][2] * l["rect"][3])
for lm in named:
    x, y, w, h = lm["rect"]
    if lm["name"] in TARGETS:
        x, y = TARGETS[lm["name"]][0] - w / 2, TARGETS[lm["name"]][1] - h / 2
    home = ""
    best = None
    for r in range(0, 700, 15):
        for k in range(max(1, r // 10)):
            ang = 2 * math.pi * k / max(1, r // 10)
            cand = [round(x + math.cos(ang) * r), round(y + math.sin(ang) * r), w, h]
            if home and district_of((cand[0] + w / 2, cand[1] + h / 2)) != home and r > 0:
                continue
            if rect_ok(cand, placed, 30, 40, 50):
                best = cand
                break
        if best:
            break
    if not best:
        # A smaller footprint for big buildings in tight spots.
        w, h = round(w * 0.8), round(h * 0.8)
        for r in range(0, 700, 15):
            for k in range(max(1, r // 10)):
                ang = 2 * math.pi * k / max(1, r // 10)
                cand = [round(x + math.cos(ang) * r), round(y + math.sin(ang) * r), w, h]
                if rect_ok(cand, placed, 30, 40, 50):
                    best = cand
                    break
            if best:
                break
    if not best:
        print("could not place", lm["name"])
        best = lm["rect"]
    lm["rect"] = best
    placed.append(best)

# 3. ordinary houses and shops between the roads, so you walk along streets
fillers = []
busy = {"centre", "market", "johns", "downing", "petersfield"}
for attempt in range(20000):
    w = rng.randrange(70, 160, 10); h = rng.randrange(50, 100, 10)
    x = rng.randrange(150, W - 150 - w); y = rng.randrange(120, H - 150 - h)
    did = district_of((x + w / 2, y + h / 2))
    if did in ("", "backs"):
        continue
    cand = [x, y, w, h]
    if rect_ok(cand, placed, 14, 30, 38):
        kind = "shop" if did in busy and rng.random() < 0.45 else "house"
        fillers.append({"name": "", "kind": kind, "rect": cand})
        placed.append(cand)
m["landmarks"] = named + fillers

# 4. trees on open ground: lots on the Backs, a few elsewhere (they don't block you)
trees = []
for attempt in range(6000):
    x = rng.uniform(150, W - 150); y = rng.uniform(150, H - 150)
    if not in_poly((x, y), inner):
        continue
    did = district_of((x, y))
    if did != "backs" and rng.random() < 0.75:
        continue
    r = rng.uniform(14, 26)
    box = [x - r, y - r, 2 * r, 2 * r]
    if any(min_dist(box, s) < HALF + 8 for s in road_samples):
        continue
    if min_dist(box, river_samples) < RIVER_HALF + 10:
        continue
    if any(dist_rect(b, (x, y)) < r + 12 for b in placed):
        continue
    if any(math.hypot(x - t[0], y - t[1]) < r + t[2] for t in trees):
        continue
    trees.append([round(x), round(y), round(r)])
    if len(trees) >= 320:
        break
m["trees"] = trees
m["walk"]["road_half_width"] = HALF
m["walk"]["bridge_extra_half_width"] = 16
json.dump(m, open(PATH, "w"), indent=1)
print(len(named), "named buildings,", len(fillers), "houses and shops,", len(trees), "trees,", len(m["districts"]), "districts")
