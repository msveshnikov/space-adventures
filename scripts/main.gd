class_name Main
extends Node
## Root of the game: title -> station (docked) <-> flight, galaxy map, pause, settings, captured screen.
## Debug: -- --autotest (scripts/autotest.gd), --trailer (promo shots, scripts/trailer.gd), --shots (render check), --fresh (ignore save), --system=N, --touch, --lang=en

static var mouse_flight := false
static var inst: Main

var world: World
var ui: CanvasLayer
var hud: Hud
var touch: TouchControls
var station_ui: StationUi
var gmap: GalaxyMap
var overlay: Control = null
var title_scr: Control = null
var state := "title"


func _init() -> void:
	inst = self


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ui = CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	Game.cargo_changed.connect(_check_tutorial_sell)
	Game.money_changed.connect(_check_tutorial_sell)
	if Game.has_arg("--shots"):
		_start_world()
		_shots()
		return
	if Game.has_arg("--trailer"):
		_start_world()
		add_child(load("res://scripts/trailer.gd").new())
		return
	if Game.has_arg("--storeshots"):
		_start_world()
		add_child(load("res://scripts/store_shots.gd").new())
		return
	if Game.has_arg("--autotest"):
		_start_world()
		var at: Node = load("res://scripts/autotest.gd").new()
		add_child(at)
		return
	show_title()
	if Game.arg_value("--pilot") != "":
		var role := Game.arg_value("--mptest", "A")
		if role.begins_with("F"):
			_mp_smooth(Game.arg_value("--pilot"), role)
		elif role.begins_with("P"):
			_mp_pirates(Game.arg_value("--pilot"), role)
		elif role.begins_with("N"):
			_mp_names(Game.arg_value("--pilot"), role)
		elif role.begins_with("C"):
			_mp_chat(Game.arg_value("--pilot"), role)
		elif role.begins_with("L"):
			_mp_link(Game.arg_value("--pilot"), role)
		else:
			_mp_test(Game.arg_value("--pilot"), role)


## Two-client check against the live server: `-- --fresh --pilot=Name --mptest=A` and `... --mptest=B`.
## A hovers near the station, B appears 400 m in front of it and shoots at it; both save a screenshot.
func _mp_test(pilot: String, role: String) -> void:
	await get_tree().process_frame
	await _connect_then_play(pilot)
	await _wait(1.0)
	launch()
	mouse_flight = false
	await _wait(3.0 if role == "A" else 5.0)
	var p := world.player
	var st := world.stations[0]
	p.autopilot = ""
	var base := world.true_pos(st) + Vector3(0, 900, 2500)
	var me := base + (Vector3.ZERO if role == "A" else Vector3(0, 0, -400))
	p.global_position = world.to_global_from_true(me)
	p.global_basis = Basis.looking_at(Vector3(0, 0, 1) if role == "A" else Vector3(0, 0, 1), Vector3.UP)
	if role == "B":
		p.global_basis = Basis.looking_at(Vector3(0, 0, 1), Vector3.UP)
	else:
		p.global_basis = Basis.looking_at(Vector3(0, 0, -1), Vector3.UP)
	p.velocity = Vector3.ZERO
	p.throttle = 0.0
	for i in (140 if role == "A" else 70):
		p.velocity = Vector3.ZERO
		p.throttle = 0.0
		if role == "B" and i > 25 and i < 45:
			var aim := Vector3(0, 0, 1)
			for r in world.remotes.values():
				aim = ((r as Node3D).global_position - p.global_position).normalized()
				p.global_basis = Basis.looking_at(aim, Vector3.UP)
			p.fire_lasers(aim)
		await _wait(0.1)
	var out := ProjectSettings.globalize_path("res://renders/game/")
	_save(out + "mp_%s.png" % role)
	print("MPTEST %s online=%s id=%d remotes=%d hull=%d shield=%d wanted=%s pilots=%d" % [role, Net.online, Net.my_id,
		world.remotes.size(), int(p.hull), int(p.shield), str(Game.state.get("wanted", false)), Net.players_online])
	await _wait(2.0)
	get_tree().quit()


