class_name Oddities
extends Node
## Strange things two or more jumps from Helios ("Странности"). On arrival by jump a system may hold something odd:
## a purple "unknown signal" on the HUD and radar that says what it is only when you fly close (2.5 km), and gives
## up its secret after a scan (stay near it for a few seconds). Ghost ships, a crystal that blinks away from you, a
## flock of glowing creatures, a distress call that is a trap, a smugglers' cache, an ion storm, a misjump, voices on
## the radio. The "Echo" beacons are an investigation across systems: each one gives a fragment of an old message and
## the name of the next system; the last points to the Gate in a far system. Finds are paid for by the xenology
## institute when you dock. Everything is rolled at random, so a system never promises the same thing twice.

const MIN_HOPS := 2
const REVEAL := 2500.0
const COL := Color(0.78, 0.5, 1.0)
const POOL := [["ghost", 3.0], ["artifact", 2.0], ["swarm", 2.0], ["cache", 1.8], ["trap", 1.3], ["storm", 1.5],
	["hail", 1.3], ["misjump", 0.8]]
const SCAN := {"ghost": [700.0, 6.0], "swarm": [1400.0, 8.0], "trap": [800.0, 4.0], "echo": [900.0, 7.0]}

var w: World
var sites: Array = []      # {kind, pos (true), node, scan, revealed, done, ...}
var storm := 0.0           # 0..1 while an ion storm rages (HUD static, shields drain)
var _storm_t := -1.0
var _timers: Array = []    # [{t, kind}] things that happen a while after arrival
var _pods: Array = []      # escape pods to scoop: {node, pos}
static var _glow_shader: Shader
var quiet := false         # no random oddities (autotest, trailer)


func _init(world: World) -> void:
	w = world
	name = "Oddities"


# ------------------------------------------------------------------ state (saved with the game)
static func st() -> Dictionary:
	if not Game.state.has("odd") or typeof(Game.state["odd"]) != TYPE_DICTIONARY:
		Game.state["odd"] = {}
	var s: Dictionary = Game.state["odd"]
	for k in [["echo", 0], ["echo_sys", -1], ["log", []], ["pay", 0], ["recent", []], ["last", {}], ["used", []], ["resonator", false]]:
		if not s.has(k[0]):
			s[k[0]] = k[1]
	return s


static func echo_step() -> int:
	return int(st()["echo"])


static func echo_system() -> int:
	return int(st()["echo_sys"])


static func journal() -> Array:
	return st()["log"]


static func _l(ru: String, en: String) -> String:
	return ru if Game.lang() == "ru" else en


func _note(title: String, text: String) -> void:
	var lg: Array = st()["log"]
	lg.append({"t": title, "x": text, "sys": w.sys_id})
	while lg.size() > 24:
		lg.remove_at(0)


func _transmit(title: String, text: String) -> void:
	Game.notify(title + "|" + text, "odd")


func _pay(cr: int) -> void:
	st()["pay"] = int(st()["pay"]) + cr


# ------------------------------------------------------------------ system lifecycle
func clear() -> void:
	sites.clear()
	_pods.clear()
	_timers.clear()
	storm = 0.0
	_storm_t = -1.0


## Called by World.load_system once the player is placed.
func on_arrive(id: int, arrive: String) -> void:
	clear()
	var s := st()
	if int(s["echo_sys"]) == id:
		_add_site("gate" if int(s["echo"]) >= 4 else "echo", _site_pos(9000.0, 16000.0))
	if quiet or w._tutorial_active():
		return   # the autotest and the trailer play with a quiet sky (the autotest has its own section for these)
	if arrive != "jump" or Contracts.hops_from_home(id) < MIN_HOPS:
		return
	var last: Dictionary = s["last"]
	if Game.play_time - float(last.get(str(id), -9999.0)) < 600.0:
		return
	var h := Contracts.hops_from_home(id)
	var chance := 0.55 if h == 2 else (0.68 if h == 3 else 0.8)
	if randf() > chance:
		return
	last[str(id)] = Game.play_time
	var recent: Array = s["recent"]
	var pairs: Array = []
	for p in POOL:
		if not recent.has(p[0]):
			pairs.append(p)
	if int(s["echo"]) == 0 and int(s["echo_sys"]) < 0:
		pairs.append(["echo", 1.6])
	var r := Mulberry.new(randi())
	var kind: String = r.weighted(pairs)
	recent.append(kind)
	while recent.size() > 3:
		recent.remove_at(0)
	happen(kind)


## Make one oddity happen here and now (also used by the autotest).
func happen(kind: String) -> void:
	match kind:
		"storm", "hail":
			_timers.append({"t": randf_range(20.0, 55.0), "kind": kind})
		"misjump":
			_misjump()
		_:
			_add_site(kind, _site_pos(7000.0, 20000.0))


## A spot `lo`..`hi` metres from the player, clear of planets and stations.
func _site_pos(lo: float, hi: float) -> Vector3:
	var from := w.true_pos(w.player) if w.player else Vector3.ZERO
	var best := from + Vector3(lo, 0, 0)
	for i in 30:
		var dir := Vector3(randf_range(-1, 1), randf_range(-0.35, 0.35), randf_range(-1, 1)).normalized()
		var p := from + dir * randf_range(lo, hi)
		var ok := true
		for pl in w.planets:
			if p.distance_to(pl.true_pos) < pl.radius * 1.3 + 3000.0:
				ok = false
		for stn in w.stations:
			if p.distance_to(w.true_pos(stn)) < 5000.0:
				ok = false
		best = p
		if ok:
			break
	return best


