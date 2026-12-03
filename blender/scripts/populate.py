"""Task 4: bring the systems to life - traffic, police patrols, pirate encounters, loot, set-dressing wrecks.

Run (after galaxy_gen.py and economy_gen.py): python blender/scripts/populate.py
Adds a `population` block to every assets/levels/system_<id>.json and writes assets/levels/tutorial.json.
Godot (task5) reads these as spawn rules; nothing here is a fixed list of live ships except set dressing.

Rebuild order: galaxy_gen.py -> economy_gen.py -> populate.py (each later step edits the system JSON).
"""
import json
import math
import os
import sys
from galaxy_gen import Rng, hash32, OUT, add, mul, sub, norm, lerp3, rnd_dir, r1, r3, length

# pirate groups: (ship, group size range, weight per security level 0/1/2)
PIRATE_GROUPS = [
    dict(id="hulk_solo", ships=["pirate_hulk"], weights=[6, 5, 3]),
    dict(id="hulk_pair", ships=["pirate_hulk", "pirate_hulk"], weights=[1, 3, 3]),
    dict(id="raider_pair", ships=["pirate_raider", "pirate_raider"], weights=[0.3, 3, 4]),
    dict(id="raider_hulk", ships=["pirate_raider", "pirate_hulk"], weights=[0.5, 3, 3]),
    dict(id="interceptor", ships=["pirate_interceptor"], weights=[0, 0.6, 2.5]),
    dict(id="interceptor_raiders", ships=["pirate_interceptor", "pirate_raider", "pirate_raider"], weights=[0, 0, 1.2]),
]
# AI behaviour presets per ship (task5 implements them)
BEHAVIOUR = {
    "pirate_hulk": dict(style="brawler", engage_km=6, flee_hull=0.15, aim_skill=0.35, uses_missiles=False,
                        note="slow, flies straight at the target, lots of hull, turret fires in a wide cone"),
    "pirate_raider": dict(style="wingman_strafe", engage_km=8, flee_hull=0.25, aim_skill=0.55, uses_missiles=True,
                          note="attacks in pairs from two sides, strafing runs, fires missiles after a lock"),
    "pirate_interceptor": dict(style="ace_tail", engage_km=10, flee_hull=0.3, aim_skill=0.8, uses_missiles=True,
                               note="fast, breaks lock with hard turns, gets behind the player, boosts away when hurt"),
    "trader": dict(style="lane", note="flies its trade lane, docks, undocks after 60-120 s; calls police when shot"),
    "police": dict(style="patrol", engage_km=12, aim_skill=0.6, uses_missiles=True,
                   note="patrols, attacks pirates and wanted players on sight, helps the player in core systems"),
}
LOOT = dict(
    containers=dict(pirate_hulk=[1, 3], pirate_raider=[1, 2], pirate_interceptor=[1, 2], trader=[3, 6]),
    tonnes_per_container=[2, 5],
    goods={"iron": 4, "copper": 3, "titanium": 2, "uranium": 1, "rare_metals": 0.6, "machinery": 1.5,
           "electronics": 1, "medicine": 1, "weapons": 1.5},
    container_life_s=180, pickup_radius_m=40)