## Signing in with a code (0.2.60), run by tools/link_check.sh: `--fresh --pilot=A --mptest=LA` prints a code and waits;
## `--fresh --pilot=B --mptest=LB --code=12345678` has a pilot of its own, tries a wrong code, then A's code;
## `--pilot=B --mptest=LC` starts again without a code and must still be A.
func _mp_link(pilot: String, role: String) -> void:
	await get_tree().process_frame
	var bad := [0]
	var ok := func(cond: bool, what: String) -> void:
		if not cond:
			bad[0] += 1
		print("MPLINK %s %s %s" % [role, "PASS" if cond else "FAIL", what])
	if role == "LA":
		await _connect_then_play(pilot)
		await _wait(1.0)
		Game.state["cash"] = 77777
		Game.state["ship"] = "cobra"
		launch()
		await _wait(1.0)
		open_pause()
		await _wait(0.3)
		_settings(false)
		await _wait(0.3)
		_show_link_code(func(): _settings(false))
		await _wait(1.0)
		var code := str(overlay.get_meta("code", ""))
		ok.call(code.length() == 8, "the pause menu shows a code (offline=%s online=%s)" % [Game.settings.get("offline"), Net.online])
		_show_link_code(func(): _settings(false))
		await _wait(1.0)
		ok.call(str(overlay.get_meta("code", "")) == code, "the window opened again shows the same code")
		print("MPLINK CODE ", code)
		var t := 0.0
		while Net.online and t < 90.0:
			await _wait(0.5)
			t += 0.5
		ok.call((overlay.get_meta("label") as Label).text == "✓", "the window says the pilot is on the other device")
	elif role == "LB":
		await _connect_then_play(pilot)
		await _wait(1.0)
		show_title()
		await _wait(0.5)
		await _connect_with_code("00000000")
		ok.call(state == "title" and overlay.has_meta("error") and (overlay.get_meta("error") as Label).visible, "a wrong code is refused")
		ok.call(Net.pilot == pilot, "a wrong code leaves this device's pilot alone")
		await _connect_with_code(Game.arg_value("--code"))
		await _wait(1.0)
		ok.call(state == "docked" and Net.online, "the code signs in and the game starts")
		ok.call(Net.previous.size() > 0 and str(Net.previous[-1]["name"]) == pilot, "the old pilot's key is kept in the file")
	if role == "LC":
		await _connect_then_play("")
		await _wait(1.0)
	if role != "LA":
		ok.call(Net.pilot != pilot, "the pilot is %s" % Net.pilot)
		ok.call(int(Game.state["cash"]) == 77777 and str(Game.state["ship"]) == "cobra", "with the progress: %d cr, %s" % [int(Game.state["cash"]), str(Game.state["ship"])])
	print("MPLINK %s fails=%d" % [role, bad[0]])
	get_tree().quit(1 if bad[0] else 0)


## Do we keep the other pilots' names (0.2.59)? `-- --fresh --server=ws://127.0.0.1:8092 --pilot=Name --mptest=NB`, 2 s
## later `... --mptest=NA`. B docks, launches again and is shot down; A watches the name on B's ship, then goes to the
## title and back into the game, then loses the connection and gets it back.
## The phrases over a real relay (0.2.62): `--mptest=CA` and, 2 s later, `--mptest=CB --lang=en`: each says three and
## must hear the other's three.
func _mp_chat(pilot: String, role: String) -> void:
	await get_tree().process_frame
	await _connect_then_play(pilot)
	await _wait(1.0)
	launch()
	mouse_flight = false
	var heard: Array = []
	Net.said.connect(func(id: int, phrase: String): heard.append("%s=%s" % [Net.names.get(id, "?"), Chat.text(phrase)]))
	for i in 100:
		if Net.others() > 0:
			break
		await _wait(0.2)
	await _wait(4.0)
	for id in ["hello", "follow", "thanks"]:
		Net.say(id)
		await _wait(1.0)
	await _wait(4.0)
	print("MPCHAT %s online=%s heard=%s fails=%d" % [role, Net.online, str(heard), 0 if heard.size() == 3 else 1])
	get_tree().quit()


func _mp_names(pilot: String, role: String) -> void:
	await get_tree().process_frame
	await _connect_then_play(pilot)
	await _wait(1.0)
	launch()
	mouse_flight = false
	var bad := [0]
	var look := func(what: String) -> void:
		var seen: Array = []
		for k in 20:                 # B is not seen while docked (1 s)
			for r in world.remotes.values():
				if is_instance_valid(r):
					seen.append((r as RemoteShip).pilot)
			if not seen.is_empty():
				break
			await _wait(0.1)
		if seen.is_empty() or str(seen).contains("#"):
			bad[0] += 1
		print("MPNAMES %s %s: %s" % [role, what, str(seen)])
	if role == "NB":
		for i in 9:
			await _wait(4.0)
			world.load_system(world.sys_id, "docked", 0)      # docked, or back at the station after a death
			_on_docked(world.docked_at)
			await _wait(1.0)
			launch()
			mouse_flight = false
		get_tree().quit()
		return
	await _wait(2.0)
	for i in 4:
		await look.call("in flight %d" % i)
		await _wait(1.75)
	show_title()
	await _wait(1.0)
	_play()
	await _wait(1.0)
	launch()
	mouse_flight = false
	for i in 3:
		await _wait(1.75)
		await look.call("after the title %d" % i)
	Net.ws.close()
	await _wait(6.0)
	for i in 3:
		await _wait(1.75)
		await look.call("after a reconnect %d" % i)
	print("MPNAMES %s online=%s fails=%d" % [role, Net.online, bad[0]])
	get_tree().quit()