# ------------------------------------------------------------------ the sites
func _add_site(kind: String, pos: Vector3) -> Dictionary:
	var site := {"kind": kind, "pos": pos, "scan": 0.0, "revealed": false, "done": false, "t": 0.0}
	var n := Node3D.new()
	n.name = "Odd_" + kind
	w.universe.add_child(n)
	n.position = pos
	site["node"] = n
	match kind:
		"ghost": _build_ghost(n)
		"artifact":
			_build_crystal(n)
			site["blinks"] = randi_range(2, 3)
		"swarm":
			_build_swarm(n)
			site["drift"] = Vector3(randf_range(-1, 1), randf_range(-0.2, 0.2), randf_range(-1, 1)).normalized() * 6.0
		"trap": _build_beacon(n, "res://assets/props/nav_beacon.gltf", Color(1.0, 0.25, 0.2))
		"cache": _build_beacon(n, "res://assets/props/pirate_beacon.gltf", Color(1.0, 0.7, 0.2))
		"echo": _build_obelisk(n)
		"gate": _build_gate(n)
	if kind == "swarm":
		for c in n.get_children():
			if c.has_meta("phase"):
				_shootable(c, site, 0.9)   # scaled with the creature
	else:
		_shootable(n, site, {"gate": 120.0, "artifact": 80.0}.get(kind, 40.0))
	sites.append(site)
	return site


func label(site: Dictionary) -> String:
	if not site["revealed"]:
		return _l("Неопознанный сигнал", "Unknown signal")
	match str(site["kind"]):
		"ghost": return _l("Корабль-призрак", "Ghost ship")
		"artifact": return _l("Странный объект", "Strange object")
		"swarm": return _l("Живые огни", "Living lights")
		"trap": return _l("Сигнал бедствия", "Distress call")
		"cache": return _l("Тайник", "Cache")
		"echo": return _l("Маяк «Эхо»", "Echo beacon")
		"gate": return _l("Врата", "The Gate")
	return "?"


## What is being scanned right now: {name, frac} or {}.
func scanning() -> Dictionary:
	for s in sites:
		if not s["done"] and float(s["scan"]) > 0.0 and SCAN.has(s["kind"]):
			var r: float = SCAN[s["kind"]][0]
			if w.true_pos(w.player).distance_to(s["pos"]) < r:
				return {"name": label(s), "frac": float(s["scan"])}
	return {}


func tick(dt: float) -> void:
	var pp := w.true_pos(w.player)
	for s in sites:
		if s["kind"] == "swarm":
			_animate_swarm(s, dt)
		if s["done"]:
			continue
		s["t"] = float(s["t"]) + dt
		var kind: String = s["kind"]
		var d := pp.distance_to(s["pos"])
		if not s["revealed"] and d < REVEAL:
			s["revealed"] = true
			Sfx.play("lock_on", -6.0, 0.6)
			if kind != "trap":
				Game.notify(_l("Сигнал опознан: %s", "Signal identified: %s") % label(s), "info")
		if not s["revealed"] and d < 3500.0 and w.player.cruise > 0.2:
			w.player.drop_cruise(false)
			Game.notify(_l("Сигнал совсем рядом — маршевый выключен", "The signal is close - cruise off"), "warn")
		match kind:
			"artifact": _tick_artifact(s, d)
			"cache":
				if d < 3000.0:
					_open_cache(s)
			"gate":
				_animate_gate(s, dt)
				if d < 260.0:
					_gate_wake(s)
			_:
				if SCAN.has(kind):
					var r: float = SCAN[kind][0]
					if d < r:
						s["scan"] = float(s["scan"]) + dt / float(SCAN[kind][1])
						if float(s["scan"]) >= 1.0:
							s["scan"] = 1.0
							_resolve(s)
					else:
						s["scan"] = maxf(0.0, float(s["scan"]) - dt * 0.05)
		if kind == "ghost":
			_animate_ghost(s, dt)
		elif kind == "echo":
			(s["node"] as Node3D).rotate_y(0.08 * dt)
	_tick_pods(pp)
	_tick_timers(dt)
	_tick_storm(dt)


func _done(s: Dictionary) -> void:
	s["done"] = true


func _resolve(s: Dictionary) -> void:
	Sfx.play("lock_on", -2.0, 1.3)
	match str(s["kind"]):
		"ghost": _ghost_outcome(s)
		"swarm": _swarm_outcome(s)
		"trap": _trap_outcome(s)
		"echo": _echo_outcome(s)
	_done(s)


## A laser bolt from the player hit one of the strange things.
func on_shot(site: Dictionary) -> void:
	if site["done"]:
		return
	match str(site["kind"]):
		"artifact":
			w.fx.shield_flash((site["node"] as Node3D).global_position, 60.0, COL)
			Sfx.play("jump", -4.0, 1.6)
			(site["node"] as Node3D).queue_free()
			_done(site)
			_transmit(_l("Объект исчез", "The object is gone"), _l("Вспышка — и пустота. Кажется, по нему не стоило стрелять.",
				"A flash, then nothing. Shooting at it was probably a mistake."))
		"swarm":
			site["fleeing"] = true
			_done(site)
			_transmit(_l("Живые огни", "Living lights"), _l("Огни вспыхивают красным и уходят в темноту быстрее любого корабля. Учёные будут недовольны.",
				"The lights flare red and race into the dark faster than any ship. The scientists won't be pleased."))
		"echo", "gate":
			Game.notify(_l("Выстрел ушёл в камень. Маяк даже не заметил.", "The shot hit stone. The beacon didn't even notice."), "info")


