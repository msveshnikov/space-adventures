class_name World
extends Node3D
## Space: builds a star system from assets/levels/system_<id>.json at runtime and runs it.
## Floating origin: everything lives under `universe`; when the player drifts > RECENTER m from the
## global origin, the universe is shifted back. Planets and the star sit in `far` and are placed
## camera-relative each frame (scaled down past FAR_LIMIT) so depth precision stays fine.

signal docked(station: Station)
signal undocked
signal player_died
signal system_loaded(id: int)
signal jump_state(state: String, t: float)   # "charging"/"tunnel"/"cancel"

const RECENTER := 3000.0
const FAR_LIMIT := 70000.0
const MASS_STATION := 9000.0     # the cruise drive drops inside this (that is how you arrive at a station)
const MASS_STATION_JUMP := 5000.0   # the hyperdrive only needs you clear of the station's traffic
const ENEMY_LOCK := 4000.0

static var inst: World

var sys: Dictionary = {}
var sys_id := 0
var universe: Node3D
var far: Node3D
var fx: SpaceFx
var proj: Projectiles
var player: PlayerShip
var stations: Array[Station] = []
var planets: Array[Planet] = []
var fields: Array[AsteroidField] = []
var ships: Array = []           # AiShip
var aim_rock: Dictionary = {}   # asteroid under the reticle (HUD ore readout)
var loot: Array = []            # Loot
var markers: Dictionary = {}    # id -> true Vector3
var env: Environment
var sun: DirectionalLight3D
var star_sprite: Node3D
var docked_at: Station = null
var death_cause := "pirates"    # "police" = arrested (shot down by the law or by a bounty hunter while wanted), "crash" = accident
var nav_target: Node3D = null
var jump_charge := -1.0
var jump_target := -1
var _field_t := 0.0
var _pirate_t := 0.0
var _pirate_cd := 0.0
var _police_due := -1.0
var _trader_respawn: Array = []
var _combat := 0.0
var _hyper: Node3D
var tutorial_drone: Ship = null
var in_tunnel := false
var remotes: Dictionary = {}    # net id -> RemoteShip
var _names: Dictionary = {}      # net id -> pilot name
var _law_t := 0.0
var _squad_due := -1.0     # seconds until a police squad arrives for a wanted player
var _squad_cd := 0.0
var _squads := 0            # squads sent in this system
var _lawful_hits := 0.0   # hits on lawful ships; 3 make a crime, one is forgiven every 20 s (0.2.55)
var _ff_note := 0.0       # seconds until the next "careful, that is a patrol" warning
var derelicts: Array = []   # wrecked freighters in deep systems: {key, pos (true), cargo, n, guarded, active}
var _hunt_t := 0.0          # time in flight in the system of an active hunt job (the ace shows up after a while)
var _hunt_spawned := false
var odd: Oddities            # strange things two or more jumps from Helios
var egg: Easter              # 0.2.53: Claude at Aurora, MaxSoft couriers
var npcs: Dictionary = {}    # shared pirates of other pilots: "owner:n" -> NetPirate
var _npc_seq := 0
var net_stats := {"npc_hit_in": 0, "phit_in": 0, "npc_died_in": 0}   # shared pirates: counters for the two-client test
var pbase: PirateBase = null   # the pirate fortress of this system (0.2.34), if it stands
var scan_ship: AiShip = null   # a police patrol scanning our hold (0.2.34)
var scan_frac := 0.0
var scan_force := false        # the autotest: customs at docking always look
var _scan_cd := 30.0
const SCAN_TIME := 6.0
const SCAN_NEAR := 1800.0
const SCAN_FLED := 4500.0
var surface: PlanetSurface = null   # 0.2.36: the land round a spaceport while the ship is down there
var _uni_saved := Vector3.ZERO       # where the space part of the system was put aside from
var entry_t := -1.0                  # atmospheric entry in progress (s), -1 = none
var _entry_port: Spaceport = null
## 0.2.47: the land below a planet with a spaceport is made a slice per frame while the ship closes in (PREP_RANGE
## planet radii), and on the way down its shaders are compiled behind the plasma one material per frame on tiny
## quads before the camera (_warm), so the landing no longer freezes the game (in a browser for many seconds).
var _prep: PlanetSurface = null
var _prep_port: Spaceport = null
var _prep_done := false
const PREP_RANGE := 2.2
var _warm: Array = []                # materials still to draw once: [material, multimesh mesh or null, lamp-lit]
var _warm_nodes: Array[Node] = []    # the quads (and the lamp) drawn this frame
var _warm_t := 0
var _warm_on := false
var _warm_frame := -1
const WARM_LAYER := 1 << 18          # render layers of the warm-up quads (a lamp lights only the second)
const WARM_LAYER_LIT := 1 << 19
var _plasma: ColorRect
var _exit_fade: ColorRect             # 0.2.41: the climb out of the atmosphere dims into space, then clears in orbit
var _plasma_k := 0.0
const UNI_ASIDE := Vector3(0, 3.0e7, 0)
const ENTRY_TIME := 1.3
var _arrival_due := -1.0     # online, the arrival ambush waits a moment to see the other pilots' pirates first

const SHARE_NEAR := 20000.0  # other pilots' pirates this close count as ours (no new gang of our own)
const FRIEND_NEAR := 15000.0 # pilots this close fly as one group: only one of them rolls random pirates
const PIRATE_CAP := 8        # at most this many pirates within SHARE_NEAR, whoever's they are


func _init() -> void:
	inst = self


func _ready() -> void:
	universe = Node3D.new()
	universe.name = "Universe"
	add_child(universe)
	far = Node3D.new()
	far.name = "Far"
	add_child(far)
	odd = Oddities.new(self)
	odd.quiet = Game.has_arg("--autotest") or Game.has_arg("--trailer") or Game.has_arg("--shots")
	add_child(odd)
	egg = Easter.new(self)
	add_child(egg)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.16, 0.17, 0.25)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = false
	add_child(sun)
	var cl := CanvasLayer.new()
	cl.layer = -1
	add_child(cl)
	_plasma = ColorRect.new()
	_plasma.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_plasma.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = load("res://shaders/entry_plasma.gdshader")
	_plasma.material = pm
	_plasma.visible = false
	cl.add_child(_plasma)
	_exit_fade = ColorRect.new()
	_exit_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_exit_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exit_fade.color = Color(0.01, 0.015, 0.04, 0.0)
	_exit_fade.visible = false
	cl.add_child(_exit_fade)
	Net.player_state.connect(_on_net_state)
	Net.player_left.connect(_on_net_left)
	Net.player_fire.connect(_on_net_fire)
	Net.got_hit.connect(_on_net_hit)
	Net.roster.connect(func(players: Array):
		_on_net_left(-1)
		for p in players:
			_names[int(p["id"])] = str(p.get("name", "")))
	Net.player_joined.connect(func(p: Dictionary): _names[int(p["id"])] = str(p.get("name", "")))
	Net.npc_state.connect(_on_npc_state)
	Net.npc_fire.connect(_on_npc_fire)
	Net.npc_hit.connect(_on_npc_hit)
	Net.npc_died.connect(_on_npc_died)
	Net.pirate_hit.connect(_on_pirate_hit)
	Net.base_hit.connect(func(_from: int, i: int, dmg: float):
		if pbase:
			pbase.net_hit(i, dmg))


func _exit_tree() -> void:
	PlanetSurface._res.clear()   # the session cache of the land's shaders and textures goes with the world


# ------------------------------------------------------------------ build / clear
func clear_system() -> void:
	_drop_surface()
	_drop_prep()
	entry_t = -1.0
	_set_plasma(0.0)
	for c in universe.get_children():
		c.queue_free()
	for c in far.get_children():
		c.queue_free()
	stations.clear()
	planets.clear()
	fields.clear()
	ships.clear()
	loot.clear()
	markers.clear()
	derelicts.clear()
	if odd:
		odd.clear()
	if egg:
		egg.clear()
	docked_at = null
	nav_target = null
	tutorial_drone = null
	remotes.clear()
	npcs.clear()
	pbase = null
	scan_ship = null
	scan_frac = 0.0
	_arrival_due = -1.0
	universe.position = Vector3.ZERO


func load_system(id: int, arrive: String = "docked", station_idx: int = 0) -> void:
	clear_system()
	sys_id = id
	sys = Game.system_data(id)
	Game.state["system"] = id
	if not Game.state["visited"].has(id):
		Game.state["visited"].append(id)
	Game.remember_prices(id)
	var low := Game.low_quality()
	# 2x MSAA except on Android and Graphics = Low: on Mali (GLES3) Godot 4.7 leaks driver memory with MSAA
	# (godotengine/godot#124258, fixed in 4.8). Desktop and web are fine.
	var no_msaa := OS.get_name() == "Android" or str(Game.settings.get("quality", "auto")) == "low"
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if no_msaa else Viewport.MSAA_2X
	var L: Dictionary = sys["lighting"]
	var pm := PanoramaSkyMaterial.new()
	pm.panorama = load("res://assets/textures/" + str(L["sky"]))
	pm.energy_multiplier = float(L.get("sky_energy", 0.6)) * 1.25
	env.sky.sky_material = pm
	env.ambient_light_color = Color(str(L["ambient_color"])).lerp(Color(0.2, 0.22, 0.3), 0.5)
	sun.light_color = Color(str(L["light_color"]))
	sun.light_energy = float(L["light_energy"]) * 1.15
	fx = SpaceFx.new()
	fx.name = "Fx"
	universe.add_child(fx)
	proj = Projectiles.new()
	proj.name = "Projectiles"
	universe.add_child(proj)
	for p in sys["planets"]:
		var pl := Planet.new()
		far.add_child(pl)
		pl.setup(p, low)
		planets.append(pl)
	_make_star(L)
	for s in sys["stations"]:
		var st: Station = Spaceport.new() if str(s.get("kind", "")) == "spaceport" else Station.new()
		universe.add_child(st)
		st.setup(s)
		stations.append(st)
	for f in sys["asteroid_fields"]:
		var af := AsteroidField.new()
		universe.add_child(af)
		af.setup(f, low)
		fields.append(af)
	for m in sys["markers"]:
		var p: Array = m["position"]
		markers[str(m["id"])] = Vector3(p[0], p[1], p[2])
	for d in sys.get("population", {}).get("set_dressing", []):
		_dressing(d)
	var salv: Dictionary = Game.state.get("salvaged", {})
	for m in sys["markers"]:
		if str(m.get("kind", "")) == "derelict":
			var key := "%d:%s" % [id, str(m["id"])]
			# salvage comes back 40 minutes (of play) after it was taken
			if salv.has(key) and Game.play_time - float(salv[key]) < 2400.0:
				continue
			var mp: Array = m["position"]
			derelicts.append({"key": key, "pos": Vector3(mp[0], mp[1], mp[2]), "cargo": str(m.get("cargo", "rare_metals")),
				"n": int(m.get("containers", 3)), "guarded": float(m.get("guarded", 0.5)), "active": false})
	player = PlayerShip.new()
	player.name = "Player"
	universe.add_child(player)
	player.setup_player()
	match arrive:
		"docked":
			_place_docked(stations[clampi(station_idx, 0, stations.size() - 1)])
		"jump":
			var jp: Vector3 = markers.get("jump_in", Vector3.ZERO)
			player.position = jp
			var to_st := (stations[0].global_position - jp).normalized()
			player.global_basis = Basis.looking_at(to_st, Vector3.UP)
			player.velocity = to_st * 120.0
			player.throttle = 0.5
			nav_target = stations[0]
	_spawn_traffic()
	_spawn_police()
	if PirateBase.alive_in(id):
		pbase = PirateBase.new()
		universe.add_child(pbase)
		pbase.build(self, id)
	_scan_cd = 30.0
	_pirate_cd = 25.0
	_police_due = -1.0
	_squad_due = -1.0
	_squad_cd = 0.0
	_squads = 0
	_lawful_hits = 0.0
	recenter(true)
	update_far(0.0)
	_hunt_t = 0.0
	_hunt_spawned = false
	var er := Contracts.errand()
	if not er.is_empty() and int(er["sys"]) != id:
		Contracts.errand_fail("ты улетел из системы, поручение отдали другому пилоту" if Game.lang() == "ru" else "you left the system, someone else took the job")
	if arrive == "jump":
		if Net.online:
			_arrival_due = 2.0
		else:
			_arrival_pirates()
		for d in derelicts:
			Game.notify(_t("distress") % _fmt_km(true_pos(player).distance_to(d["pos"])), "warn")
		if Game.pirate_outbreak(id):
			Game.notify(_t("outbreak"), "danger")
		var hj := Contracts.hunt_here(id)
		if not hj.is_empty():
			Game.notify(_t("hunt_here") % _ace_label(int(hj["ace"])), "warn")
	odd.on_arrive(id, arrive)
	egg.on_arrive(id, arrive)
	Sfx.music("music_flight")
	Net.join(id, arrive == "docked")
	system_loaded.emit(id)
	Game.save_game()