## How smoothly we see another pilot over a bad link (0.2.58): `node tools/lag_proxy.js 8093 ws://127.0.0.1:8092 125 40
## 0.03`, then `-- --fresh --server=ws://127.0.0.1:8093 --pilot=Name --mptest=FA` and `... --mptest=FB`. B flies loops
## and shoots; A stands 600 m away with two pirates and measures how B's ship moves on its screen; B watches the copies
## of the pirates.
func _mp_smooth(pilot: String, role: String) -> void:
	await get_tree().process_frame
	await _connect_then_play(pilot)
	await _wait(1.0)
	launch()
	mouse_flight = false
	await _wait(3.0)
	var p := world.player
	p.autopilot = ""
	p.auto_input = false
	p.set_physics_process(false)          # flown by hand below, without the ship's own physics
	var base := world.true_pos(world.stations[0]) + Vector3(0, 900, 14000)
	if role == "FA":
		p.global_position = world.to_global_from_true(base + Vector3(0, 0, 900))
		p.velocity = Vector3.ZERO
		world.spawn_pirates(false, base + Vector3(0, 400, -1500))
	var last := {}
	var still := 0
	var leap := 0
	var worst := 0.0
	var n := 0
	var lag := 0.0
	var shots := 0
	var t := 0.0
	while t < 28.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		p.hull = p.max_hull
		p.shield = p.max_shield
		if role == "FB":
			var at := func(x: float) -> Vector3: return base + Vector3(sin(x * 0.55) * 420.0, sin(x * 0.9) * 160.0, cos(x * 0.4) * 380.0)
			var a: Vector3 = at.call(t)
			p.velocity = ((at.call(t + 0.01) as Vector3) - a) / 0.01
			p.global_position = world.to_global_from_true(a)
			p.global_basis = Basis.looking_at(p.velocity.normalized(), Vector3.UP)
			if fmod(t, 3.0) < 1.0:
				p.heat = 0.0
				p.energy = p.max_energy
				p._fire_cd -= dt
				if p.fire_lasers(p.forward()):
					shots += 1
		var seen: Array = world.remotes.values() if role == "FA" else world.npcs.values()
		for s in seen:
			if not is_instance_valid(s):
				continue
			var tr: NetTrack = s.track
			var id: int = s.get_instance_id()
			if t > 6.0 and last.has(id):
				var v: Vector3 = (tr.pos - (last[id][0] as Vector3)) / dt
				var want := tr.vel.length()
				n += 1
				lag += tr.lag_ms
				still += int(want > 30.0 and v.length() < want * 0.25)
				leap += int(want > 30.0 and v.length() > want * 2.0)
				worst = maxf(worst, (v - (last[id][1] as Vector3)).length())
				last[id] = [tr.pos, v]
			else:
				last[id] = [tr.pos, tr.vel]
	print("MPSMOOTH %s online=%s frames=%d still=%d leaps=%d worst speed jump=%.1f m/s lag=+%d ms shots=%d" % [role, Net.online, n,
		still, leap, worst, int(lag / maxi(n, 1)), shots])
	get_tree().quit()


