class_name PlayerShip
extends Ship
## The player's ship: cockpit camera, input (mouse virtual stick, keyboard, gamepad, touch, gyro),
## target lock, aim assist, energy pips, cruise, docking computer / slot spin assist, launch.

var cam: Camera3D
var cockpit: Node3D
var input_vec := Vector3.ZERO           # pitch, yaw, roll (-1..1)
var throttle_target := 0.5
var lock := 0.0                         # 0..1 lock progress on `target`
var locked := false
var autopilot := ""                     # "", "dock", "launch"
var docked_station: Station = null
var touch: Dictionary = {"stick": Vector2.ZERO, "fire": false, "throttle": -1.0}
var gyro_on := true
var _shake := 0.0
var _launch_t := 0.0
var _lock_beep := 0.0
var _cruise_want := false
var _ap_station: Station = null
var _ap_final := false
var aim_dir := Vector3.FORWARD
var lead_pos := Vector3.ZERO
var has_lead := false
var _was_overheated := false
var hand_input := 0.0                    # deliberate stick: keys, gamepad, touch (not the resting mouse, not tilt)
var auto_input := false                  # autotest drives input directly
var third_person := false               # the chase camera behind the ship (Game.settings "third_person")
var _cam_eye := Transform3D()           # the cockpit camera's place
var fov_add := 0.0                      # 0.2.50: wider (speed) or narrower view on top of the 75 degrees: climb out, jump
var _cine_t := -1.0                     # 0.2.50: the fly-by shot from outside after the climb out (seconds in, -1 = off)
var _cine_len := 0.0
var _tp_swing := Vector2.ZERO           # the chase camera lags into turns (smoothed yaw, pitch)
## The cockpit (and the camera with it) is pitched down a little, so the ship's nose - the reticle, where the lasers
## go and where the ship flies - sits higher on the canopy glass instead of on the dashboard edge.
const AIM_PITCH_DEG := 10.0


func _on_paint() -> void:
	apply_paint(Game.paint())


func setup_player() -> void:
	setup_ship(Game.state.get("ship", "sparrow"), "player")
	apply_paint(Game.paint())
	if not Game.paint_changed.is_connected(_on_paint):
		Game.paint_changed.connect(_on_paint)
	model.visible = false
	max_speed = Game.stat("speed")
	max_shield = Game.stat("shield")
	max_hull = Game.stat("hull")
	max_energy = Game.stat("energy")
	shield = max_shield
	hull = clampf(float(Game.state.get("hull", max_hull)), 1.0, max_hull)
	energy = max_energy
	missiles = int(Game.state.get("missiles", 0))
	drift = 0.9
	accel = 120.0
	var eye := model.find_child("COCKPIT_eye", true, false) as Node3D
	var eye_t := Transform3D(Basis(), Vector3(0, 1.6, -1.3))
	if eye:
		eye_t = Transform3D(Basis(), to_local(eye.global_position))
	cam = Camera3D.new()
	cam.near = 0.35   # nothing of the cockpit in view is closer than 0.4 m; a larger near = finer depth
	cam.far = 120000.0
	cam.fov = 75.0
	_cam_eye = eye_t * Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(AIM_PITCH_DEG)), Vector3.ZERO)
	cam.transform = _cam_eye
	add_child(cam)
	cam.current = true
	cockpit = (load("res://assets/ships/cockpit_sparrow.gltf") as PackedScene).instantiate()
	cam.add_child(cockpit)
	for mi in cockpit.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi as MeshInstance3D).layers = 1
	for l in cockpit.find_children("*", "OmniLight3D", true, false):
		(l as OmniLight3D).omni_range = 2.6
		(l as OmniLight3D).light_energy = 0.3
		(l as OmniLight3D).position = Vector3(0, 0.35, 0.15)   # above and behind the eye: no hot spot on the bezels
		(l as OmniLight3D).light_color = Color(1.0, 0.9, 0.78)
	# tame the button/lamp bloom and the normal-map sparkle of the worn metal
	for mi in cockpit.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for si in m3.mesh.get_surface_count():
			var mat := m3.get_active_material(si)
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				if bm.resource_name.begins_with("EMIT"):
					bm.emission_energy_multiplier = 1.6
				elif bm.normal_enabled:
					bm.normal_scale = 0.5
	set_cockpit_alarm(false)


