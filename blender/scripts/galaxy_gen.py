"""Task 3: deterministic galaxy generator (plain Python, no bpy - easy to port to GDScript or the server).

Run: python blender/scripts/galaxy_gen.py [--seed 1977] [--count 50]
Out: assets/levels/galaxy.json, assets/levels/system_<id>.json

Determinism
- PRNG = mulberry32 (32-bit ints only; GDScript port: mask every op with 0xFFFFFFFF).
- Map positions grow system by system (system N depends only on systems < N), so raising --count adds new systems
  without moving the first 20. Everything inside a system uses its own RNG seeded by hash32(galaxy_seed, id).
- Systems 20+ ("the deep") grow outside the original 100 x 60 ly cluster. The first 20 keep their security and
  economy exactly as in the 20-system galaxy (saves and the server's history stay valid); the deep is frontier or
  wild space with richer belts, derelict wrecks to salvage and pirate aces.
- Systems 0 (Helios) and 1 (Kordit) are hand-tuned on top of the generator (the vertical slice).
- 0.2.51: systems 50-99 are a second civilisation far to the east and the wild space between: 50-84 the Azure Concord
  (its capital Aurora = 50; its own core, frontier and wild rim, spindle stations, crystal / alien-jungle / acid
  worlds, violet and teal gas giants, Concord spaceports), 85-94 two wild chains from the old deep to the Concord,
  95-99 the Wild Heart between them (pirate havens). They grow from their own RNG, so systems 0-49 stay as they were.

Coordinates inside a system = Godot world space: metres, +Y up, the star at the origin.
Orientation of a node = "forward" (its -Z, where a docking slot opens) + "up" -> Basis.looking_at(forward, up).
Galaxy map coordinates = light years, x right, y down (screen-like), cluster about 100 x 60 ly.
"""
import json
import math
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "levels")
M32 = 0xFFFFFFFF


# ------------------------------------------------------------------ PRNG
def imul(a, b):
    return (a * b) & M32


def hash32(*vals):
    h = 2166136261
    for v in vals:
        for byte in int(v & M32).to_bytes(4, "little"):
            h = imul(h ^ byte, 16777619)
    return h


class Rng:
    def __init__(self, seed):
        self.a = seed & M32

    def next(self):
        self.a = (self.a + 0x6D2B79F5) & M32
        t = self.a
        t = imul(t ^ (t >> 15), t | 1)
        t = (t ^ ((t + imul(t ^ (t >> 7), t | 61)) & M32)) & M32
        return ((t ^ (t >> 14)) & M32) / 4294967296.0

    def rng(self, a, b):
        return a + (b - a) * self.next()

    def int(self, a, b):  # inclusive
        return a + int(self.next() * (b - a + 1)) % (b - a + 1)

    def pick(self, seq):
        return seq[int(self.next() * len(seq)) % len(seq)]

    def weighted(self, pairs):
        tot = sum(w for _, w in pairs)
        r = self.next() * tot
        for v, w in pairs:
            r -= w
            if r <= 0:
                return v
        return pairs[-1][0]


# ------------------------------------------------------------------ names (en + ru from one syllable table)
SYL = [("ve", "ве"), ("ga", "га"), ("lan", "лан"), ("tor", "тор"), ("ri", "ри"), ("sa", "са"), ("mar", "мар"),
       ("ne", "не"), ("ka", "ка"), ("del", "дел"), ("ox", "окс"), ("ra", "ра"), ("thea", "тея"), ("lu", "лу"),
       ("cyn", "син"), ("dor", "дор"), ("ma", "ма"), ("ris", "рис"), ("ta", "та"), ("van", "ван"), ("zel", "зел"),
       ("o", "о"), ("bra", "бра"), ("nis", "нис"), ("el", "эл"), ("ta", "та"), ("ion", "ион"), ("sol", "сол"),
       ("ar", "ар"), ("go", "го"), ("cas", "кас"), ("mi", "ми"), ("ra", "ра"), ("vel", "вел"), ("aur", "авр"),
       ("u", "у"), ("lis", "лис"), ("ter", "тер"), ("na", "на"), ("xis", "ксис"), ("yr", "ир"), ("pha", "фа")]
END = [("", ""), ("", ""), ("", ""), (" Prime", " Прайм"), (" Major", " Мажор"), (" Minor", " Минор")]
STATION_WORDS = [("Port", "Порт"), ("Hub", "Узел"), ("Gate", "Врата"), ("Station", "Станция"), ("Outpost", "Пост"),
                 ("Haven", "Гавань"), ("Dock", "Док"), ("Works", "Завод")]


def make_name(r, used, ends=None):
    for _ in range(100):
        n = 2 if r.next() < 0.7 else 3
        parts = [r.pick(SYL) for _ in range(n)]
        vow = "aeiouy"
        if len(set(p[0] for p in parts)) < n:
            continue
        if any(parts[i][0][-1] in vow and parts[i + 1][0][0] in vow for i in range(n - 1)):
            continue
        if any(parts[i][0][-1] not in vow and parts[i + 1][0][0] not in vow and n == 3 for i in range(n - 1)):
            continue
        en = "".join(p[0] for p in parts)
        ru = "".join(p[1] for p in parts)
        if len(en) < 4 or len(en) > 9 or en in used:
            continue
        e = r.pick(ends or END)
        used.add(en)
        return en.capitalize() + e[0], ru.capitalize() + e[1]
    return f"System {len(used)}", f"Система {len(used)}"