## Shared pirates with two clients: `--mptest=PA` (starts first) and `--mptest=PB` 4 s later, same pilot spot.
## A calls a pirate gang on itself; B flies 600 m away, sees copies of A's pirates and shoots them down. Both are kept
## alive. Checks: B sees the copies, B rolls no gang of its own, A gets B's hits, the kills reach B (bounty), pirates
## that switch to B hurt B.
func _mp_pirates(pilot: String, role: String) -> void:
	await get_tree().process_frame
	await _connect_then_play(pilot)
	await _wait(1.0)
	launch()
	mouse_flight = false
	await _wait(3.0 if role == "PA" else 1.0)
	var p := world.player
	var st := world.stations[0]
	p.autopilot = ""
	var base := world.true_pos(st) + Vector3(0, 900, 14000)
	var me := base + (Vector3.ZERO if role == "PA" else Vector3(600, 0, 0))
	var b0 := int(Game.state.get("pending_bounty", 0))
	var k0 := int(Game.state.get("kills", 0))
	var max_seen := 0
	var b_rolled := false
	for i in 450:
		p.global_position = world.to_global_from_true(me)
		p.velocity = Vector3.ZERO
		p.throttle = 0.0
		p.hull = p.max_hull
		p.shield = p.max_shield
		if role == "PA" and i == 20:
			world.spawn_pirates(false, me + Vector3(0, 0, -2500))
		if role == "PA":
			for s in world.ships:
				if is_instance_valid(s) and (s as AiShip).hunt is RemoteShip:
					b_rolled = true      # here: a pirate turned on the other pilot
		if role == "PB":
			max_seen = maxi(max_seen, world.npcs.size())
			for s in world.ships:
				if is_instance_valid(s) and (s as AiShip).faction == "pirate" and not (s is NetPirate):
					b_rolled = true
			var best: Node3D = null
			for k in world.npcs:
				var np = world.npcs[k]
				if is_instance_valid(np) and (best == null or (np as Node3D).global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position)):
					best = np
			if best and i > 60 and i % 3 == 0:
				var aim := (Ship.lead_point(p.global_position, p.velocity, best, 1700.0) - p.global_position).normalized()
				p.global_basis = Basis.looking_at(aim, Vector3.UP)
				p.target = best
				p.heat = 0.0
				p.energy = p.max_energy
				p.fire_lasers(aim)
		if i == 150:
			Game.state["mp_probe"] = "rolls=%s shared_near=%d pirates_near=%d" % [str(world._rolls_pirates()),
				world.shared_pirates_near(world.SHARE_NEAR), world.pirates_near(world.SHARE_NEAR)]
		if i == 200:
			_save(ProjectSettings.globalize_path("res://renders/game/") + "mp_pirates_%s.png" % role)
		await _wait(0.1)
	var own := 0
	for s in world.ships:
		if is_instance_valid(s) and (s as AiShip).faction == "pirate" and not (s is NetPirate):
			own += 1
	print("MPPIRATES %s id=%d online=%s own_pirates=%d copies_seen=%d b_rolled=%s kills=+%d bounty=+%d stats=%s %s" % [role,
		Net.my_id, Net.online, own, max_seen, str(b_rolled), int(Game.state.get("kills", 0)) - k0,
		int(Game.state.get("pending_bounty", 0)) - b0, str(world.net_stats), str(Game.state.get("mp_probe", ""))])
	await _wait(2.0)
	get_tree().quit()


# ------------------------------------------------------------------ title
func show_title() -> void:
	state = "title"
	get_tree().paused = false
	_clear_overlay()
	if world:
		world.queue_free()
		world = null
	for n in [hud, touch, station_ui, gmap]:
		if n and is_instance_valid(n):
			n.queue_free()
	hud = null
	touch = null
	station_ui = null
	gmap = null
	Sfx.music("music_menu")
	Sfx.set_engine(0, false, false)
	title_scr = Screens.title(_play, _new_game, func(): _settings(true), func(): get_tree().quit())
	ui.add_child(title_scr)


func _play() -> void:
	if Net.disabled() or Net.online or bool(Game.settings.get("offline", false)):
		_enter_game()
	elif Net.has_account():
		_connect_then_play("")
	else:
		_set_overlay(Screens.pilot_name(func(n: String): _connect_then_play(n), func():
			Game.settings["offline"] = true
			Game.save_settings()
			_enter_game(), _clear_overlay, "", _login_by_code))


## 0.2.60: the pilot from another device. From the pause menu it goes to the title first: the world must not run while
## the pilot and the whole state change under it.
func _login_by_code() -> void:
	if state != "title":
		Game.save_game()
		show_title()
	_set_overlay(Screens.enter_code(_connect_with_code, _clear_overlay))


func _connect_with_code(code: String) -> void:
	var box := Screens.connecting()
	_set_overlay(box)
	var err := await _sign_in(func(): Net.start_with_code(code), box, 12.0)
	if not is_instance_valid(box) or state != "title":
		Net.cancel_link()
		return
	if err != "" or not Net.online:
		Net.cancel_link()
		var ru := Game.lang() == "ru"
		var msg := {"link_bad": "Код не подошёл: он действует 30 минут и только один раз" if ru else "This code does not work: it is valid for 30 minutes and only once",
			"link_limit": "Слишком много попыток — подождите 10 минут" if ru else "Too many tries - wait 10 minutes"}
		_set_overlay(Screens.enter_code(_connect_with_code, _clear_overlay, str(msg.get(err,
			"Нет связи с сервером — попробуйте ещё раз" if ru else "No connection to the server - try again"))))
		return
	Game.settings["offline"] = false
	Game.save_settings()
	_enter_game()
	Game.notify(("С возвращением, %s! Прогресс загружен" if Game.lang() == "ru" else "Welcome back, %s! Your progress is loaded") % Net.pilot, "good")