func set_cockpit_alarm(on: bool) -> void:
	for mi in cockpit.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var mat := m.get_active_material(s)
			if mat is BaseMaterial3D and mat.resource_name.begins_with("EMITANIM_alarm"):
				(mat as BaseMaterial3D).emission_energy_multiplier = (4.0 + 3.0 * sin(Time.get_ticks_msec() * 0.012)) if on else 0.15


# ------------------------------------------------------------------ docking
func dock_lock(st: Station) -> void:
	docked_station = st
	autopilot = ""
	velocity = Vector3.ZERO
	throttle = 0.0
	throttle_target = 0.0
	cruise = 0.0
	var pt := st.pad_transform()
	global_transform = Transform3D(pt.basis, pt.origin + pt.basis.y * 2.0)
	shield = max_shield
	missiles = int(Game.state.get("missiles", missiles))
	refresh_stats()


func refresh_stats() -> void:
	max_speed = Game.stat("speed")
	max_shield = Game.stat("shield")
	max_hull = Game.stat("hull")
	max_energy = Game.stat("energy")
	hull = clampf(float(Game.state.get("hull", max_hull)), 1.0, max_hull)
	missiles = int(Game.state.get("missiles", 0))


func undock_from(st: Station) -> void:
	docked_station = null
	refresh_stats()
	if st is Spaceport and World.inst.surface:
		# 0.2.36: out of the hangar and down the runway (PlanetSurface.drive), then the climb to orbit
		autopilot = "takeoff"
		World.inst.surface.takeoff_phase = 0
		velocity = Vector3.ZERO
		throttle = 0.1
		throttle_target = 0.1
		return
	autopilot = "launch"
	_launch_t = 0.0
	_ap_station = st
	global_basis = Basis.looking_at(st.axis_out(), st.spinner.global_basis.y)
	velocity = st.axis_out() * 60.0
	throttle = 0.4
	throttle_target = 0.4


# ------------------------------------------------------------------ main loop
var fab_t := 0.0   # missile fabricator (Corvette, Titan): seconds into the current missile


## The big ships make their own missiles in flight, one every `missile_fab` seconds, up to the racks' size.
func _tick_fab(dt: float) -> void:
	var period := Game.ship_mod("missile_fab", 0.0)
	if period <= 0.0 or missiles >= int(Game.stat("missile_slots")):
		fab_t = 0.0
		return
	fab_t += dt
	if fab_t >= period:
		fab_t = 0.0
		missiles += 1
		Game.notify(("Завод собрал ракету: %d" if Game.lang() == "ru" else "Fabricator built a missile: %d") % missiles, "info")


func _physics_process(dt: float) -> void:
	if dead:
		return
	if docked_station:
		var pt := docked_station.pad_transform()
		global_transform = Transform3D(pt.basis, pt.origin + pt.basis.y * 2.0)
		Sfx.set_engine(0.0, false, false)
		return
	_read_input(dt)
	if autopilot != "dock":
		drift = 0.9
	var surf := World.inst.surface
	if surf:
		# 0.2.36: on a planet. The stick takes the ship back from the autoland / the climb (not while on the ground).
		if autopilot in ["land", "takeoff"] and not auto_input and hand_input > 0.35 and not (autopilot == "takeoff" and surf.takeoff_phase == 0):
			Game.notify(World.inst._t("land_off" if autopilot == "land" else "manual"), "info")
			autopilot = ""
		if surf.drive(self, dt):
			tick_systems(dt)
			Game.state["hull"] = hull
			Sfx.set_engine(throttle, false, true)
			_tick_shake(dt)
			_tick_view(dt)
			return
		if autopilot in ["land", "takeoff"]:
			surf.guide(self, dt)
	elif autopilot == "launch":
		_launch(dt)
	elif autopilot == "dock":
		_dock_autopilot(dt)
	elif autopilot == "port":
		_port_autopilot(dt)
	else:
		_spin_assist(dt)
	_tick_cruise(dt)
	_aim_and_fire(dt)
	tick_systems(dt)
	_tick_fab(dt)
	fly(dt, input_vec.x, input_vec.y, input_vec.z, throttle_target)
	Game.state["missiles"] = missiles
	Game.state["hull"] = hull
	Sfx.set_engine(throttle, cruise > 0.5, true)
	_tick_shake(dt)
	_tick_view(dt)
	if overheated and not _was_overheated:
		Sfx.play("warning")
	_was_overheated = overheated