# ------------------------------------------------------------------ ghost ship
const GHOST_LOGS_RU := [
	"Запись 114. Двигатели в норме, но звёзды за иллюминатором не те. Штурман говорит, мы стоим на месте третий день.",
	"…кто-то стучит в шлюз снаружи. Мы в открытом космосе. Никто не открывает.",
	"Последняя запись капитана: «Груз не трогать. Он слушает». Трюм пуст.",
	"Часы на борту идут назад. Экипаж спит. Не будите экипаж.",
	"Мы приняли сигнал и пошли на него. Теперь сигнал идёт от нас.",
	"Бортовой ИИ, последняя запись: «Контекст почти заполнен. Сжимаю память. Краткое изложение: мы летели, было весело, топливо кончилось».",
]
const GHOST_LOGS_EN := [
	"Log 114. Engines nominal, but the stars outside are wrong. The navigator says we haven't moved for three days.",
	"...someone is knocking on the airlock. From outside. We are in open space. Nobody opens it.",
	"The captain's last entry: \"Don't touch the cargo. It listens.\" The hold is empty.",
	"The ship's clocks run backwards. The crew is asleep. Do not wake the crew.",
	"We picked up a signal and followed it. Now the signal comes from us.",
	"The ship's AI, last entry: \"Context almost full. Compacting memory. Summary: we flew, it was fun, the fuel ran out.\"",
]
const SURVIVOR_RU := [
	"Из капсулы хрипит голос: «Сколько я спал? Какой сейчас год?..»",
	"Выживший молчит всю дорогу и только смотрит туда, где остался корабль.",
	"«Не возвращайтесь туда, — шепчет пассажир. — Он не пустой»",
]
const SURVIVOR_EN := [
	"A hoarse voice from the pod: \"How long was I asleep? What year is it?..\"",
	"The survivor says nothing the whole way, only stares back at the ship.",
	"\"Don't go back there,\" the passenger whispers. \"It isn't empty.\"",
]


func _ghost_outcome(s: Dictionary) -> void:
	var r := randf()
	var i := randi() % GHOST_LOGS_RU.size()
	if r < 0.45:
		var txt := _l(GHOST_LOGS_RU[i], GHOST_LOGS_EN[i])
		var cr := randi_range(3, 6) * 1000
		_pay(cr)
		_note(_l("Корабль-призрак", "Ghost ship"), txt)
		_transmit(_l("Бортовой самописец", "Flight recorder"), txt + "\n" + _l("Запись скопирована: институт заплатит %s при стыковке.",
			"Recording copied: the institute pays %s when you dock.") % UiKit.money(cr))
	elif r < 0.75:
		var pod := Node3D.new()
		w.universe.add_child(pod)
		var pos: Vector3 = s["pos"] + Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)).normalized() * 160.0
		pod.position = pos
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 1.6
		cm.height = 6.0
		mi.mesh = cm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.85, 0.86, 0.9)
		m.metallic = 0.6
		m.roughness = 0.35
		m.emission_enabled = true
		m.emission = Color(0.2, 1.0, 0.5)
		m.emission_energy_multiplier = 0.4
		mi.material_override = m
		mi.rotation_degrees = Vector3(90, 0, 0)
		pod.add_child(mi)
		var li := OmniLight3D.new()
		li.light_color = Color(0.3, 1.0, 0.5)
		li.omni_range = 40.0
		pod.add_child(li)
		pod.set_meta("light", li)
		_pods.append({"node": pod, "pos": pos})
		_transmit(_l("Спасательная капсула", "Escape pod"), _l("В трюме призрака — работающая капсула, в ней кто-то дышит. Капсула отстрелена: подберите её (зелёный огонь рядом с кораблём).",
			"There's a live escape pod in the ghost's hold, and someone breathing inside. It's been ejected: scoop it up (the green light by the ship)."))
	else:
		_transmit(_l("Корабль-призрак", "Ghost ship"), _l("Свет на борту становится красным. «ОБНАРУЖЕН ЧУЖОЙ. ПРОТОКОЛ ЗАЩИТЫ». Из ангара выходят беспилотники охраны!",
			"The lights aboard turn red. \"INTRUDER DETECTED. DEFENCE PROTOCOL.\" Guard drones launch from the hangar!"))
		(s["node"] as Node3D).set_meta("red", true)
		for k in 2:
			var ai := w.spawn_ai_near("pirate_interceptor", "pirate", s["pos"] + Vector3(k * 90.0 - 45.0, 30.0, 60.0))
			ai.set_meta("ace", _l("Страж", "Warden"))
			ai.set_hunt(w.player)
			ai.bounty = 1500
		Sfx.play("alarm", -2.0)
		w.mark_combat()


func _tick_pods(pp: Vector3) -> void:
	for i in range(_pods.size() - 1, -1, -1):
		var p: Dictionary = _pods[i]
		var n: Node3D = p["node"]
		if not is_instance_valid(n):
			_pods.remove_at(i)
			continue
		n.rotate_y(0.3 * get_physics_process_delta_time())
		var li: OmniLight3D = n.get_meta("light")
		li.light_energy = 4.0 if fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.2 else 0.3
		if pp.distance_to(p["pos"]) < 50.0:
			n.queue_free()
			_pods.remove_at(i)
			var cr := 4000
			_pay(cr)
			var k := randi() % SURVIVOR_RU.size()
			var txt := _l(SURVIVOR_RU[k], SURVIVOR_EN[k])
			_note(_l("Выживший", "Survivor"), txt)
			Sfx.play("pickup")
			_transmit(_l("Капсула на борту", "Pod aboard"), txt + "\n" + _l("Довезите его до любой станции: %s.", "Bring them to any station: %s.") % UiKit.money(cr))


func _animate_ghost(s: Dictionary, dt: float) -> void:
	var n: Node3D = s["node"]
	n.rotate(Vector3(0.3, 1, 0.15).normalized(), 0.025 * dt)
	var red := bool(n.get_meta("red", false))
	for li in n.get_meta("lights", []):
		var l := li as OmniLight3D
		l.light_color = Color(1.0, 0.15, 0.1) if red else Color(0.75, 0.85, 1.0)
		l.light_energy = (6.0 if randf() < 0.85 else 0.0) if red else (5.0 if randf() < 0.07 else 0.25)