## The code for another device. On the title we may not be connected yet; in the game a lost connection comes back by itself.
func _show_link_code(on_back: Callable) -> void:
	var ru := Game.lang() == "ru"
	var dlg := Screens.link_code(on_back)
	_set_overlay(dlg)
	if bool(Game.settings.get("offline", false)):
		(dlg.get_meta("fail") as Callable).call("Включите «Онлайн» в настройках: код выдаёт сервер" if ru else "Switch Online on in Settings: the server gives the code")
		return
	if not Net.online and state == "title":
		await _sign_in(func(): Net.start(), dlg, 8.0)
		if not is_instance_valid(dlg):
			return
	if Net.online:
		Net.request_link_code()
	else:
		(dlg.get_meta("fail") as Callable).call("Нет связи с сервером — попробуйте позже" if ru else "No connection to the server - try later")


## Run `begin` and wait for the server's answer while `box` is on the screen. Returns the error code, "" if there is none.
func _sign_in(begin: Callable, box: Control, timeout: float) -> String:
	var res := {"done": false, "err": ""}
	var ok_cb := func(_first: bool): res["done"] = true
	var err_cb := func(code: String):
		res["done"] = true
		res["err"] = code
	Net.welcomed.connect(ok_cb)
	Net.name_error.connect(err_cb)
	begin.call()
	var t := 0.0
	while not bool(res["done"]) and t < timeout and is_instance_valid(box):
		await get_tree().process_frame
		t += get_process_delta_time()
	Net.welcomed.disconnect(ok_cb)
	Net.name_error.disconnect(err_cb)
	return str(res["err"])


## Connect to the shared galaxy before the world loads (the server keeps the pilot's progress).
func _connect_then_play(pilot: String) -> void:
	var box := Screens.connecting()
	_set_overlay(box)
	var err := await _sign_in(func(): Net.start(pilot), box, 6.0)
	if not is_instance_valid(box) or state != "title":
		return
	if err != "":
		var msg := {"name_taken": "Это имя уже занято. Если это ваш пилот — нажмите «У меня уже есть пилот»" if Game.lang() == "ru" else
				"This name is taken. If it is your pilot, press \"I already have a pilot\"",
			"name_short": "Имя слишком короткое" if Game.lang() == "ru" else "The name is too short"}
		_set_overlay(Screens.pilot_name(func(n: String): _connect_then_play(n), func(): _enter_game(), _clear_overlay,
			str(msg.get(err, err)), _login_by_code))
		return
	if not Net.online:
		Game.notify("Сервер недоступен — играем офлайн, переподключимся сами" if Game.lang() == "ru" else
			"Server unreachable - playing offline, will reconnect", "warn")
	_enter_game()


func _enter_game() -> void:
	_clear_overlay()
	if title_scr:
		title_scr.queue_free()
		title_scr = null
	_start_world()
	if Net.update_available() and not _update_offered:
		_update_offered = true
		_set_overlay(Screens.update(Net.latest, func():
			Net.open_update()
			_clear_overlay(), _clear_overlay))


var _update_offered := false


func _new_game() -> void:
	Game.wipe_save()
	Net.upload_local = true
	if Net.online:
		Net.save_progress()
		Net.upload_local = false
	_play()


func _start_world() -> void:
	world = World.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	world.docked.connect(_on_docked)
	world.player_died.connect(_on_player_died)
	world.system_loaded.connect(func(_id: int): _bind_player())
	hud = Hud.new()
	add_child(hud)
	hud.bind(world)
	touch = TouchControls.new()
	hud.add_child(touch)
	touch.map_pressed.connect(func(): open_map(true))
	touch.pause_pressed.connect(open_pause)
	hud.chat = ChatPanel.new()
	hud.add_child(hud.chat)      # after the touch controls: it gets the fingers first
	touch.chat_pressed.connect(hud.chat.toggle)
	station_ui = StationUi.new()
	ui.add_child(station_ui)
	station_ui.visible = false
	station_ui.launch.connect(launch)
	station_ui.open_map.connect(func(): open_map(false))
	station_ui.dialog_open.connect(_set_overlay)
	station_ui.dialog_close.connect(func():
		if overlay != null and overlay == station_ui.marta_dlg:
			_clear_overlay())
	gmap = GalaxyMap.new()
	ui.add_child(gmap)
	gmap.visible = false
	gmap.process_mode = Node.PROCESS_MODE_ALWAYS
	gmap.closed.connect(close_map)
	var sid := int(Game.arg_value("--system", str(Game.state.get("system", 0))))
	world.load_system(sid, "docked", int(Game.state.get("station", 0)))
	_on_docked(world.docked_at)


func _bind_player() -> void:
	if touch and world and world.player:
		touch.player = world.player