func _make_star(L: Dictionary) -> void:
	star_sprite = Node3D.new()
	far.add_child(star_sprite)
	for pair in [["sun_glow", 1.0, Color(str(L["light_color"])) * 2.5], ["sun_rays", 3.2, Color(str(L["light_color"])) * 1.4]]:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2, 2) * float(pair[1])
		mi.mesh = q
		var m := SpaceFx.additive(load("res://assets/textures/fx/%s.png" % pair[0]), pair[2])
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		star_sprite.add_child(mi)


func _dressing(d: Dictionary) -> void:
	var path := "res://assets/" + str(d["model"])
	if not ResourceLoader.exists(path):
		return
	var n: Node3D = (load(path) as PackedScene).instantiate()
	var p: Array = d["position"]
	n.position = Vector3(p[0], p[1], p[2])
	var r: Array = d.get("rotation_deg", [0, 0, 0])
	n.rotation_degrees = Vector3(r[0], r[1], r[2])
	n.set_meta("spin", float(d.get("spin_deg_s", 0.0)))
	n.scale = Vector3.ONE * float(d.get("scale", 1.0))
	n.add_to_group("dressing")
	for sb in n.find_children("*", "StaticBody3D", true, false):
		(sb as StaticBody3D).collision_layer = 1
	universe.add_child(n)


func _place_docked(st: Station) -> void:
	docked_at = st
	Game.state["docked"] = true
	Game.state["station"] = st.id
	if st is Spaceport:
		enter_surface(st as Spaceport, true)
	player.dock_lock(st)


## A new ship bought at the shipyard: the player's ship node is rebuilt (model, hardpoints, cockpit eye) on the pad.
func swap_player_ship() -> void:
	var st := docked_at
	var old := player
	player = PlayerShip.new()
	player.name = "Player"
	old.name = "PlayerOld"
	universe.add_child(player)
	player.setup_player()
	old.queue_free()
	if st:
		player.dock_lock(st)


# ------------------------------------------------------------------ coordinates
func true_pos(n: Node3D) -> Vector3:
	return n.global_position - universe.global_position


func to_global_from_true(p: Vector3) -> Vector3:
	return p + universe.global_position


func recenter(force := false) -> void:
	if player == null or surface:
		return
	var p := player.global_position
	if force or p.length() > RECENTER:
		universe.global_position -= p
		if fx:
			fx.shift(-p)


