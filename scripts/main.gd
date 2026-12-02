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
	if Game.has_arg("--autotest"):
		_start_world()
		var at: Node = load("res://scripts/autotest.gd").new()
		add_child(at)
		return
	show_title()
	if Game.arg_value("--pilot") != "":
		_mp_test(Game.arg_value("--pilot"), Game.arg_value("--mptest", "A"))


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
			_enter_game(), _clear_overlay))


## Connect to the shared galaxy before the world loads (the server keeps the pilot's progress).
func _connect_then_play(pilot: String) -> void:
	var box := Screens.connecting()
	_set_overlay(box)
	var res := {"done": false, "err": ""}
	var ok_cb := func(_first: bool): res["done"] = true
	var err_cb := func(code: String):
		res["done"] = true
		res["err"] = code
	Net.welcomed.connect(ok_cb)
	Net.name_error.connect(err_cb)
	Net.start(pilot)
	var t := 0.0
	while not bool(res["done"]) and t < 6.0 and is_instance_valid(box):
		await get_tree().process_frame
		t += get_process_delta_time()
	Net.welcomed.disconnect(ok_cb)
	Net.name_error.disconnect(err_cb)
	if not is_instance_valid(box) or state != "title":
		return
	if str(res["err"]) != "":
		var msg := {"name_taken": "Это имя уже занято другим пилотом" if Game.lang() == "ru" else "This name is taken by another pilot",
			"name_short": "Имя слишком короткое" if Game.lang() == "ru" else "The name is too short"}
		_set_overlay(Screens.pilot_name(func(n: String): _connect_then_play(n), func(): _enter_game(), _clear_overlay,
			str(msg.get(str(res["err"]), res["err"]))))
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
	station_ui = StationUi.new()
	ui.add_child(station_ui)
	station_ui.visible = false
	station_ui.launch.connect(launch)
	station_ui.open_map.connect(func(): open_map(false))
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
	state = "flight"
	station_ui.visible = false
	hud.visible = true
	touch.visible = Game.use_touch()
	touch.player = world.player
	mouse_flight = not Game.use_touch()
	world.undock()
	Game.save_game()
	hud.show_tutorial_step()


func _unhandled_input(e: InputEvent) -> void:
	# Esc / Android back closes a dialog that knows how (settings)
	if overlay and is_instance_valid(overlay) and overlay.has_meta("on_cancel") and (e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		(overlay.get_meta("on_cancel") as Callable).call()
		return
	if state == "flight":
		if e.is_action_pressed("map"):
			open_map(true)
		elif e.is_action_pressed("pause"):
			open_pause()
	elif state == "map" and (e.is_action_pressed("map") or e.is_action_pressed("pause")):
		close_map()
	elif state == "pause" and e.is_action_pressed("pause"):
		_resume()
	if e is InputEventScreenTouch and not Game.use_touch() and state == "flight":
		# first touch on a desktop/web build switches the phone controls on
		Game.settings["touch"] = "on"
		touch.visible = true
		mouse_flight = false


func open_map(in_flight: bool) -> void:
	var prev := state
	state = "map"
	gmap.set_meta("prev", prev)
	if in_flight:
		get_tree().paused = true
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
		_resume()))


func _resume() -> void:
	_clear_overlay()
	get_tree().paused = false
	state = "flight"
	mouse_flight = not Game.use_touch()


func _settings(from_title: bool) -> void:
	_set_overlay(Screens.settings(func():
		_clear_overlay()
		if from_title:
			return
		if state == "pause":
			open_pause_again()))


func open_pause_again() -> void:
	state = "flight"
	open_pause()


func _set_overlay(c: Control) -> void:
	_clear_overlay()
	overlay = c
	ui.add_child(c)


func _clear_overlay() -> void:
	if overlay and is_instance_valid(overlay):
		overlay.queue_free()
	overlay = null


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
	var d: Dictionary = Game.economy.get("defeat", {})
	var total := int(Game.state["cash"]) + int(Game.state["bank"])
	var ransom := 0
	if total > 0:
		ransom = mini(total, maxi(int(total * float(d.get("ransom_share", 0.3))), int(d.get("ransom_min", 500))))
	var from_cash := mini(ransom, int(Game.state["cash"]))
	Game.state["cash"] = int(Game.state["cash"]) - from_cash
	Game.state["bank"] = int(Game.state["bank"]) - (ransom - from_cash)
	var lost := Game.cargo_used()
	Game.state["cargo"] = {}
	Game.state["paid"] = {}
	Game.state["upgrades"] = {}
	Game.state["missiles"] = 0
	Game.state["hull"] = Game.stat("hull")
	Game.state["fuel_ly"] = Game.stat("jump")
	Game.state["pending_bounty"] = 0
	Game.state["deaths"] = int(Game.state.get("deaths", 0)) + 1
	Game.save_game()
	hud.visible = false
	touch.visible = false
	_set_overlay(Screens.captured(ransom, lost, world.death_cause == "police", func():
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
