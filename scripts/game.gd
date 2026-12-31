extends Node
## Autoload "Game": data tables (JSON from Blender tasks 3-4), player state, live market, save/load,
## settings, input map (built in code) and UI strings (ru/en).

var SAVE_PATH := "user://save.json"   # test runs (--autotest, --shots, --pilot) keep their own file
const SETTINGS_PATH := "user://settings.json"
const LEVELS := "res://assets/levels/"

signal money_changed
signal cargo_changed
signal paint_changed
signal message(text: String, kind: String)
signal pad_mode_changed

# ------------------------------------------------------------------ static data
var galaxy: Dictionary = {}
var economy: Dictionary = {}
var ai: Dictionary = {}
var tutorial_data: Dictionary = {}
var goods_by_id: Dictionary = {}
var upgrades_by_id: Dictionary = {}
var _systems_cache: Dictionary = {}

## Base ship stats (ships_list.md). Upgrades override some of them for the player.
const SHIPS := {
	"sparrow": {"name_ru": "Воробей", "name_en": "Sparrow", "speed": 220.0, "turn": Vector3(70, 45, 110), "shield": 100.0,
		"hull": 100.0, "energy": 100.0, "regen": 12.0, "cargo": 20, "lasers": 1, "laser_dmg": 9.0, "missiles": 0, "jump": 10.0, "length": 14.0},
	"police": {"name_ru": "Патруль", "name_en": "Police", "speed": 240.0, "turn": Vector3(75, 50, 120), "shield": 220.0,
		"hull": 220.0, "energy": 150.0, "regen": 16.0, "cargo": 0, "lasers": 2, "laser_dmg": 9.0, "missiles": 4, "length": 20.0},
	"pirate_hulk": {"name_ru": "Корыто", "name_en": "Hulk", "speed": 150.0, "turn": Vector3(40, 30, 60), "shield": 60.0,
		"hull": 220.0, "energy": 80.0, "regen": 8.0, "cargo": 30, "lasers": 2, "laser_dmg": 6.0, "missiles": 0, "length": 22.0},
	"pirate_raider": {"name_ru": "Рейдер", "name_en": "Raider", "speed": 210.0, "turn": Vector3(65, 45, 100), "shield": 120.0,
		"hull": 140.0, "energy": 110.0, "regen": 12.0, "cargo": 15, "lasers": 4, "laser_dmg": 5.0, "missiles": 4, "length": 18.0},
	"pirate_interceptor": {"name_ru": "Перехватчик", "name_en": "Interceptor", "speed": 280.0, "turn": Vector3(95, 60, 160),
		"shield": 160.0, "hull": 120.0, "energy": 140.0, "regen": 18.0, "cargo": 8, "lasers": 2, "laser_dmg": 10.0, "missiles": 2, "length": 16.0},
	"drone": {"name_ru": "Учебный дрон", "name_en": "Training drone", "model": "res://assets/props/training_drone.gltf", "speed": 60.0,
		"turn": Vector3(40, 40, 40), "shield": 0.0, "hull": 40.0, "energy": 10.0, "regen": 1.0, "cargo": 0, "lasers": 0,
		"laser_dmg": 0.0, "missiles": 0, "length": 7.0},
	# the pirate base (0.2.34): parts that don't move
	"pirate_turret": {"name_ru": "Турель", "name_en": "Turret", "model": "res://assets/props/pirate_turret.gltf", "speed": 0.0,
		"turn": Vector3(0, 0, 0), "shield": 160.0, "hull": 360.0, "energy": 220.0, "regen": 30.0, "cargo": 0, "lasers": 2,
		"laser_dmg": 4.0, "missiles": 0, "length": 12.0},
	"pirate_core": {"name_ru": "Цитадель", "name_en": "Citadel", "model": "res://assets/props/pirate_core.gltf", "speed": 0.0,
		"turn": Vector3(0, 0, 0), "shield": 0.0, "hull": 3200.0, "energy": 100.0, "regen": 1.0, "cargo": 0, "lasers": 0,
		"laser_dmg": 0.0, "missiles": 0, "length": 100.0},
	# ships for sale at the shipyard (0.2.23); the player's stats come from upgrades x SHOP mods, these are for others' view
	"mule": {"name_ru": "Мул", "name_en": "Mule", "speed": 190.0, "turn": Vector3(70, 45, 110), "shield": 125.0,
		"hull": 160.0, "energy": 110.0, "regen": 12.0, "cargo": 50, "lasers": 1, "laser_dmg": 8.5, "missiles": 0, "jump": 10.0, "length": 23.0},
	"wanderer": {"name_ru": "Странник", "name_en": "Wanderer", "speed": 245.0, "turn": Vector3(70, 45, 110), "shield": 120.0,
		"hull": 115.0, "energy": 120.0, "regen": 13.0, "cargo": 28, "lasers": 1, "laser_dmg": 9.0, "missiles": 0, "jump": 15.0, "length": 21.0},
	"falcon": {"name_ru": "Сокол", "name_en": "Falcon", "speed": 260.0, "turn": Vector3(70, 45, 110), "shield": 190.0,
		"hull": 160.0, "energy": 150.0, "regen": 17.0, "cargo": 22, "lasers": 4, "laser_dmg": 5.5, "missiles": 6, "jump": 12.0, "length": 23.0},
	"corvette": {"name_ru": "Корвет", "name_en": "Corvette", "speed": 230.0, "turn": Vector3(70, 45, 110), "shield": 300.0,
		"hull": 300.0, "energy": 220.0, "regen": 22.0, "cargo": 48, "lasers": 5, "laser_dmg": 7.0, "missiles": 12, "jump": 15.0, "length": 40.0},
	# the 0.2.24 ladder: each ship bigger, better armed and with more missile racks than the one before
	"cobra": {"name_ru": "Кобра", "name_en": "Cobra", "speed": 225.0, "turn": Vector3(70, 45, 110), "shield": 130.0,
		"hull": 130.0, "energy": 120.0, "regen": 14.0, "cargo": 32, "lasers": 2, "laser_dmg": 7.5, "missiles": 4, "jump": 11.0, "length": 19.0},
	"barracuda": {"name_ru": "Барракуда", "name_en": "Barracuda", "speed": 220.0, "turn": Vector3(70, 45, 110), "shield": 240.0,
		"hull": 250.0, "energy": 190.0, "regen": 20.0, "cargo": 36, "lasers": 4, "laser_dmg": 7.0, "missiles": 10, "jump": 13.0, "length": 30.0},
	"titan": {"name_ru": "Титан", "name_en": "Titan", "speed": 220.0, "turn": Vector3(70, 45, 110), "shield": 400.0,
		"hull": 400.0, "energy": 280.0, "regen": 26.0, "cargo": 64, "lasers": 6, "laser_dmg": 7.5, "missiles": 18, "jump": 18.0, "length": 46.0},
	"trader": {"name_ru": "Грузовик", "name_en": "Freighter", "speed": 120.0, "turn": Vector3(20, 15, 30), "shield": 200.0,
		"hull": 500.0, "energy": 120.0, "regen": 10.0, "cargo": 400, "lasers": 0, "laser_dmg": 0.0, "missiles": 0, "length": 60.0},
}