func update_far(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or surface:
		return
	var cg := cam.global_position
	var ct := cg - universe.global_position
	var to_star := (-ct).normalized()
	sun.global_basis = Basis.looking_at(-to_star, Vector3.UP if absf(to_star.y) < 0.99 else Vector3.RIGHT)
	for p in planets:
		p.update_far(cg, ct, to_star, FAR_LIMIT, dt)
	if star_sprite:
		var d := ct.length()
		var s := (FAR_LIMIT * 1.25) / maxf(d, 1.0)
		star_sprite.global_position = cg + to_star * FAR_LIMIT * 1.25
		var r := float(sys["lighting"]["star_radius"]) * s * 2.2
		star_sprite.scale = Vector3.ONE * r
		star_sprite.look_at(cg, cam.global_basis.y)


# ------------------------------------------------------------------ main loop
func _physics_process(dt: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_tick_entry(dt)
	if in_tunnel:   # 0.2.50: the tunnel rattles the ship and the hands all the way through
		player._shake = maxf(player._shake, 0.35)
		Game.rumble_every("tunnel", 0.4, 0.3, 0.18)
	if surface == null and _exit_fade.visible:
		set_exit_fade(_exit_fade.color.a - dt / maxf(Engine.time_scale, 0.01) / 1.0)
	if surface:
		_physics_surface(dt)
		return
	recenter()
	_field_t -= dt
	if _field_t <= 0.0:
		_field_t = 0.3
		for f in fields:
			f.update_near(player.global_position)
	for n in get_tree().get_nodes_in_group("dressing"):
		var sp := float((n as Node).get_meta("spin", 0.0))
		if sp != 0.0:
			(n as Node3D).rotate_y(deg_to_rad(sp) * dt)
	if docked_at == null and not in_tunnel and not player.dead:
		_tick_pirates(dt)
		_tick_traders(dt)
		_tick_loot()
		_tick_derelicts()
		odd.tick(dt)
		egg.tick(dt)
		_tick_hunt(dt)
		_tick_errand()
		_aim_rock()
		_tick_dock()
		_tick_jump(dt)
		_tick_tutorial()
		_tick_planet_crash()
		_tick_scan(dt)
		if pbase:
			pbase.tick(self, dt)
	_combat = maxf(0.0, _combat - dt)
	Game.tick_market(dt)
	if not player.dead:
		Net.send_state(true_pos(player), player.global_basis.get_rotation_quaternion(), player.velocity, player.shield,
			player.hull, docked_at != null, player.throttle + player.cruise * 2.0)
	_share_pirates()
	_law_t -= dt
	if _law_t <= 0.0:
		_law_t = 2.0
		tick_law(2.0)


func _process(dt: float) -> void:
	update_far(dt)


func enemies_near(r: float) -> int:
	var n := 0
	for s in ships:
		if is_instance_valid(s) and (s as AiShip).hostile_to_player() and (s as Node3D).global_position.distance_to(player.global_position) < r:
			n += 1
	return n


func in_combat() -> bool:
	return _combat > 0.0


func mark_combat() -> void:
	if _combat <= 0.0:
		Sfx.music("music_combat")
	_combat = 12.0


func mass_lock(for_jump := false) -> String:
	if surface or entry_t >= 0.0:
		return "planet"
	for st in stations:
		if st is Spaceport:
			continue
		if st.global_position.distance_to(player.global_position) < (MASS_STATION_JUMP if for_jump else MASS_STATION):
			return "station_jump" if for_jump else "station"
	var pt := true_pos(player)
	for p in planets:
		if p.true_pos.distance_to(pt) < p.radius * 1.6:
			return "planet"
	if enemies_near(ENEMY_LOCK) > 0:
		return "enemy"
	return ""


# ------------------------------------------------------------------ traffic & police
func _spawn_traffic() -> void:
	_trader_respawn.clear()
	var pop: Dictionary = sys.get("population", {})
	var used := {}
	for t in pop.get("traffic", []):
		var lane := _lane(str(t["lane"]))
		if lane.is_empty():
			continue
		# 0.2.54: two traders of Haiku (56) had the same lane and start and were built inside each other
		var st := float(t["start_t"])
		while used.has("%s@%.3f" % [t["lane"], st]):
			st = fmod(st + 0.037, 1.0)
		used["%s@%.3f" % [t["lane"], st]] = true
		var ai := _new_ai("trader", "trader")
		ai.set_lane(lane, st, stations[clampi(int(t["station"]), 0, stations.size() - 1)])
		ai.ai_speed = float(t.get("speed", 100))


func _lane(id: String) -> Array:
	for l in sys.get("trade_lanes", []):
		if str(l["id"]) == id:
			var pts: Array = []
			for p in l["points"]:
				pts.append(Vector3(p[0], p[1], p[2]))
			return pts
	return []


func _spawn_police() -> void:
	for p in sys.get("population", {}).get("police", []):
		var route: Array = []
		for r in sys.get("patrol_routes", []):
			if str(r["id"]) == str(p["route"]):
				for q in r["points"]:
					route.append(Vector3(q[0], q[1], q[2]))
		if route.is_empty():
			continue
		var ai := _new_ai("police", "police")
		ai.set_patrol(route, float(p["start_t"]))


func _new_ai(id: String, fac: String) -> AiShip:
	var ai := AiShip.new()
	universe.add_child(ai)
	ai.setup_ship(id, fac)
	ai.died.connect(_on_ai_died)
	ai.hit.connect(_on_ai_hit)
	_pass_through_ai(ai)
	ships.append(ai)
	return ai


## 0.2.54: AI ships pass through each other. Their hulls are many-sided convex shapes: two ships stuck inside each
## other cost ~100 ms of collision solving per frame each (Haiku ran at 1 fps). They still hit the player, stations,
## rocks and the turrets of a pirate base.
func _pass_through_ai(ai: AiShip) -> void:
	for o in ships:
		if o is AiShip and not o is BaseGun and is_instance_valid(o) and o != ai:
			ai.add_collision_exception_with(o)
			(o as AiShip).add_collision_exception_with(ai)


func spawn_ai_near(id: String, fac: String, true_at: Vector3) -> AiShip:
	var ai := _new_ai(id, fac)
	ai.position = true_at
	return ai


func _tick_traders(dt: float) -> void:
	for i in range(_trader_respawn.size() - 1, -1, -1):
		_trader_respawn[i][0] -= dt
		if _trader_respawn[i][0] <= 0.0:
			var t: Dictionary = _trader_respawn[i][1]
			_trader_respawn.remove_at(i)
			var lane := _lane(str(t["lane"]))
			if lane.is_empty():
				continue
			var ai := _new_ai("trader", "trader")
			ai.set_lane(lane, 0.0, stations[clampi(int(t["station"]), 0, stations.size() - 1)])


func trader_docked(ai: AiShip) -> void:
	ships.erase(ai)
	var pop: Dictionary = sys.get("population", {})
	var tr: Array = pop.get("traffic", [])
	if not tr.is_empty():
		_trader_respawn.append([randf_range(60, 150), tr[randi() % tr.size()]])
	ai.queue_free()


# ------------------------------------------------------------------ pirates
func _tutorial_active() -> bool:
	return not bool(Game.state.get("tutorial_done", false))


func _arrival_pirates() -> void:
	if _tutorial_active():
		return
	var pir: Dictionary = sys.get("population", {}).get("pirates", {})
	if randf() < float(pir.get("on_arrival_chance", 0.0)):
		spawn_pirates(true)


func _tick_pirates(dt: float) -> void:
	_pirate_cd -= dt
	_pirate_t += dt
	if _arrival_due > 0.0:
		_arrival_due -= dt
		if _arrival_due <= 0.0 and shared_pirates_near(SHARE_NEAR) == 0 and friends_near(FRIEND_NEAR) == 0:
			_arrival_pirates()
	if _police_due > 0.0:
		_police_due -= dt
		if _police_due <= 0.0:
			_police_arrive()
	if _pirate_t < 5.0:
		return
	_pirate_t = 0.0
	if _tutorial_active() or _pirate_cd > 0.0:
		return
	if law_active():
		return      # the police are after the player: no random pirate ambush on top of that
	var pir: Dictionary = sys.get("population", {}).get("pirates", {})
	var alive := 0
	for s in ships:
		if is_instance_valid(s) and (s as AiShip).faction == "pirate" and not (s is NetPirate) and not (s is BaseGun):
			alive += 1
	if alive > 0 or shared_pirates_near(SHARE_NEAR) > 0 or not _rolls_pirates():
		return
	var ch := float(pir.get("per_minute_chance", 0.0)) / 12.0 * (2.5 if Game.pirate_outbreak(sys_id) else 1.0)
	for f in fields:
		if f.contains_local(f.to_local(player.global_position)):
			ch += float(pir.get("in_belt_bonus", 0.0)) / 12.0
	for st in stations:
		if st.global_position.distance_to(player.global_position) < 12000.0:
			ch *= 0.3
	if randf() < ch:
		spawn_pirates(false)


## A pirate group near the player (or around `at`, a true position). `job` = a hunt contract: its ace leads the group.
func spawn_pirates(at_arrival: bool, at := Vector3.INF, job := {}) -> void:
	var pir: Dictionary = sys.get("population", {}).get("pirates", {})
	var groups: Array = pir.get("groups", [])
	if groups.is_empty():
		return
	var pairs: Array = []
	for g in groups:
		pairs.append([g, float(g["weight"])])
	var r := Mulberry.new(randi())
	var g: Dictionary = r.weighted(pairs)
	if not job.is_empty():   # a hunted ace flies with its best wingmen
		for gg in groups:
			if "pirate_interceptor" in gg["ships"] and gg["ships"].size() > g["ships"].size():
				g = gg
		if not "pirate_interceptor" in g["ships"]:
			g = {"ships": ["pirate_interceptor", "pirate_raider"]}
	var dist_km: Array = pir.get("spawn_distance_km", [6, 12])
	var d := randf_range(float(dist_km[0]), float(dist_km[1])) * 1000.0 * (0.5 if at_arrival else 1.0)
	var dir := (player.forward() + Vector3(randf_range(-0.7, 0.7), randf_range(-0.4, 0.4), randf_range(-0.7, 0.7))).normalized()
	if player.cruise > 0.1 and at == Vector3.INF:
		player.drop_cruise(true)
		Game.notify(_t("interdict"), "danger")
		d = 3500.0
	var base := true_pos(player) + dir * d
	if at != Vector3.INF:
		base = at + Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)).normalized() * 1800.0
	var k := 0
	var gang: Array = (g["ships"] as Array).duplicate()
	if job.is_empty() and friends_near(FRIEND_NEAR) > 0:
		gang.append(gang[gang.size() - 1])     # two pilots together meet one gang, one ship bigger
	var room := PIRATE_CAP - pirates_near(SHARE_NEAR)
	if gang.size() > maxi(room, 1):
		gang.resize(maxi(room, 1))
	for sid in gang:
		var ai := spawn_ai_near(str(sid), "pirate", base + Vector3(k * 120.0, k * 40.0, -k * 80.0))
		ai.basis = Basis.looking_at((true_pos(player) - ai.position).normalized(), Vector3.UP)
		ai.set_hunt(player)
		ai.bounty = int(Game.economy.get("bounty", {}).get(str(sid), 1000) * float(pir.get("bounty_mult", 1.0)) * (1.5 if Game.pirate_outbreak(sys_id) else 1.0))
		if k == 0 and (not job.is_empty() or randf() < float(pir.get("ace_chance", 0.0))):
			# an ace: a named pilot, tougher, three times the bounty
			var ai_idx := int(job["ace"]) if not job.is_empty() else randi() % Contracts.ACE_NAMES.size()
			ai.set_meta("ace", _ace_label(ai_idx))
			if not job.is_empty():
				ai.set_meta("job", str(job["id"]))
			ai.max_hull *= 1.8
			ai.hull = ai.max_hull
			ai.max_shield *= 1.5
			ai.shield = ai.max_shield
			ai.bounty *= 3
			Game.notify(_t("ace") % _ace_label(ai_idx), "danger")
		k += 1
	_pirate_cd = float(pir.get("cooldown_s", 150)) * (0.5 if Game.pirate_outbreak(sys_id) else 1.0)
	if groups.is_empty() or job.is_empty():
		Game.notify(_t("pirates"), "danger")
	Sfx.play("alarm", -2.0)
	mark_combat()
	Net.send_distress(sys_id)
	var resp = pir.get("police_response_s", null)
	if resp != null:
		_police_due = float(resp)


func _police_arrive() -> void:
	var pirates := 0
	for s in ships:
		if is_instance_valid(s) and (s as AiShip).faction == "pirate" and not (s is NetPirate):
			pirates += 1
	if pirates == 0:
		return
	for k in 2:
		var at := true_pos(player) + Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)).normalized() * 2500.0
		var ai := spawn_ai_near("police", "police", at)
		ai.set_hunt_pirates()
	Game.notify(_t("police"), "info")


func _on_ai_hit(s: Ship, by: Node) -> void:
	var a := s as AiShip
	if a.has_meta("claude"):
		egg.on_hit(a, by)   # never a crime, never a fight
		return
	if a.faction == "pirate" and a.mode == "hunt" and by != a.hunt and randf() < 0.12:
		# shared pirates: a pirate turns on whoever is shooting it, sometimes
		if by is RemoteShip and is_instance_valid(by):
			a.set_hunt(by as Node3D)
		elif by == player and docked_at == null:
			a.set_hunt(player)
	if by == player:
		mark_combat()
		var ai := s as AiShip
		if ai.faction in ["trader", "police"]:
			# a stray shot is forgiven; the third hit on a lawful ship in policed space is a crime. In a fight with
			# pirates a hit counts for a quarter and does not turn the ship on the player (0.2.55): a patrol that came
			# to help, caught in the crossfire, no longer starts a manhunt
			if friendly_fire(ai):
				_lawful_hits += 0.25
				if _ff_note <= 0.0:
					_ff_note = 8.0
					Game.notify(_t("ff"), "warn")
			else:
				ai.provoked(player)
				_lawful_hits += 1.0
			if _lawful_hits >= 3.0:
				make_wanted()


func _on_ai_died(s: Ship, killer: Node) -> void:
	ships.erase(s)
	if s is BaseGun:
		if pbase and (s as BaseGun).base == pbase:
			pbase.part_died(self, s as BaseGun, killer)
		return
	var ai := s as AiShip
	var by_pilot := killer is RemoteShip and is_instance_valid(killer)      # another pilot finished our pirate
	var player_kill := killer == player or (ai.faction == "pirate" and not by_pilot and ai.player_dmg >= 0.5 * (ai.max_hull + ai.max_shield))
	if ai.faction == "pirate" and ai.net_n >= 0:
		_report_kill(ai, (killer as RemoteShip).net_id if by_pilot else (Net.my_id if killer == player else -1))
	if by_pilot and ai.faction == "pirate":
		Game.notify(_t("coop_kill") % (killer as RemoteShip).pilot, "info")
		if ai.player_dmg >= 0.25 * (ai.max_hull + ai.max_shield):
			Game.state["pending_bounty"] = int(Game.state["pending_bounty"]) + ai.bounty / 2
			Game.notify(_t("assist") % (ai.bounty / 2), "reward")
		if ai.has_meta("job"):
			Contracts.ace_killed(str(ai.get_meta("job")))
	if player_kill:
		if ai.faction == "pirate":
			Game.state["kills"] = int(Game.state["kills"]) + 1
			var kb: Dictionary = Game.state.get("kills_by", {})
			kb[ai.ship_id] = int(kb.get(ai.ship_id, 0)) + 1
			Game.state["kills_by"] = kb
			Game.state["pending_bounty"] = int(Game.state["pending_bounty"]) + ai.bounty
			if ai.has_meta("ace"):
				Game.notify(_t("ace_down") % [str(ai.get_meta("ace")), ai.bounty], "reward")
			else:
				Game.notify(_t("bounty") % ai.bounty, "reward")
			if ai.has_meta("job"):
				Contracts.ace_killed(str(ai.get_meta("job")))
		elif ai.faction in ["trader", "police"] and killer == player:
			make_wanted()
	if s == tutorial_drone:
		Game.state["tutorial"] = "jump"
		Game.notify(_tut_line("jump"), "tutorial")
	_drop_loot(ai)


func _drop_loot(ai: AiShip) -> void:
	var L: Dictionary = Game.ai.get("loot", {})
	var rng: Array = L.get("containers", {}).get(ai.ship_id, [0, 0])
	var n := randi_range(int(rng[0]), int(rng[1])) if rng.size() == 2 else 0
	var goods: Dictionary = L.get("goods", {"iron": 1})
	var pairs: Array = []
	for k in goods:
		pairs.append([k, float(goods[k])])
	var r := Mulberry.new(randi())
	var tpc: Array = L.get("tonnes_per_container", [2, 5])
	for i in n:
		var lt := Loot.new()
		universe.add_child(lt)
		lt.setup(str(r.weighted(pairs)), randi_range(int(tpc[0]), int(tpc[1])))
		lt.global_position = ai.global_position + Vector3(randf_range(-20, 20), randf_range(-20, 20), randf_range(-20, 20))
		lt.vel = ai.velocity * 0.3 + Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
		loot.append(lt)