# ------------------------------------------------------------------ docked / flight
func _on_docked(st: Station) -> void:
	state = "docked"
	mouse_flight = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.visible = false
	touch.visible = false
	station_ui.open(st)
	_check_tutorial_sell()


func launch() -> void:
	if world.docked_at == null:
		return
	if overlay != null and is_instance_valid(overlay) and overlay == station_ui.marta_dlg:
		_clear_overlay()
	state = "flight"
	station_ui.visible = false
	hud.visible = true
	touch.visible = Game.use_touch()
	touch.player = world.player
	mouse_flight = Game.mouse_steering()
	world.undock()
	Game.save_game()
	hud.show_tutorial_step()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("back"):
		get_viewport().set_input_as_handled()
		if Game.back_pressed():
			_on_back()
		return
	# Esc / gamepad B closes a dialog that knows how (settings, pause)
	if overlay and is_instance_valid(overlay) and overlay.has_meta("on_cancel") and (e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		(overlay.get_meta("on_cancel") as Callable).call()
		return
	if state == "flight":
		if e.is_action_pressed("map"):
			open_map(true)
		elif e.is_action_pressed("pause"):
			open_pause()
		elif e.is_action_pressed("chat"):
			get_viewport().set_input_as_handled()
			hud.chat.toggle()
	elif state == "map" and (e.is_action_pressed("map") or e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel")):
		close_map()
	elif state == "pause" and e.is_action_pressed("pause"):
		_resume()
	elif state == "docked" and (overlay == null or not is_instance_valid(overlay)):
		# gamepad in the station: Back / Select - galaxy map, Y - launch
		if e.is_action_pressed("map"):
			get_viewport().set_input_as_handled()
			open_map(false)
		elif e is InputEventJoypadButton and (e as InputEventJoypadButton).pressed and (e as InputEventJoypadButton).button_index == JOY_BUTTON_Y:
			get_viewport().set_input_as_handled()
			launch()
	if e is InputEventScreenTouch and not Game.use_touch() and state == "flight" and not Game.is_tv:
		# first touch on a desktop/web build switches the phone controls on
		Game.settings["touch"] = "on"
		touch.visible = true
		mouse_flight = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and Game.back_pressed():
		_on_back()


## Android Back (TV remote, phone): one step back - dialog, pause, map, flight -> pause, station -> title, title -> quit.
func _on_back() -> void:
	if overlay and is_instance_valid(overlay):
		if overlay.has_meta("on_cancel"):
			(overlay.get_meta("on_cancel") as Callable).call()
		return
	match state:
		"title":
			get_tree().quit()
		"flight":
			if ChatPanel.is_open:
				hud.chat.close()
			else:
				open_pause()
		"pause":
			_resume()
		"map":
			close_map()
		"docked":
			Game.save_game()
			show_title()


## Gamepad / TV remote: a menu screen always has a focused button, so the D-pad and A (OK) work at once.
func _process(_dt: float) -> void:
	if not Game.pad_mode or state in ["flight", "map", "captured"] and not (overlay and is_instance_valid(overlay)):
		return
	var f := get_viewport().gui_get_focus_owner()
	var dialog := overlay != null and is_instance_valid(overlay)
	# a dialog over the title or the station takes the focus from the buttons under it
	if f != null and f.is_visible_in_tree() and (not dialog or overlay.is_ancestor_of(f)):
		return
	var scr: Control = null
	if overlay and is_instance_valid(overlay):
		scr = overlay
	elif state == "docked" and station_ui and station_ui.visible:
		station_ui.focus_default()
		return
	elif state == "title" and title_scr and is_instance_valid(title_scr):
		scr = title_scr
	if scr:
		UiKit.focus_first(scr)


func open_map(in_flight: bool) -> void:
	var prev := state
	state = "map"
	gmap.set_meta("prev", prev)
	if in_flight:
		get_tree().paused = true
	get_viewport().gui_release_focus()   # the map takes the D-pad itself (GalaxyMap._input)
	gmap.open(in_flight and world.docked_at == null)


func close_map() -> void:
	gmap.visible = false
	get_tree().paused = false
	state = str(gmap.get_meta("prev", "flight"))
	if world.docked_at != null:
		state = "docked"
		station_ui.show_tab(station_ui.tab)


func open_pause() -> void:
	if state != "flight":
		return
	state = "pause"
	get_tree().paused = true
	mouse_flight = false
	_set_overlay(Screens.pause(_resume, func(): _settings(false), func():
		Game.save_game()
		show_title(), func():
		Game.state["tutorial_done"] = true
		hud.tut_panel.visible = false
		_resume(), _tv_actions(), _open_phrases if Net.others() > 0 else Callable()))


## The phrases from the pause menu: the way for the gamepad and the TV remote.
func _open_phrases() -> void:
	_set_overlay(Screens.phrases(func(id: String):
		_resume()
		Net.say(id), open_pause_again))


## The TV remote has only arrows, OK and Back: the pause menu carries the flight commands of the other buttons.
func _tv_actions() -> Array:
	if not Game.is_tv or world == null or world.player == null:
		return []
	var p := world.player
	var ru := Game.lang() == "ru"
	var act := func(cb: Callable) -> Callable:
		return func():
			_resume()
			cb.call()
	return [
		["Стыковка" if ru else "Dock", act.call(p.request_dock)],
		["Маршевый двигатель" if ru else "Cruise drive", act.call(p.toggle_cruise)],
		["Гиперпрыжок" if ru else "Hyperjump", act.call(func(): world.start_jump(int(Game.state.get("jump_target", -1))))],
		["Карта галактики" if ru else "Galaxy map", act.call(func(): open_map(true))],
		["Следующая цель" if ru else "Next target", act.call(p.cycle_target)],
		["Вид: кабина / сзади" if ru else "View: cockpit / outside", act.call(p.toggle_view)],
		["Энергия в щиты" if ru else "Power to shields", act.call(func(): p.add_pip(0))],
		["Энергия в двигатели" if ru else "Power to engines", act.call(func(): p.add_pip(1))],
		["Энергия в оружие" if ru else "Power to weapons", act.call(func(): p.add_pip(2))],
		["Энергия поровну" if ru else "Power even", act.call(p.reset_pips)],
		["Ракета" if ru else "Missile", act.call(p.launch_missile)],
		["Газ: стоп" if ru else "Throttle: stop", act.call(func(): p.throttle_target = 0.0)],
		["Газ: половина" if ru else "Throttle: half", act.call(func(): p.throttle_target = 0.5)],
		["Газ: полный" if ru else "Throttle: full", act.call(func(): p.throttle_target = 1.0)],
	]


func _resume() -> void:
	_clear_overlay()
	get_tree().paused = false
	state = "flight"
	mouse_flight = Game.mouse_steering()


func _settings(from_title: bool) -> void:
	_set_overlay(Screens.settings(func():
		_clear_overlay()
		if from_title:
			return
		if state == "pause":
			open_pause_again(), func(): _show_link_code(func(): _settings(from_title)), _login_by_code))


func open_pause_again() -> void:
	state = "flight"
	open_pause()


func _set_overlay(c: Control) -> void:
	_clear_overlay()
	overlay = c
	ui.add_child(c)
	_block_under(true)


func _clear_overlay() -> void:
	if overlay and is_instance_valid(overlay):
		overlay.queue_free()
	overlay = null
	_block_under(false)


## While a dialog is open the D-pad must not wander onto the title / station buttons under it.
func _block_under(on: bool) -> void:
	for n in [title_scr, station_ui]:
		if n and is_instance_valid(n):
			(n as Control).focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if on else Control.FOCUS_BEHAVIOR_INHERITED


# ------------------------------------------------------------------ tutorial: the docked steps
## Trade steps of the tutorial (sell the machinery in Kordit, buy ore, refuel, sell it at home) advance on market and
## service actions; the flight steps live in World._tick_tutorial / jump arrival.
func _check_tutorial_sell() -> void:
	if bool(Game.state.get("tutorial_done", false)) or world == null or world.docked_at == null:
		return
	var step := str(Game.state.get("tutorial", ""))
	var cargo: Dictionary = Game.state["cargo"]
	match step:
		"sell":
			if world.sys_id == 1 and not cargo.has("machinery"):
				Game.state["tut_buys"] = int(Game.state.get("buys", 0))
				_tut_next("buy")
		"buy":
			# a purchase made during this step (the hold may already carry loot or earlier goods)
			if world.sys_id == 1 and int(Game.state.get("buys", 0)) > int(Game.state.get("tut_buys", 0)):
				Game.state["tut_good"] = str(Game.state.get("last_bought", ""))
				_tut_next("fuel")
				_check_tutorial_sell()
		"fuel":
			if float(Game.state["fuel_ly"]) >= Game.stat("jump") - 0.05:
				_tut_next("return")
		"sell_home":
			if world.sys_id == 0 and int(cargo.get(str(Game.state.get("tut_good", "")), 0)) == 0:
				finish_tutorial()


func _tut_next(step: String) -> void:
	Game.state["tutorial"] = step
	Game.notify(Game.tutorial_line(step), "tutorial")
	Sfx.play("lock_on", -8.0)


## The instructor's goodbye: training bonus and what to do next.
func finish_tutorial() -> void:
	if bool(Game.state.get("tutorial_done", false)):
		return
	Game.state["tutorial_done"] = true
	Game.state["tutorial"] = "done"
	var rw: Dictionary = Game.tutorial_data.get("reward", {})
	Game.add_cash(int(rw.get("cash", 1000)))
	Game.notify(str(rw.get("note_ru" if Game.lang() == "ru" else "note_en", "")), "tutorial_bye")
	Sfx.play("ui_buy")
	Game.save_game()


# ------------------------------------------------------------------ defeat = captured
func _on_player_died() -> void:
	state = "captured"
	mouse_flight = false
	Sfx.play("alarm")
	await get_tree().create_timer(2.5).timeout
	if world.death_cause == "crash":
		_crashed()
		return
	var ransom := Game.ransom_now()   # 30% of the cash on board (0.2.24: the bank keeps savings safe)
	var from_cash := mini(ransom, int(Game.state["cash"]))
	Game.state["cash"] = int(Game.state["cash"]) - from_cash
	Game.state["bank"] = int(Game.state["bank"]) - (ransom - from_cash)
	var lost: Dictionary = Game.state.get("cargo", {}).duplicate()
	# the pirates (or the police) take the ship; the upgrades are the pilot's for good, like on a ship bought in the
	# shipyard, so the next ship gets them all (0.2.28: they used to be lost and the ship kept)
	var ship_lost := str(Game.state.get("ship", "sparrow"))
	Game.state["ship"] = "sparrow"
	Game.state["cargo"] = {}
	Game.state["paid"] = {}
	Game.state["missiles"] = 0
	Game.state["hull"] = Game.stat("hull")
	Game.state["fuel_ly"] = Game.stat("jump")
	Game.state["pending_bounty"] = 0
	Game.state["deaths"] = int(Game.state.get("deaths", 0)) + 1
	Game.save_game()
	hud.visible = false
	touch.visible = false
	_set_overlay(Screens.captured(ransom, lost, world.death_cause == "police", ship_lost, func():
		_clear_overlay()
		world.load_system(world.sys_id, "docked", 0)
		_on_docked(world.docked_at)))


## An accident (asteroid, station, planet): rescuers tow the wreck home, the ship is rebuilt with its upgrades,
## no money is taken - only the cargo in the hold is gone.
func _crashed() -> void:
	var lost := Game.cargo_used()
	Game.state["cargo"] = {}
	Game.state["paid"] = {}
	Game.state["hull"] = Game.stat("hull")
	Game.state["deaths"] = int(Game.state.get("deaths", 0)) + 1
	Game.save_game()
	hud.visible = false
	touch.visible = false
	_set_overlay(Screens.crashed(lost, func():
		_clear_overlay()
		world.load_system(world.sys_id, "docked", 0)
		_on_docked(world.docked_at)))


# ------------------------------------------------------------------ render check (--shots)
func _shots() -> void:
	await get_tree().process_frame
	var out := ProjectSettings.globalize_path("res://renders/game/")
	DirAccess.make_dir_recursive_absolute(out)
	station_ui.visible = true
	await _wait(1.0)
	_save(out + "s%d_docked.png" % world.sys_id)
	launch()
	mouse_flight = false
	await _wait(0.5)
	var p := world.player
	var st := world.stations[0]
	p.autopilot = ""
	p.global_position = st.approach_point(2600.0) + Vector3(500, 300, 0)
	p.global_basis = Basis.looking_at((st.global_position - p.global_position).normalized(), Vector3.UP)
	p.velocity = Vector3.ZERO
	p.throttle_target = 0.0
	world.recenter(true)
	await _wait(1.5)
	_save(out + "s%d_station.png" % world.sys_id)
	var pl := world.planets[0]
	p.global_basis = Basis.looking_at((pl.true_pos - world.true_pos(p)).normalized(), Vector3.UP)
	await _wait(1.0)
	_save(out + "s%d_planet.png" % world.sys_id)
	p.global_position = world.to_global_from_true(world.markers["jump_in"])
	p.global_basis = Basis.looking_at((st.global_position - p.global_position).normalized(), Vector3.UP)
	world.recenter(true)
	await _wait(1.5)
	_save(out + "s%d_jump.png" % world.sys_id)
	if not world.fields.is_empty():
		var f := world.fields[0]
		p.global_position = f.global_position - (st.global_position - f.global_position).normalized() * 1500.0
		p.global_basis = Basis.looking_at((st.global_position - p.global_position).normalized(), Vector3.UP)
		world.recenter(true)
		for f2 in world.fields:
			f2.update_near(p.global_position)
		await _wait(1.5)
		_save(out + "s%d_belt.png" % world.sys_id)
	get_tree().quit()


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _save(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("SHOT ", path, " fps=", Engine.get_frames_per_second())