func _read_input(dt: float) -> void:
	hand_input = 0.0
	if auto_input:
		input_vec = Vector3.ZERO   # the autotest steers by setting the basis directly
		return
	if World.inst.in_tunnel:
		input_vec = Vector3.ZERO
		return
	var sens := float(Game.settings.get("sensitivity", 1.0))
	var inv := -1.0 if bool(Game.settings.get("invert_y", false)) else 1.0
	var p := Input.get_axis("pitch_down", "pitch_up")
	var y := Input.get_axis("yaw_left", "yaw_right")
	var r := Input.get_axis("roll_left", "roll_right")
	var hand := Vector2(p, y)
	# mouse virtual stick (desktop): offset from the screen centre
	var vp := get_viewport().get_visible_rect().size
	var mp := get_viewport().get_mouse_position()
	var mouse_in := mp.x >= 0.0 and mp.y >= 0.0 and mp.x <= vp.x and mp.y <= vp.y
	# the gamepad in hand (pad_mode): a mouse left off-centre must not steer; moving it switches it back on
	if Main.mouse_flight and not ChatPanel.is_open and Game.mouse_steering() and not Game.pad_mode and mouse_in and DisplayServer.window_is_focused():
		var m := mp - reticle_screen()
		var full := vp.y * 0.32
		var dz := vp.y * 0.03
		var mv := Vector2(m.x, m.y)
		if mv.length() > dz:
			mv = mv.normalized() * (mv.length() - dz) / full
			y += clampf(mv.x, -1, 1)
			p += clampf(-mv.y, -1, 1) * inv
	# gamepad: the left stick steers like the touch stick (stick up = nose up, the invert setting flips it), with a
	# touch of roll into the turn; the right stick rolls (x) and moves the throttle (y)
	var ls := Input.get_vector("stick_left", "stick_right", "stick_up", "stick_down", 0.15)
	if ls != Vector2.ZERO:
		ls = ls * ls.length()   # finer aim near the centre
		y += ls.x
		r += ls.x * 0.3
		p += -ls.y * inv
		hand += Vector2(-ls.y, ls.x)
	r += Input.get_axis("stick_roll_left", "stick_roll_right")
	var thr := Input.get_axis("stick_throttle_down", "stick_throttle_up")
	if absf(thr) > 0.2:
		throttle_target = clampf(throttle_target + thr * dt * 0.8, 0.0, 1.0)
	# touch stick: x = yaw + a bit of roll, y = pitch
	var ts: Vector2 = touch["stick"]
	if ts != Vector2.ZERO:
		y += ts.x
		r += ts.x * 0.35
		p += -ts.y * inv
		hand += Vector2(-ts.y, ts.x)
	hand_input = hand.length()
	if Game.use_touch() and bool(Game.settings.get("gyro", true)):
		var g := Input.get_gyroscope()
		p += clampf(g.x * 0.35, -0.3, 0.3)
		y += clampf(-g.y * 0.35, -0.3, 0.3)
	input_vec = Vector3(clampf(p * sens, -1, 1), clampf(y * sens, -1, 1), clampf(r, -1, 1))
	if Input.is_action_pressed("throttle_up"):
		throttle_target = minf(1.0, throttle_target + dt * 0.7)
	if Input.is_action_pressed("throttle_down"):
		throttle_target = maxf(0.0, throttle_target - dt * 0.7)
	if float(touch["throttle"]) >= 0.0:
		throttle_target = float(touch["throttle"])


## One-shot commands come as unhandled events, not polled: a gamepad A / OK that a menu button took (Resume, LAUNCH,
## the map's jump) must not also dock the ship on the next physics frame. Trigger axes count once per pull.
func _unhandled_input(e: InputEvent) -> void:
	if auto_input or dead or docked_station or World.inst == null or World.inst.in_tunnel:
		return
	if e is InputEventMouseMotion or e is InputEventScreenDrag:
		return
	for a in ["cruise", "target", "missile", "dock", "jump", "pip_shields", "pip_engines", "pip_weapons", "pip_reset", "view"]:
		if e.is_action_pressed(a) and Input.is_action_just_pressed(a):
			match a:
				"cruise": toggle_cruise()
				"target": cycle_target()
				"missile": launch_missile()
				"dock": request_dock()
				"jump": World.inst.start_jump(int(Game.state.get("jump_target", -1)))
				"pip_shields": add_pip(0)
				"pip_engines": add_pip(1)
				"pip_weapons": add_pip(2)
				"pip_reset": reset_pips()
				"view": toggle_view()


## Where the ship's nose is on the screen (the reticle).
func reticle_screen() -> Vector2:
	if cam == null or not cam.is_inside_tree():
		return get_viewport().get_visible_rect().size * 0.5
	return cam.unproject_position(cam.global_position + forward() * 1000.0)