## Ships the shipyard sells. The installed upgrades move to the new ship; `mods` scale them (x) or add (jump_add ly,
## missile_add racks). The old ship is taken in part exchange for TRADE_IN of its price.
const SHOP := {
	"sparrow": {"price": 15000, "mods": {},
		"role_ru": "Лёгкий универсал, с него все начинают", "role_en": "Light all-rounder, where everyone starts"},
	"cobra": {"price": 60000, "mods": {"shield": 1.3, "hull": 1.3, "energy": 1.2, "cooling": 1.15, "cargo": 1.6, "turn_mult": 0.95,
		"jump_add": 1.0, "missile_add": 4}, "role_ru": "Многоцелевой: две пушки, +4 ракеты, трюм ×1.6",
		"role_en": "Multirole: two cannons, +4 missiles, hold x1.6"},
	"falcon": {"price": 150000, "mods": {"speed": 1.15, "turn_mult": 1.15, "shield": 1.6, "hull": 1.4, "energy": 1.5, "cooling": 1.35,
		"cargo": 1.1, "jump_add": 2.0, "missile_add": 6}, "role_ru": "Тяжёлый истребитель: четыре пушки, +6 ракет, быстрый и вёрткий",
		"role_en": "Heavy fighter: four cannons, +6 missiles, fast and agile"},
	"barracuda": {"price": 320000, "mods": {"turn_mult": 0.85, "shield": 2.1, "hull": 2.2, "energy": 1.8, "cooling": 1.5,
		"cargo": 1.8, "jump_add": 3.0, "missile_add": 10}, "role_ru": "Канонерка: турель и четыре пушки, +10 ракет, броня ×2.2",
		"role_en": "Gunship: a turret and four cannons, +10 missiles, armour x2.2"},
	"corvette": {"price": 600000, "mods": {"speed": 1.05, "turn_mult": 0.8, "shield": 2.7, "hull": 2.7, "energy": 2.2, "cooling": 1.7,
		"cargo": 2.4, "jump_add": 5.0, "missile_add": 12, "missile_fab": 60.0},
		"role_ru": "Корвет: пять пушек, +12 ракет и ракетный завод (1 ракета в минуту)",
		"role_en": "Corvette: five cannons, +12 missiles and a missile fabricator (1 a minute)"},
	"titan": {"price": 1200000, "mods": {"turn_mult": 0.7, "shield": 3.5, "hull": 3.5, "energy": 2.8, "cooling": 2.0,
		"cargo": 3.2, "jump_add": 8.0, "missile_add": 18, "missile_fab": 30.0},
		"role_ru": "Флагман: шесть пушек, +18 ракет, завод даёт ракету каждые 30 с",
		"role_en": "Flagship: six cannons, +18 missiles, the fabricator makes one every 30 s"},
	# sold until 0.2.23: whoever owns one keeps flying it (and can sell it), the yard no longer offers them
	"mule": {"price": 90000, "mods": {"cargo": 2.5, "hull": 1.6, "shield": 1.25, "speed": 0.85, "turn_mult": 0.75, "energy": 1.1},
		"role_ru": "Грузовоз: трюм ×2.5, толстый корпус, но неповоротлив", "role_en": "Hauler: hold x2.5, thick hull, but sluggish"},
	"wanderer": {"price": 160000, "mods": {"jump_add": 5.0, "speed": 1.12, "cargo": 1.4, "shield": 1.2, "hull": 1.15, "energy": 1.2},
		"role_ru": "Разведчик: прыжок +5 св. лет, быстрый, трюм ×1.4", "role_en": "Explorer: jump +5 ly, fast, hold x1.4"},
}
const SHOP_ORDER := ["sparrow", "cobra", "falcon", "barracuda", "corvette", "titan"]
const TRADE_IN := 0.6


func ship_mod(key: String, def := 1.0) -> float:
	return float(SHOP.get(state.get("ship", "sparrow"), {}).get("mods", {}).get(key, def))


## Player stat for any ship (`ship_id`) with the current upgrades - the shipyard compares ships with it.
func stat_for(ship_id: String, key: String) -> float:
	var keep: String = state.get("ship", "sparrow")
	state["ship"] = ship_id
	var v := stat(key)
	state["ship"] = keep
	return v


# ------------------------------------------------------------------ player state (saved)
var state: Dictionary = {}
var settings: Dictionary = {
	"lang": "", "music": 0.6, "sfx": 0.8, "sensitivity": 1.0, "invert_y": false, "gyro": true,
	"quality": "auto", "touch": "auto", "aim_assist": true, "vibration": true,
}
var market_offsets: Dictionary = {}   # "sys:good" -> offset (live price shift)
var play_time := 0.0
var cmdline: PackedStringArray = []
## Android TV (or `-- --tv` on a PC): no touch UI, the remote / gamepad drives every menu, Back goes back.
var is_tv := false
## The player is using a gamepad (or the TV remote) right now: menus keep a focused button, hints name pad buttons.
var pad_mode := false
var _back_ms := -1000


func _init() -> void:
	cmdline = OS.get_cmdline_user_args()
	# 0.2.47: the web build takes test switches from the address, e.g. index.html#args=--autotest,--surfperf
	if OS.has_feature("web"):
		var h := str(JavaScriptBridge.eval("location.hash", true))
		if h.begins_with("#args="):
			cmdline.append_array(h.substr(6).uri_decode().split(",", false))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	galaxy = _load_json(LEVELS + "galaxy.json")
	economy = _load_json(LEVELS + "economy.json")
	ai = _load_json(LEVELS + "ai.json")
	tutorial_data = _load_json(LEVELS + "tutorial.json")
	for g in economy.get("goods", []):
		goods_by_id[g["id"]] = g
	for u in economy.get("upgrades", []):
		upgrades_by_id[u["id"]] = u
	is_tv = has_arg("--tv") or _has_tv_ui()
	pad_mode = is_tv
	if OS.has_feature("android"):
		# Back (the TV remote, the phone gesture) steps back through the screens instead of killing the game;
		# on the title screen it quits (Main)
		get_tree().quit_on_go_back = false
	_load_settings()
	_build_input_map()
	if has_arg("--autotest") or has_arg("--shots") or has_arg("--trailer") or has_arg("--storeshots") or arg_value("--pilot") != "":
		SAVE_PATH = "user://save_test.json"
	if has_arg("--fresh") or not load_game():
		new_game()