## An ore chunk from a mined asteroid (2 t), drifting at `vel`; scooped like cargo containers.
func spawn_ore(good: String, tonnes: int, at: Vector3, vel: Vector3) -> void:
	var lt := Loot.new()
	universe.add_child(lt)
	lt.setup_ore(good, tonnes)
	lt.global_position = at
	lt.vel = vel
	loot.append(lt)


## The asteroid under the reticle within 3 km: {field, i, dist} or {} (refreshed by _physics_process).
func _aim_rock() -> void:
	aim_rock = {}
	if fields.is_empty():
		return
	var q := PhysicsRayQueryParameters3D.create(player.global_position, player.global_position + player.forward() * 3000.0, 1)
	q.exclude = [player.get_rid()]
	var res := get_world_3d().direct_space_state.intersect_ray(q)
	if res.is_empty() or not (res["collider"] as Node).has_meta("rock"):
		return
	var col := res["collider"] as Node
	aim_rock = {"field": col.get_parent(), "i": int(col.get_meta("rock")),
		"dist": player.global_position.distance_to(res["position"])}


func _tick_loot() -> void:
	for i in range(loot.size() - 1, -1, -1):
		var lt: Loot = loot[i]
		if not is_instance_valid(lt):
			loot.remove_at(i)
			continue
		var ld := lt.global_position.distance_to(player.global_position)
		if lt.ore and ld < 250.0 and ld > 1.0 and not lt.warned:
			# cargo scoop pulls ore chunks in from close by
			lt.vel = lt.vel.lerp(player.velocity + (player.global_position - lt.global_position) / ld * 60.0, 0.05)
		if ld < 45.0:
			var got := Game.add_cargo(lt.good, lt.tonnes)
			if got > 0:
				Game.notify(_t("picked") % [got, Game.name_of(Game.goods_by_id[lt.good])], "good")
				Sfx.play("pickup")
				lt.queue_free()
				loot.remove_at(i)
			elif not lt.warned:
				lt.warned = true
				Game.notify(_t("hold_full"), "warn")


# ------------------------------------------------------------------ docking
func _tick_dock() -> void:
	if player.autopilot == "launch":
		return
	for st in stations:
		if st.in_dock_zone(player.global_position):
			if player.speed() < 160.0:
				dock(st)
			return


func dock(st: Station) -> void:
	docked_at = st
	Game.state["docked"] = true
	Game.state["station"] = st.id
	player.dock_lock(st)
	Sfx.play("dock")
	_customs()
	var b := int(Game.state.get("pending_bounty", 0))
	Game.state["bounty_paid_here"] = b     # the Bounties tab shows what this docking paid (0.2.43)
	if b > 0:
		Game.add_cash(b)
		Game.state["pending_bounty"] = 0
		Game.state["bounty_total"] = int(Game.state.get("bounty_total", 0)) + b
		Game.notify(_t("bounty_paid") % b, "reward")
	Game.state["jobs_paid"] = []
	Contracts.on_dock(sys_id, st.id)
	odd.on_dock()
	var thanks := Contracts.errand_dock(sys_id, st.id)
	if thanks != "":
		if pardon("marta"):
			thanks += _t("marta_pardon")
		Game.state["marta_says"] = thanks
	elif bool(Game.state.get("wanted", false)):
		Game.notify(_t("fine_due") % UiKit.money(FINE), "warn")
	Game.state["hull"] = player.hull
	Game.remember_prices(sys_id)
	Sfx.music("music_menu")
	if Game.state.get("tutorial") == "undock" and not _tutorial_active():
		pass
	Game.save_game()
	docked.emit(st)


func undock() -> void:
	if docked_at == null:
		return
	var st := docked_at
	docked_at = null
	Game.state["docked"] = false
	player.undock_from(st)
	Sfx.play("undock")
	Sfx.music("music_flight")
	nav_target = st if Game.state.get("tutorial") != "beacon" and not st is Spaceport else null
	var er := Contracts.errand()
	if not er.is_empty() and int(er["sys"]) == sys_id:
		nav_target = stations[clampi(int(er["to_st"]), 0, stations.size() - 1)]
		er["undock_t"] = Game.play_time
	undocked.emit()


# ------------------------------------------------------------------ hyperjump
func can_jump(target: int) -> String:
	if target < 0 or target == sys_id:
		return _t("no_target")
	var d := Game.distance_ly(sys_id, target)
	if d > Game.stat("jump") + 0.01:
		return Game.t("out_of_range")
	if float(Game.state.get("fuel_ly", 0.0)) < d - 0.01:
		return _t("no_fuel")
	var ml := mass_lock(true)
	if ml != "":
		return _t("mass_" + ml)
	return ""


func start_jump(target: int) -> bool:
	var why := can_jump(target)
	if why != "":
		Game.notify(why, "warn")
		Sfx.play("warning")
		return false
	jump_target = target
	jump_charge = 0.0
	Sfx.play("jump_charge")
	Game.notify(_t("charging") % Game.sys_name(target), "info")
	return true


func _tick_jump(dt: float) -> void:
	if jump_charge < 0.0:
		return
	var ml := mass_lock(true)
	if ml != "":
		jump_charge = -1.0
		Game.notify(_t("mass_" + ml), "warn")
		jump_state.emit("cancel", 0.0)
		player.create_tween().tween_property(player, "fov_add", 0.0, 0.4)
		return
	jump_charge += dt
	jump_state.emit("charging", jump_charge / 4.0)
	# 0.2.50: the drive winds up: the view draws in a little, the ship trembles harder, a quickening pulse in the hands
	var c := clampf(jump_charge / 4.0, 0.0, 1.0)
	player.fov_add = -8.0 * c * c
	player._shake = maxf(player._shake, c * c * 0.5)
	Game.rumble_every("charge", lerpf(0.55, 0.14, c), 0.12 + 0.5 * c, 0.08)
	if jump_charge >= 4.0:
		jump_charge = -1.0
		_hyperspace()


func _hyperspace() -> void:
	in_tunnel = true
	var target := jump_target
	var d := Game.distance_ly(sys_id, target)
	Game.state["fuel_ly"] = maxf(0.0, float(Game.state["fuel_ly"]) - d)
	Sfx.play("jump")
	jump_state.emit("tunnel", 0.0)
	_tunnel_fx(true)
	# 0.2.50: the snap into the tunnel: a hard jolt, the view flung wide, a short pale-blue burst
	Game.rumble(1.0, 0.5)
	player._shake = 1.0
	var ftw := player.create_tween()
	ftw.tween_property(player, "fov_add", 22.0, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_EXPO)
	ftw.tween_property(player, "fov_add", 15.0, 1.6).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	# the tunnel ends in a bright flash that hides the system swap: the first frames of a freshly built system
	# (new cockpit before its screens are set up, sky and lights not applied yet) used to blink through
	var flash := CanvasLayer.new()
	flash.layer = 50
	var fr := ColorRect.new()
	fr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 0.2.43: a deep blue veil that comes up gently, not a white flash (it startled young pilots on a dark screen)
	fr.color = Color(0.62, 0.8, 1.0, 0.4)
	flash.add_child(fr)
	get_tree().root.add_child(flash)
	fr.create_tween().tween_property(fr, "color", Color(0.2, 0.36, 0.62, 0.0), 0.45).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(1.9).timeout
	var tw := fr.create_tween()
	tw.tween_property(fr, "color:a", 1.0, 0.5).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	await tw.finished
	_tunnel_fx(false)
	load_system(target, "jump")
	for i in 4:   # let the new system render behind the flash, then fade it out
		await get_tree().process_frame
	in_tunnel = false
	var tw2 := fr.create_tween()
	tw2.tween_property(fr, "color:a", 0.0, 0.7).set_ease(Tween.EASE_OUT)
	tw2.tween_callback(flash.queue_free)
	# 0.2.50: dropping out: the streaks run on and slow to nothing round the new sky, the ship comes out fast and
	# shaking, the view eases back from wide
	_tunnel_fx(true, true)
	player.fov_add = 18.0
	player.create_tween().tween_property(player, "fov_add", 0.0, 1.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	player.velocity = player.forward() * player.max_speed * 1.5
	player._shake = 0.8
	Game.rumble(0.75, 0.35)
	Sfx.play("jump", -9.0, 0.7)
	jump_state.emit("arrived", 1.0)
	Game.notify(_t("arrived") % Game.sys_name(target), "info")
	if not _tutorial_active():
		pass
	elif Game.state.get("tutorial") == "jump" and target == 1:
		Game.state["tutorial"] = "sell"
		Game.notify(_tut_line("sell"), "tutorial")
	elif str(Game.state.get("tutorial")) in ["buy", "fuel", "return"] and target == 0:
		if Game.cargo_used() > 0:
			Game.state["tutorial"] = "sell_home"
			Game.notify(_tut_line("sell_home"), "tutorial")
		else:
			Main.inst.finish_tutorial()


# ------------------------------------------------------------------ the deep: derelicts, hunted aces
func _ace_label(i: int) -> String:
	var a := Contracts.ace_name(i)
	return str(a[0] if Game.lang() == "ru" else a[1])


func _fmt_km(m: float) -> String:
	return ("%.0f км" if Game.lang() == "ru" else "%.0f km") % (m / 1000.0)


## Within 4 km of a derelict its cargo pods float free (and sometimes the pirates who gutted it come back).
func _tick_derelicts() -> void:
	for d in derelicts:
		if d["active"] or true_pos(player).distance_to(d["pos"]) > 4000.0:
			continue
		d["active"] = true
		var salv: Dictionary = Game.state.get("salvaged", {})
		salv[d["key"]] = Game.play_time
		Game.state["salvaged"] = salv
		for i in int(d["n"]):
			var lt := Loot.new()
			universe.add_child(lt)
			lt.setup(str(d["cargo"]), randi_range(2, 4))
			lt.life = 900.0
			lt.position = d["pos"] + Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)).normalized() * randf_range(150, 450)
			lt.vel = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
			loot.append(lt)
		Game.notify(_t("salvage") % [int(d["n"]), Game.name_of(Game.goods_by_id.get(str(d["cargo"]), {}))], "info")
		if randf() < float(d["guarded"]) and not _tutorial_active():
			spawn_pirates(false, d["pos"])