def population(sysd):
    r = Rng(hash32(sysd["seed"], 555))
    sec = sysd["security"]
    pol = sysd["police_level"]
    pir = sysd["pirate_level"]
    stations = sysd["stations"]
    traffic = []
    n_traders = [6, 4, 2][sec] + (1 if sysd["economy"] in ("industrial", "hightech") else 0)
    for i in range(n_traders):
        lane = r.pick(sysd["trade_lanes"])
        traffic.append(dict(id=f"trader_{i}", ship="trader", lane=lane["id"], station=lane["station"],
                            start_t=round(r.next(), 3), speed=round(r.rng(90, 120)), dock_wait_s=[60, 120],
                            livery=r.pick(["#e8b52a", "#2fb0a8", "#d9d6cf", "#c2452d"])))
    police = []
    for route in sysd["patrol_routes"]:
        n = max(0, round(pol * 3))
        for k in range(n):
            police.append(dict(id=f"police_{route['id']}_{k}", ship="police", route=route["id"],
                               start_t=round(k / max(1, n), 3), group=2 if sec == 0 and k == 0 else 1))
    # pirates: encounter table + timing; spawns at pirate_ambush markers or around the player in a belt
    groups = [dict(id=g["id"], ships=g["ships"], weight=g["weights"][sec]) for g in PIRATE_GROUPS if g["weights"][sec] > 0]
    ambush = [m["id"] for m in sysd["markers"] if m["kind"] == "pirate_ambush"]
    pirates = dict(
        level=pir,
        on_arrival_chance=round([0.05, 0.35, 0.6][sec], 2),        # a group waits near the jump point
        per_minute_chance=round([0.03, 0.12, 0.22][sec], 3),       # while flying in normal space (not docked)
        in_belt_bonus=0.15 if sysd["asteroid_fields"] else 0.0,
        max_groups=[1, 2, 3][sec], cooldown_s=[300, 150, 90][sec],
        spawn_markers=ambush, spawn_distance_km=[6, 12],
        groups=groups, bounty_mult=[1.0, 1.2, 1.5][sec] * (1.6 if sysd.get("deep") else 1.0),
        # an ace leads the group now and then: a named pilot, tougher, three times the bounty
        ace_chance=round([0.0, 0.08, 0.15][sec] + (0.2 if sysd.get("deep") else 0.0), 2),
        police_response_s=[25, 70, None][sec])
    # set dressing: wrecks near the ambush points, beacons, a pirate beacon in wild systems
    dressing = []
    for m in [m for m in sysd["markers"] if m["kind"] == "pirate_ambush"]:
        for k in range(r.int(1, 3) if sec else r.int(0, 1)):
            dressing.append(dict(model=f"props/wreck_{r.pick(['panel', 'engine', 'truss', 'wing'])}.gltf",
                                 position=r1(add(m["position"], mul(rnd_dir(r, 0.5), r.rng(200, 900)))),
                                 rotation_deg=[round(r.rng(0, 360)) for _ in range(3)], spin_deg_s=round(r.rng(-3, 3), 2)))
    for m in [m for m in sysd["markers"] if m["kind"] == "nav_beacon"]:
        dressing.append(dict(model="props/nav_beacon.gltf", position=m["position"], rotation_deg=[0, 0, 0], spin_deg_s=4))
    jump = next(m for m in sysd["markers"] if m["id"] == "jump_in")
    dressing.append(dict(model="props/jump_buoy.gltf", position=r1(add(jump["position"], [600, 150, 0])), rotation_deg=[0, 0, 0], spin_deg_s=10))
    dressing.append(dict(model="props/jump_buoy.gltf", position=r1(add(jump["position"], [-600, -150, 0])), rotation_deg=[0, 0, 0], spin_deg_s=-10))
    for m in [m for m in sysd["markers"] if m["kind"] == "derelict"]:
        # the wrecked freighter: big broken pieces drifting together (its cargo containers are spawned by Godot)
        for k in range(r.int(5, 8)):
            dressing.append(dict(model=f"props/wreck_{r.pick(['panel', 'engine', 'truss', 'wing'])}.gltf",
                                 position=r1(add(m["position"], mul(rnd_dir(r, 0.6), r.rng(40, 380)))),
                                 rotation_deg=[round(r.rng(0, 360)) for _ in range(3)], spin_deg_s=round(r.rng(-2, 2), 2),
                                 scale=round(r.rng(1.6, 2.6), 2)))
    if sec == 2 and ambush:
        m0 = next(m for m in sysd["markers"] if m["id"] == ambush[0])
        dressing.append(dict(model="props/pirate_beacon.gltf", position=r1(add(m0["position"], [0, 400, 0])), rotation_deg=[0, 0, 0], spin_deg_s=2))
    fx = []
    for st in stations:
        fx.append(dict(kind="station_traffic_lights", station=st["id"]))
        if st["kind"] == "mining":
            fx.append(dict(kind="flare_flame", station=st["id"], node="flare_flame"))
    if sysd["asteroid_fields"]:
        fx.append(dict(kind="belt_dust", field=0, chips_multimesh=1500, dust_particles=True))
    fx.append(dict(kind="space_dust", density=1.0 if sec < 2 else 1.4))
    return dict(traffic=traffic, police=police, pirates=pirates, set_dressing=dressing, fx=fx)