func has_arg(a: String) -> bool:
	return cmdline.has(a)


func arg_value(prefix: String, def: String = "") -> String:
	for a in cmdline:
		if a.begins_with(prefix + "="):
			return a.substr(prefix.length() + 1)
	return def


func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("missing " + path)
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


func system_data(id: int) -> Dictionary:
	if not _systems_cache.has(id):
		var d := _load_json(LEVELS + "system_%d.json" % id)
		# 0.2.36: every planet with a spaceport adds one more "station" (kind spaceport) after the space stations,
		# so station ids, the save's docking place, the market and the jobs work for it unchanged
		var sts: Array = d.get("stations", [])
		for p in d.get("planets", []):
			if bool(p.get("spaceport", false)) and bool(p.get("solid", true)):
				sts.append(Spaceport.station_entry(p, sts.size()))
		_systems_cache[id] = d
	return _systems_cache[id]


## Only the space stations of a system (no spaceports): Marta's errands run between them.
func space_stations(id: int) -> Array:
	return system_data(id).get("stations", []).filter(func(s): return str(s.get("kind", "")) != "spaceport")


## Docked at a planet's spaceport right now?
func at_spaceport() -> bool:
	if not bool(state.get("docked", false)):
		return false
	var sts: Array = system_data(int(state.get("system", 0))).get("stations", [])
	var i := int(state.get("station", 0))
	return i >= 0 and i < sts.size() and str(sts[i].get("kind", "")) == "spaceport"


## Market spread: a spaceport's planetary market takes half the station's cut (0.2.36: "better prices down there").
func spread() -> float:
	var sp := float(economy.get("rules", {}).get("spread", 0.04))
	return sp * 0.5 if at_spaceport() else sp


func system_brief(id: int) -> Dictionary:
	for s in galaxy.get("systems", []):
		if int(s["id"]) == id:
			return s
	return {}


func sys_name(id: int) -> String:
	var s := system_brief(id)
	return str(s.get("name_ru" if lang() == "ru" else "name_en", "?"))


func name_of(d: Dictionary) -> String:
	return str(d.get("name_ru" if lang() == "ru" else "name_en", d.get("name_en", "?")))


func distance_ly(a: int, b: int) -> float:
	var pa: Array = system_brief(a).get("map_pos", [0, 0])
	var pb: Array = system_brief(b).get("map_pos", [0, 0])
	return Vector2(pa[0], pa[1]).distance_to(Vector2(pb[0], pb[1]))


# ------------------------------------------------------------------ new game / derived stats
func new_game() -> void:
	var st: Dictionary = economy.get("start", {})
	state = {
		"version": 1, "system": int(st.get("system", 0)), "station": int(st.get("station", 0)), "docked": true,
		"ship": "sparrow", "cash": int(st.get("cash", 1500)), "bank": int(st.get("bank", 0)),
		"cargo": {}, "upgrades": {}, "missiles": 0, "hull": 100.0, "fuel_ly": 10.0,
		"kills": 0, "kills_by": {}, "trade_profit": 0, "earned": 0, "pending_bounty": 0, "bounty_total": 0,
		"visited": [int(st.get("system", 0))], "known_prices": {}, "tutorial": "undock", "tutorial_done": false,
		"jump_target": -1, "deaths": 0, "insured": false, "time": 0.0,
	}
	for c in st.get("cargo", []):
		state["cargo"][c[0]] = int(c[1])
	state["fuel_ly"] = stat("jump")
	state["hull"] = stat("hull")
	remember_prices(state["system"])


func upgrade_level(id: String) -> int:
	return int(state.get("upgrades", {}).get(id, 0))


func upgrade_value(id: String) -> float:
	var u: Dictionary = upgrades_by_id.get(id, {})
	var lv: Array = u.get("levels", [])
	if lv.is_empty():
		return 0.0
	return float(lv[clampi(upgrade_level(id), 0, lv.size() - 1)]["value"])


## Player ship stat with upgrades applied.
func stat(key: String) -> float:
	var base: Dictionary = SHIPS[state.get("ship", "sparrow")]
	match key:
		"speed": return upgrade_value("engine") * ship_mod("speed")
		"turn_mult": return upgrade_value("thrusters") * ship_mod("turn_mult")
		"jump": return upgrade_value("hyperdrive") + ship_mod("jump_add", 0.0) + (2.0 if bool(state.get("odd", {}).get("resonator", false)) else 0.0)
		"shield": return roundf(upgrade_value("shields") * ship_mod("shield"))
		"hull": return roundf(upgrade_value("hull") * ship_mod("hull"))
		"energy": return roundf(upgrade_value("energy") * ship_mod("energy"))
		"laser_mult": return upgrade_value("laser")
		"cooling": return upgrade_value("cooling") * ship_mod("cooling")
		"missile_slots": return upgrade_value("missiles") + ship_mod("missile_add", 0.0)
		"cargo": return floorf(upgrade_value("cargo") * ship_mod("cargo"))
		"docking_computer": return upgrade_value("docking_computer")
		"scanner": return upgrade_value("scanner")
	return float(base.get(key, 0.0))


func cargo_used() -> int:
	var n := 0
	for k in state["cargo"]:
		n += int(state["cargo"][k])
	return n


func cargo_free() -> int:
	return int(stat("cargo")) - cargo_used()


func add_cargo(good: String, t: int) -> int:
	var add := mini(t, cargo_free())
	if add <= 0:
		return 0
	state["cargo"][good] = int(state["cargo"].get(good, 0)) + add
	cargo_changed.emit()
	return add


func add_cash(v: int) -> void:
	state["cash"] = int(state["cash"]) + v
	if v > 0:
		state["earned"] = int(state.get("earned", 0)) + v
	money_changed.emit()


# ------------------------------------------------------------------ market (live prices)
func _osc(sys_id: int, good: String) -> float:
	var r: Dictionary = economy.get("rules", {}).get("oscillation", {})
	var amp := float(r.get("amplitude", 0.04))
	var g: Dictionary = system_data(sys_id).get("market", {}).get("goods", {}).get(good, {})
	var phase := float(g.get("phase", 0.0))
	var period := lerpf(float(r.get("period_min_s", 1200)), float(r.get("period_max_s", 2400)), fposmod(phase, 1.0))
	return 1.0 + amp * sin(TAU * play_time / period + phase)