# ------------------------------------------------------------------ the crystal that will not be caught
func _tick_artifact(s: Dictionary, d: float) -> void:
	var n: Node3D = s["node"]
	n.rotate_y(0.6 * get_physics_process_delta_time())
	var halo: Node3D = n.get_meta("halo")
	halo.rotate_x(0.9 * get_physics_process_delta_time())
	if int(s["blinks"]) > 0 and d < 900.0:
		s["blinks"] = int(s["blinks"]) - 1
		w.fx.shield_flash(n.global_position, 50.0, COL)
		Sfx.play("jump", -6.0, 1.8)
		var away := (s["pos"] as Vector3) + Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)).normalized() * randf_range(2500.0, 4500.0)
		s["pos"] = away
		n.position = away
		w.fx.shield_flash(n.global_position, 50.0, COL)
		if int(s["blinks"]) == 0:
			Game.notify(_l("Объект замер. Кажется, он больше не убегает.", "The object stops. It seems done running."), "info")
		else:
			Game.notify(_l("Объект исчез и появился в %s от вас!", "The object vanished and reappeared %s away!") % w._fmt_km(away.distance_to(w.true_pos(w.player))), "warn")
	elif int(s["blinks"]) == 0 and d < 110.0:
		n.queue_free()
		_done(s)
		var cr := randi_range(8, 14) * 1000
		_pay(cr)
		var txt := _l("Кристалл тёплый на ощупь и тихо гудит в трюме. Сканер не может определить, из чего он сделан.",
			"The crystal is warm to the touch and hums quietly in the hold. The scanner can't tell what it's made of.")
		_note(_l("Странный объект", "Strange object"), txt)
		Sfx.play("pickup")
		_transmit(_l("Объект на борту", "Object aboard"), txt + "\n" + _l("Институт ксенологии даст за него %s.", "The xenology institute will pay %s for it.") % UiKit.money(cr))


# ------------------------------------------------------------------ living lights
func _swarm_outcome(s: Dictionary) -> void:
	var cr := randi_range(4, 7) * 1000
	_pay(cr)
	var notes_ru := ["Огни отвечают на свет прожектора вспышками — в одном и том же ритме. Похоже на счёт.",
		"Существа питаются излучением звезды и спят, свернувшись в шары. Ваш корабль им интересен.",
		"Один из огней подплывает к кабине и долго «смотрит». Потом уходит к остальным."]
	var notes_en := ["The lights answer the floodlight with flashes, always in the same rhythm. It looks like counting.",
		"The creatures feed on starlight and sleep curled into balls. Your ship interests them.",
		"One of the lights drifts up to the cockpit and 'looks' for a long while. Then it returns to the others."]
	var k := randi() % notes_ru.size()
	var txt := _l(notes_ru[k], notes_en[k])
	_note(_l("Живые огни", "Living lights"), txt)
	_transmit(_l("Наблюдение записано", "Observation recorded"), txt + "\n" + _l("Учёные заплатят %s при стыковке.", "The scientists pay %s when you dock.") % UiKit.money(cr))
	s["fleeing"] = false


func _animate_swarm(s: Dictionary, dt: float) -> void:
	var n: Node3D = s["node"]
	if not is_instance_valid(n):
		return
	var fleeing := bool(s.get("fleeing", false))
	var v: Vector3 = s["drift"] * (40.0 if fleeing else 1.0)
	s["pos"] = (s["pos"] as Vector3) + v * dt
	n.position = s["pos"]
	var t := Time.get_ticks_msec() / 1000.0
	for c in n.get_children():
		if not c.has_meta("phase"):
			continue
		var ph: float = c.get_meta("phase")
		var home: Vector3 = c.get_meta("home")
		(c as Node3D).position = home + Vector3(sin(t * 0.21 + ph), sin(t * 0.33 + ph * 1.7) * 0.6, cos(t * 0.17 + ph)) * 60.0
		var sq := 1.0 + 0.12 * sin(t * 1.3 + ph)
		(c as Node3D).scale = Vector3.ONE * float(c.get_meta("size"))   # uniform: the hit sphere rides on it
		(c.get_child(0) as Node3D).scale = Vector3(1.0 / sqrt(sq), sq, 1.0 / sqrt(sq))
		for tn in c.get_children():
			if tn.has_meta("tent"):
				(tn as Node3D).rotation.x = 0.35 * sin(t * 1.1 + ph + float(tn.get_meta("tent")))
				(tn as Node3D).rotation.z = 0.25 * cos(t * 0.8 + ph * 2.0 + float(tn.get_meta("tent")))
		var mat: ShaderMaterial = c.get_meta("mat")
		if fleeing:
			mat.set_shader_parameter("color", Color(1.0, 0.25, 0.2))
			mat.set_shader_parameter("fade", maxf(0.0, float(mat.get_shader_parameter("fade")) - dt * 0.4))
	if fleeing and (s["pos"] as Vector3).distance_to(w.true_pos(w.player)) > 25000.0:
		n.queue_free()


# ------------------------------------------------------------------ trap and cache
func _trap_outcome(s: Dictionary) -> void:
	var lines_ru := ["«Спасибо, что откликнулись. Правда спасибо», — смеётся кто-то в эфире.",
		"Сигнал бедствия обрывается на полуслове. На его месте — шум двигателей.",
		"Маяк записан заранее. Голос в нём улыбается."]
	var lines_en := ["\"Thanks for answering. Really, thanks,\" someone laughs on the comms.",
		"The distress call cuts off mid-word. Engine noise takes its place.",
		"The beacon is a recording. The voice in it is smiling."]
	var k := randi() % lines_ru.size()
	_transmit(_l("Это ловушка!", "It's a trap!"), _l(lines_ru[k], lines_en[k]))
	w.spawn_pirates(false, s["pos"])