func reset_pips() -> void:
	pips = Vector3(2, 2, 2)
	Sfx.play("ui_click")


func add_pip(i: int) -> void:
	if pips[i] >= 4:
		return
	pips[i] += 1
	for k in 3:
		if k != i and pips[k] > 0 and pips.x + pips.y + pips.z > 6:
			pips[k] -= 1
			if pips.x + pips.y + pips.z <= 6:
				break
	Sfx.play("ui_click")


# ------------------------------------------------------------------ cruise
func toggle_cruise() -> void:
	if _cruise_want or cruise > 0.0:
		drop_cruise(false)
		return
	var ml := World.inst.mass_lock()
	if ml != "":
		Game.notify(World.inst._t(cruise_lock_key(ml)), "warn")
		Sfx.play("warning")
		return
	_cruise_want = true
	Sfx.play("cruise_on")
	Game.rumble(0.3, 0.12)


## The line for a cruise drive held back by `ml` (mass_lock): a planet holds the drive, not "the jump" (0.2.50).
static func cruise_lock_key(ml: String) -> String:
	return "mass_planet_cruise" if ml == "planet" else "mass_" + ml


func drop_cruise(forced: bool) -> void:
	_cruise_want = false
	if forced and cruise > 0.2:
		velocity = forward() * max_speed
		_shake = 0.6
		Game.rumble(0.6, 0.25)


func _tick_cruise(dt: float) -> void:
	if _cruise_want:
		var ml := World.inst.mass_lock()
		if ml != "":
			drop_cruise(true)
			Game.notify(World.inst._t(cruise_lock_key(ml)), "warn")
		else:
			cruise = minf(1.0, cruise + dt * 0.5)
	else:
		cruise = maxf(0.0, cruise - dt * 1.5)
		if cruise <= 0.0 and velocity.length() > max_speed * 1.5:
			velocity = velocity.normalized() * max_speed * 1.5


# ------------------------------------------------------------------ targeting, lock, firing
func hostiles() -> Array:
	var out: Array = []
	for s in World.inst.ships:
		if is_instance_valid(s) and not (s as Ship).dead:
			out.append(s)
	for r in World.inst.remotes.values():
		if is_instance_valid(r):
			out.append(r)
	return out


func cycle_target() -> void:
	var cand: Array = []
	for s in hostiles():
		var to: Vector3 = (s as Node3D).global_position - global_position
		if to.length() < 15000.0:
			cand.append([forward().angle_to(to.normalized()) + (0.0 if s.hostile_to_player() else 1.0), s])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	if cand.is_empty():
		target = null
		return
	var idx := 0
	for i in cand.size():
		if cand[i][1] == target:
			idx = (i + 1) % cand.size()
	target = cand[idx][1]
	lock = 0.0
	locked = false
	Sfx.play("ui_click")


func _auto_target() -> void:
	if target and is_instance_valid(target) and not (target as Ship).dead:
		return
	target = null
	var best := 0.35
	for s in hostiles():
		if not s.hostile_to_player() and (s as Ship).faction != "drone":
			continue
		var to: Vector3 = (s as Node3D).global_position - global_position
		if to.length() > 6000.0:
			continue
		var a := forward().angle_to(to.normalized())
		if a < best:
			best = a
			target = s
	lock = 0.0
	locked = false


func assist_strength() -> float:
	if not bool(Game.settings.get("aim_assist", true)):
		return 0.0
	if Game.use_touch():
		return 0.7
	if Game.pad_mode:
		return 0.45
	return 0.2