func price(sys_id: int, good: String) -> float:
	var g: Dictionary = system_data(sys_id).get("market", {}).get("goods", {}).get(good, {})
	var base := float(g.get("price", goods_by_id.get(good, {}).get("base", 100))) * event_price_mult(sys_id, good)
	var off := float(market_offsets.get("%d:%s" % [sys_id, good], 0.0))
	var clamp_r: Dictionary = economy.get("rules", {}).get("clamp", {})
	var basep := float(goods_by_id.get(good, {}).get("base", base))
	return clampf(base * _osc(sys_id, good) * (1.0 + off), basep * float(clamp_r.get("min_factor", 0.35)),
		basep * float(clamp_r.get("max_factor", 2.2)))


func buy_price(sys_id: int, good: String) -> int:
	return int(round(price(sys_id, good) * (1.0 + spread())))


func sell_price(sys_id: int, good: String) -> int:
	return int(round(price(sys_id, good) * (1.0 - spread())))


func stock(sys_id: int, good: String) -> int:
	var g: Dictionary = system_data(sys_id).get("market", {}).get("goods", {}).get(good, {})
	var key := "stock:%d:%s" % [sys_id, good]
	return int(market_offsets.get(key, g.get("stock", 0)))


func is_illegal(sys_id: int, good: String) -> bool:
	return bool(system_data(sys_id).get("market", {}).get("goods", {}).get(good, {}).get("illegal", false))


# ------------------------------------------------------------------ contraband (0.2.34)
## Goods banned in a system still sell there - to the black market in the back rooms of the station, at a premium.
## Police patrols scan holds in flight and customs scan some ships at docking; contraband found is confiscated
## and fined.
const BLACK_MULT := 1.4
const FINE_PART := 0.5


func black_price(sys_id: int, good: String) -> int:
	return int(round(price(sys_id, good) * BLACK_MULT * (1.0 - spread())))


## Tonnes of cargo that are banned in `sys_id`.
func contraband_t(sys_id: int) -> int:
	var n := 0
	for g in state.get("cargo", {}):
		if is_illegal(sys_id, str(g)):
			n += int(state["cargo"][g])
	return n


## Takes the banned cargo and the fine (half its black-market value, what the pilot can pay). Returns [tonnes, fine].
func confiscate(sys_id: int) -> Array:
	var t := 0
	var val := 0
	for g in state.get("cargo", {}).keys():
		if is_illegal(sys_id, str(g)):
			var q := int(state["cargo"][g])
			t += q
			val += black_price(sys_id, str(g)) * q
			state["cargo"].erase(g)
			state.get("paid", {}).erase(g)
	var fine := mini(int(val * FINE_PART), maxi(int(state["cash"]), 0))
	if fine > 0:
		add_cash(-fine)
	state["confiscated"] = int(state.get("confiscated", 0)) + t
	cargo_changed.emit()
	return [t, fine]


# ------------------------------------------------------------------ galaxy news (0.2.34)
## Three stories at a time, the same for every pilot because they come from the clock: a shortage (one good x1.6 in
## one system), a glut (x0.6) and a pirate outbreak (more pirates, bounties x1.5). Each lasts two hours; the three
## start 40 minutes apart, so the board changes every 40 minutes.
const NEWS_EPOCH := 7200
const NEWS_MULT := {"shortage": 1.6, "glut": 0.6}
var news_override: Array = []     # the autotest pins the stories here
var _news_cache: Array = []
var _news_key := -1


func news_now() -> int:
	return int(Time.get_unix_time_from_system())


func news() -> Array:
	if not news_override.is_empty():
		return news_override
	var now := news_now()
	if now / 30 == _news_key:
		return _news_cache
	_news_key = now / 30
	var out: Array = []
	var ids: Array = []
	for s in galaxy.get("systems", []):
		ids.append(int(s["id"]))
	if ids.is_empty():
		return out
	var kinds := ["shortage", "glut", "pirates"]
	for slot in 3:
		var shift: int = slot * NEWS_EPOCH / 3
		var ep := (now + shift) / NEWS_EPOCH
		var r := RandomNumberGenerator.new()
		r.seed = hash("news:%d:%d" % [slot, ep])
		var e := {"kind": kinds[slot], "ends": (ep + 1) * NEWS_EPOCH - shift, "id": "%d:%d" % [slot, ep]}
		if slot < 2:
			var sid: int = ids[r.randi() % ids.size()]
			var legal: Array = []
			for g in economy.get("goods", []):
				if not is_illegal(sid, str(g["id"])):
					legal.append(str(g["id"]))
			e["sys"] = sid
			e["good"] = legal[r.randi() % legal.size()]
		else:
			var wild: Array = []
			for s in galaxy.get("systems", []):
				if int(s["security"]) >= 1 and int(s["id"]) != 0:
					wild.append(int(s["id"]))
			e["sys"] = wild[r.randi() % wild.size()]
		out.append(e)
	if out.size() == 3 and out[0]["sys"] == out[1]["sys"] and out[0]["good"] == out[1]["good"]:
		out.remove_at(1)     # the same good can't be short and glutted at once
	_news_cache = out
	return out


func event_price_mult(sys_id: int, good: String) -> float:
	for e in news():
		if int(e["sys"]) == sys_id and str(e.get("good", "")) == good:
			return float(NEWS_MULT.get(str(e["kind"]), 1.0))
	return 1.0


func pirate_outbreak(sys_id: int) -> bool:
	for e in news():
		if str(e["kind"]) == "pirates" and int(e["sys"]) == sys_id:
			return true
	return false


## "Shortage of Medicine at Kordit" and the line under it.
func news_text(e: Dictionary) -> Array:
	var ru := lang() == "ru"
	var sn := sys_name(int(e["sys"]))
	var gn := name_of(goods_by_id.get(str(e.get("good", "")), {})) if e.has("good") else ""
	match str(e["kind"]):
		"shortage":
			return [("%s: дефицит — %s" if ru else "%s: shortage of %s") % [sn, gn],
				"Цена выросла в 1,6 раза — везите туда этот товар" if ru else "The price is up 1.6 times - bring it there"]
		"glut":
			return [("%s: затоваривание — %s" if ru else "%s: glut of %s") % [sn, gn],
				"Цена упала до 0,6 — дешёвая закупка" if ru else "The price is down to 0.6 - buy it cheap"]
	return [("%s: пиратская вспышка" if ru else "%s: pirate outbreak") % sn,
		"Пиратов больше, награды за них ×1,5" if ru else "More pirates about, bounties x1.5"]


