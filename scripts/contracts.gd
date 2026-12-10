class_name Contracts
extends RefCounted
## Station job board ("Задания"): work that sends the pilot across the galaxy, offline as well as online.
##   delivery - bring N t of a good to a station in another system (buy it yourself; the fee is on top of the sale)
##   scout    - fly to a system you have never visited and dock there (cartographers pay for fresh charts)
##   hunt     - a named pirate ace waits in another system; kill it (the reward joins the bounties, paid on docking)
## Offers are deterministic per station and change every 15 minutes of play; at most MAX_ACTIVE jobs at once.
## Far systems (galaxy.json "deep") pay half as much again.

const MAX_ACTIVE := 3
const EPOCH_S := 900.0
const DELIVERY_GOODS := ["machinery", "electronics", "medicine", "copper", "titanium", "iron"]
const ACE_NAMES := [["Чёрный Векс", "Black Vex"], ["Сорока", "Magpie"], ["Барон Крейн", "Baron Krane"], ["Ржавая Ида", "Rusty Ida"],
	["Шакал", "Jackal"], ["Тихий Орм", "Silent Orm"], ["Мадам Скорпион", "Madame Scorpion"], ["Кривой Дэн", "Crooked Dan"],
	["Вдова Лис", "Widow Lis"], ["Капитан Гарь", "Captain Soot"], ["Северный Ворон", "North Raven"], ["Близнецы Рэй", "The Ray Twins"]]


static func _ru() -> bool:
	return Game.lang() == "ru"


static func active() -> Array:
	if not Game.state.has("contracts"):
		Game.state["contracts"] = []
	return Game.state["contracts"]


static func _is_deep(sid: int) -> bool:
	return bool(Game.system_brief(sid).get("deep", false))


static func ace_name(i: int = -1) -> Array:
	return ACE_NAMES[i % ACE_NAMES.size()] if i >= 0 else ACE_NAMES[randi() % ACE_NAMES.size()]


static func station_name(sid: int, st: int) -> String:
	var sts: Array = Game.system_data(sid).get("stations", [])
	return Game.name_of(sts[clampi(st, 0, sts.size() - 1)]) if not sts.is_empty() else Game.sys_name(sid)


## Three offers for this station, the same for everyone during one 15-minute window.
static func offers(sid: int, st: int) -> Array:
	var epoch := int(Game.play_time / EPOCH_S)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([sid, st, epoch, 7177])
	var taken := {}
	for c in active():
		taken[str(c["id"])] = true
	for id in Game.state.get("contracts_done", []):
		taken[str(id)] = true
	var near: Array = []    # [id, ly]
	for s in Game.galaxy["systems"]:
		var o := int(s["id"])
		if o != sid:
			near.append([o, Game.distance_ly(sid, o)])
	var out: Array = []
	for k in 3:
		var kind: String = ["delivery", "scout", "hunt"][k] if rng.randf() < 0.75 else ["delivery", "hunt", "delivery"][k]
		var c := {}
		match kind:
			"delivery": c = _delivery(sid, near, rng)
			"scout": c = _scout(near, rng)
			"hunt": c = _hunt(near, rng)
		if c.is_empty():
			c = _delivery(sid, near, rng)
		if c.is_empty():
			continue
		c["id"] = "%d_%d_%d_%d" % [sid, st, epoch, k]
		c["from"] = sid
		if not taken.has(c["id"]):
			out.append(c)
	return out


static func _pick(cands: Array, rng: RandomNumberGenerator, deep_weight := 3.0) -> Array:
	if cands.is_empty():
		return []
	var tot := 0.0
	for c in cands:
		tot += deep_weight if _is_deep(int(c[0])) else 1.0
	var r := rng.randf() * tot
	for c in cands:
		r -= deep_weight if _is_deep(int(c[0])) else 1.0
		if r <= 0.0:
			return c
	return cands[-1]


