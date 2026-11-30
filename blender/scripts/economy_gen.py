"""Task 4: economy - goods, base prices per system, live-price rules, upgrades, services, bounties.

Run (after galaxy_gen.py): python blender/scripts/economy_gen.py
Out: assets/levels/economy.json, economy.md (tables + best routes), and a `market` block in every system_<id>.json.

Prices are understandable and predictable: price = base x economy factor x small fixed per-system offset (+-6%).
A good is cheap where it is produced and dear where it is needed. The live part (Godot, later the server):
slow oscillation around the base, a drop after the player sells a lot (and a rise after buying), and an
exponential return to the base (rules in economy.json["rules"]).
"""
import json
import math
import os
from galaxy_gen import Rng, hash32, OUT

GOODS = [  # id, en, ru, base cr/t, category, legal
    ("iron", "Iron ore", "Железная руда", 120, "ore", True),
    ("copper", "Copper", "Медь", 190, "ore", True),
    ("titanium", "Titanium", "Титан", 420, "ore", True),
    ("uranium", "Uranium", "Уран", 880, "ore", True),
    ("rare_metals", "Rare metals", "Редкие металлы", 1550, "ore", True),
    ("machinery", "Machinery", "Машины", 640, "industrial", True),
    ("electronics", "Electronics", "Электроника", 1080, "tech", True),
    ("medicine", "Medicine", "Медикаменты", 820, "bio", True),
    ("weapons", "Weapons", "Оружие", 1400, "contraband", False),
]
# economy factor: < 1 = produced here (cheap, big stock), > 1 = needed here (dear, small stock)
FACTOR = {
    "mining":       dict(iron=0.55, copper=0.58, titanium=0.62, uranium=0.66, rare_metals=0.72,
                         machinery=1.45, electronics=1.30, medicine=1.40, weapons=1.25),
    "industrial":   dict(iron=1.50, copper=1.45, titanium=1.40, uranium=1.30, rare_metals=1.15,
                         machinery=0.66, electronics=0.92, medicine=1.10, weapons=0.80),
    "agricultural": dict(iron=1.20, copper=1.15, titanium=1.10, uranium=1.25, rare_metals=1.10,
                         machinery=1.40, electronics=1.30, medicine=0.62, weapons=1.35),
    "hightech":     dict(iron=1.05, copper=1.25, titanium=1.30, uranium=1.20, rare_metals=1.60,
                         machinery=1.05, electronics=0.60, medicine=0.85, weapons=1.10),
}
SPREAD = 0.04          # station sells at price*(1+SPREAD), buys at price*(1-SPREAD)
FUEL_CR_PER_LY = 30
UPGRADES = [  # id, ru, levels: (value, price)
    ("engine", "Двигатель (скорость)", [(220, 0), (245, 6000), (270, 15000), (300, 34000)], "max_speed m/s"),
    ("thrusters", "Маневровые (поворот)", [(1.0, 0), (1.12, 5000), (1.25, 12000), (1.4, 28000)], "turn rate x"),
    ("hyperdrive", "Гипердвигатель (дальность)", [(10, 0), (12, 9000), (15, 24000), (19, 55000)], "jump range ly"),
    ("shields", "Щиты", [(100, 0), (140, 7000), (190, 18000), (250, 40000)], "shield points"),
    ("hull", "Броня корпуса", [(100, 0), (140, 6000), (190, 16000), (250, 36000)], "hull points"),
    ("energy", "Генератор (энергия)", [(100, 0), (130, 6500), (165, 17000), (210, 38000)], "energy capacity"),
    ("laser", "Лазер", [(1.0, 0), (1.35, 8000), (1.8, 20000), (2.4, 45000)], "laser damage x"),
    ("cooling", "Охлаждение лазера", [(1.0, 0), (1.3, 4000), (1.7, 11000), (2.2, 26000)], "heat dissipation x"),
    ("missiles", "Ракетная подвеска", [(0, 0), (2, 5000), (4, 14000), (6, 30000)], "homing missiles carried"),
    ("cargo", "Трюм", [(20, 0), (30, 5000), (45, 14000), (65, 32000)], "tonnes"),
    ("docking_computer", "Стыковочный компьютер", [(0, 0), (1, 12000)], "auto-docking"),
    ("scanner", "Сканер цен", [(0, 0), (1, 3000)], "shows neighbour prices on the map"),
]
SERVICES = dict(fuel_cr_per_ly=FUEL_CR_PER_LY, repair_cr_per_hull_point=18, missile_cr=450,
                price_digest_cr=150, docking_fee_cr=0, insurance_rate=0.08)