func news_left(e: Dictionary) -> String:
	var s := maxi(int(e["ends"]) - news_now(), 0)
	var ru := lang() == "ru"
	if s >= 3600:
		return ("ещё %d ч %02d мин" if ru else "%dh %02dm left") % [s / 3600, (s % 3600) / 60]
	return ("ещё %d мин" if ru else "%d min left") % maxi(s / 60, 1)


# ------------------------------------------------------------------ paint schemes (0.2.34)
## Bought once, yours for every ship. `hull` / `livery` tint the hull and livery materials of the model.
const PAINTS := {
	"factory": {"name_ru": "Заводская", "name_en": "Factory", "price": 0},
	"crimson": {"name_ru": "Багровая", "name_en": "Crimson", "price": 2500, "hull": Color(0.62, 0.16, 0.14), "livery": Color(0.95, 0.85, 0.6)},
	"cobalt": {"name_ru": "Кобальт", "name_en": "Cobalt", "price": 2500, "hull": Color(0.2, 0.32, 0.62), "livery": Color(1.0, 0.62, 0.15)},
	"jungle": {"name_ru": "Джунгли", "name_en": "Jungle", "price": 3500, "hull": Color(0.33, 0.42, 0.24), "livery": Color(0.15, 0.15, 0.13)},
	"arctic": {"name_ru": "Арктика", "name_en": "Arctic", "price": 3500, "hull": Color(1.0, 1.0, 1.0), "livery": Color(0.2, 0.85, 1.0)},
	"stealth": {"name_ru": "Стелс", "name_en": "Stealth", "price": 6000, "hull": Color(0.16, 0.17, 0.19), "livery": Color(0.85, 0.12, 0.1)},
	"royal": {"name_ru": "Королевская", "name_en": "Royal", "price": 9000, "hull": Color(0.36, 0.17, 0.52), "livery": Color(1.0, 0.8, 0.25)},
	"gold": {"name_ru": "Золото", "name_en": "Gold", "price": 20000, "hull": Color(1.0, 0.78, 0.3), "livery": Color(0.12, 0.12, 0.14)},
	# 0.2.53: not for sale - Claude gives it at Aurora (Easter)
	"claude": {"name_ru": "Claude", "name_en": "Claude", "price": 0, "gift": true, "hull": Color(0.85, 0.47, 0.34), "livery": Color(0.98, 0.94, 0.86)},
}
const PAINT_ORDER := ["factory", "crimson", "cobalt", "jungle", "arctic", "stealth", "royal", "gold", "claude"]


func paint() -> String:
	var p := str(state.get("paint", "factory"))
	return p if PAINTS.has(p) else "factory"


func owns_paint(id: String) -> bool:
	return id == "factory" or id in state.get("paints", [])


## Buys (if not owned) and applies a scheme. Returns false when the pilot can't pay.
func choose_paint(id: String) -> bool:
	if not PAINTS.has(id):
		return false
	if not owns_paint(id):
		if bool(PAINTS[id].get("gift", false)):
			return false
		var pr := int(PAINTS[id]["price"])
		if int(state["cash"]) < pr:
			return false
		add_cash(-pr)
		var owned: Array = state.get("paints", [])
		owned.append(id)
		state["paints"] = owned
		Sfx.play("ui_buy")
	state["paint"] = id
	paint_changed.emit()
	return true


func _impact(sys_id: int, good: String, q: int, selling: bool) -> void:
	var k := float(economy.get("rules", {}).get("trade_impact", {}).get("k", 0.35))
	var s := float(stock(sys_id, good))
	var key := "%d:%s" % [sys_id, good]
	var off := float(market_offsets.get(key, 0.0))
	if selling:
		off -= k * q / (s + q)
		market_offsets["stock:%d:%s" % [sys_id, good]] = int(s) + q
	else:
		off += k * q / maxf(s - q, 1.0)
		market_offsets["stock:%d:%s" % [sys_id, good]] = maxi(int(s) - q, 0)
	market_offsets[key] = clampf(off, -0.5, 0.5)
	Net.trade(sys_id, good, q, selling, int(s))


func buy(good: String, q: int) -> int:
	var sid: int = state["system"]
	if is_illegal(sid, good):
		return 0
	q = mini(q, mini(stock(sid, good), cargo_free()))
	var unit := buy_price(sid, good)
	q = mini(q, int(state["cash"]) / maxi(unit, 1))
	if q <= 0:
		return 0
	add_cash(-unit * q)
	state["cargo"][good] = int(state["cargo"].get(good, 0)) + q
	state["last_bought"] = good
	state["buys"] = int(state.get("buys", 0)) + 1
	var paid: Dictionary = state.get("paid", {})
	paid[good] = float(paid.get(good, 0.0)) + unit * q
	state["paid"] = paid
	_impact(sid, good, q, false)
	cargo_changed.emit()
	Sfx.play("ui_buy")
	return q


func sell(good: String, q: int) -> int:
	var sid: int = state["system"]
	var have := int(state["cargo"].get(good, 0))
	q = mini(q, have)
	if q <= 0:
		return 0
	var unit := black_price(sid, good) if is_illegal(sid, good) else sell_price(sid, good)
	var paid: Dictionary = state.get("paid", {})
	var avg := float(paid.get(good, 0.0)) / maxf(have, 1)
	paid[good] = maxf(float(paid.get(good, 0.0)) - avg * q, 0.0)
	state["paid"] = paid
	add_cash(unit * q)
	state["trade_profit"] = int(state.get("trade_profit", 0)) + int(unit * q - avg * q)
	state["cargo"][good] = have - q
	if state["cargo"][good] <= 0:
		state["cargo"].erase(good)
	_impact(sid, good, q, true)
	cargo_changed.emit()
	Sfx.play("ui_sell")
	return q


func tick_market(dt: float) -> void:
	play_time += dt
	var hl := float(economy.get("rules", {}).get("recovery", {}).get("half_life_s", 900))
	var f := pow(0.5, dt / hl)
	for k in market_offsets.keys():
		if not str(k).begins_with("stock:"):
			market_offsets[k] = float(market_offsets[k]) * f
	regen_stock(dt)


## Station stock drifts back to the system's normal amount (economy.json rules.stock.regen_per_min of the normal
## amount a minute, at least 0.5 t): a hold you emptied refills in about 50 minutes, a glut you sold drains away
## (0.2.35; until then stock never came back). Stock is kept per device, prices are shared.
func regen_stock(dt: float) -> void:
	var rate := float(economy.get("rules", {}).get("stock", {}).get("regen_per_min", 0.02)) / 60.0
	for k in market_offsets.keys():
		var ks := str(k)
		if not ks.begins_with("stock:"):
			continue
		var p := ks.split(":")
		var norm := float(system_data(int(p[1])).get("market", {}).get("goods", {}).get(p[2], {}).get("stock", 0))
		var cur := float(market_offsets[k])
		# an emptied hold refills at a steady pace; a big glut (far above normal) drains faster at first
		var step := maxf(maxf(norm, absf(cur - norm)) * rate, 0.5 / 60.0) * dt
		if absf(norm - cur) <= step:
			market_offsets.erase(k)
		else:
			market_offsets[k] = cur + signf(norm - cur) * step