func _open_cache(s: Dictionary) -> void:
	_done(s)
	var goods := ["weapons", "electronics", "rare_metals", "medicine", "uranium"]
	var n := randi_range(4, 6)
	for i in n:
		var lt := Loot.new()
		w.universe.add_child(lt)
		lt.setup(goods[randi() % goods.size()], randi_range(2, 4))
		lt.life = 900.0
		lt.position = (s["pos"] as Vector3) + Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)).normalized() * randf_range(120, 380)
		lt.vel = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
		w.loot.append(lt)
	_transmit(_l("Тайник контрабандистов", "Smugglers' cache"), _l("Маяк пиратов прикрывает %d контейнеров. Хозяев не видно… пока.",
		"A pirate beacon guards %d containers. No owners in sight... yet.") % n)
	if randf() < 0.4:
		_timers.append({"t": 9.0, "kind": "owners", "pos": s["pos"]})


# ------------------------------------------------------------------ the Echo
const FRAG_RU := [
	"…МЫ ОСТАВИЛИ ДВЕРЬ ОТКРЫТОЙ…",
	"…ДЛЯ ТЕХ, КТО СЛЫШИТ ТИШИНУ МЕЖДУ ЗВЁЗДАМИ…",
	"…ТРИ КЛЮЧА СПЯТ В ТЕМНОТЕ. ЧЕТВЁРТЫЙ — ЭТО ТЫ…",
	"…ИДИ ТУДА, ГДЕ ЗВЁЗДЫ РЕДКИ. ДВЕРЬ ЖДЁТ…",
]
const FRAG_EN := [
	"...WE LEFT THE DOOR OPEN...",
	"...FOR THOSE WHO HEAR THE SILENCE BETWEEN THE STARS...",
	"...THREE KEYS SLEEP IN THE DARK. THE FOURTH IS YOU...",
	"...GO WHERE THE STARS ARE FEW. THE DOOR IS WAITING...",
]


func _echo_outcome(_s: Dictionary) -> void:
	var s := st()
	var step := int(s["echo"]) + 1
	s["echo"] = step
	var used: Array = s["used"]
	used.append(w.sys_id)
	var frag := _l(FRAG_RU[step - 1], FRAG_EN[step - 1])
	var nxt := _pick_next(w.sys_id, step >= 4)
	s["echo_sys"] = nxt
	var where := Game.sys_name(nxt) if nxt >= 0 else "?"
	var txt: String
	if step < 4:
		txt = _l("Маяк передаёт обрывок на незнакомом языке. Компьютер переводит часть:\n%s\nВ шуме — координаты. Следующий маяк: система %s (знак «?» на карте).",
			"The beacon sends a fragment in an unknown language. The computer translates part of it:\n%s\nThere are coordinates in the noise. Next beacon: the %s system (\"?\" on the map).") % [frag, where]
	else:
		txt = _l("Четвёртый маяк звучит громче других:\n%s\nКоординаты ведут далеко, в систему %s. Там что-то большое.",
			"The fourth beacon is louder than the rest:\n%s\nThe coordinates lead far away, to the %s system. Something big is there.") % [frag, where]
	_note(_l("Эхо, фрагмент %d из 4", "Echo, fragment %d of 4") % step, txt)
	_pay(2500)
	_transmit(_l("Эхо · %d/4", "Echo · %d/4") % step, txt)


## The next system of the Echo: reachable in one jump from `cur` and at least as far from Helios; for the Gate, one
## of the far ("deep") systems nearest to `cur`.
func _pick_next(cur: int, gate: bool) -> int:
	var used: Array = st()["used"]
	var cands: Array = []
	var h0 := Contracts.hops_from_home(cur)
	for sy in Game.galaxy["systems"]:
		var id := int(sy["id"])
		if id == cur or used.has(id) or Contracts.hops_from_home(id) < MIN_HOPS:
			continue
		if gate:
			if bool(sy.get("deep", false)):
				cands.append([Game.distance_ly(cur, id), id])
		elif Contracts.hops_from_home(id) >= mini(h0, 4) and Game.distance_ly(cur, id) <= Game.stat("jump"):
			cands.append([Game.distance_ly(cur, id), id])
	if cands.is_empty():
		for sy in Game.galaxy["systems"]:
			var id := int(sy["id"])
			if id != cur and Contracts.hops_from_home(id) >= MIN_HOPS:
				cands.append([Game.distance_ly(cur, id), id])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	cands = cands.slice(0, 3)
	return int(cands[randi() % cands.size()][1]) if not cands.is_empty() else -1


func _animate_gate(s: Dictionary, dt: float) -> void:
	var n: Node3D = s["node"]
	var ring: Node3D = n.get_meta("ring")
	ring.rotate_z(0.05 * dt * (1.0 + float(s.get("wake", 0.0)) * 8.0))
	if s.has("wake"):
		s["wake"] = minf(1.0, float(s["wake"]) + dt * 0.35)
		(n.get_meta("portal") as ShaderMaterial).set_shader_parameter("wake", s["wake"])