BOUNTY = dict(pirate_hulk=900, pirate_raider=2200, pirate_interceptor=4500, security_mult={"0": 1.0, "1": 1.2, "2": 1.5})
START = dict(system=0, station=0, ship="sparrow", cash=1500, bank=0,
             cargo=[["machinery", 5]], note="5 t of machinery is the tutorial cargo sold in Kordit")
DEFEAT = dict(ransom_share=0.3, ransom_min=500, lose_cargo=True, lose_ship=True, new_ship="sparrow",
              respawn="nearest_station", note="ransom = 30% of bank+cash (at least 500 if there is money); "
                                              "a lost ship is refunded by insurance (run 2)")
RULES = dict(
    oscillation=dict(amplitude=0.04, period_min_s=1200, period_max_s=2400,
                     formula="price *= 1 + amplitude * sin(2*pi*t/period + phase(system, good))"),
    trade_impact=dict(k=0.35, formula="after the player sells q t: offset -= k * q / (stock + q); "
                                      "after buying q t: offset += k * q / max(stock - q, 1); |offset| <= 0.5"),
    recovery=dict(half_life_s=900, formula="offset *= 0.5 ** (dt / half_life_s)"),
    stock=dict(produced=[250, 600], neutral=[60, 160], needed=[10, 60], regen_per_min=0.02),
    clamp=dict(min_factor=0.35, max_factor=2.2),
    spread=SPREAD,
    note="Single-player keeps offsets locally per system; in run 3 the server owns them (shared prices).")


def system_market(sysd):
    econ = sysd["economy"]
    r = Rng(hash32(sysd["seed"], 4242))
    goods = {}
    for gid, en, ru, base, cat, legal in GOODS:
        f = FACTOR[econ][gid]
        off = 1 + r.rng(-0.06, 0.06)
        price = base * f * off
        if f < 0.85:
            stock = r.int(*RULES["stock"]["produced"])
        elif f > 1.15:
            stock = r.int(*RULES["stock"]["needed"])
        else:
            stock = r.int(*RULES["stock"]["neutral"])
        illegal = (not legal) and sysd["security"] == 0
        goods[gid] = dict(price=round(price), buy=round(price * (1 + SPREAD)), sell=round(price * (1 - SPREAD)),
                          stock=stock if not illegal else 0, illegal=illegal, phase=round(r.rng(0, 6.283), 3))
    return dict(goods=goods, fuel_cr_per_ly=FUEL_CR_PER_LY, black_market=sysd["security"] == 2)


def best_routes(systems, lanes, cargo=20, max_ly=10):
    out = []
    by = {s["id"]: s for s in systems}
    for a, b, d in lanes:
        if d > max_ly:
            continue
        for x, y in ((a, b), (b, a)):
            for gid, *_ in GOODS:
                ga, gb = by[x]["market"]["goods"][gid], by[y]["market"]["goods"][gid]
                if ga["illegal"] or gb["illegal"] or ga["stock"] < cargo:
                    continue
                profit = round((gb["sell"] - ga["buy"]) * cargo - d * FUEL_CR_PER_LY)
                if profit > 0:
                    out.append((profit, x, y, gid, ga["buy"], gb["sell"], d))
    out.sort(reverse=True)
    return out