func remember_prices(sys_id: int) -> void:
	var kp: Dictionary = state.get("known_prices", {})
	var row := {}
	for g in goods_by_id:
		row[g] = [buy_price(sys_id, g), sell_price(sys_id, g)]
	kp[str(sys_id)] = row
	state["known_prices"] = kp


# ------------------------------------------------------------------ ratings (Elite-like)
const COMBAT_RANKS_RU := ["Безобидный", "Почти безобидный", "Новичок", "Средний", "Выше среднего", "Опытный", "Опасный", "Смертельно опасный", "Элита"]
const COMBAT_RANKS_EN := ["Harmless", "Mostly Harmless", "Novice", "Competent", "Above Average", "Expert", "Dangerous", "Deadly", "Elite"]
const TRADE_RANKS_RU := ["Нищий", "Торговец-новичок", "Лавочник", "Купец", "Негоциант", "Брокер", "Магнат", "Тайкун", "Элита"]
const TRADE_RANKS_EN := ["Penniless", "Peddler", "Dealer", "Merchant", "Broker", "Entrepreneur", "Tycoon", "Magnate", "Elite"]


const COMBAT_STEPS := [0, 2, 6, 15, 35, 70, 140, 280, 560]          # pirates destroyed
const TRADE_STEPS := [0, 5000, 20000, 60000, 150000, 400000, 1000000, 2500000, 6000000]   # trade profit, cr


func combat_rank() -> String:
	return (COMBAT_RANKS_RU if lang() == "ru" else COMBAT_RANKS_EN)[int(rank_progress("combat")[0])]


func trade_rank() -> String:
	return (TRADE_RANKS_RU if lang() == "ru" else TRADE_RANKS_EN)[int(rank_progress("trade")[0])]


## [rank index, value, threshold of this rank, threshold of the next (-1 at Elite), next rank's name]
func rank_progress(kind: String) -> Array:
	var combat := kind == "combat"
	var v := int(state.get("kills", 0)) if combat else int(state.get("trade_profit", 0))
	var steps: Array = COMBAT_STEPS if combat else TRADE_STEPS
	var i := 0
	for j in steps.size():
		if v >= int(steps[j]):
			i = j
	var names: Array = (COMBAT_RANKS_RU if lang() == "ru" else COMBAT_RANKS_EN) if combat else (TRADE_RANKS_RU if lang() == "ru" else TRADE_RANKS_EN)
	var top := i >= steps.size() - 1
	return [i, v, int(steps[i]), -1 if top else int(steps[i + 1]), "" if top else str(names[i + 1])]


## What the pirates would take if they caught the player now: a share of the cash on board (at least the minimum,
## which comes out of the bank if the pockets are empty). Money in the bank is otherwise safe.
func ransom_now() -> int:
	var d: Dictionary = economy.get("defeat", {})
	var cash := int(state.get("cash", 0))
	var total := cash + int(state.get("bank", 0))
	if total <= 0:
		return 0
	return mini(total, maxi(int(cash * float(d.get("ransom_share", 0.3))), int(d.get("ransom_min", 500))))


# ------------------------------------------------------------------ save / load
func save_game() -> void:
	state["time"] = play_time
	var d := {"state": state, "market": market_offsets, "saved_at": Time.get_unix_time_from_system()}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
	Net.save_progress()


## Progress from the server (it is authoritative when online): normalise JSON numbers like load_game does.
func adopt_server_state(prof: Dictionary) -> void:
	state = prof.duplicate(true)
	play_time = float(state.get("time", play_time))
	_normalise_state()
	save_game()


func _normalise_state() -> void:
	for k in ["system", "station", "cash", "bank", "kills", "trade_profit", "earned", "pending_bounty", "bounty_total", "jobs_done", "jump_target", "deaths", "missiles"]:
		if state.has(k):
			state[k] = int(state[k])
	for k in state.get("cargo", {}).keys():
		state["cargo"][k] = int(state["cargo"][k])
	for k in state.get("upgrades", {}).keys():
		state["upgrades"][k] = int(state["upgrades"][k])
	var v: Array = []
	for x in state.get("visited", []):
		v.append(int(x))
	state["visited"] = v
	if not state.has("cargo"):
		state["cargo"] = {}
	if not state.has("upgrades"):
		state["upgrades"] = {}


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var d = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary) or not d.has("state"):
		return false
	state = d["state"]
	market_offsets = d.get("market", {})
	play_time = float(state.get("time", 0.0))
	# the stations kept trading while the game was closed: refill their stock for the time away (up to a day)
	# (saves from before 0.2.35 have no time: their stock never refilled, so it all comes back at once)
	var away := Time.get_unix_time_from_system() - float(d.get("saved_at", 0.0)) if d.has("saved_at") else 86400.0
	if away > 0.0:
		regen_stock(minf(away, 86400.0))
	# JSON numbers come back as floats
	for k in ["system", "station", "cash", "bank", "kills", "trade_profit", "earned", "pending_bounty", "bounty_total", "jobs_done", "jump_target", "deaths", "missiles"]:
		if state.has(k):
			state[k] = int(state[k])
	for k in state.get("cargo", {}).keys():
		state["cargo"][k] = int(state["cargo"][k])
	for k in state.get("upgrades", {}).keys():
		state["upgrades"][k] = int(state["upgrades"][k])
	var v: Array = []
	for x in state.get("visited", []):
		v.append(int(x))
	state["visited"] = v
	return true


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func wipe_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	market_offsets = {}
	play_time = 0.0
	new_game()


# ------------------------------------------------------------------ settings
func _load_settings() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if d is Dictionary:
			for k in d:
				settings[k] = d[k]
	if str(settings["lang"]) == "":
		settings["lang"] = "ru" if OS.get_locale_language() in ["ru", "uk", "be", "kk"] else "en"
	var al := arg_value("--lang")
	if al != "":
		settings["lang"] = al


func save_settings() -> void:
	if arg_value("--pilot") != "":     # test clients leave the player's own settings alone
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(settings))


func lang() -> String:
	return str(settings.get("lang", "ru"))


func is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")