# ------------------------------------------------------------------ tables
STARS = {  # kind: (sky panorama, light colour, light energy, ambient colour, star visual radius m, weight)
    "yellow": dict(sky="yellow", color="#fff1d6", energy=1.6, ambient="#2a2a40", radius=4000, w=4),
    "red": dict(sky="red", color="#ffb08a", energy=1.15, ambient="#2a1818", radius=6500, w=3),
    "blue": dict(sky="blue", color="#d6e6ff", energy=2.1, ambient="#1c2638", radius=3000, w=2),
    "white": dict(sky="blue", color="#f4f6ff", energy=1.8, ambient="#22263a", radius=3500, w=2),
}
ECON = {
    "mining": dict(ru="добывающая", planets=[("gas_orange", 3), ("gas_blue", 2), ("volcanic", 3), ("desert", 2), ("ice", 2)]),
    "industrial": dict(ru="промышленная", planets=[("terran", 2), ("desert", 3), ("volcanic", 1), ("gas_orange", 1), ("ice", 1)]),
    "agricultural": dict(ru="аграрная", planets=[("terran", 4), ("ocean", 4), ("toxic", 1), ("gas_blue", 1)]),
    "hightech": dict(ru="высокотехнологичная", planets=[("ocean", 2), ("terran", 2), ("ice", 2), ("gas_blue", 2), ("toxic", 1)]),
}
SECURITY = {0: dict(id="core", ru="Центр — мирная зона", pvp=False, police=1.0, pirates=0.15),
            1: dict(id="frontier", ru="Окраина", pvp=False, police=0.35, pirates=0.6),
            2: dict(id="wild", ru="Дикий космос", pvp=True, police=0.0, pirates=1.0)}
GAS = ("gas_orange", "gas_blue", "gas_violet", "gas_teal")
# 0.2.51: the second region's worlds per economy (new kinds: crystal, jungle, gas_violet, gas_teal; toxic is landable)
REGION_PLANETS = {
    "concord": {
        "mining": [("gas_violet", 3), ("gas_teal", 2), ("crystal", 3), ("volcanic", 1), ("ice", 1)],
        "industrial": [("crystal", 2), ("desert", 1), ("jungle", 1), ("gas_violet", 1), ("toxic", 1), ("terran", 1)],
        "agricultural": [("jungle", 4), ("ocean", 2), ("terran", 1), ("gas_teal", 1)],
        "hightech": [("crystal", 3), ("jungle", 2), ("ocean", 1), ("gas_teal", 2), ("ice", 1)]},
    "wilds": {e: [("toxic", 3), ("volcanic", 3), ("crystal", 2), ("gas_violet", 2), ("gas_orange", 1), ("desert", 1),
                  ("ice", 1), ("jungle", 1)] for e in ("mining", "industrial", "agricultural", "hightech")},
}
REGION_LIVERIES = {
    "concord": {0: [("#f2f4f2", "#1fb8a8"), ("#e8ecf2", "#c9a032"), ("#f4f2ee", "#7a5ad0")],
                1: [("#dcdcd4", "#1f9c8f"), ("#e0d8c8", "#c9a032"), ("#d8dce4", "#6a7ad8")],
                2: [("#a8a4a8", "#6a3a9a"), ("#8f8a84", "#2f8a7a")]},
    "wilds": {2: [("#9a948c", "#7a8a2a"), ("#8f8a84", "#a8281f"), ("#a09486", "#5a5f66")]},
}
REGION_SECURITY_RU = {"concord": {0: "Содружество — мирная зона", 1: "Окраина Содружества", 2: "Дикий рубеж Содружества"},
                      "wilds": {2: "Дикий перешеек"}}
REGION_SECURITY_EN = {"concord": {0: "concord core", 1: "concord frontier", 2: "concord rim"}, "wilds": {2: "wild bridge"}}
LIVERIES = {0: [("#ffffff", "#e8762a"), ("#c9d4e6", "#2f6fd0"), ("#ffffff", "#2fb0a8")],
            1: [("#c8b69a", "#8a5a2b"), ("#d8d2c8", "#c9a032"), ("#ffffff", "#e8762a")],
            2: [("#a89f94", "#a8281f"), ("#8f8a84", "#5a5f66")]}