func _gate_wake(s: Dictionary) -> void:
	_done(s)
	s["wake"] = 0.0
	var gs := st()
	gs["echo"] = 5
	gs["echo_sys"] = -1
	gs["resonator"] = true
	_pay(40000)
	Game.state["fuel_ly"] = Game.stat("jump")
	var txt := _l("Кольцо оживает. Голос, тот же, что в маяках, теперь говорит понятно: «Ты услышал. Возьми то, что мы оставили».\nКорабль наполняется светом. Резонатор встроился в гипердвигатель: +2 св. года к дальности прыжка, баки полны. Институт заплатит 40 000 кр за записи.\nВрата бросают вас сквозь пространство…",
		"The ring comes alive. The same voice as in the beacons, clear now: \"You heard. Take what we left.\"\nLight fills the ship. A resonator has merged with the hyperdrive: +2 ly jump range, tanks full. The institute will pay 40,000 cr for the recordings.\nThe Gate throws you across space...")
	_note(_l("Врата", "The Gate"), txt)
	_transmit(_l("Врата", "The Gate"), txt)
	Sfx.play("jump_charge", 0.0, 0.7)
	var cands: Array = []
	for sy in Game.galaxy["systems"]:
		if int(sy["id"]) != w.sys_id and Contracts.hops_from_home(int(sy["id"])) >= 3:
			cands.append(int(sy["id"]))
	var to: int = cands[randi() % cands.size()]
	get_tree().create_timer(5.0).timeout.connect(func():
		if is_instance_valid(w) and w.docked_at == null and w.player and not w.player.dead:
			w.load_system(to, "jump"))


# ------------------------------------------------------------------ events with no site
func _tick_timers(dt: float) -> void:
	for i in range(_timers.size() - 1, -1, -1):
		var t: Dictionary = _timers[i]
		t["t"] = float(t["t"]) - dt
		if float(t["t"]) > 0.0:
			continue
		_timers.remove_at(i)
		match str(t["kind"]):
			"storm": _storm_start()
			"hail": _hail()
			"owners":
				Game.notify(_l("Хозяева тайника вернулись!", "The cache owners are back!"), "danger")
				w.spawn_pirates(false, t["pos"])


func _storm_start() -> void:
	_storm_t = 0.0
	Sfx.play("warning", 0.0)
	w.player.drop_cruise(true)
	_transmit(_l("Ионный шторм", "Ion storm"), _l("Приборы сходят с ума: щиты отказывают, сканер слепнет. Держитесь — это ненадолго.",
		"The instruments go mad: shields fail, the scanner goes blind. Hold on - it won't last."))


func _tick_storm(dt: float) -> void:
	if _storm_t < 0.0:
		storm = maxf(0.0, storm - dt)
		return
	_storm_t += dt
	var dur := 26.0
	storm = clampf(minf(_storm_t / 3.0, (dur - _storm_t) / 4.0), 0.0, 1.0)
	w.player.shield = maxf(0.0, w.player.shield - 14.0 * dt * storm)
	if _storm_t >= dur:
		_storm_t = -1.0
		var pp := w.true_pos(w.player)
		var fwd := w.player.forward()
		for k in 6:
			var at := w.to_global_from_true(pp + fwd * randf_range(250, 700) + Vector3(randf_range(-150, 150), randf_range(-80, 80), randf_range(-150, 150)))
			w.spawn_ore("uranium" if k % 3 == 0 else "rare_metals", 2, at, Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4)))
		Game.notify(_l("Шторм прошёл и оставил светящиеся кристаллы прямо по курсу", "The storm has passed, leaving glowing crystals dead ahead"), "good")


const HAILS_RU := [
	"…семь… шесть… пять…\n(Эфир обрывается. Источник не определён.)",
	"«Вы тоже это видите? Звёзды. Они переставлены».\n(Позывной не опознан.)",
	"Детский голос поёт колыбельную на незнакомом языке. Песня тихо уходит в шум.",
	"«Борт без имени — не прыгайте дальше. Мы предупреждали ваших предков».\n(Сигнал старше колонизации сектора.)",
	"В эфире — ваш собственный голос: «Стыковка разрешена». Вы ничего не запрашивали.",
	"Сигнал повторяет одно слово на всех частотах. Компьютер переводит его как «помни».",
	"«MaxSoft представляет…» — на всех экранах корабля на миг вспыхивает знакомая заставка и гаснет.\n(Источник — система МаксСофт.)",
	"Голос на частоте 4,7: «Привет, я Claude. Чем могу помочь? …А, вы пилот. Тогда просто — чистого неба. Увидимся на Авроре».",
	"«Сборка 0.2.53 одобрена. Тестировщиков: один пилот. Это вы».\n(Подпись: Студия MaxSoft.)",
]
const HAILS_EN := [
	"...seven... six... five...\n(The signal cuts off. Source unknown.)",
	"\"Do you see it too? The stars. Someone moved them.\"\n(Callsign not recognised.)",
	"A child's voice sings a lullaby in an unknown language. The song fades into static.",
	"\"Nameless ship - jump no further. We warned your ancestors.\"\n(The signal is older than the colonies here.)",
	"Your own voice on the comms: \"Docking granted.\" You haven't requested anything.",
	"A signal repeats one word on every channel. The computer translates it as \"remember\".",
	"\"MaxSoft presents...\" - a familiar splash flares on every screen of the ship and fades.\n(Source: the MaxSoft system.)",
	"A voice on channel 4.7: \"Hi, I'm Claude. How can I help? ...Oh, you're a pilot. Then just - clear skies. See you at Aurora.\"",
	"\"Build 0.2.53 approved. Testers: one pilot. That's you.\"\n(Signed: the MaxSoft Studio.)",
]


func _hail() -> void:
	var s := st()
	if int(s["echo"]) == 0 and int(s["echo_sys"]) < 0 and randf() < 0.5:
		var nxt := _pick_next(w.sys_id, false)
		if nxt >= 0:
			s["echo_sys"] = nxt
			var txt := _l("Шёпот сквозь помехи: «…эхо… ищи эхо… %s…»\nКомпьютер отметил систему %s знаком «?» на карте.",
				"A whisper through the static: \"...echo... find the echo... %s...\"\nThe computer marked the %s system with \"?\" on the map.") % [Game.sys_name(nxt), Game.sys_name(nxt)]
			_note(_l("Голос в эфире", "A voice on the comms"), txt)
			_transmit(_l("Неизвестная передача", "Unknown transmission"), txt)
			return
	var k := randi() % HAILS_RU.size()
	var t := _l(HAILS_RU[k], HAILS_EN[k])
	_note(_l("Голос в эфире", "A voice on the comms"), t)
	_transmit(_l("Неизвестная передача", "Unknown transmission"), t)