## Marta's errand: the clock, and the ambush on the way (25 s after undocking).
func _tick_errand() -> void:
	var e := Contracts.errand()
	if e.is_empty():
		return
	if Contracts.errand_left() <= 0.0:
		Contracts.errand_fail("время вышло, станция справилась своими силами" if Game.lang() == "ru" else "time is up, the station managed on its own")
		return
	if bool(e.get("ambush", false)) and not bool(e.get("ambushed", false)) and float(e.get("undock_t", -1.0)) >= 0.0 \
			and Game.play_time - float(e["undock_t"]) > 25.0 and int(e["sys"]) == sys_id:
		e["ambushed"] = true
		Game.notify("Марта: осторожно, пираты пронюхали про груз!" if Game.lang() == "ru" else "Marta: careful, pirates got wind of the load!", "danger")
		spawn_pirates(false)


## A hunt job in this system: the ace turns up after half a minute of flight.
func _tick_hunt(dt: float) -> void:
	if _hunt_spawned:
		return
	var job := Contracts.hunt_here(sys_id)
	if job.is_empty():
		return
	_hunt_t += dt
	if _hunt_t > 30.0:
		_hunt_spawned = true
		spawn_pirates(false, Vector3.INF, job)


## The hyperspace tunnel round the camera. 0.2.50: two layers of streaks (a wide blue one and a tighter violet one)
## turning opposite ways; going in they speed up, and on `arriving` a fresh tunnel round the new system's sky runs on,
## slows down and fades out.
func _tunnel_fx(on: bool, arriving := false) -> void:
	var cam := player.cam if player and is_instance_valid(player) and player.cam else get_viewport().get_camera_3d()
	if not on:
		if _hyper:
			_hyper.queue_free()
			_hyper = null
		return
	if _hyper:
		_hyper.queue_free()
	_hyper = Node3D.new()   # a pivot whose Y axis runs along the nose
	cam.add_child(_hyper)
	# the tunnel runs along the ship's nose, so its vanishing point is the reticle (the camera is pitched down
	# by PlayerShip.AIM_PITCH_DEG, so the camera's own axis points below it)
	var fwd := Vector3.FORWARD
	if player and is_instance_valid(player):
		fwd = (cam.global_basis.inverse() * player.forward()).normalized()
	_hyper.basis = Basis(Quaternion(Vector3.UP, fwd))
	var tex: Texture2D = load("res://assets/textures/fx/hyper_streaks.png")
	var tw := _hyper.create_tween().set_parallel(true)
	for layer in 2:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 60.0 if layer == 0 else 34.0
		cm.bottom_radius = cm.top_radius
		cm.height = 2000.0
		cm.radial_segments = 24
		cm.cap_top = false
		cm.cap_bottom = false
		mi.mesh = cm
		var col := Color(0.6, 0.8, 1.6) if layer == 0 else Color(0.75, 0.5, 1.4)
		var m := SpaceFx.additive(tex, col, false)
		m.uv1_scale = Vector3(2, 6, 1) if layer == 0 else Vector3(3, 4, 1)
		mi.material_override = m
		_hyper.add_child(mi)
		var spin := (0.7 if layer == 0 else -1.1) * (0.5 if arriving else 1.0)
		var run := (12.0 if layer == 0 else 16.0) * (0.45 if arriving else 1.0)
		var dur := 1.5 if arriving else 2.4
		var t1 := tw.tween_method(func(v: float): m.uv1_offset = Vector3(0, v, 0), 0.0, run, dur)
		var t2 := tw.tween_property(mi, "rotation:y", spin * dur, dur)
		if arriving:
			t1.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			t2.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			tw.tween_property(m, "albedo_color", Color(0, 0, 0), dur).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
		else:
			t1.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			t2.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	if arriving:
		var pivot := _hyper
		tw.chain().tween_callback(func():
			if is_instance_valid(pivot):
				pivot.queue_free()
			if _hyper == pivot:
				_hyper = null)


# ------------------------------------------------------------------ other pilots (Net)
func _on_net_state(id: int, m: Dictionary) -> void:
	if bool(m.get("dk", false)):
		_on_net_left(id)
		return
	var r: RemoteShip = remotes.get(id)
	if r == null or not is_instance_valid(r):
		r = RemoteShip.new()
		universe.add_child(r)
		r.setup_remote(id, _pilot_name(id), str(m.get("ship", "sparrow")))
		remotes[id] = r
	if r.pilot == "":
		r.pilot = _pilot_name(id)
	r.apply_state(m, self)


func _pilot_name(id: int) -> String:
	if _names.has(id):
		return str(_names[id])
	return ("Пилот #%d" if Game.lang() == "ru" else "Pilot #%d") % id


func _on_net_left(id: int) -> void:
	_drop_npcs(id)
	if id < 0:
		for k in remotes.keys():
			if is_instance_valid(remotes[k]):
				(remotes[k] as Node).queue_free()
		remotes.clear()
		return
	if remotes.has(id):
		if is_instance_valid(remotes[id]):
			(remotes[id] as Node).queue_free()
		remotes.erase(id)


func _on_net_fire(id: int, m: Dictionary) -> void:
	var r: RemoteShip = remotes.get(id)
	if r and is_instance_valid(r):
		var p: Array = m.get("p", [0, 0, 0])
		var d: Array = m.get("d", [0, 0, -1])
		r.show_fire(Vector3(p[0], p[1], p[2]), Vector3(d[0], d[1], d[2]).normalized())


func _on_net_hit(from_id: int, dmg: float, from_name: String) -> void:
	if player == null or player.dead or docked_at != null:
		return
	var r = remotes.get(from_id)
	player.take_damage(dmg, r if r and is_instance_valid(r) else null, player.global_position + player.forward() * 4.0)
	mark_combat()


# ------------------------------------------------------------------ shared pirates (Net)
## Pirates near us, whoever's they are.
func pirates_near(r: float) -> int:
	var n := 0
	for s in ships:
		if is_instance_valid(s) and (s as AiShip).faction == "pirate" and not (s as Ship).dead and not (s is BaseGun) \
				and (s as Node3D).global_position.distance_to(player.global_position) < r:
			n += 1
	return n


## Other pilots' pirates near us.
func shared_pirates_near(r: float) -> int:
	var n := 0
	for k in npcs:
		var np: NetPirate = npcs[k]
		if is_instance_valid(np) and not np.dead and np.global_position.distance_to(player.global_position) < r:
			n += 1
	return n


## Other pilots flying near us.
func friends_near(r: float) -> int:
	var n := 0
	for rs in remotes.values():
		if is_instance_valid(rs) and (rs as Node3D).global_position.distance_to(player.global_position) < r:
			n += 1
	return n


## Pilots flying together roll random pirates once for the group: the one with the lowest net id does it.
func _rolls_pirates() -> bool:
	for rs in remotes.values():
		if is_instance_valid(rs) and (rs as RemoteShip).net_id < Net.my_id \
				and (rs as Node3D).global_position.distance_to(player.global_position) < FRIEND_NEAR:
			return false
	return true


## Five times a second: our pirates go to the others in the system; copies nobody updates any more are removed.
func _share_pirates() -> void:
	for k in npcs.keys():
		var np: NetPirate = npcs[k]
		if not is_instance_valid(np) or np.expired():
			_remove_npc(k)
	if not Net.online:
		return
	var l: Array = []
	for s in ships:
		var ai := s as AiShip
		if not is_instance_valid(ai) or ai is NetPirate or ai is BaseGun or ai.dead or ai.faction != "pirate":
			continue
		if ai.net_n < 0:
			ai.net_n = _npc_seq
			_npc_seq += 1
		var tp := true_pos(ai)
		var q := ai.global_basis.get_rotation_quaternion()
		var v := ai.velocity
		l.append([ai.net_n, ai.ship_id, str(ai.get_meta("ace", "")), snappedf(tp.x, 0.1), snappedf(tp.y, 0.1), snappedf(tp.z, 0.1),
			snappedf(q.x, 0.001), snappedf(q.y, 0.001), snappedf(q.z, 0.001), snappedf(q.w, 0.001),
			snappedf(v.x, 0.1), snappedf(v.y, 0.1), snappedf(v.z, 0.1), int(ai.shield), int(ai.hull), int(ai.max_shield), int(ai.max_hull)])
		if l.size() >= 16:
			break
	if not l.is_empty() or _npcs_sent:
		Net.send_npcs(l)     # one empty list after the last one dies or flees, so the others drop their copies
	_npcs_sent = not l.is_empty()


var _npcs_sent := false


func _on_npc_state(owner: int, l: Array) -> void:
	if player == null or not is_instance_valid(player):
		return
	var seen := {}
	for a in l:
		if not (a is Array) or (a as Array).size() < 17:
			continue
		var key := "%d:%d" % [owner, int(a[0])]
		seen[key] = true
		var np: NetPirate = npcs.get(key)
		if np == null or not is_instance_valid(np):
			np = NetPirate.new()
			universe.add_child(np)
			np.setup_proxy(owner, int(a[0]), str(a[1]), str(a[2]))
			npcs[key] = np
			_pass_through_ai(np)
			ships.append(np)
		np.apply_net(a)
	for k in npcs.keys():
		if (k as String).begins_with("%d:" % owner) and not seen.has(k):
			_remove_npc(k)


func _remove_npc(k: String) -> void:
	var np = npcs.get(k)
	npcs.erase(k)
	if np != null and is_instance_valid(np):
		ships.erase(np)
		(np as Node).queue_free()


func _drop_npcs(owner: int) -> void:
	for k in npcs.keys():
		if owner < 0 or (k as String).begins_with("%d:" % owner):
			_remove_npc(k)


func _on_npc_fire(owner: int, m: Dictionary) -> void:
	var np = npcs.get("%d:%d" % [owner, int(m.get("n", -1))])
	if np != null and is_instance_valid(np):
		var p: Array = m.get("p", [0, 0, 0])
		var d: Array = m.get("d", [0, 0, -1])
		(np as NetPirate).show_fire(Vector3(p[0], p[1], p[2]), Vector3(d[0], d[1], d[2]).normalized())


## Another pilot hit one of our pirates.
func _on_npc_hit(from_id: int, n: int, dmg: float) -> void:
	for s in ships:
		var ai := s as AiShip
		if is_instance_valid(ai) and not (ai is NetPirate) and ai.net_n == n and not ai.dead:
			net_stats["npc_hit_in"] += 1
			ai.net_dmg[from_id] = float(ai.net_dmg.get(from_id, 0.0)) + dmg
			var by = remotes.get(from_id)
			ai.take_damage(dmg, by if by != null and is_instance_valid(by) else null, ai.global_position + ai.forward() * ai.radius * 0.5)
			return


## One of another pilot's pirates hit us.
func _on_pirate_hit(from_id: int, n: int, dmg: float) -> void:
	if player == null or player.dead or docked_at != null:
		return
	var np = npcs.get("%d:%d" % [from_id, n])
	net_stats["phit_in"] += 1
	player.take_damage(dmg, np if np != null and is_instance_valid(np) else null, player.global_position + player.forward() * 4.0)
	mark_combat()