func use_touch() -> bool:
	if has_arg("--touch"):
		return true
	if is_tv:
		return false
	match str(settings.get("touch", "auto")):
		"on": return true
		"off": return false
	return is_mobile() or DisplayServer.is_touchscreen_available() and OS.has_feature("web") and is_mobile()


## The mouse virtual stick steers only on a PC / web with a mouse: never on a TV (no mouse - the cursor sits in a corner
## and the ship kept turning toward it) or with touch controls.
func mouse_steering() -> bool:
	return not use_touch() and not is_tv


func low_quality() -> bool:
	var q := str(settings.get("quality", "auto"))
	if q == "low":
		return true
	if q == "high":
		return false
	return OS.has_feature("web") or OS.has_feature("mobile") or RenderingServer.get_video_adapter_name().to_lower().contains("intel")


# ------------------------------------------------------------------ input map (built in code)
func _key(action: String, keys: Array, joy_buttons: Array = [], joy_axes: Array = [], mouse: Array = []) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
		if OS.has_feature("android"):
			# TV remotes and some Bluetooth keyboards report only the logical key code
			var e2 := InputEventKey.new()
			e2.keycode = k
			InputMap.action_add_event(action, e2)
	for b in joy_buttons:
		var j := InputEventJoypadButton.new()
		j.button_index = b
		InputMap.action_add_event(action, j)
	for ax in joy_axes:
		var m := InputEventJoypadMotion.new()
		m.axis = ax[0]
		m.axis_value = ax[1]
		InputMap.action_add_event(action, m)
	for mb in mouse:
		var me := InputEventMouseButton.new()
		me.button_index = mb
		InputMap.action_add_event(action, me)


## Keyboard, mouse and gamepad. Gamepad: left stick - course (pitch / yaw), right stick - roll (x) and throttle (y),
## RT fire, LT / B missile, A dock, X cruise, Y jump, LB / RB next target, D-pad up/down throttle, left/right power to
## shields / weapons, L3 power to engines, R3 even power, Back - galaxy map, Start - pause. The TV remote: arrows steer,
## OK fires, Back opens the pause menu with every other command (Screens.pause).
func _build_input_map() -> void:
	_key("pitch_up", [KEY_UP])
	_key("pitch_down", [KEY_DOWN])
	_key("roll_left", [KEY_A, KEY_Q])
	_key("roll_right", [KEY_D, KEY_E])
	_key("yaw_left", [KEY_LEFT])
	_key("yaw_right", [KEY_RIGHT])
	# gamepad sticks, read by PlayerShip._read_input (dead zone, invert setting)
	_key("stick_left", [], [], [[JOY_AXIS_LEFT_X, -1.0]])
	_key("stick_right", [], [], [[JOY_AXIS_LEFT_X, 1.0]])
	_key("stick_up", [], [], [[JOY_AXIS_LEFT_Y, -1.0]])
	_key("stick_down", [], [], [[JOY_AXIS_LEFT_Y, 1.0]])
	_key("stick_roll_left", [], [], [[JOY_AXIS_RIGHT_X, -1.0]])
	_key("stick_roll_right", [], [], [[JOY_AXIS_RIGHT_X, 1.0]])
	_key("stick_throttle_up", [], [], [[JOY_AXIS_RIGHT_Y, -1.0]])
	_key("stick_throttle_down", [], [], [[JOY_AXIS_RIGHT_Y, 1.0]])
	_key("throttle_up", [KEY_W, KEY_SHIFT], [JOY_BUTTON_DPAD_UP])
	_key("throttle_down", [KEY_S, KEY_CTRL], [JOY_BUTTON_DPAD_DOWN])
	_key("fire", [KEY_SPACE], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]], [MOUSE_BUTTON_LEFT])
	_key("missile", [KEY_R], [JOY_BUTTON_B], [[JOY_AXIS_TRIGGER_LEFT, 1.0]], [MOUSE_BUTTON_RIGHT])
	InputMap.action_set_deadzone("missile", 0.5)
	_key("target", [KEY_T], [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER])
	_key("cruise", [KEY_J], [JOY_BUTTON_X])
	_key("jump", [KEY_H], [JOY_BUTTON_Y])
	_key("map", [KEY_M, KEY_TAB], [JOY_BUTTON_BACK])
	_key("dock", [KEY_F], [JOY_BUTTON_A])
	_key("pause", [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START])
	_key("pip_shields", [KEY_1], [JOY_BUTTON_DPAD_LEFT])
	_key("pip_engines", [KEY_2], [JOY_BUTTON_LEFT_STICK])
	_key("pip_weapons", [KEY_3], [JOY_BUTTON_DPAD_RIGHT])
	_key("pip_reset", [KEY_4], [JOY_BUTTON_RIGHT_STICK])
	_key("free_look", [KEY_C], [])
	_key("view", [KEY_V], [])
	_key("chat", [] if is_tv else [KEY_ENTER, KEY_KP_ENTER])
	# Godot's own ui_accept / ui_cancel know only keys: A presses the focused button, B goes back
	_key("ui_accept", [], [JOY_BUTTON_A])
	_key("ui_cancel", [], [JOY_BUTTON_B])
	# Android Back (TV remote, phone): also arrives as NOTIFICATION_WM_GO_BACK_REQUEST, see back_pressed()
	InputMap.add_action("back")
	var bk := InputEventKey.new()
	bk.keycode = KEY_BACK
	InputMap.action_add_event("back", bk)
	if is_tv:
		# the remote's OK fires in flight (menus take it as ui_accept first)
		_key("fire", [KEY_ENTER, KEY_KP_ENTER])


## One Android Back press, whichever way it arrived (a key event and the window notification can both come): true once.
func back_pressed() -> bool:
	var now := Time.get_ticks_msec()
	if now - _back_ms < 250:
		return false
	_back_ms = now
	return true


func _has_tv_ui() -> bool:
	if not Engine.has_singleton("AndroidRuntime"):
		return false
	var runtime = Engine.get_singleton("AndroidRuntime")
	var context = runtime.getApplicationContext()
	var ui_mode = context.getSystemService("uimode")
	return ui_mode != null and ui_mode.getCurrentModeType() == 4   # Configuration.UI_MODE_TYPE_TELEVISION


## Gamepad / remote in use: menus show a focused button and hints name the pad buttons. The mouse or a touch switches
## it off again (not on a TV).
func _input(e: InputEvent) -> void:
	var pad := pad_mode
	if e is InputEventJoypadButton and (e as InputEventJoypadButton).pressed:
		pad = true
	elif e is InputEventJoypadMotion and absf((e as InputEventJoypadMotion).axis_value) > 0.5:
		pad = true
	elif is_tv:
		pad = true
	elif e is InputEventScreenTouch or (e is InputEventMouseMotion and (e as InputEventMouseMotion).relative.length() > 3.0) 			or e is InputEventMouseButton:
		pad = false
	if pad != pad_mode:
		pad_mode = pad
		pad_mode_changed.emit()