CORE_CENTER = (50.0, 31.0)
ORIGINAL = 20   # the first galaxy: its systems never change
FIRST_GALAXY = 50          # 0.2.51: systems 0-49 (the old galaxy) never change either
CONCORD_CENTER = (182.0, 40.0)
CONCORD_N = 35
CONCORD_R = 30.0
BRIDGE_ANCHORS = (36, 46)  # Torra (north) and Zelion (south): the old deep's east edge
END_CONCORD = [("", ""), ("", ""), ("", ""), (" Nova", " Нова"), (" Alta", " Альта"), (" Serena", " Серена")]
END_WILDS = [("", ""), ("", ""), (" Drift", " Дрейф"), (" Reach", " Предел"), (" Scar", " Шрам")]


# ------------------------------------------------------------------ vector helpers
def v3(x, y, z):
    return [round(x, 1), round(y, 1), round(z, 1)]


def add(a, b):
    return [a[i] + b[i] for i in range(3)]


def sub(a, b):
    return [a[i] - b[i] for i in range(3)]


def mul(a, s):
    return [a[i] * s for i in range(3)]


def norm(a):
    L = math.sqrt(sum(x * x for x in a)) or 1.0
    return [x / L for x in a]


def length(a):
    return math.sqrt(sum(x * x for x in a))


def lerp3(a, b, t):
    return [a[i] + (b[i] - a[i]) * t for i in range(3)]


def cross(a, b):
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def rnd_dir(r, flat=0.15):
    a = r.rng(0, 2 * math.pi)
    y = r.rng(-flat, flat)
    return norm([math.cos(a), y, math.sin(a)])


def r1(v):
    return [round(x, 1) for x in v]


def r3(v):
    return [round(x, 4) for x in v]


# ------------------------------------------------------------------ galaxy map
def grow_map(seed, count):
    r = Rng(hash32(seed, 0xC0FFEE))
    pts = [(50.0, 31.0), (58.4, 35.9)]  # Helios (core centre), Kordit (frontier, 9.7 ly)
    while len(pts) < count:
        for _ in range(600):
            # grow from systems with few neighbours, so the cluster spreads evenly around Helios
            base = r.weighted([(q, 1.0 / (1 + sum(1 for o in pts if math.dist(o, q) < 10.5)) ** 2) for q in pts])
            a = r.rng(0, 2 * math.pi)
            d = r.rng(7.2, 9.8)
            p = (base[0] + math.cos(a) * d, base[1] + math.sin(a) * d * 0.9)
            lo, hi = ((6, 5), (94, 55)) if len(pts) < ORIGINAL else ((-34, -22), (134, 82))
            if not (lo[0] <= p[0] <= hi[0] and lo[1] <= p[1] <= hi[1]):
                continue
            if min(math.dist(p, q) for q in pts) < 7.0:
                continue
            pts.append(p)
            break
        else:
            raise RuntimeError("map growth stuck")
    return [(round(x, 2), round(y, 2)) for x, y in pts]


def _ok(p, pts, lo=7.0):
    return min(math.dist(p, q) for q in pts) >= lo