func _aim_and_fire(dt: float) -> void:
	if World.inst.surface:
		has_lead = false
		return
	_auto_target()
	aim_dir = forward()
	has_lead = false
	if target and is_instance_valid(target):
		var spd := 1700.0
		lead_pos = Ship.lead_point(global_position, velocity, target, spd)
		has_lead = true
		var to_lead := (lead_pos - global_position).normalized()
		var ang := rad_to_deg(forward().angle_to(to_lead))
		var dist := global_position.distance_to(target.global_position)
		var lock_time := 1.5 if (target as Ship).ship_id == "pirate_interceptor" else 1.0
		if ang < 9.0 and dist < 3500.0:
			lock = minf(1.0, lock + dt / lock_time)
		else:
			lock = maxf(0.0, lock - dt * 0.8)
		if lock >= 1.0 and not locked:
			locked = true
			Sfx.play("lock_on")
		elif lock < 0.6 and locked:
			locked = false
		if lock > 0.0 and not locked:
			_lock_beep -= dt
			if _lock_beep <= 0.0:
				_lock_beep = 0.35 - 0.25 * lock
				Sfx.play("lock_beep", -10.0)
		var asst := assist_strength()
		if locked and ang < 5.0:
			aim_dir = forward().slerp(to_lead, asst).normalized()
			if Game.use_touch() or asst >= 0.45:
				# the reticle "sticks": a gentle nudge of the nose toward the lead point
				var lp := global_basis.inverse() * to_lead
				input_vec.x += clampf(-lp.y * 2.0, -0.25, 0.25) * asst
				input_vec.y += clampf(lp.x * 2.0, -0.25, 0.25) * asst
	else:
		lock = 0.0
		locked = false
	var want_fire := Input.is_action_pressed("fire") or bool(touch["fire"])
	if auto_input:
		want_fire = bool(touch["fire"])
	elif ChatPanel.is_open and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_key_pressed(KEY_SPACE):
		want_fire = bool(touch["fire"])     # the click picks a phrase
	if want_fire and cruise <= 0.05 and autopilot == "" and not World.inst.in_tunnel:
		fire_lasers(aim_dir)


func launch_missile() -> void:
	if missiles <= 0:
		Game.notify(Game.t("missiles") + ": 0", "warn")
		return
	if not locked or target == null:
		Game.notify("Нет захвата цели" if Game.lang() == "ru" else "No target lock", "warn")
		Sfx.play("warning")
		return
	fire_missile(target)


# ------------------------------------------------------------------ damage & death
func take_damage(amount: float, by: Node, at: Vector3, collision := false) -> void:
	super.take_damage(amount, by, at, collision)
	_shake = minf(1.0, _shake + amount * 0.03)
	# 0.2.50: felt in the hands: a missile (60) or a ram gives a long hard jolt, laser bolts a short tick each
	if amount >= 35.0:
		Game.rumble(1.0, clampf(0.25 + amount / 200.0, 0.3, 0.6))
	else:
		Game.rumble_every("hit", 0.12, clampf(0.25 + amount / 40.0, 0.25, 0.8), 0.07)
	if hull < max_hull * 0.35:
		Sfx.play("alarm", -8.0)
	Sfx.play("shield_hit" if shield > 0.0 else "hull_hit", -2.0)
	if by and (by is AiShip or by is RemoteShip):
		World.inst.mark_combat()


func die(killer: Node) -> void:
	if dead:
		return
	dead = true
	# a hostile who hit us in the last 15 s gets the kill (ramming a rock mid-fight is still their win)
	var recent := is_instance_valid(last_attacker) and Time.get_ticks_msec() - last_attacked_ms < 15000
	var by: Node = killer if is_instance_valid(killer) else (last_attacker if recent else null)
	var was_wanted := bool(Game.state.get("wanted", false))
	if by == null:
		World.inst.death_cause = "crash"     # asteroid, station, planet: rescuers, not pirates
	else:
		World.inst.death_cause = "police" if (by is AiShip and (by as AiShip).faction == "police") \
			or (was_wanted and by is RemoteShip) else "pirates"
	if by != null:
		Game.state["wanted"] = false      # the law is satisfied (online the server clears it too)
	if is_instance_valid(last_attacker) and last_attacker is RemoteShip:
		Net.send_died((last_attacker as RemoteShip).net_id)
	else:
		Net.send_died(-1)
	World.inst.fx.explosion(global_position + forward() * 30.0, 50.0)
	Game.rumble(1.0, 0.8)
	Sfx.set_engine(0, false, false)
	World.inst.player_died.emit()


func _tick_shake(dt: float) -> void:
	_shake = maxf(0.0, _shake - dt * 1.6)
	var s := _shake * _shake * 0.06 + cruise * 0.004
	cam.h_offset = randf_range(-s, s)
	cam.v_offset = randf_range(-s, s)
	cam.fov = clampf(75.0 + fov_add, 50.0, 125.0)
	set_cockpit_alarm(World.inst.in_combat() or hull < max_hull * 0.3)


## Cockpit <-> camera behind the ship. The choice is a setting, so it stays across jumps and restarts.
func toggle_view() -> void:
	Game.settings["third_person"] = not bool(Game.settings.get("third_person", false))
	Game.save_settings()
	Sfx.play("ui_click")