## Our pirate died: tell the room who shot it down and who helped (a quarter of its strength or more).
func _report_kill(ai: AiShip, by: int) -> void:
	var total := ai.max_hull + ai.max_shield
	var assist: Array = []
	if by != Net.my_id and ai.player_dmg >= 0.25 * total:
		assist.append(Net.my_id)
	for id in ai.net_dmg:
		if int(id) != by and float(ai.net_dmg[id]) >= 0.25 * total:
			assist.append(int(id))
	Net.send_npc_die(ai.net_n, by, assist, ai.bounty, str(ai.get_meta("ace", "")))


## Another pilot's pirate died: the copy blows up (with its own cargo containers here); the bounty is ours if we shot
## it down, half of it if we helped.
func _on_npc_died(owner: int, m: Dictionary) -> void:
	var key := "%d:%d" % [owner, int(m.get("n", -1))]
	var np = npcs.get(key)
	net_stats["npc_died_in"] += 1
	var ship_id := "pirate_raider"
	if np != null and is_instance_valid(np):
		ship_id = (np as NetPirate).ship_id
		npcs.erase(key)
		ships.erase(np)
		_drop_loot(np as AiShip)
		(np as NetPirate).die(null)
	var bounty := int(m.get("bounty", 0))
	var ace := str(m.get("ace", ""))
	if int(m.get("by", -1)) == Net.my_id:
		Game.state["kills"] = int(Game.state["kills"]) + 1
		var kb: Dictionary = Game.state.get("kills_by", {})
		kb[ship_id] = int(kb.get(ship_id, 0)) + 1
		Game.state["kills_by"] = kb
		Game.state["pending_bounty"] = int(Game.state["pending_bounty"]) + bounty
		if ace != "":
			Game.notify(_t("ace_down") % [ace, bounty], "reward")
		else:
			Game.notify(_t("bounty") % bounty, "reward")
	elif Net.my_id in (m.get("assist", []) as Array).map(func(x): return int(x)):
		Game.state["pending_bounty"] = int(Game.state["pending_bounty"]) + bounty / 2
		Game.notify(_t("assist") % (bounty / 2), "reward")


# ------------------------------------------------------------------ planets, tutorial
func _tick_planet_crash() -> void:
	if entry_t >= 0.0:
		return
	var pt := true_pos(player)
	for p in planets:
		var d := p.true_pos.distance_to(pt)
		# 0.2.36: a planet with a spaceport takes a ship coming down into its atmosphere: entry, then the surface
		var sp := port_of(p)
		if sp and d < p.radius * PREP_RANGE and _prep_port != sp:
			_drop_prep()
			_start_prep(sp)
		elif sp and sp == _prep_port and d > p.radius * PREP_RANGE * 1.4:
			_drop_prep()
		if sp and d < p.radius * 1.07 and player.velocity.dot((pt - p.true_pos).normalized()) < -2.0:
			start_entry(sp)
			return
		if d < p.radius * 1.015:
			var n := (pt - p.true_pos).normalized()
			player.global_position += n * (p.radius * 1.02 - d)
			if player.velocity.dot(n) < 0.0:
				player.take_damage(player.velocity.length() * 0.8 + 20.0, null, player.global_position)
				player.velocity = n * 60.0
				Game.notify(_t("atmo"), "danger")


# ------------------------------------------------------------------ planets: entry, the surface, back to orbit (0.2.36)
func port_of(p: Planet) -> Spaceport:
	for st in stations:
		if st is Spaceport and (st as Spaceport).planet == p:
			return st as Spaceport
	return null


## Make the land of `sp` in the background, a few ms of work per frame.
func _start_prep(sp: Spaceport) -> void:
	var s := PlanetSurface.new()
	s.hover = _ship_hover(player)
	s.budget_us = 3000 if OS.get_name() == "Android" else 4000
	_prep = s
	_prep_port = sp
	_prep_done = false
	var t0 := Time.get_ticks_msec()
	await s.build(sp)
	if _prep != s:
		s.free()   # given up on the way (another planet, a jump)
		return
	_prep_done = true
	print("surface %s prepared in %d ms" % [sp.biome(), Time.get_ticks_msec() - t0])


func _drop_prep() -> void:
	if _prep and _prep_done:
		_prep.free()
	# one still being built frees itself when it finishes
	_prep = null
	_prep_port = null
	_prep_done = false


func start_entry(sp: Spaceport) -> void:
	entry_t = 0.0
	_entry_port = sp
	if _prep_port != sp:
		_drop_prep()
		_start_prep(sp)
	if _prep and not _prep_done:
		_prep.budget_us = 12000   # the plasma is up: finish it faster
	player.drop_cruise(false)
	Game.rumble(0.45, 0.2)
	if sp.atmosphere_on():
		Sfx.play("atmo_entry", -2.0)
	Game.notify(_t("entry") % Game.name_of(sp.data), "warn")


func _set_plasma(k: float, cold := false) -> void:
	_plasma_k = k
	_plasma.visible = k > 0.01
	var m := _plasma.material as ShaderMaterial
	m.set_shader_parameter("strength", k)
	# the entry burns orange; the climb out (0.2.50) is a thin pale blue shock round the nose
	m.set_shader_parameter("hot", Color(0.42, 0.66, 1.0) if cold else Color(1.0, 0.55, 0.18))
	m.set_shader_parameter("core", Color(0.82, 0.92, 1.0) if cold else Color(1.0, 0.92, 0.75))


## The climb out's shock glow (0..1); the entry's plasma has the screen while it runs.
func set_exit_glow(k: float) -> void:
	if entry_t >= 0.0 or (k <= 0.0 and not _plasma.visible):
		return
	_set_plasma(k, true)


func _tick_entry(dt: float) -> void:
	if entry_t < 0.0:
		return
	entry_t += dt
	var atmo := _entry_port != null and _entry_port.atmosphere_on()
	if surface == null:
		# in space: the glow builds up round the nose, the ship shakes
		var k := clampf(entry_t / ENTRY_TIME, 0.0, 1.0)
		_set_plasma(k * k if atmo else k * 0.35)
		player._shake = maxf(player._shake, k * 0.8)
		Game.rumble_every("entry", lerpf(0.4, 0.2, k), 0.3 + 0.6 * k, 0.16)   # 0.2.50: the burn in the hands
		if entry_t >= ENTRY_TIME and _entry_port:
			if _prep and _prep_port == _entry_port and not _prep_done:
				_prep.budget_us = 40000   # still building: hold in the glow and give it most of the frame
				entry_t = ENTRY_TIME
				return
			var land := player.autopilot == "port"
			enter_surface(_entry_port, false)
			if land:
				player.autopilot = "land"
			Game.rumble(0.9, 0.4)
			_start_warm(atmo)
		return
	if _warm_on:
		entry_t = ENTRY_TIME   # the glow (or the dark veil) holds while the shaders compile
		_set_plasma(1.0 if atmo else 0.0)
		player._shake = maxf(player._shake, 0.6)
		Game.rumble_every("entry", 0.3, 0.45, 0.14)
		_tick_warm(atmo)
		return
	# down below: it fades as the ship slows in the thick air
	var f := clampf(1.0 - (entry_t - ENTRY_TIME) / 2.6, 0.0, 1.0)
	_set_plasma(f * f if atmo else 0.0)
	player._shake = maxf(player._shake, f * 0.6)
	if f > 0.15:
		Game.rumble_every("entry", 0.35, 0.45 * f, 0.12)
	if f <= 0.0:
		entry_t = -1.0
		_set_plasma(0.0)


## Ship belly under its origin, from the model (where it rests on a runway or a pad).
func _ship_hover(p: PlayerShip) -> float:
	var lo := 0.0
	var inv := p.global_transform.affine_inverse()
	for mi in p.model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.is_visible_in_tree():
			continue
		var bb: AABB = inv * m.global_transform * m.get_aabb()
		lo = minf(lo, bb.position.y)
	return clampf(-lo + 0.2, 1.2, 12.0)


## Put the space part of the system aside and build the land round `sp`'s spaceport. docked: the ship is in the
## hangar (a game loaded there), else it arrives from orbit out on the approach.
func enter_surface(sp: Spaceport, docked: bool) -> void:
	if surface:
		return
	var pre := _prep != null and _prep_port == sp and _prep_done
	var built: PlanetSurface = _prep if pre else null
	if pre:
		_prep = null
		_prep_port = null
		_prep_done = false
	else:
		_drop_prep()
	_uni_saved = universe.position
	player.reparent(self, true)
	universe.position = _uni_saved + UNI_ASIDE
	universe.visible = false
	universe.process_mode = Node.PROCESS_MODE_DISABLED
	far.visible = false
	if star_sprite:
		star_sprite.visible = false
	if built:
		surface = built
		add_child(surface)
	else:
		surface = PlanetSurface.new()
		add_child(surface)
		surface.hover = _ship_hover(player)
		var t0 := Time.get_ticks_msec()
		surface.build(sp)   # budget 0: all of it now
		print("surface %s built in %d ms" % [sp.biome(), Time.get_ticks_msec() - t0])
	_log_frames("surface " + sp.biome())
	surface.apply_env(env, sun)
	nav_target = null
	if docked:
		surface.tt_angle = PI
		surface.tt_target = PI
	else:
		surface.spawn(player)
		player.autopilot = ""
		Game.notify(_t("approach") % [Game.name_of(sp.data), dock_key()], "info")


## The land is in the scene but hidden; its materials are drawn on tiny quads before the camera, behind the plasma
## (or a dark veil on an airless world), a few a frame, so their shaders compile with the land's light and fog.
func _start_warm(atmo: bool) -> void:
	var cam := get_viewport().get_camera_3d()
	if surface == null or cam == null:
		return
	_warm.clear()
	var seen := {}
	for n in surface.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		var mm := n is MultiMeshInstance3D
		var mesh: Mesh = (n as MultiMeshInstance3D).multimesh.mesh if mm else ((n as MeshInstance3D).mesh if n is MeshInstance3D else null)
		if mesh == null:
			continue
		var in_port := surface.model != null and surface.model.is_ancestor_of(n)
		for si in mesh.get_surface_count():
			var mat: Material = gi.material_override
			if mat == null and n is MeshInstance3D:
				mat = (n as MeshInstance3D).get_active_material(si)
			if mat == null:
				mat = mesh.surface_get_material(si)
			if mat == null:
				continue
			for lit in ([false, true] if in_port else [false]):
				# copies of one material (the approach lights, the dock lamps) share a shader: once is enough
				var mk := str(mat.get_rid().get_id())
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					mk = bm.resource_name if bm.resource_name != "" else "%d/%d/%d/%d/%s" % [bm.transparency, bm.shading_mode, bm.billboard_mode, bm.blend_mode, bm.albedo_texture != null]
				elif mat is ShaderMaterial:
					mk = str((mat as ShaderMaterial).shader.get_rid().get_id()) if (mat as ShaderMaterial).shader else mk
				var key := "%s|%s|%s" % [mk, mm, lit]
				if seen.has(key):
					continue
				seen[key] = true
				_warm.append([mat, mesh if mm else null, lit])
	surface.visible = false
	_warm_on = true
	_warm_t = Time.get_ticks_usec()
	if not atmo:
		set_exit_fade(1.0)
	var lamp := OmniLight3D.new()
	lamp.omni_range = 6.0
	lamp.light_cull_mask = WARM_LAYER_LIT
	lamp.shadow_enabled = false
	cam.add_child(lamp)
	lamp.position = Vector3(0, 0, -1.0)
	_warm_nodes.append(lamp)