static func _delivery(sid: int, near: Array, rng: RandomNumberGenerator) -> Dictionary:
	var econ := str(Game.system_brief(sid).get("economy", ""))
	var f: Dictionary = Game.economy.get("factors", {})
	# a good that is cheap here, wanted where it goes
	var goods: Array = []
	for g in DELIVERY_GOODS:
		if float(f.get(econ, {}).get(g, 1.0)) < 1.05:
			goods.append(g)
	if goods.is_empty():
		goods = DELIVERY_GOODS.duplicate()
	var good: String = goods[rng.randi() % goods.size()]
	var cands: Array = []
	for n in near:
		var e := str(Game.system_brief(int(n[0])).get("economy", ""))
		if float(n[1]) >= 6.0 and float(n[1]) <= 30.0 and float(f.get(e, {}).get(good, 1.0)) > 1.0:
			cands.append(n)
	var dest := _pick(cands, rng, 1.5)
	if dest.is_empty():
		return {}
	var qty := clampi(int(Game.stat("cargo") * 0.5), 4, 20)
	var reward := int(qty * (90.0 + 38.0 * float(dest[1])) * (1.5 if _is_deep(int(dest[0])) else 1.0) / 50.0) * 50
	var nst := int(Game.system_brief(int(dest[0])).get("stations", 1))
	return {"type": "delivery", "sys": int(dest[0]), "station": rng.randi() % maxi(nst, 1), "good": good, "qty": qty, "reward": reward}


static func _scout(near: Array, rng: RandomNumberGenerator) -> Dictionary:
	var cands: Array = []
	for n in near:
		if float(n[1]) >= 8.0 and float(n[1]) <= 45.0 and not Game.state["visited"].has(int(n[0])):
			cands.append(n)
	var dest := _pick(cands, rng)
	if dest.is_empty():
		return {}
	var reward := int((1500.0 + 170.0 * float(dest[1])) * (1.5 if _is_deep(int(dest[0])) else 1.0) / 50.0) * 50
	return {"type": "scout", "sys": int(dest[0]), "reward": reward}


static func _hunt(near: Array, rng: RandomNumberGenerator) -> Dictionary:
	var cands: Array = []
	for n in near:
		if float(n[1]) <= 38.0 and int(Game.system_brief(int(n[0])).get("security", 0)) >= 1:
			cands.append(n)
	var dest := _pick(cands, rng)
	if dest.is_empty():
		return {}
	var reward := int((5000.0 + 260.0 * float(dest[1])) * (1.6 if _is_deep(int(dest[0])) else 1.0) / 100.0) * 100
	return {"type": "hunt", "sys": int(dest[0]), "ace": rng.randi() % ACE_NAMES.size(), "reward": reward}


static func describe(c: Dictionary) -> String:
	var ru := _ru()
	var sid := int(c["sys"])
	var where := "%s (%.0f %s)" % [Game.sys_name(sid), Game.distance_ly(int(Game.state["system"]), sid), Game.t("ly")]
	match str(c["type"]):
		"delivery":
			var g: Dictionary = Game.goods_by_id.get(str(c["good"]), {})
			return ("Доставка: %d т «%s» на %s, %s. Товар купите сами." if ru else "Delivery: %d t of %s to %s, %s. Buy the goods yourself.") % [
				int(c["qty"]), Game.name_of(g), station_name(sid, int(c["station"])), where]
		"scout":
			return ("Разведка: долететь до %s и пристыковаться — картографам нужны свежие карты." if ru else
				"Scouting: fly to %s and dock there - the cartographers want fresh charts.") % where
		"hunt":
			var a := ace_name(int(c["ace"]))
			return ("Охота: пиратский ас «%s» в системе %s. Уничтожьте его — награда при стыковке." if ru else
				"Hunt: the pirate ace \"%s\" in %s. Destroy them - paid when you dock.") % [a[0] if ru else a[1], where]
	return ""


static func take(c: Dictionary) -> bool:
	if active().size() >= MAX_ACTIVE:
		return false
	var cc := c.duplicate()
	cc["taken"] = Game.play_time
	active().append(cc)
	Game.notify(("Задание принято: %s" if _ru() else "Job accepted: %s") % describe(cc), "info")
	Game.save_game()
	return true


static func abandon(id: String) -> void:
	var a := active()
	for i in a.size():
		if str(a[i]["id"]) == id:
			a.remove_at(i)
			_done(id)
			break
	Game.save_game()


static func _done(id: String) -> void:
	var d: Array = Game.state.get("contracts_done", [])
	d.append(id)
	while d.size() > 60:
		d.remove_at(0)
	Game.state["contracts_done"] = d