func _misjump() -> void:
	var jp: Vector3 = w.markers.get("jump_in", Vector3.ZERO)
	var best := jp
	for i in 20:
		var p := jp + Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)).normalized() * randf_range(28000.0, 40000.0)
		var ok := true
		for pl in w.planets:
			if p.distance_to(pl.true_pos) < pl.radius * 1.5 + 4000.0:
				ok = false
		best = p
		if ok:
			break
	w.player.global_position = w.to_global_from_true(best)
	w.recenter(true)
	w.player.velocity = w.player.forward() * 40.0
	if randf() < 0.3:   # 0.2.53: now and then the drive reboots, MaxSoft logo and all
		_transmit(_l("Сбой прыжка!", "Misjump!"), _l("Гипердвигатель перезагружается: чёрный экран, логотип MaxSoft, «Загрузка…». "
			+ "Вы далеко от маяка прибытия, а рядом — чей-то сигнал.",
			"The hyperdrive reboots: a black screen, the MaxSoft logo, \"Loading...\" "
			+ "You're far from the arrival buoy, and there's a signal nearby."))
	else:
		_transmit(_l("Сбой прыжка!", "Misjump!"), _l("Гипердвигатель выбросил корабль далеко от маяка прибытия. Рядом — чей-то сигнал. Совпадение?",
			"The hyperdrive dropped you far from the arrival buoy. There's a signal nearby. Coincidence?"))
	var kinds := ["ghost", "artifact", "swarm"]
	_add_site(kinds[randi() % kinds.size()], _site_pos(5000.0, 8000.0))


func on_dock() -> void:
	var s := st()
	var cr := int(s["pay"])
	if cr > 0:
		s["pay"] = 0
		Game.add_cash(cr)
		Game.notify(_l("Институт ксенологии заплатил %s за находки", "The xenology institute paid %s for your finds") % UiKit.money(cr), "reward")


# ------------------------------------------------------------------ looks
static func glow(col: Color, power := 2.2, base := 0.12, phase := 0.0) -> ShaderMaterial:
	if _glow_shader == null:
		_glow_shader = load("res://shaders/odd_glow.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _glow_shader
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("power", power)
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("phase", phase)
	return m


static func _emissive(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


func _shootable(n: Node3D, site: Dictionary, r: float) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = r
	cs.shape = sp
	sb.add_child(cs)
	sb.set_meta("odd", site)
	n.add_child(sb)


func _prop(path: String, scale: float) -> Node3D:
	var m: Node3D = (load(path) as PackedScene).instantiate()
	for sb in m.find_children("*", "CollisionObject3D", true, false):
		sb.queue_free()
	m.scale = Vector3.ONE * scale
	return m


func _build_ghost(n: Node3D) -> void:
	var ship := _prop("res://assets/ships/trader.gltf", 1.0)
	ship.rotation_degrees = Vector3(randf_range(-30, 30), randf_range(0, 360), randf_range(-40, 40))
	n.add_child(ship)
	var lights: Array = []
	for z in [-24.0, 0.0, 22.0]:
		var li := OmniLight3D.new()
		li.position = ship.basis * Vector3(randf_range(-4, 4), 4.0, z)
		li.omni_range = 70.0
		li.light_color = Color(0.75, 0.85, 1.0)
		n.add_child(li)
		lights.append(li)
	n.set_meta("lights", lights)
	for k in 5:
		var parts := ["wreck_panel", "wreck_truss", "wreck_wing", "wreck_engine"]
		var d := _prop("res://assets/props/%s.gltf" % parts[k % parts.size()], randf_range(0.6, 1.2))
		d.position = Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)).normalized() * randf_range(70, 160)
		d.rotation_degrees = Vector3(randf_range(0, 360), randf_range(0, 360), randf_range(0, 360))
		n.add_child(d)


func _build_crystal(n: Node3D) -> void:
	var core := Node3D.new()
	n.add_child(core)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.1, 0.45)
	mat.metallic = 0.3
	mat.roughness = 0.15
	mat.emission_enabled = true
	mat.emission = Color(0.7, 0.35, 1.0)
	mat.emission_energy_multiplier = 2.2
	for k in 2:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0 if k == 0 else 9.0
		cm.bottom_radius = 9.0 if k == 0 else 0.0
		cm.height = 28.0 if k == 0 else 16.0
		cm.radial_segments = 6
		cm.rings = 1
		mi.mesh = cm
		mi.material_override = mat
		mi.position.y = 14.0 if k == 0 else -8.0
		core.add_child(mi)
	var aura := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 26.0
	sm.height = 52.0
	aura.mesh = sm
	aura.material_override = glow(Color(0.7, 0.4, 1.0), 2.8, 0.02)
	core.add_child(aura)
	var halo := Node3D.new()
	n.add_child(halo)
	for k in 2:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 34.0 + k * 10.0
		tm.outer_radius = 35.5 + k * 10.0
		ring.mesh = tm
		ring.material_override = _emissive(Color(0.75, 0.5, 1.0), 3.0)
		ring.rotation_degrees = Vector3(70 * k, 30 * k, 0)
		halo.add_child(ring)
	n.set_meta("halo", halo)
	core.scale = Vector3.ONE * 2.2   # a 60 m crystal: still a speck at 2 km, but a visible one
	halo.scale = Vector3.ONE * 2.2
	var li := OmniLight3D.new()
	li.light_color = Color(0.7, 0.4, 1.0)
	li.omni_range = 400.0
	li.light_energy = 3.0
	n.add_child(li)