func _tick_warm(atmo: bool) -> void:
	# once per drawn frame: two physics steps in one frame would take the quads away before they are drawn
	if Engine.get_process_frames() == _warm_frame:
		return
	_warm_frame = Engine.get_process_frames()
	var cam := get_viewport().get_camera_3d()
	var now := Time.get_ticks_usec()
	var slow := now - _warm_t > 40000 or _warm_nodes.size() <= 1   # one at a time until a frame comes back fast
	if now - _warm_t > 300000 and _warm_nodes.size() > 1:
		var names: Array[String] = []
		for i in range(1, _warm_nodes.size()):
			var mt := (_warm_nodes[i] as GeometryInstance3D).material_override
			names.append("%s%s" % [mt.resource_name if mt.resource_name != "" else mt.get_class(), "(mm)" if _warm_nodes[i] is MultiMeshInstance3D else ""])
		print("warm-up: %d ms for %s" % [(now - _warm_t) / 1000, ", ".join(names)])
	_warm_t = now
	for i in range(_warm_nodes.size() - 1, 0, -1):   # [0] is the lamp
		_warm_nodes[i].queue_free()
		_warm_nodes.remove_at(i)
	if _warm.is_empty() or cam == null:
		_end_warm()
		if not atmo:
			set_exit_fade(0.0)
		return
	for k in (1 if slow else 3):
		if _warm.is_empty():
			break
		var it: Array = _warm.pop_front()
		var node: GeometryInstance3D
		if it[1] != null:
			var m := MultiMesh.new()
			m.transform_format = MultiMesh.TRANSFORM_3D
			m.use_colors = true
			m.mesh = it[1]
			m.instance_count = 1
			m.set_instance_transform(0, Transform3D(Basis().scaled(Vector3.ONE * 0.002), Vector3.ZERO))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = m
			node = mmi
		else:
			var q := QuadMesh.new()
			q.size = Vector2(0.03, 0.03)
			var mi := MeshInstance3D.new()
			mi.mesh = q
			node = mi
		node.material_override = it[0]
		node.layers = WARM_LAYER_LIT if it[2] else WARM_LAYER
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cam.add_child(node)
		node.position = Vector3((k - 2.5) * 0.04, 0.0, -1.0)
		_warm_nodes.append(node)


func _end_warm() -> void:
	for n in _warm_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_warm_nodes.clear()
	_warm.clear()
	if _warm_on and surface:
		surface.visible = true
	_warm_on = false


## The first frames after a big change, in ms (shader compiles and uploads show up here).
func _log_frames(tag: String) -> void:
	var out: Array[String] = []
	var t := Time.get_ticks_usec()
	for i in 6:
		await get_tree().process_frame
		var n := Time.get_ticks_usec()
		out.append(str((n - t) / 1000))
		t = n
	print("%s: first frames %s ms" % [tag, ", ".join(out)])