def tutorial(helios, kordit):
    m = {x["id"]: x for x in helios["markers"]}
    return dict(
        version=1, system=0, start_station=0, jump_target=1, sell_station=0, cargo=[["machinery", 5]],
        instructor=dict(name_ru="Инструктор Марта Келл", name_en="Instructor Marta Kell", portrait="concept/characters/npc_instructor.png"),
        pirates_disabled_until_step="done", skippable=True,
        steps=[
            dict(id="undock", ru="Взлёт. Плавно добавь газ и выведи корабль из шлюза — вращение станции поможет.",
                 en="Launch. Ease the throttle up and fly out of the slot.", done="ship_outside_station", marker="tutorial_undock",
                 hint_ru="Газ: W / ползунок справа на телефоне / правый триггер"),
            dict(id="beacon", ru="Видишь маяк на радаре? Развернись к нему и долети. Маршевый ускоритель — J.",
                 en="Fly to the beacon. Cruise boost: J.", done="within_m:1500", marker="tutorial_beacon",
                 hint_ru="Маркер цели на стекле показывает, куда повернуть"),
            dict(id="target", ru="Учебная мишень. Захвати её — держи в рамке, пока не замкнётся, — и стреляй. Следи за нагревом лазера.",
                 en="Lock the training drone and shoot it. Watch the laser heat.", done="destroyed:training_drone",
                 marker="tutorial_target", spawn=dict(model="props/training_drone.gltf", marker="tutorial_target", hull=40, moves=True),
                 hint_ru="Захват: удерживай цель в центре; огонь: ЛКМ / кнопка справа / правый триггер"),
            dict(id="jump", ru="Открой карту галактики, выбери Кордит и прыгай. Отойди от станции — у масс прыжок не заряжается.",
                 en="Open the galaxy map, select Kordit and jump.", done="arrived:1", marker="tutorial_jump",
                 hint_ru="Карта: M / кнопка карты; прыжок: H"),
            dict(id="sell", ru="Ты в Кордите. Долети до Глубинного завода, пристыкуйся и продай машины — здесь они в цене.",
                 en="Dock at Kordit Deep Works and sell the machinery.", done="sold:machinery", system=1, marker="station_approach_0",
                 hint_ru="Стыковка: войди в щель вдоль оси, совпади с вращением"),
        ],
        reward=dict(cash=1000, note_ru="Премия за обучение — 1000 cr. Дальше — сам: торгуй, улучшай корабль, охоться на пиратов."))


def main():
    gal = json.load(open(os.path.join(OUT, "galaxy.json"), encoding="utf8"))
    systems = {}
    for s in gal["systems"]:
        p = os.path.join(OUT, s["file"])
        sysd = json.load(open(p, encoding="utf8"))
        sysd["population"] = population(sysd)
        json.dump(sysd, open(p, "w", encoding="utf8"), ensure_ascii=False, indent=1)
        systems[s["id"]] = sysd
    json.dump(dict(behaviour=BEHAVIOUR, loot=LOOT, pirate_groups=PIRATE_GROUPS),
              open(os.path.join(OUT, "ai.json"), "w", encoding="utf8"), ensure_ascii=False, indent=1)
    # tutorial.json has been edited by hand since (longer texts, English hints, the goodbye): rewrite it only on request
    if "--tutorial" in sys.argv or not os.path.exists(os.path.join(OUT, "tutorial.json")):
        json.dump(tutorial(systems[0], systems[1]), open(os.path.join(OUT, "tutorial.json"), "w", encoding="utf8"),
                  ensure_ascii=False, indent=1)
    for sid in (0, 1):
        pp = systems[sid]["population"]
        print(sid, "traders", len(pp["traffic"]), "police", len(pp["police"]), "pirate groups",
              [g["id"] for g in pp["pirates"]["groups"]], "arrival", pp["pirates"]["on_arrival_chance"],
              "dressing", len(pp["set_dressing"]))
    print("DONE")


if __name__ == "__main__":
    main()