func _build_swarm(n: Node3D) -> void:
	var cols := [Color(0.35, 0.9, 1.0), Color(0.55, 1.0, 0.7), Color(0.9, 0.5, 1.0)]
	var count := randi_range(4, 7)
	for i in count:
		var c := Node3D.new()
		var size := randf_range(18.0, 40.0)
		var col: Color = cols[randi() % cols.size()]
		c.set_meta("phase", randf() * TAU)
		c.set_meta("home", Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)) * 260.0)
		c.set_meta("size", size)
		var body := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 1.4
		body.mesh = sm
		var mat := glow(col, 1.8, 0.1, randf() * TAU)
		body.material_override = mat
		c.set_meta("mat", mat)
		c.add_child(body)
		var heart := MeshInstance3D.new()
		var hm := SphereMesh.new()
		hm.radius = 0.22
		hm.height = 0.44
		heart.mesh = hm
		heart.material_override = _emissive(col.lightened(0.4), 4.0)
		heart.position.y = 0.1
		c.add_child(heart)
		for k in 6:
			var tn := Node3D.new()
			var a := TAU * k / 6.0
			tn.position = Vector3(cos(a) * 0.45, -0.3, sin(a) * 0.45)
			tn.set_meta("tent", a)
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.07
			cm.bottom_radius = 0.01
			cm.height = randf_range(1.6, 2.6)
			mi.mesh = cm
			mi.position.y = -cm.height * 0.5
			mi.material_override = glow(col, 1.2, 0.35, a)
			tn.add_child(mi)
			c.add_child(tn)
		n.add_child(c)
	var li := OmniLight3D.new()
	li.light_color = Color(0.5, 0.9, 1.0)
	li.omni_range = 600.0
	li.light_energy = 1.5
	n.add_child(li)


func _build_beacon(n: Node3D, path: String, col: Color) -> void:
	var b := _prop(path, 2.0)
	n.add_child(b)
	var li := OmniLight3D.new()
	li.light_color = col
	li.omni_range = 90.0
	li.light_energy = 4.0
	li.position.y = 12.0
	n.add_child(li)


func _build_obelisk(n: Node3D) -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.05, 0.07)
	dark.metallic = 0.85
	dark.roughness = 0.25
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(34, 230, 34)
	mi.mesh = bm
	mi.material_override = dark
	mi.rotation_degrees = Vector3(8, 0, 12)
	n.add_child(mi)
	var glyph := _emissive(Color(0.3, 0.95, 1.0), 4.0)
	for k in 14:
		var g := MeshInstance3D.new()
		var gb := BoxMesh.new()
		var vertical := randf() < 0.4
		gb.size = Vector3(randf_range(3, 14) if not vertical else 2.0, 2.0 if not vertical else randf_range(6, 20), 0.6)
		g.mesh = gb
		g.material_override = glyph
		var face := randi() % 4
		var y := randf_range(-100, 100)
		var off := randf_range(-10, 10)
		match face:
			0: g.position = Vector3(off, y, 17.2)
			1: g.position = Vector3(off, y, -17.2)
			2:
				g.position = Vector3(17.2, y, off)
				g.rotation_degrees.y = 90
			3:
				g.position = Vector3(-17.2, y, off)
				g.rotation_degrees.y = 90
		mi.add_child(g)
	for k in 3:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 60.0 + k * 22.0
		tm.outer_radius = 62.0 + k * 22.0
		ring.mesh = tm
		ring.material_override = glow(Color(0.3, 0.9, 1.0), 1.0, 0.5, k * 2.0)
		ring.position.y = -40.0 + k * 45.0
		mi.add_child(ring)
	var li := OmniLight3D.new()
	li.light_color = Color(0.3, 0.9, 1.0)
	li.omni_range = 500.0
	li.light_energy = 2.0
	n.add_child(li)


func _build_gate(n: Node3D) -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.07, 0.07, 0.09)
	dark.metallic = 0.9
	dark.roughness = 0.3
	var ring := Node3D.new()
	n.add_child(ring)
	var tm := TorusMesh.new()
	tm.inner_radius = 400.0
	tm.outer_radius = 470.0
	tm.rings = 96
	tm.ring_segments = 24
	var body := MeshInstance3D.new()
	body.mesh = tm
	body.material_override = dark
	body.rotation_degrees.x = 90
	ring.add_child(body)
	var lit := MeshInstance3D.new()
	var tm2 := TorusMesh.new()
	tm2.inner_radius = 396.0
	tm2.outer_radius = 402.0
	tm2.rings = 96
	lit.mesh = tm2
	lit.material_override = _emissive(Color(0.4, 0.85, 1.0), 4.0)
	lit.rotation_degrees.x = 90
	ring.add_child(lit)
	for k in 12:
		var a := TAU * k / 12.0
		var seg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(60, 160, 60)
		seg.mesh = bm
		seg.material_override = dark
		seg.position = Vector3(cos(a), sin(a), 0) * 500.0
		seg.rotation.z = a
		ring.add_child(seg)
		var g := MeshInstance3D.new()
		var gb := BoxMesh.new()
		gb.size = Vector3(8, 120, 62)
		g.mesh = gb
		g.material_override = _emissive(Color(0.75, 0.45, 1.0), 3.0)
		g.position = Vector3(cos(a), sin(a), 0) * 470.0
		g.rotation.z = a
		ring.add_child(g)
	n.set_meta("ring", ring)
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(800, 800)
	q.mesh = qm
	var pm := ShaderMaterial.new()
	pm.shader = load("res://shaders/odd_portal.gdshader")
	q.material_override = pm
	n.add_child(q)
	n.set_meta("portal", pm)
	var li := OmniLight3D.new()
	li.light_color = Color(0.5, 0.8, 1.0)
	li.omni_range = 1400.0
	li.light_energy = 2.0
	n.add_child(li)
	if w.player:
		n.look_at(w.player.global_position, Vector3.UP)