# ------------------------------------------------------------------ UI strings
const STR := {
	"play": ["ИГРАТЬ", "PLAY"], "continue": ["ПРОДОЛЖИТЬ", "CONTINUE"], "new_game": ["НОВАЯ ИГРА", "NEW GAME"],
	"settings": ["НАСТРОЙКИ", "SETTINGS"], "exit": ["ВЫХОД", "EXIT"], "back": ["Назад", "Back"],
	"market": ["Рынок", "Market"], "shipyard": ["Верфь", "Shipyard"], "services": ["Ремонт и топливо", "Repair & fuel"],
	"bank": ["Банк", "Bank"], "bounties": ["Награды", "Bounties"], "jobs": ["Задания", "Jobs"], "news": ["Новости", "News"], "galaxy": ["Карта галактики", "Galaxy map"],
	"launch": ["ВЗЛЁТ", "LAUNCH"], "buy": ["Купить", "Buy"], "sell": ["Продать", "Sell"], "all": ["Всё", "All"],
	"cargo": ["Трюм", "Cargo"], "credits": ["кр", "cr"], "cash": ["Наличные", "Cash"], "deposit": ["Положить", "Deposit"],
	"withdraw": ["Снять", "Withdraw"], "repair": ["Починить корпус", "Repair hull"], "refuel": ["Заправить", "Refuel"],
	"missiles": ["Ракеты", "Missiles"], "level": ["ур.", "lv."], "max": ["макс.", "max"],
	"price_digest": ["Купить сводку цен соседей", "Buy neighbour price digest"],
	"jump_to": ["ПРЫЖОК", "JUMP"], "set_route": ["Проложить прыжок", "Set jump"], "out_of_range": ["Вне дальности прыжка", "Out of jump range"],
	"docked_at": ["Пристыкован:", "Docked at:"], "shield": ["Щит", "Shield"], "hull": ["Корпус", "Hull"],
	"energy": ["Энергия", "Energy"], "heat": ["Нагрев", "Heat"], "speed": ["Скорость", "Speed"],
	"pause": ["ПАУЗА", "PAUSED"], "resume": ["Продолжить", "Resume"], "to_menu": ["В главное меню", "Main menu"],
	"captured": ["ВЫ В ПЛЕНУ У ПИРАТОВ", "CAPTURED BY PIRATES"], "ransom": ["Выкуп", "Ransom"],
	"lost_cargo": ["Груз потерян", "Cargo lost"], "lost_ship": ["Корабль потерян", "Ship lost"],
	"arrested": ["ВЫ АРЕСТОВАНЫ", "ARRESTED BY THE POLICE"], "fine": ["Штраф", "Fine"],
	"seized_cargo": ["Груз конфискован", "Cargo seized"], "seized_ship": ["Корабль конфискован", "Ship impounded"],
	"music": ["Музыка", "Music"], "sfx": ["Звуки", "Sound"], "sensitivity": ["Чувствительность", "Sensitivity"],
	"invert": ["Инверсия по вертикали", "Invert vertical"], "gyro": ["Доводка наклоном (гироскоп)", "Gyro fine aim"],
	"quality": ["Графика", "Graphics"], "language": ["Язык", "Language"], "touch": ["Экранное управление", "Touch controls"],
	"aim_assist": ["Помощь в прицеливании", "Aim assist"], "third_person": ["Камера за кораблём (V)", "Camera behind the ship (V)"], "vibration": ["Вибрация", "Vibration"], "skip_tutorial": ["Пропустить обучение", "Skip tutorial"],
	"economy": ["Экономика", "Economy"], "security": ["Безопасность", "Security"], "last_prices": ["Последние известные цены", "Last known prices"],
	"no_prices": ["Цены неизвестны — побывайте там или купите сводку", "Prices unknown - visit or buy a digest"],
	"distance": ["Расстояние", "Distance"], "ly": ["св. лет", "ly"], "rank_combat": ["Боевой рейтинг", "Combat rank"],
	"rank_trade": ["Торговый рейтинг", "Trade rank"], "controls": ["Управление", "Controls"],
}


func t(key: String) -> String:
	var v: Array = STR.get(key, [key, key])
	return v[0] if lang() == "ru" else v[1]


## Text (+ hint) of the current tutorial step, "" when there is none.
func tutorial_text() -> String:
	if bool(state.get("tutorial_done", false)):
		return ""
	var step := str(state.get("tutorial", ""))
	var ru := lang() == "ru"
	for s in tutorial_data.get("steps", []):
		if str(s["id"]) == step:
			var t := str(s["ru" if ru else "en"])
			t = _pad_keys(t)
			var hk := "hint_ru" if ru else "hint_en"
			if pad_mode and s.has("pad_" + hk):
				hk = "pad_" + hk
			if s.has(hk):
				t += "
" + str(s[hk])
			return t
	return ""


func tutorial_line(step: String) -> String:
	for s in tutorial_data.get("steps", []):
		if str(s["id"]) == step:
			return _pad_keys(str(s["ru" if lang() == "ru" else "en"]))
	return ""


## Keyboard keys named in the tutorial lines -> gamepad buttons while the pad is in use.
func _pad_keys(t: String) -> String:
	if not pad_mode:
		return t
	return t.replace("Маршевый ускоритель — J.", "Маршевый ускоритель — X.").replace("Cruise boost: J.", "Cruise boost: X.")


## 0.2.39: a jolt felt in the hands: the phone's vibration motor and every connected gamepad (strength 0..1).
func rumble(strength: float, seconds: float) -> void:
	if not bool(settings.get("vibration", true)) or has_arg("--autotest"):
		return
	strength = clampf(strength, 0.0, 1.0)
	if OS.get_name() == "Android" or OS.get_name() == "iOS" or OS.has_feature("web_android"):
		Input.vibrate_handheld(int(seconds * 1000.0), strength)
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, strength * 0.6, strength, seconds)


var _rumble_last := {}

## 0.2.50: a rumble repeated while something lasts (entry, the climb out, the jump charge): at most one per
## `interval` seconds of real time for each `key`, so a per-frame call gives a steady pulse, not a solid buzz.
func rumble_every(key: String, interval: float, strength: float, seconds: float) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_rumble_last.get(key, -100000)) < int(interval * 1000.0):
		return
	_rumble_last[key] = now
	rumble(strength, seconds)


func notify(text: String, kind: String = "info") -> void:
	message.emit(text, kind)