static func _complete(c: Dictionary, paid_now: bool) -> void:
	var r := int(c["reward"])
	if paid_now:
		Game.add_cash(r)
	else:
		Game.state["pending_bounty"] = int(Game.state.get("pending_bounty", 0)) + r
	Game.state["jobs_done"] = int(Game.state.get("jobs_done", 0)) + 1
	Game.notify(("Задание выполнено! +%s" if _ru() else "Job done! +%s") % UiKit.money(r), "reward")
	var a := active()
	for i in a.size():
		if str(a[i]["id"]) == str(c["id"]):
			a.remove_at(i)
			break
	_done(str(c["id"]))
	if paid_now:   # the station shows what this docking paid before Marta's window (0.2.56)
		var pd: Array = Game.state.get("jobs_paid", [])
		pd.append({"type": str(c["type"]), "sys": int(c["sys"]), "station": int(c.get("station", -1)),
			"good": str(c.get("good", "")), "qty": int(c.get("qty", 0)), "reward": r})
		Game.state["jobs_paid"] = pd


## Docking: hand over deliveries for this station, close scouting jobs for this system.
static func on_dock(sid: int, st: int) -> void:
	for c in active().duplicate():
		if int(c["sys"]) != sid:
			continue
		match str(c["type"]):
			"scout":
				_complete(c, true)
			"delivery":
				if int(c["station"]) == st:
					var g := str(c["good"])
					var have := int(Game.state["cargo"].get(g, 0))
					if have >= int(c["qty"]):
						Game.state["cargo"][g] = have - int(c["qty"])
						if int(Game.state["cargo"][g]) <= 0:
							Game.state["cargo"].erase(g)
						Game.cargo_changed.emit()
						_complete(c, true)
					else:
						Game.notify(("Для доставки не хватает груза: нужно %d т «%s», в трюме %d т" if _ru() else
							"Not enough cargo for the delivery: %d t of %s needed, %d t aboard") % [int(c["qty"]),
							Game.name_of(Game.goods_by_id.get(g, {})), have], "warn")


## The hunt job for this system, if one is active.
static func hunt_here(sid: int) -> Dictionary:
	for c in active():
		if str(c["type"]) == "hunt" and int(c["sys"]) == sid:
			return c
	return {}


static func ace_killed(id: String) -> void:
	for c in active():
		if str(c["id"]) == id:
			_complete(c, false)
			return


## Systems with an active job (for the galaxy map).
static func targets() -> Dictionary:
	var t := {}
	for c in active():
		t[int(c["sys"])] = true
	return t


# ------------------------------------------------------------------ Marta's errands
## Three or more jumps from Helios, in a system with two or more stations, instructor Marta calls in on docking:
## something went wrong at another station of the same system - rush a load over there before the timer runs out.
## The cargo is hers (given for free); the fee is big and grows with the distance from home. Some runs are ambushed.
## One errand at a time; a system offers again 30 minutes (of play) after the last one, 10 after a "not now".

const ERRAND_HOPS := 3
const ERRANDS := [
	{"good": "medicine", "qty": 4, "ambush": 0.3, "tag": ["МЕДИЦИНА · СРОЧНО", "MEDICAL · URGENT"],
		"ru": "Пилот, это Марта! Беда: на станции «%s» вспышка лихорадки, а лекарства застряли здесь. Отвези 4 т медикаментов — люди ждут!",
		"en": "Pilot, it's Marta! Trouble: a fever outbreak on %s, and the medicine is stuck here. Take 4 t of it over - people are waiting!"},
	{"good": "machinery", "qty": 5, "ambush": 0.3, "tag": ["ЖИЗНЕОБЕСПЕЧЕНИЕ", "LIFE SUPPORT"],
		"ru": "Марта на связи. На станции «%s» отказало жизнеобеспечение. Запчасти — 5 т машин — уже грузят тебе в трюм. Лети быстрее!",
		"en": "Marta here. Life support failed on %s. The spare parts - 5 t of machinery - are going into your hold. Hurry!"},
	{"good": "electronics", "qty": 3, "ambush": 0.35, "tag": ["НАВИГАЦИЯ · СРОЧНО", "NAVIGATION · URGENT"],
		"ru": "Это Марта. У станции «%s» сгорел навигационный компьютер — корабли не могут сесть. Нужны 3 т электроники, срочно!",
		"en": "Marta here. The navigation computer of %s burnt out - ships can't dock. They need 3 t of electronics, fast!"},
	{"good": "uranium", "qty": 2, "ambush": 0.4, "tag": ["ЭНЕРГИЯ · СРОЧНО", "POWER · URGENT"],
		"ru": "Пилот, выручай! Реактор станции «%s» глохнет. Довези 2 т урана, пока они не остались без света и тепла.",
		"en": "Pilot, help! The reactor of %s is dying. Bring them 2 t of uranium before the lights and heat go out."},
	{"good": "weapons", "qty": 3, "ambush": 1.0, "tag": ["ОБОРОНА · ЗАСАДА", "DEFENCE · AMBUSH"],
		"ru": "Марта на связи. Пираты осадили станцию «%s». Отвези им 3 т оружия для обороны. Будь готов — по дороге тебя попытаются перехватить.",
		"en": "Marta here. Pirates are besieging %s. Take them 3 t of weapons. Be ready - they will try to intercept you on the way."},
]

