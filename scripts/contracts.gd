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