def main():
    gal = json.load(open(os.path.join(OUT, "galaxy.json"), encoding="utf8"))
    systems = []
    for s in gal["systems"]:
        p = os.path.join(OUT, s["file"])
        sysd = json.load(open(p, encoding="utf8"))
        sysd["market"] = system_market(sysd)
        json.dump(sysd, open(p, "w", encoding="utf8"), ensure_ascii=False, indent=1)
        systems.append(sysd)
    eco = dict(version=1, currency="кредиты (cr)", goods=[dict(id=g[0], name_en=g[1], name_ru=g[2], base=g[3],
                                                                category=g[4], legal=g[5]) for g in GOODS],
               factors=FACTOR, rules=RULES, services=SERVICES, bounty=BOUNTY, start=START, defeat=DEFEAT,
               upgrades=[dict(id=u[0], name_ru=u[1], unit=u[3], levels=[dict(value=v, price=pr) for v, pr in u[2]])
                         for u in UPGRADES])
    json.dump(eco, open(os.path.join(OUT, "economy.json"), "w", encoding="utf8"), ensure_ascii=False, indent=1)
    routes = best_routes(systems, gal["lanes"])
    names = {s["id"]: s["name_ru"] for s in systems}
    hk = [r_ for r_ in routes if {r_[1], r_[2]} == {0, 1}]
    # markdown summary
    L = ["# Экономика (task4)", "",
         "Генерируется `python blender/scripts/economy_gen.py` (после galaxy_gen.py). Данные — assets/levels/economy.json,",
         "цены систем — блок `market` в system_<id>.json.", "",
         "## Товары и множители по типу экономики", "",
         "Цена = база × множитель × постоянный сдвиг системы (±6%). Станция продаёт на 4% дороже, покупает на 4% дешевле.",
         "Множитель < 1 — товар производят (дёшево, большой запас), > 1 — товар нужен (дорого, мало).", "",
         "| Товар | База | Добывающая | Промышленная | Аграрная | Высокотехн. |", "|---|---|---|---|---|---|"]
    for gid, en, ru, base, cat, legal in GOODS:
        L.append(f"| {ru}{'' if legal else ' (контрабанда)'} | {base} | " +
                 " | ".join(f"{FACTOR[e][gid]:.2f}" for e in ("mining", "industrial", "agricultural", "hightech")) + " |")
    L += ["", "## Гелиос ↔ Кордит (вертикальный срез)", "",
          "| Товар | Гелиос покупка/продажа | Кордит покупка/продажа |", "|---|---|---|"]
    for gid, en, ru, *_ in GOODS:
        h, k = systems[0]["market"]["goods"][gid], systems[1]["market"]["goods"][gid]
        L.append(f"| {ru} | {h['buy']} / {h['sell']}{' (запрещено)' if h['illegal'] else ''} | {k['buy']} / {k['sell']} |")
    L += ["", "Лучшие рейсы между ними (трюм «Воробья» 20 т, топливо 30 cr/св. год):", ""]
    for p_, x, y, gid, b, s_, d in hk[:4]:
        L.append(f"- {names[x]} → {names[y]}: {dict((g[0], g[2]) for g in GOODS)[gid]} — купить {b}, продать {s_}, "
                 f"прибыль {p_} cr за рейс ({s_ / b:.1f}× цена; топливо {round(d * FUEL_CR_PER_LY)} cr)")
    L += ["", "## 12 самых выгодных рейсов в пределах 10 св. лет", "", "| Откуда → куда | Товар | Купить | Продать | Прибыль за 20 т |", "|---|---|---|---|---|"]
    for p_, x, y, gid, b, s_, d in routes[:12]:
        L.append(f"| {names[x]} → {names[y]} ({d} св. лет) | {dict((g[0], g[2]) for g in GOODS)[gid]} | {b} | {s_} | {p_} |")
    L += ["", "## Живые цены", "",
          f"- Колебание: ±{int(RULES['oscillation']['amplitude'] * 100)}% с периодом 20–40 мин, фаза своя у каждой пары система/товар.",
          f"- Сделка игрока: продажа q т снижает цену на {RULES['trade_impact']['k']}·q/(запас+q), покупка — поднимает;",
          "  сдвиг не больше ±50%.",
          f"- Возврат к норме: сдвиг уменьшается вдвое каждые {RULES['recovery']['half_life_s'] // 60} мин.",
          "- В прогоне 3 сдвиги хранит сервер — цены общие для всех игроков.", "",
          "## Старт, поражение, услуги", "",
          f"- Старт: Гелиос, «Воробей», {START['cash']} cr наличными, в трюме 5 т машин (учебный груз, продаётся в Кордите).",
          f"- Плен: выкуп {int(DEFEAT['ransom_share'] * 100)}% денег (не меньше {DEFEAT['ransom_min']}), груз и корабль теряются,"
          " игрок получает новый «Воробей» на ближайшей станции.",
          f"- Топливо {FUEL_CR_PER_LY} cr/св. год, ремонт {SERVICES['repair_cr_per_hull_point']} cr за единицу корпуса,"
          f" ракета {SERVICES['missile_cr']} cr, сводка цен соседей {SERVICES['price_digest_cr']} cr.",
          f"- Награды: «Корыто» {BOUNTY['pirate_hulk']}, «Рейдер» {BOUNTY['pirate_raider']}, «Перехватчик» {BOUNTY['pirate_interceptor']}"
          " cr (×1.2 на окраине, ×1.5 в диком космосе).", "",
          "## Улучшения (верфь)", "", "| Улучшение | Ур. 1 | Ур. 2 | Ур. 3 |", "|---|---|---|---|"]
    for uid, ru, lv, unit in UPGRADES:
        L.append(f"| {ru} ({unit}) | " + " | ".join(f"{v} — {p} cr" for v, p in lv[1:]) + " |" + (" |" * (3 - len(lv[1:]))))
    open(os.path.join(os.path.dirname(OUT), "..", "economy.md"), "w", encoding="utf8").write("\n".join(L) + "\n")
    print("routes", len(routes), "top", routes[:3])
    print("helios<->kordit", hk[:4])
    print("DONE")


if __name__ == "__main__":
    main()