static var _hops: Dictionary = {}


## Jumps from Helios along lanes a starter ship can fly (<= 10 ly).
static func hops_from_home(sid: int) -> int:
	if _hops.is_empty():
		var adj := {}
		for s in Game.galaxy["systems"]:
			adj[int(s["id"])] = []
		for l in Game.galaxy["lanes"]:
			if float(l[2]) <= 10.0:
				adj[int(l[0])].append(int(l[1]))
				adj[int(l[1])].append(int(l[0]))
		_hops[0] = 0
		var q := [0]
		while not q.is_empty():
			var u: int = q.pop_front()
			for v in adj[u]:
				if not _hops.has(v):
					_hops[v] = int(_hops[u]) + 1
					q.append(v)
	return int(_hops.get(sid, 99))


static func errand() -> Dictionary:
	return Game.state.get("errand", {})


## Marta's call for this station, or {} (tutorial first, one errand at a time, cooldowns per system).
static func errand_offer(sid: int, st: int) -> Dictionary:
	if not bool(Game.state.get("tutorial_done", false)) or not errand().is_empty():
		return {}
	if hops_from_home(sid) < ERRAND_HOPS:
		return {}
	var sts: Array = Game.space_stations(sid)
	if sts.size() < 2 or st >= sts.size():   # not from a spaceport either
		return {}
	var cool: Dictionary = Game.state.get("errand_cool", {})
	if Game.play_time < float(cool.get(str(sid), -1.0)):
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([sid, st, int(Game.play_time / 1800.0), 4242])
	var here: Array = sts[clampi(st, 0, sts.size() - 1)]["position"]
	var far: Array = []
	for o in sts:
		if int(o["id"]) != st:
			var op: Array = o["position"]
			far.append([int(o["id"]), Vector3(here[0], here[1], here[2]).distance_to(Vector3(op[0], op[1], op[2])) / 1000.0])
	far.sort_custom(func(a, b): return a[1] > b[1])
	var dest: Array = far[rng.randi() % mini(2, far.size())]   # one of the two farthest stations
	var si := rng.randi() % ERRANDS.size()
	var e: Dictionary = ERRANDS[si]
	var km := float(dest[1])
	var reward := int((6000.0 + 1500.0 * hops_from_home(sid) + 4.0 * km) * (1.5 if _is_deep(sid) else 1.0) / 100.0) * 100
	return {"sys": sid, "from_st": st, "to_st": int(dest[0]), "km": km, "scen": si, "good": str(e["good"]), "qty": int(e["qty"]),
		"reward": reward, "time": maxf(240.0, 150.0 + km * 0.5), "ambush": rng.randf() < float(e["ambush"])}


static func errand_text(o: Dictionary) -> String:
	return errand_story(o) + ("\n%s · %.0f км · награда %s" if _ru() else "\n%s · %.0f km · reward %s") % [
		_clock(float(o["time"])), float(o["km"]), UiKit.money(int(o["reward"]))]


## Marta's call itself, without the clock / distance / fee line.
static func errand_story(o: Dictionary) -> String:
	var e: Dictionary = ERRANDS[int(o["scen"]) % ERRANDS.size()]
	return str(e["ru" if _ru() else "en"]) % station_name(int(o["sys"]), int(o["to_st"]))


## The tag in the corner of Marta's dialog ("MEDICAL · URGENT").
static func errand_tag(o: Dictionary) -> String:
	var e: Dictionary = ERRANDS[int(o["scen"]) % ERRANDS.size()]
	return str(e["tag"][0 if _ru() else 1])


## How likely pirates wait on the way: the scenario's odds (not the roll itself).
static func errand_risk(o: Dictionary) -> float:
	return float(ERRANDS[int(o["scen"]) % ERRANDS.size()]["ambush"])


## A good's name in the current language.
static func good_name(id: String) -> String:
	for g in Game.economy["goods"]:
		if str(g["id"]) == id:
			return Game.name_of(g)
	return id