## Outside: the ship's own model is shown and the camera rides behind and above it, swinging a little into turns
## and pulling back on the cruise drive. It aims at a point far ahead, so the reticle stays near the centre.
func _tick_view(dt: float) -> void:
	var want := bool(Game.settings.get("third_person", false))
	if want != third_person:
		third_person = want
		model.visible = want
		cockpit.visible = not want
		_tp_swing = Vector2.ZERO
	var L := float(Game.SHIPS.get(ship_id, {}).get("length", 14.0))
	var normal := _cam_eye
	if third_person:
		_tp_swing = _tp_swing.lerp(Vector2(input_vec.y, input_vec.x), 1.0 - exp(-3.0 * dt))
		var pos := Vector3(-_tp_swing.x * L * 0.22, L * 0.38 - _tp_swing.y * L * 0.1, L * (1.35 + 0.35 * cruise))
		var look := Vector3(0.0, L * 0.12, -L * 6.0)
		normal = Transform3D(Basis.looking_at(look - pos, Vector3.UP), pos)
	if _cine_t < 0.0:
		cam.transform = normal
		return
	_tick_cine(dt, L, normal)


## 0.2.50: a fly-by after the climb out: the camera starts outside, ahead of the ship and above it, looking back past
## it at the planet it has just left, then swings round behind it and settles into the pilot's own view (the cockpit
## or the chase camera). A deliberate stick cuts it short.
func cine_flyby(length := 4.2) -> void:
	_cine_t = 0.0
	_cine_len = length


func _tick_cine(dt: float, L: float, normal: Transform3D) -> void:
	_cine_t += dt
	if hand_input > 0.5 and _cine_t < _cine_len - 0.7:
		_cine_t = _cine_len - 0.7   # the pilot wants the stick: swing home now
	var u := clampf(_cine_t / _cine_len, 0.0, 1.0)
	var e := smoothstep(0.0, 1.0, u)
	var ang := lerpf(deg_to_rad(28.0), PI, e)        # round the ship's up axis: from ahead to behind
	var r := lerpf(L * 3.4, L * 1.5, e)
	var pos := Vector3(sin(ang) * r, lerpf(L * 1.1, L * 0.45, e), -cos(ang) * r)
	var look := Vector3(0.0, -L * 0.15, L * 0.6).lerp(Vector3(0.0, L * 0.12, -L * 6.0), smoothstep(0.35, 0.9, u))
	var shot := Transform3D(Basis.looking_at(look - pos, Vector3.UP), pos)
	var b := smoothstep(0.7, 1.0, u)
	cam.transform = shot.interpolate_with(normal, b)
	var outside := third_person or b < 0.8
	model.visible = outside
	cockpit.visible = not outside
	if u >= 1.0:
		_cine_t = -1.0
		cam.transform = normal
		model.visible = third_person
		cockpit.visible = not third_person


# ------------------------------------------------------------------ docking computer, spin assist, launch
func request_dock() -> void:
	if World.inst.surface:
		World.inst.surface.request_land(self)
		return
	if autopilot == "dock" or autopilot == "port":
		autopilot = ""
		return
	var st := _nearest_station()
	if st is Spaceport:
		_request_port(st as Spaceport)
		return
	if st == null or st.global_position.distance_to(global_position) > 20000.0:
		Game.notify("Станция далеко — подлетите ближе 20 км" if Game.lang() == "ru" else "Station too far - get within 20 km", "warn")
		return
	if Game.stat("docking_computer") < 1.0 and not auto_input:
		# no computer: station traffic control takes over only right in front of the slot
		var mouth := st.slot_transform().origin
		var along := (global_position - mouth).dot(st.axis_out())
		var off := ((global_position - mouth) - st.axis_out() * along).length()
		if along < 0.0 or along > 3000.0 or off > 600.0:
			Game.notify("Подлетите к шлюзу: до 3 км перед щелью (зелёные и красные огни) — диспетчер заведёт вас внутрь. Или купите стыковочный компьютер." if Game.lang() == "ru" else
				"Fly to the slot: within 3 km in front of it (green/red lights) and traffic control will guide you in. Or buy a docking computer.", "warn")
			return
		autopilot = "dock"
		_ap_station = st
		_ap_final = true
		drop_cruise(false)
		Game.notify("Диспетчер станции ведёт вас к шлюзу" if Game.lang() == "ru" else "Station traffic control is guiding you in", "info")
		return
	autopilot = "dock"
	_ap_station = st
	_ap_final = false
	drop_cruise(false)
	Game.notify("Стыковочный компьютер включён" if Game.lang() == "ru" else "Docking computer engaged", "info")