def grow_second(seed, pts):
    """0.2.51: the Azure Concord (35 systems round CONCORD_CENTER, the capital first), two wild chains from the old
    deep's east edge to the nearest Concord systems, and the Wild Heart (5 systems) between the chains.
    Returns (points, region per point) for ids 50.. in order."""
    r = Rng(hash32(seed, 0xA2C0))
    allp = list(pts)
    conc = [CONCORD_CENTER]
    allp.append(CONCORD_CENTER)
    while len(conc) < CONCORD_N:
        for _ in range(2000):
            base = r.weighted([(q, 1.0 / (1 + sum(1 for o in conc if math.dist(o, q) < 10.5)) ** 2) for q in conc])
            a = r.rng(0, 2 * math.pi)
            d = r.rng(7.2, 9.4)
            p = (base[0] + math.cos(a) * d, base[1] + math.sin(a) * d * 0.9)
            if math.dist(p, CONCORD_CENTER) > CONCORD_R or not _ok(p, allp):
                continue
            conc.append(p)
            allp.append(p)
            break
        else:
            raise RuntimeError("concord growth stuck")
    chains = []
    for anchor in BRIDGE_ANCHORS:
        a = pts[anchor]
        b = min(conc, key=lambda q: math.dist(q, a))
        D = math.dist(a, b)
        n = max(2, math.ceil(D / 8.4))
        ux, uy = (b[0] - a[0]) / D, (b[1] - a[1]) / D
        for _ in range(4000):
            ch, prev, good = [], a, True
            for k in range(1, n):
                t = k / n + r.rng(-0.04, 0.04)
                j = r.rng(-3.0, 3.0)
                p = (a[0] + (b[0] - a[0]) * t - uy * j, a[1] + (b[1] - a[1]) * t + ux * j)
                if not (6.8 <= math.dist(prev, p) <= 9.6) or not _ok(p, allp + ch, 7.0):
                    good = False
                    break
                ch.append(p)
                prev = p
            if good and math.dist(prev, b) <= 9.6:
                break
        else:
            raise RuntimeError("bridge chain stuck")
        chains.append(ch)
        allp += ch
    heart = []
    mids = chains[0][len(chains[0]) // 2 - 1:len(chains[0]) // 2 + 1] + chains[1][len(chains[1]) // 2 - 1:len(chains[1]) // 2 + 1]
    heart_n = 50 - len(conc) - len(chains[0]) - len(chains[1])   # 50 new systems in all
    lo_y = max(q[1] for q in chains[0][:3]) + 2.5
    hi_y = min(q[1] for q in chains[1][:3]) - 2.5
    for _ in range(20000):
        if len(heart) >= heart_n:
            break
        base = r.pick(mids + heart)
        a = r.rng(0, 2 * math.pi)
        d = r.rng(7.2, 9.4)
        p = (base[0] + math.cos(a) * d, base[1] + math.sin(a) * d)
        if lo_y <= p[1] <= hi_y and p[0] < 146.0 and _ok(p, allp + heart, 7.0):
            heart.append(p)
    if len(heart) < 3:
        raise RuntimeError("wild heart growth stuck")
    allp += heart
    # whatever did not fit in the Heart goes to the Concord's rim
    while len(conc) + len(chains[0]) + len(chains[1]) + len(heart) < 50:
        for _ in range(4000):
            base = r.pick(conc)
            a = r.rng(0, 2 * math.pi)
            d = r.rng(7.2, 9.4)
            p = (base[0] + math.cos(a) * d, base[1] + math.sin(a) * d * 0.9)
            if math.dist(p, CONCORD_CENTER) <= CONCORD_R + 8 and _ok(p, allp):
                conc.append(p)
                allp.append(p)
                break
        else:
            raise RuntimeError("concord rim growth stuck")
    out = conc + chains[0] + chains[1] + heart
    regions = ["concord"] * len(conc) + ["wilds"] * (len(chains[0]) + len(chains[1]) + len(heart))
    return [(round(x, 2), round(y, 2)) for x, y in out], regions


def concord_security(p):
    d = math.dist(p, CONCORD_CENTER)
    return 0 if d < 15 else (1 if d < 25 else 2)


def security_levels(pts):
    """Rank by distance from the core: nearest ~35% = core (peaceful), next ~35% = frontier, rest = wild.
    Helios is always core, Kordit always frontier."""
    order = sorted(range(len(pts)), key=lambda i: math.dist(pts[i], CORE_CENTER))
    lev = {}
    n = len(pts)
    for rank, i in enumerate(order):
        lev[i] = 0 if rank < round(n * 0.35) else (1 if rank < round(n * 0.7) else 2)
    lev[0], lev[1] = 0, 1
    return lev


DEEP_LY = 34.0   # new systems this far from the core are "the deep"


def deep_security(p):
    """Systems beyond the first 20, by distance from the core: core, frontier, then wild space."""
    d = math.dist(p, CORE_CENTER)
    return 0 if d < 20 else (1 if d < DEEP_LY else 2)


# ------------------------------------------------------------------ one system
def build_system(seed, sid, pos, sec, used_names, econ_override=None, star_override=None, name_override=None,
                 hook_planets=None, hook_stations=None, deep=False, region=None):
    """region None = the old galaxy (0-49): every random draw stays exactly as it was. "concord" / "wilds" = 0.2.51."""
    r = Rng(hash32(seed, sid, 77))
    ends = END_CONCORD if region == "concord" else (END_WILDS if region == "wilds" else None)
    name_en, name_ru = name_override or make_name(r, used_names, ends)
    if region == "concord":
        star = star_override or r.weighted([("yellow", 3), ("white", 3), ("blue", 3), ("red", 1)])
        econ = econ_override or r.weighted([("mining", 2), ("industrial", 2), ("agricultural", 3), ("hightech", 4)])
    elif region == "wilds":
        star = star_override or r.weighted([("red", 4), ("yellow", 2), ("blue", 1), ("white", 1)])
        econ = econ_override or r.weighted([("mining", 5), ("industrial", 2), ("agricultural", 1), ("hightech", 1)])
    else:
        star = star_override or r.weighted([(k, v["w"]) for k, v in STARS.items()])
        econ = econ_override or r.weighted([("mining", 3), ("industrial", 3), ("agricultural", 3), ("hightech", 2)])
    st = STARS[star]
    sky = "nebula" if sec == 2 else st["sky"]
    if region == "concord":
        sky = "nebula" if sec == 2 else ("aurora" if r.next() < 0.7 else st["sky"])
    elif region == "wilds":
        sky = "emerald" if r.next() < 0.7 else "nebula"
    ptable = REGION_PLANETS[region][econ] if region else ECON[econ]["planets"]
    npl = r.int(1, 4)
    planets = []
    orbit = r.rng(110e3, 160e3)
    for i in range(npl):
        kind = r.weighted(ptable)
        gas = kind in GAS
        radius = r.rng(25e3, 40e3) if gas else r.rng(6e3, 15e3)
        d = rnd_dir(r, 0.05)
        pos3 = mul(d, orbit)
        planets.append(dict(
            id=i, name_en=f"{name_en} {'ABCD'[i]}", name_ru=f"{name_ru} {'АБВГ'[i]}", type=kind,
            texture=f"planets/{kind}_{r.int(0, 1)}", hue_shift=round(r.rng(-0.06, 0.06), 3),
            clouds=(-1 if gas or kind == "toxic" else r.int(0, 3)), ring=(r.int(0, 1) if gas and r.next() < 0.55 else -1),
            radius=round(radius), position=r1(pos3), axial_tilt=round(r.rng(-25, 25), 1),
            rotation_period=round(r.rng(600, 2400)), atmosphere=(kind not in ("ice",)),
            solid=not gas, spaceport=(not gas and r.next() < 0.65) if region else (not gas and kind != "toxic" and r.next() < 0.6),
            spaceport_latlon=[round(r.rng(-50, 50), 1), round(r.rng(-180, 180), 1)]))
        if region == "concord":
            planets[-1]["port_style"] = "concord"   # domed hangar, needle tower (build_spaceport.py --style concord)
        orbit += r.rng(120e3, 220e3)
    if hook_planets:
        hook_planets(planets)
    # stations: one per planet (two at the main planet of busy systems)
    stations = []
    sw_used = set()
    for p in planets:
        n_st = 1 + (1 if p["id"] == 0 and r.next() < 0.35 else 0)
        for k in range(n_st):
            kind = "mining" if p["type"] in GAS or (econ == "mining" and r.next() < 0.5) else "ring"
            if region == "concord" and kind == "ring" and r.next() < 0.8:
                kind = "spindle"   # 0.2.51: the Concord's own station (concept/concord/concord_station.png)
            # outside the planet's ring if it has one
            alt = (p["radius"] * 2.5 + r.rng(3e3, 5e3)) if p["ring"] >= 0 else p["radius"] + r.rng(4e3, 7e3)
            d = rnd_dir(r, 0.25)
            spos = add(p["position"], mul(d, alt))
            # the slot (and the approach from the jump point) runs across the starlight, away from the planet:
            # the player flies in with the star to the side, as in the concept art, not into it or with it behind
            fwd = norm(cross([0, 1, 0], norm(spos)))
            if sum(fwd[i] * (spos[i] - p["position"][i]) for i in range(3)) < 0:
                fwd = mul(fwd, -1)
            fwd = norm(add(fwd, [0, r.rng(-0.12, 0.12), 0]))
            hull, liv = r.pick(REGION_LIVERIES.get(region, {}).get(sec) or LIVERIES[sec]) if region else r.pick(LIVERIES[sec])
            for _ in range(10):
                w = r.pick(STATION_WORDS)
                if w[0] not in sw_used:
                    break
            sw_used.add(w[0])
            stations.append(dict(
                id=len(stations), name_en=f"{p['name_en']} {w[0]}", name_ru=f"{w[1]} {p['name_ru']}",
                kind=kind, model=f"architecture/station_{kind}.gltf", planet=p["id"], position=r1(spos),
                forward=r3(fwd), up=[0, 1, 0], spin_deg_s=round(r.rng(3.5, 7.0) if kind in ("ring", "spindle") else r.rng(1.0, 2.0), 2),
                hull_tint=hull, livery=liv, services=["market", "shipyard", "repair", "bank", "bounty"] +
                (["price_digest"] if sec < 2 else []) + (["black_market"] if sec == 2 else [])))
    if hook_stations:
        hook_stations(stations, planets)
    main = stations[0]
    # jump-in point: 30-60 km out along the main station's slot axis (+-25 deg), never inside a planet
    ang = math.radians(r.rng(-25, 25))
    f0 = main["forward"]
    side = norm(cross(f0, [0, 1, 0]))
    jd = norm(add(add(mul(f0, math.cos(ang)), mul(side, math.sin(ang))), [0, r.rng(-0.15, 0.15), 0]))
    jump_dist = r.rng(30e3, 60e3)
    jump_in = add(main["position"], mul(jd, jump_dist))
    for p in planets:
        if length(sub(jump_in, p["position"])) < p["radius"] * 1.6:
            jump_in = add(main["position"], mul(jd, -jump_dist))
    jump_fwd = norm(sub(main["position"], jump_in))
    markers = [dict(kind="jump_in", id="jump_in", position=r1(jump_in), forward=r3(jump_fwd))]
    beacon = 0
    for s_ in stations:
        app = add(s_["position"], mul(s_["forward"], 5000))
        markers.append(dict(kind="station_approach", id=f"station_approach_{s_['id']}", station=s_["id"],
                            position=r1(app), forward=r3(mul(s_["forward"], -1))))
        markers.append(dict(kind="nav_beacon", id=f"nav_beacon_{beacon}", station=s_["id"],
                            position=r1(add(app, [0, 1500, 0]))))
        beacon += 1
    markers.append(dict(kind="nav_beacon", id=f"nav_beacon_{beacon}", position=r1(add(jump_in, [0, -800, 0]))))
    # asteroid fields: a slab across the path jump_in -> main station (belt), plus planetary rings fields
    fields = []
    has_belt = econ == "mining" or r.next() < 0.35 or (deep and r.next() < 0.5)
    if has_belt:
        t = r.rng(0.35, 0.6)
        c = lerp3(jump_in, main["position"], t)
        fields.append(dict(id=0, kind="belt", center=r1(c), normal=r3(jump_fwd), radius=round(r.rng(9e3, 14e3)),
                           thickness=round(r.rng(2.5e3, 4e3)), count=r.int(260, 420), seed=r.int(1, 1 << 30),
                           size=[30, 380], mix={"stone": 4, "iron": 2, "carbon": 2, "metal": 1, "ice": 1}))
        if deep:   # the deep: metal-rich rocks (titanium, rare metals) and more of them
            fields[-1].update(count=fields[-1]["count"] + 120, mix={"stone": 3, "iron": 3, "carbon": 1, "metal": 3, "ice": 1},
                              rich=True)
    # pirate ambush candidates along the lane and in the field
    for k in range(3):
        t = 0.25 + 0.25 * k
        p = add(lerp3(jump_in, main["position"], t), mul(rnd_dir(r, 0.4), r.rng(2e3, 5e3)))
        markers.append(dict(kind="pirate_ambush", id=f"pirate_ambush_{k}", position=r1(p)))
    if deep:
        # a derelict off the lane: a wrecked freighter with salvage (and sometimes its killers still around)
        mid = lerp3(jump_in, main["position"], r.rng(0.3, 0.7))
        off = norm(cross(jump_fwd, [0, 1, 0]))
        dpos = add(add(mid, mul(off, r.rng(9e3, 16e3) * (1 if r.next() < 0.5 else -1))), [0, r.rng(-2e3, 2e3), 0])
        markers.append(dict(kind="derelict", id="derelict_0", position=r1(dpos),
                            cargo=r.weighted([("rare_metals", 2), ("electronics", 2), ("medicine", 2), ("weapons", 1), ("uranium", 1)]),
                            containers=r.int(3, 5), guarded=round(0.35 if sec == 1 else 0.6, 2)))
    lanes = []
    for s_ in stations:
        app = add(s_["position"], mul(s_["forward"], 5000))
        mid = add(lerp3(jump_in, app, 0.5), mul(rnd_dir(r, 0.3), 3000))
        lanes.append(dict(id=f"trade_lane_{s_['id']}", station=s_["id"], points=[r1(jump_in), r1(mid), r1(app)]))
    patrols = []
    if SECURITY[sec]["police"] > 0:
        for s_ in stations[:2]:
            ring = []
            for k in range(6):
                a = 2 * math.pi * k / 6
                off = [math.cos(a) * 9000, math.sin(a * 2) * 1500, math.sin(a) * 9000]
                ring.append(r1(add(s_["position"], off)))
            patrols.append(dict(id=f"patrol_route_{s_['id']}", station=s_["id"], points=ring, loop=True))
    lighting = dict(star=star, sky=f"sky/sky_{sky}.png", light_color=st["color"], light_energy=st["energy"],
                    ambient_color=st["ambient"], ambient_energy=0.35, sky_energy=0.6 if sky != "nebula" else 0.8,
                    star_radius=st["radius"], glow=True)
    out = dict(id=sid, name_en=name_en, name_ru=name_ru, map_pos=list(pos), star=star, economy=econ,
               economy_ru=ECON[econ]["ru"], security=sec, security_id=SECURITY[sec]["id"],
               security_ru=SECURITY[sec]["ru"], pvp_allowed=SECURITY[sec]["pvp"], police_level=SECURITY[sec]["police"],
               pirate_level=SECURITY[sec]["pirates"], deep=deep, lighting=lighting, star_position=[0, 0, 0], planets=planets,
               stations=stations, asteroid_fields=fields, markers=markers, trade_lanes=lanes, patrol_routes=patrols,
               seed=hash32(seed, sid, 99))
    if region:
        out["region"] = region
        out["security_ru"] = REGION_SECURITY_RU[region].get(sec, out["security_ru"])
        out["security_id"] = REGION_SECURITY_EN[region].get(sec, out["security_id"])
    return out


def helios_planets(planets):
    planets[0].update(type="terran", texture="planets/terran_0", clouds=0, ring=-1, radius=9000, solid=True,
                      atmosphere=True, spaceport=True)


def helios_stations(stations, planets):
    stations[0].update(kind="ring", model="architecture/station_ring.gltf", hull_tint="#ffffff", livery="#e8762a",
                       name_en="Helios Gate", name_ru="Врата Гелиоса")


def tune_helios(s):
    """Helios: industrial core system, terran planet with a ring station, tutorial markers, no belt."""
    st = s["stations"][0]
    s["asteroid_fields"] = []
    app = next(m for m in s["markers"] if m["id"] == "station_approach_0")
    fwd = st["forward"]
    side = norm(cross(fwd, [0, 1, 0]))
    # tutorial: undock -> beacon (8 km) -> training drone -> jump point (15 km) -> jump to Kordit
    b = add(st["position"], add(mul(fwd, 8000), mul(side, 1500)))
    s["markers"] += [
        dict(kind="tutorial", id="tutorial_beacon", step=2, position=r1(b)),
        dict(kind="tutorial", id="tutorial_target", step=3, position=r1(add(b, add(mul(fwd, 2500), [0, 400, 0])))),
        dict(kind="tutorial", id="tutorial_jump", step=4, position=r1(add(st["position"], mul(fwd, 15000)))),
        dict(kind="tutorial", id="tutorial_undock", step=1, position=app["position"])]
    s["tutorial"] = dict(jump_target=1, steps=["undock", "beacon", "target", "jump", "sell"])


def kordit_planets(planets):
    del planets[2:]
    p0 = planets[0]
    p0.update(type="gas_orange", texture="planets/gas_orange_0", clouds=-1, ring=0, radius=32000, solid=False,
              atmosphere=True, spaceport=False)
    if len(planets) > 1:
        planets[1].update(type="volcanic", texture="planets/volcanic_0", clouds=1, ring=-1, radius=8000,
                          solid=True, atmosphere=True, spaceport=False)


def kordit_stations(stations, planets):
    for x in stations:
        if x["planet"] == 1:
            x.update(kind="ring", model="architecture/station_ring.gltf", spin_deg_s=5.0)
    stations[0].update(kind="mining", model="architecture/station_mining.gltf", hull_tint="#ffffff", livery="#c9a032",
                       name_en="Kordit Deep Works", name_ru="Глубинный завод Кордит", spin_deg_s=1.5)


def tune_kordit(s):
    """Kordit: mining frontier, red dwarf, banded gas giant with rings and a mining station, a dense belt across the
    path from the jump point to the station, pirates."""
    st = s["stations"][0]
    jump = next(m for m in s["markers"] if m["id"] == "jump_in")
    fwd = norm(sub(st["position"], jump["position"]))
    if not s["asteroid_fields"]:
        s["asteroid_fields"].append(dict(id=0, kind="belt", center=[0, 0, 0], normal=[0, 0, 1], radius=12000,
                                         thickness=3500, count=380, seed=424242, size=[30, 380], mix={}))
    f = s["asteroid_fields"][0]
    f.update(center=r1(lerp3(jump["position"], st["position"], 0.5)), normal=r3(fwd), radius=9000, thickness=3200,
             count=650, mix={"stone": 3, "iron": 3, "carbon": 2, "metal": 2, "ice": 1})


def aurora_planets(planets):
    """Aurora, the Concord's capital: an alien-jungle garden world with the spaceport, a crystal world, a violet giant."""
    kinds = [("jungle", 9500, True), ("crystal", 7500, True), ("gas_violet", 34000, False)]
    while len(planets) < 3:
        q = dict(planets[-1])
        q["id"] = len(planets)
        q["position"] = r1(mul(norm(q["position"]), length(q["position"]) + 170e3))
        q["name_en"] = q["name_en"][:-1] + "ABCD"[q["id"]]
        q["name_ru"] = q["name_ru"][:-1] + "АБВГ"[q["id"]]
        planets.append(q)
    del planets[3:]
    for p, (kind, rad, solid) in zip(planets, kinds):
        p.update(type=kind, texture=f"planets/{kind}_0", radius=rad, solid=solid, atmosphere=True, spaceport=solid,
                 clouds=(1 if kind == "jungle" else (3 if solid else -1)), ring=(1 if not solid else -1), hue_shift=0.0)
        if solid:
            p["port_style"] = "concord"
        else:
            p.pop("port_style", None)


def aurora_stations(stations, planets):
    stations[0].update(kind="spindle", model="architecture/station_spindle.gltf", hull_tint="#f2f4f2", livery="#1fb8a8",
                       name_en="Aurora Spire", name_ru="Шпиль Авроры", spin_deg_s=3.0)


# 0.2.53: easter eggs. A few new systems take names after the game's co-author (the Claude models: Opus, Sonnet,
# Haiku) and its maker's studio (MaxSoft). Applied after generation, so no random draw moves.
# sid: (en, ru, {old station name_en: (en, ru)})
RENAMES = {
    51: ("Opus", "Опус", {}),
    53: ("MaxSoft", "МаксСофт", {"Iongo A Works": ("MaxSoft Studio", "Студия MaxSoft")}),
    54: ("Sonnet", "Сонет", {}),
    56: ("Haiku", "Хайку", {}),
    50: (None, None, {"Aurora B Haven": ("Anthropic Yards", "Верфи Антропик")}),
}


def rename_easter_eggs(systems):
    for s in systems:
        if s["id"] not in RENAMES:
            continue
        en, ru, st_names = RENAMES[s["id"]]
        for st in s["stations"]:
            if st["name_en"] in st_names:
                st["name_en"], st["name_ru"] = st_names[st["name_en"]]
        if en:
            old_en, old_ru = s["name_en"], s["name_ru"]
            for o in [s] + s["planets"] + s["stations"]:
                o["name_en"] = o["name_en"].replace(old_en, en)
                o["name_ru"] = o["name_ru"].replace(old_ru, ru)


def main():
    seed = int(sys.argv[sys.argv.index("--seed") + 1]) if "--seed" in sys.argv else 1977
    count = int(sys.argv[sys.argv.index("--count") + 1]) if "--count" in sys.argv else 100
    pts = grow_map(seed, min(count, FIRST_GALAXY))
    regions = [None] * len(pts)
    if count > FIRST_GALAXY:
        more, reg = grow_second(seed, pts)
        pts += more[:count - FIRST_GALAXY]
        regions += reg[:count - FIRST_GALAXY]
    used = {"Helios", "Kordit", "Aurora"}
    systems = []
    lev = security_levels(pts[:ORIGINAL])
    for sid, p in enumerate(pts):
        if regions[sid]:
            reg = regions[sid]
            sec = concord_security(p) if reg == "concord" else 2
            if sid == FIRST_GALAXY:
                s = build_system(seed, sid, p, 0, used, "hightech", "white", ("Aurora", "Аврора"),
                                 hook_planets=aurora_planets, hook_stations=aurora_stations, region=reg)
                s["asteroid_fields"] = []
                s["lighting"]["sky"] = "sky/sky_aurora.png"
                s["lighting"]["sky_energy"] = 0.75
            else:
                s = build_system(seed, sid, p, sec, used, deep=(sec == 2), region=reg)
            systems.append(s)
            continue
        sec = lev[sid] if sid < ORIGINAL else deep_security(p)
        if sid == 0:
            s = build_system(seed, sid, p, sec, used, "industrial", "yellow", ("Helios", "Гелиос"),
                             hook_planets=helios_planets, hook_stations=helios_stations)
            tune_helios(s)
        elif sid == 1:
            s = build_system(seed, sid, p, sec, used, "mining", "red", ("Kordit", "Кордит"),
                             hook_planets=kordit_planets, hook_stations=kordit_stations)
            tune_kordit(s)
        else:
            s = build_system(seed, sid, p, sec, used, deep=sid >= ORIGINAL and math.dist(p, CORE_CENTER) >= DEEP_LY)
        systems.append(s)
    # balance: every economy type at least 3 times (re-roll a non-slice system's economy if needed)
    first = systems[:ORIGINAL]   # balanced as in the 20-system galaxy, so those systems keep their economy
    for econ in ECON:
        while sum(1 for s in first if s["economy"] == econ) < 4:
            cands = [s for s in first[2:] if sum(1 for t in first if t["economy"] == s["economy"]) > 4]
            cands[0]["economy"] = econ
            cands[0]["economy_ru"] = ECON[econ]["ru"]
    rename_easter_eggs(systems)
    # jump lanes for the map (<= 12 ly), distances
    lanes = []
    for i in range(len(pts)):
        for j in range(i + 1, len(pts)):
            d = math.dist(pts[i], pts[j])
            if d <= 12.0:
                lanes.append([i, j, round(d, 2)])
    os.makedirs(OUT, exist_ok=True)
    for s in systems:
        with open(os.path.join(OUT, f"system_{s['id']}.json"), "w", encoding="utf8") as f:
            json.dump(s, f, ensure_ascii=False, indent=1)
    gal = dict(seed=seed, version=1, units=dict(map="light years", system="metres, Godot axes (+Y up), star at origin"),
               start_system=0, start_station=0, map_size=[100, 60], core_center=list(CORE_CENTER),
               systems=[dict(id=s["id"], name_en=s["name_en"], name_ru=s["name_ru"], map_pos=s["map_pos"], star=s["star"],
                             economy=s["economy"], economy_ru=s["economy_ru"], security=s["security"],
                             security_id=s["security_id"], planets=len(s["planets"]), stations=len(s["stations"]),
                             belt=bool(s["asteroid_fields"]), deep=s["deep"], region=s.get("region", "home"),
                             file=f"system_{s['id']}.json") for s in systems],
               lanes=lanes)
    with open(os.path.join(OUT, "galaxy.json"), "w", encoding="utf8") as f:
        json.dump(gal, f, ensure_ascii=False, indent=1)
    # report
    from collections import Counter
    print("systems", len(systems), "lanes<=12ly", len(lanes))
    print("economy", Counter(s["economy"] for s in systems), "security", Counter(s["security"] for s in systems),
          "stars", Counter(s["star"] for s in systems))
    for s in systems[:3]:
        print(s["id"], s["name_en"], s["name_ru"], s["map_pos"], s["economy"], s["security_id"],
              [p["type"] for p in s["planets"]], [st["kind"] for st in s["stations"]],
              "jump->station km", round(length(sub(s["stations"][0]["position"], s["markers"][0]["position"])) / 1000, 1))
    print("names", [s["name_en"] for s in systems])
    for s in systems[FIRST_GALAXY:]:
        print(s["id"], s["name_en"], s["name_ru"], s["map_pos"], s["region"], s["security"], s["economy"], s["star"],
              s["lighting"]["sky"][8:], [p["type"] + ("*" if p["spaceport"] else "") for p in s["planets"]],
              [st["kind"] for st in s["stations"]])
    print("DONE")


if __name__ == "__main__":
    main()