## "Tell me more": what is carried, where, how long, what happens on a miss, and the danger.
static func errand_details(o: Dictionary) -> String:
	var g := good_name(str(o["good"]))
	var dest := station_name(int(o["sys"]), int(o["to_st"]))
	var risk := errand_risk(o)
	if _ru():
		return ("Груз — %d т, «%s» — выдаём бесплатно, его уже грузят. Доставь его на «%s» в этой же системе: %.0f км, "
			+ "на всё %s. Не успеешь или уйдёшь прыжком — поручение сорвётся, груз оставишь себе.
%s") % [int(o["qty"]), g,
			dest, float(o["km"]), _clock(float(o["time"])),
			"Тебя почти наверняка попытаются перехватить: проверь щиты и ракеты." if risk >= 0.9 else
			"Пираты тут бывают — держи сенсоры включёнными, а двигатель наготове."]
	return ("The load - %d t of %s - is free, it's going aboard now. Take it to %s in this system: %.0f km, %s in all. "
		+ "Miss the clock or jump out and the errand is off; the load is yours to keep.
%s") % [int(o["qty"]), g, dest,
		float(o["km"]), _clock(float(o["time"])),
		"They will almost surely try to intercept you: check your shields and missiles." if risk >= 0.9 else
		"Pirates are seen around here - keep your sensors hot and your engines ready."]


static func _clock(s: float) -> String:
	s = maxf(s, 0.0)
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


static func errand_take(o: Dictionary) -> bool:
	if Game.cargo_free() < int(o["qty"]):
		return false
	Game.add_cargo(str(o["good"]), int(o["qty"]))
	var e := o.duplicate()
	e["deadline"] = Game.play_time + float(o["time"])
	e["undock_t"] = -1.0
	Game.state["errand"] = e
	Game.save_game()
	return true


static func errand_decline(o: Dictionary) -> void:
	var cool: Dictionary = Game.state.get("errand_cool", {})
	cool[str(int(o["sys"]))] = Game.play_time + 600.0
	Game.state["errand_cool"] = cool


static func _errand_end(cool_s: float) -> void:
	var e := errand()
	var cool: Dictionary = Game.state.get("errand_cool", {})
	cool[str(int(e.get("sys", -1)))] = Game.play_time + cool_s
	Game.state["errand_cool"] = cool
	Game.state["errand"] = {}


## Time left on the errand clock (seconds), or -1 without an errand.
static func errand_left() -> float:
	var e := errand()
	return float(e["deadline"]) - Game.play_time if not e.is_empty() else -1.0


## Called on docking: hands the load over at the right station. Returns Marta's thank-you line (or "").
static func errand_dock(sid: int, st: int) -> String:
	var e := errand()
	if e.is_empty() or int(e["sys"]) != sid or int(e["to_st"]) != st:
		return ""
	var g := str(e["good"])
	var have := int(Game.state["cargo"].get(g, 0))
	if have < int(e["qty"]):
		Game.notify(("Марта: груза не хватает — нужно %d т, в трюме %d т" if _ru() else "Marta: the load is short - %d t needed, %d t aboard") % [int(e["qty"]), have], "warn")
		return ""
	Game.state["cargo"][g] = have - int(e["qty"])
	if int(Game.state["cargo"][g]) <= 0:
		Game.state["cargo"].erase(g)
	Game.cargo_changed.emit()
	var r := int(e["reward"])
	Game.add_cash(r)
	Game.state["errands_done"] = int(Game.state.get("errands_done", 0)) + 1
	Game.state["jobs_done"] = int(Game.state.get("jobs_done", 0)) + 1
	Game.state["marta_paid"] = e.duplicate()   # for the thank-you dialog
	_errand_end(1800.0)
	Game.notify(("Поручение Марты выполнено! +%s" if _ru() else "Marta's errand done! +%s") % UiKit.money(r), "reward")
	return ("Успел! Станция «%s» спасена — спасибо, пилот. Перевела тебе %s. Я ещё позвоню, когда будет горячо." if _ru() else
		"You made it! %s is saved - thank you, pilot. I've sent you %s. I'll call again when things get hot.") % [station_name(sid, st), UiKit.money(r)]


## Runs out of time, or the pilot left the system: the errand is off (the load stays in the hold).
static func errand_fail(why: String) -> void:
	if errand().is_empty():
		return
	_errand_end(900.0)
	Game.notify(("Марта: %s. Груз оставь себе." if _ru() else "Marta: %s. Keep the load.") % why, "warn")