## 0.2.36: the dock command near a planet with a spaceport. The docking computer flies there and down into the atmosphere (and
## then lands); without it the pilot dives in by hand and the tower meets them on the glide path.
func _request_port(sp: Spaceport) -> void:
	if sp.global_position.distance_to(global_position) > sp.planet_radius() * 4.0 + 20000.0:
		Game.notify(World.inst._t("port_far"), "warn")
		return
	if Game.stat("docking_computer") < 1.0 and not auto_input:
		Game.notify(World.inst._t("port_manual"), "warn")
		return
	autopilot = "port"
	_ap_station = sp
	_ap_final = false
	Game.notify(World.inst._t("port_pc"), "info")


func _port_autopilot(dt: float) -> void:
	var sp := _ap_station as Spaceport
	if sp == null or not is_instance_valid(sp):
		autopilot = ""
		return
	var high := sp.global_position + sp.up * sp.planet_radius() * 0.3
	if not _ap_final and global_position.distance_to(high) < 2500.0:
		_ap_final = true
	if not _ap_final:
		var goal := _detour(sp, high)
		var a := _steer_to(goal, sp.up, dt)
		throttle_target = 1.0 if a < 0.5 else 0.3
		var d_goal := global_position.distance_to(goal)
		if d_goal > 12000.0 and a < 0.2 and World.inst.mass_lock() == "":
			_cruise_want = true
		elif d_goal < 12000.0 or a > 0.4:
			_cruise_want = false
		return
	_cruise_want = false
	_steer_to(sp.global_position, sp.up, dt, 0.8)
	throttle_target = 0.8


func _nearest_station() -> Station:
	var nt = World.inst.nav_target
	if nt is Spaceport and is_instance_valid(nt):
		return nt
	var best: Station = null
	var bd := INF
	for st in World.inst.stations:
		if st is Spaceport:
			continue
		var d := st.global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = st
	# a spaceport only close to its planet, and when the nose points at it or it is much nearer than the station
	for st in World.inst.stations:
		if not st is Spaceport:
			continue
		var sp := st as Spaceport
		if sp.planet_center().distance_to(global_position) > sp.planet_radius() * 2.2:
			continue
		var d := sp.global_position.distance_to(global_position)
		var facing := forward().dot((sp.global_position - global_position).normalized()) > 0.866
		if facing or d < bd * 0.5:
			return sp
	return best


func _steer_to(point: Vector3, up: Vector3, dt: float, max_rate := 1.0) -> float:
	var to := (point - global_position).normalized()
	var lp := global_basis.inverse() * to
	input_vec.x = clampf(lp.y * 3.0, -max_rate, max_rate)
	input_vec.y = clampf(lp.x * 3.0, -max_rate, max_rate)
	if lp.z > 0.0:
		input_vec.y = 1.0 if lp.x >= 0.0 else -1.0
	var lu := global_basis.inverse() * up
	input_vec.z = clampf(-lu.x * 2.0, -0.6, 0.6)
	return forward().angle_to(to)


func _dock_autopilot(dt: float) -> void:
	var st := _ap_station
	if st == null or not is_instance_valid(st):
		autopilot = ""
		drift = 0.9
		return
	var app := st.approach_point(1800.0)
	var mouth := st.slot_transform().origin
	var ax := st.axis_out()
	var d_app := global_position.distance_to(app)
	var along := (global_position - mouth).dot(ax)
	var off_v := (global_position - mouth) - ax * along
	var axis_off := off_v.length()
	# final approach is sticky: once lined up we stay on it unless we drift far off the axis
	if _ap_final and (axis_off > 400.0 + maxf(along, 0.0) * 0.1 or along > 4000.0 or along < -20.0 and axis_off > 30.0):
		_ap_final = false
	if not _ap_final and (d_app < 300.0 or (along > 300.0 and along < 4000.0 and axis_off < 80.0 + along * 0.05)):
		_ap_final = true
	if not _ap_final:
		drift = 0.9
		var goal := _detour(st, app)
		var a := _steer_to(goal, Vector3.UP, dt)
		throttle_target = 1.0 if a < 0.5 else 0.3
		var d_goal := global_position.distance_to(goal)
		if d_goal > 12000.0 and a < 0.2 and World.inst.mass_lock() == "":
			_cruise_want = true
		elif d_goal < 12000.0 or a > 0.4:
			_cruise_want = false
		return
	_cruise_want = false
	# The docking computer fires the manoeuvring thrusters: sideways drift dies in ~0.3 s instead of ~1 s, so turning
	# onto the axis does not carry the ship into the slot walls.
	drift = 3.5
	var target_pt: Vector3
	var aligned := true
	if along > 30.0:
		# chase a point on the slot axis ahead of us: converges onto the axis before the mouth instead of cutting in
		# at an angle (the old version steered straight at the pad from wherever the final approach began)
		var lead := clampf(along * 0.45, 90.0, 700.0)
		target_pt = mouth + ax * maxf(along - lead, -40.0)
		var lat_v := (velocity - ax * velocity.dot(ax)).length()
		var cone := 6.0 + along * 0.05
		aligned = axis_off < cone and lat_v < 6.0 + along * 0.02 and forward().dot(-ax) > 0.985
	else:
		target_pt = st.pad_transform().origin
	_steer_to(target_pt, st.spinner.global_basis.y, dt, 0.6)
	_spin_assist(dt, true)
	var thr := clampf(global_position.distance_to(mouth) / 1400.0, 0.25, 0.7)
	if not aligned and along < 700.0:
		# not lined up close to the mouth: crawl (or stop) and fix it first
		thr = 0.05 if along < 250.0 else 0.15
	throttle_target = thr