## Climb out: back to space above the spaceport, nose up, moving away from the planet.
func leave_surface(flyby := false) -> void:
	if surface == null:
		return
	var sp := surface.port
	_drop_surface()
	var up := sp.up
	var pt := true_pos(sp) + up * (sp.planet_radius() * 0.12 + 300.0)
	player.global_position = to_global_from_true(pt)
	var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	player.global_basis = Basis.looking_at(up, side)
	player.velocity = up * 160.0
	player.autopilot = ""
	player.throttle_target = 0.6
	recenter(true)
	update_far(0.0)
	nav_target = null
	# 0.2.50: out into the black: a last jolt, the fly-by shot over the planet left below, the view eases back
	_set_plasma(0.0)
	Game.rumble(0.8, 0.35)
	Sfx.play("undock", -6.0, 0.8)
	if flyby:
		player.cine_flyby()
	var tw := player.create_tween()
	tw.tween_property(player, "fov_add", 0.0, 2.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	Game.notify(_t("orbit"), "info")


## The dark veil over the screen at the top of the climb (0..1); in orbit it clears by itself.
func set_exit_fade(a: float) -> void:
	a = clampf(a, 0.0, 1.0)
	_exit_fade.color.a = a
	_exit_fade.visible = a > 0.005


## Tear the surface down and bring the space part of the system back (also on a system reload or death down there).
## What to press for the dock / autoland command on this device (F, the A button, or the DOCK touch button).
func dock_key() -> String:
	if Game.use_touch() and not Game.pad_mode:
		return "«СТЫКОВКА»" if Game.lang() == "ru" else "DOCK"
	return "A" if Game.pad_mode else "F"


func _drop_surface() -> void:
	_end_warm()
	if surface == null:
		return
	surface.restore_env(env, sun)
	surface.queue_free()
	surface = null
	universe.position = _uni_saved
	universe.visible = true
	universe.process_mode = Node.PROCESS_MODE_INHERIT
	far.visible = true
	if star_sprite:
		star_sprite.visible = true
	if player and is_instance_valid(player) and player.get_parent() == self:
		player.reparent(universe, true)


func _physics_surface(dt: float) -> void:
	surface.tick(dt, player)
	_combat = maxf(0.0, _combat - dt)
	Game.tick_market(dt)
	if not player.dead and surface:
		Net.send_state(true_pos(surface.port) if is_instance_valid(surface.port) else Vector3.ZERO, Quaternion.IDENTITY,
			Vector3.ZERO, player.shield, player.hull, true, 0.0)


func _tick_tutorial() -> void:
	if not _tutorial_active():
		return
	var step := str(Game.state.get("tutorial", "undock"))
	match step:
		"undock":
			var st := stations[0]
			if player.global_position.distance_to(st.slot_transform().origin) > 700.0:
				Game.state["tutorial"] = "beacon"
				Game.notify(_tut_line("beacon"), "tutorial")
		"beacon":
			if markers.has("tutorial_beacon") and to_global_from_true(markers["tutorial_beacon"]).distance_to(player.global_position) < 1600.0:
				Game.state["tutorial"] = "target"
				Game.notify(_tut_line("target"), "tutorial")
				_spawn_drone()
		"target":
			if tutorial_drone == null or not is_instance_valid(tutorial_drone):
				_spawn_drone()


func _spawn_drone() -> void:
	if sys_id != 0 or not markers.has("tutorial_target"):
		return
	var ai := spawn_ai_near("drone", "drone", markers["tutorial_target"])
	ai.set_drone()
	tutorial_drone = ai


func _tut_line(step: String) -> String:
	for s in Game.tutorial_data.get("steps", []):
		if str(s["id"]) == step:
			return str(s["ru" if Game.lang() == "ru" else "en"])
	return ""


# ------------------------------------------------------------------ the law
# Attacking a lawful pilot or ship in core/frontier space makes the player wanted (online the server decides it for
# PvP). While wanted outside wild space, local patrols turn on the player and a Confederation squad warps in next
# to them (3 ships in the core, 2 on the frontier), interdicting cruise; if the player outruns it, another follows.
# Wanted is cleared when the player is shot down, pays the fine at a station (the Bounties tab), finishes Marta's
# errand or destroys a pirate base (0.2.55).
const FINE := 5000


func make_wanted() -> void:
	if bool(Game.state.get("wanted", false)) or int(sys.get("security", 2)) >= 2:
		return
	Game.state["wanted"] = true
	Game.notify(_t("wanted"), "danger")


## The law lets the pilot go: why = "fine" | "marta" | "base". Online the relay clears the PvP wanted flag too.
## Returns false if the pilot was not wanted.
func pardon(why: String) -> bool:
	if not bool(Game.state.get("wanted", false)):
		return false
	Game.state["wanted"] = false
	_lawful_hits = 0.0
	_squad_due = -1.0
	Net.send_pardon()
	Game.notify(_t("pardon_" + why), "reward")
	return true


## A lawful ship in the middle of a fight with pirates: a patrol hunting them, or any pirate within 3 km of it or of
## the player. A hit on it is a stray shot, not an attack (0.2.55).
func friendly_fire(ai: AiShip) -> bool:
	if ai.mode == "hunt_pirates" or (ai.mode == "hunt" and is_instance_valid(ai.hunt) and ai.hunt is AiShip
			and (ai.hunt as AiShip).faction == "pirate"):
		return true
	for s in ships:
		if is_instance_valid(s) and not (s as Ship).dead and (s as AiShip).faction == "pirate":
			var at := (s as Node3D).global_position
			if at.distance_to(ai.global_position) < 3000.0 or at.distance_to(player.global_position) < 3000.0:
				return true
	return false


func law_active() -> bool:
	return bool(Game.state.get("wanted", false)) and int(sys.get("security", 2)) < 2 and docked_at == null \
		and player != null and not player.dead


func police_on_player() -> Array:
	var out: Array = []
	for s in ships:
		if is_instance_valid(s) and not (s as Ship).dead and (s as AiShip).faction == "police" \
				and (s as AiShip).mode == "hunt" and (s as AiShip).hunt == player:
			out.append(s)
	return out


func tick_law(dt: float) -> void:
	_squad_cd = maxf(0.0, _squad_cd - dt)
	_lawful_hits = maxf(0.0, _lawful_hits - dt / 20.0)
	_ff_note -= dt
	if not law_active():
		_squad_due = -1.0
		if not bool(Game.state.get("wanted", false)):
			for s in police_on_player():
				(s as AiShip).calm()
		return
	var chasers := police_on_player()
	for s in ships:
		if is_instance_valid(s) and (s as AiShip).faction == "police" and not chasers.has(s):
			(s as AiShip).provoked(player)
	if _squad_due >= 0.0:
		_squad_due -= dt
		if _squad_due <= 0.0:
			_squad_due = -1.0
			police_squad()
		return
	for s in chasers:
		if (s as Node3D).global_position.distance_to(player.global_position) < 12000.0:
			return
	if _squad_cd <= 0.0:
		_squad_due = randf_range(20.0, 30.0) if _squads == 0 else randf_range(8.0, 14.0)
		Game.notify(_t("squad_sent"), "danger")


func police_squad() -> void:
	var n := 3 if int(sys.get("security", 2)) == 0 else 2
	var d := randf_range(3000.0, 4500.0)
	if player.cruise > 0.1:
		player.drop_cruise(true)
		Game.notify(_t("interdict"), "danger")
		d = 2500.0
	for s in police_on_player():      # chasers left far behind are replaced by the new squad
		if (s as Node3D).global_position.distance_to(player.global_position) > 15000.0:
			ships.erase(s)
			s.queue_free()
	var dir := (player.forward() + Vector3(randf_range(-0.6, 0.6), randf_range(-0.3, 0.3), randf_range(-0.6, 0.6))).normalized()
	var base := true_pos(player) + dir * d
	for k in n:
		var ai := spawn_ai_near("police", "police", base + Vector3(k * 110.0, k * 35.0, -k * 80.0))
		ai.basis = Basis.looking_at((true_pos(player) - ai.position).normalized(), Vector3.UP)
		ai.provoked(player)
	_squads += 1
	_squad_cd = 45.0
	Game.notify(_t("squad"), "danger")
	Sfx.play("alarm", -2.0)
	mark_combat()


# ------------------------------------------------------------------ contraband (0.2.34)
## A police patrol near a pilot with banned cargo flies up and scans the hold for SCAN_TIME seconds, staying within
## SCAN_NEAR. Running from it (beyond SCAN_FLED) makes the pilot wanted; a finished scan confiscates the cargo and fines.
func _tick_scan(dt: float) -> void:
	if scan_ship and (not is_instance_valid(scan_ship) or scan_ship.dead or scan_ship.mode != "scan"):
		scan_ship = null
	if scan_ship == null:
		scan_frac = 0.0
		_scan_cd -= dt
		if _scan_cd > 0.0 or law_active() or Game.contraband_t(sys_id) == 0 or player.cruise > 0.1:
			return
		for s in ships:
			var ai := s as AiShip
			if is_instance_valid(ai) and not ai.dead and ai.faction == "police" and ai.mode == "patrol" \
					and ai.global_position.distance_to(player.global_position) < 3500.0:
				scan_ship = ai
				ai.mode = "scan"
				ai.hunt = player
				Game.notify(_t("scan_start"), "warn")
				Sfx.play("alarm", -10.0)
				return
		return
	var d := scan_ship.global_position.distance_to(player.global_position)
	if d > SCAN_FLED:
		Game.notify(_t("scan_fled"), "danger")
		make_wanted()
		scan_ship.provoked(player)
		scan_ship = null
		_scan_cd = 60.0
		return
	if d < SCAN_NEAR:
		scan_frac += dt / SCAN_TIME
	if scan_frac >= 1.0:
		var r := Game.confiscate(sys_id)
		if int(r[0]) > 0:
			Game.notify(_t("scan_caught") % [int(r[0]), int(r[1])], "danger")
			Sfx.play("alarm", -4.0)
		else:
			Game.notify(_t("scan_clean"), "info")
		scan_ship.mode = "patrol"
		scan_ship.hunt = null
		scan_ship = null
		scan_frac = 0.0
		_scan_cd = 150.0


## Station customs look into some holds at docking: in core space a third of them, on the frontier one in six.
func _customs() -> void:
	var n := Game.contraband_t(sys_id)
	if n == 0:
		return
	var ch := 0.33 if int(sys.get("security", 2)) == 0 else 0.16
	if scan_force or randf() < ch:
		var r := Game.confiscate(sys_id)
		Game.notify(_t("customs") % [int(r[0]), int(r[1])], "danger")
	else:
		Game.notify(_t("customs_pass"), "warn")


# ------------------------------------------------------------------ text
const TXT := {
	"pirates": ["Внимание: пираты на радаре!", "Warning: pirates on radar!"],
	"police": ["Патруль Конфедерации идёт на помощь", "Confederation patrol is responding"],
	"bounty": ["Пират уничтожен. Награда %d кр — получите на станции", "Pirate destroyed. Bounty %d cr - collect at a station"],
	"distress": ["Сигнал бедствия: разбитый грузовик в %s (метка SOS)", "Distress signal: a wrecked freighter %s away (SOS marker)"],
	"salvage": ["Обломки грузовика: %d контейнеров, груз — %s. Подберите их!", "Freighter wreck: %d containers of %s. Scoop them!"],
	"ace": ["На связи пиратский ас %s! Его голова дорого стоит", "Pirate ace %s is here - worth a fat bounty"],
	"ace_down": ["Ас %s сбит! Награда %d кр — получите на станции", "Ace %s destroyed! Bounty %d cr - collect at a station"],
	"hunt_here": ["Задание: ас %s где-то здесь — скоро появится", "Job: the ace %s is around here - they will show up soon"],
	"bounty_paid": ["Станция выплатила награды: %d кр", "Station paid bounties: %d cr"],
	"wanted": ["Вы атаковали мирный корабль — полиция вас разыскивает!", "You attacked a lawful ship - you are wanted!"],
	"squad_sent": ["Полиция выслала за вами наряд!", "The police have dispatched a squad after you!"],
	"squad": ["Патруль Конфедерации: заглушите двигатели и приготовьтесь к досмотру!", "Confederation patrol: cut your engines and prepare to be boarded!"],
	"picked": ["Подобран груз: %d т %s", "Cargo scooped: %d t %s"], "hold_full": ["Трюм полон", "Cargo hold full"],
	"interdict": ["Вас выдернули из маршевого режима!", "Interdicted - cruise dropped!"],
	"no_target": ["Выберите систему на карте", "Pick a system on the map"], "no_fuel": ["Не хватает топлива", "Not enough fuel"],
	"mass_station": ["Слишком близко к станции — отлетите на 9 км", "Too close to the station - move 9 km away"],
	"mass_station_jump": ["Слишком близко к станции для прыжка — отлетите на 5 км", "Too close to the station to jump - move 5 km away"],
	"mass_planet": ["Гравитация планеты мешает прыжку", "Planet gravity blocks the jump"],
	"mass_planet_cruise": ["Гравитация планеты мешает маршевому двигателю", "Planet gravity holds back the cruise drive"],
	"mass_enemy": ["Рядом враги — сначала оторвитесь", "Enemies nearby - get clear first"],
	"charging": ["Зарядка гипердвигателя: %s", "Charging hyperdrive: %s"], "arrived": ["Прибытие: %s", "Arrived: %s"],
	"atmo": ["Слишком близко к планете!", "Too close to the planet!"],
	"entry": ["Вход в атмосферу: %s", "Atmospheric entry: %s"],
	"approach": ["%s: заходите по глиссаде через голографические ворота. %s — автопосадка", "%s: fly down the glide path through the holo gates. %s - autoland"],
	"touchdown": ["Касание! Рулим в ангар", "Touchdown! Taxiing to the hangar"],
	"liftoff": ["Отрыв! Набор высоты — выход на орбиту на 2,6 км", "Liftoff! Climbing - orbit at 2.6 km"],
	"orbit": ["Вы на орбите", "You are in orbit"],
	"manual": ["Ручное управление. Выход на орбиту — на высоте 2,6 км", "Manual control. Orbit at 2.6 km up"],
	"ground_hit": ["Удар о землю!", "Ground impact!"],
	"land_off": ["Автопосадка выключена", "Autoland off"],
	"land_gates": ["Зайдите в ворота глиссады (последние 6 км) — тогда диспетчер посадит вас. Или купите стыковочный компьютер",
		"Fly into the glide-path gates (the last 6 km) and the tower will land you. Or buy a docking computer"],
	"land_on_pc": ["Стыковочный компьютер ведёт на посадку", "Docking computer is landing the ship"],
	"land_on_tower": ["Диспетчер космопорта ведёт вас на посадку", "Spaceport tower is guiding you down"],
	"port_far": ["Космопорт далеко — подлетите к планете ближе", "The spaceport is far - get closer to the planet"],
	"port_pc": ["Стыковочный компьютер: курс на космопорт", "Docking computer: heading for the spaceport"],
	"port_manual": ["Спуститесь в атмосферу планеты — диспетчер космопорта встретит вас на глиссаде. Или купите стыковочный компьютер",
		"Dive into the planet's atmosphere - the spaceport tower will meet you on the glide path. Or buy a docking computer"],
	"assist": ["Помощь в бою: половина награды, %d кр — получите на станции", "Combat assist: half the bounty, %d cr - collect at a station"],
	"coop_kill": ["%s добил вашего пирата", "%s finished off your pirate"],
	"outbreak": ["Новости: здесь пиратская вспышка — пиратов больше, награды ×1,5", "News: a pirate outbreak here - more pirates, bounties x1.5"],
	"scan_start": ["Полиция сканирует ваш трюм — держитесь ближе 1,8 км, не уходите", "Police are scanning your hold - stay within 1.8 km, don't run"],
	"ff": ["Осторожно: вы попали по патрулю — он бьётся с пиратами на вашей стороне", "Careful: you hit a patrol - it is fighting the pirates on your side"],
	"fine_due": ["Вы в розыске. Штраф %s можно заплатить во вкладке «Награды»", "You are wanted. Pay the %s fine on the Bounties tab"],
	"pardon_fine": ["Штраф уплачен — розыск снят", "Fine paid - you are no longer wanted"],
	"pardon_marta": ["Марта замолвила за вас словечко — розыск снят", "Marta put in a word for you - you are no longer wanted"],
	"pardon_base": ["Конфедерация благодарит за пиратскую базу — розыск снят", "The Confederation thanks you for the pirate base - you are no longer wanted"],
	"marta_pardon": [" И ещё: я поговорила с кем надо в полиции — розыск с тебя сняли. Только больше не стреляй по патрулям!",
		" And one more thing: I had a word with the police - you are no longer wanted. Just stop shooting at patrols!"],
	"scan_fled": ["Вы ушли от досмотра — полиция вас разыскивает!", "You ran from a police scan - you are wanted!"],
	"scan_caught": ["Досмотр: найдено %d т контрабанды — конфисковано, штраф %d кр", "Scan: %d t of contraband found - confiscated, fined %d cr"],
	"scan_clean": ["Досмотр окончен: нарушений нет. Счастливого пути", "Scan complete: all clear. Fly safe"],
	"customs": ["Таможня станции: %d т контрабанды конфисковано, штраф %d кр", "Station customs: %d t of contraband confiscated, fined %d cr"],
	"customs_pass": ["Таможня не стала досматривать ваш трюм. Чёрный рынок — на вкладке «Рынок»", "Customs waved you through. The black market is on the Market tab"],
}


func _t(k: String) -> String:
	var v: Array = TXT.get(k, [k, k])
	return v[0] if Game.lang() == "ru" else v[1]