## Route to `goal` around the station and around planets: if the straight line passes through one of them, aim at a
## point beside it first (repeated, so the new leg is checked too). A station behind a planet used to mean flying
## straight into the planet on the docking computer.
func _detour(st: Station, goal: Vector3) -> Vector3:
	var g := goal
	var p := global_position
	for i in 4:
		var hit := _first_block(st, p, g)
		if hit.is_empty():
			return g
		var c: Vector3 = hit[0]
		var r: float = hit[1]
		if p.distance_to(c) < r:
			# already inside a planet's safety shell: climb out while sliding round towards the goal
			var n := (p - c).normalized()
			var tan := (g - p) - n * (g - p).dot(n)
			if tan.length() < 1.0:
				tan = n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT)
			return p + n * 1500.0 + tan.normalized() * 3000.0
		var dir := (g - p).normalized()
		var closest := p + dir * (c - p).dot(dir)
		var side := closest - c
		if side.length() < 1.0:
			side = dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT)
		g = c + side.normalized() * r * 1.3
	return g


## The nearest sphere the straight line p -> g runs into: [centre, radius], or [] if the way is clear.
## The target station (unless we are already inside its radius) and every planet with a 1.2 km shell above the
## crash height (stations orbit at least 4 km up, so the shell never swallows a slot or its approach point).
func _first_block(st: Station, p: Vector3, g: Vector3) -> Array:
	var obs: Array = []
	if st.global_position.distance_to(p) >= (st.radius + 250.0) * 0.9:
		obs.append([st.global_position, st.radius + 250.0])
	for pl in World.inst.planets:
		obs.append([World.inst.to_global_from_true(pl.true_pos), pl.radius * 1.015 + 1200.0])
	var seg := g - p
	var l := seg.length()
	if l < 1.0:
		return []
	var dir := seg / l
	var best: Array = []
	var bt := INF
	for o in obs:
		var c: Vector3 = o[0]
		var r: float = o[1]
		if p.distance_to(c) < r:
			# inside a shell (planets only): it blocks only if the leg heads further down
			if dir.dot(c - p) > 0.0:
				return o
			continue
		var t := clampf((c - p).dot(dir), 0.0, l)
		if (p + dir * t).distance_to(c) < r and t < bt:
			bt = t
			best = o
	return best


func _spin_assist(dt: float, force := false) -> void:
	# near a slot and lined up with it: roll together with the station so the slot looks still
	for st in World.inst.stations:
		if st is Spaceport:
			continue
		var mouth := st.slot_transform().origin
		var rel := global_position - mouth
		var along := rel.dot(st.axis_out())
		if along < -260.0 or along > 1500.0:
			continue
		var off := (rel - st.axis_out() * along).length()
		if not force and (off > 160.0 or forward().dot(-st.axis_out()) < 0.85):
			continue
		rotate(st.axis_out(), -st.spin_rad_s * dt)
		if absf(input_vec.z) < 0.15:
			var lu := global_basis.inverse() * st.spinner.global_basis.y
			input_vec.z = clampf(-lu.x * 1.5, -0.5, 0.5)
		return


func _launch(dt: float) -> void:
	_launch_t += dt
	var st := _ap_station
	if st and is_instance_valid(st):
		input_vec = Vector3.ZERO
		throttle_target = 0.6
	if _launch_t > 3.5:
		autopilot = ""
