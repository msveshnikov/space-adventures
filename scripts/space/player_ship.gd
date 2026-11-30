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
var auto_input := false                  # autotest drives input directly


func setup_player() -> void:
	setup_ship(Game.state.get("ship", "sparrow"), "player")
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
	cam.near = 0.2
	cam.far = 120000.0
	cam.fov = 75.0
	cam.transform = eye_t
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
	global_transform = Transform3D(st.spinner.global_basis, pt.origin + st.spinner.global_basis.y * 2.0)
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
	autopilot = "launch"
	_launch_t = 0.0
	_ap_station = st
	global_basis = Basis.looking_at(st.axis_out(), st.spinner.global_basis.y)
	velocity = st.axis_out() * 60.0
	throttle = 0.4
	throttle_target = 0.4


# ------------------------------------------------------------------ main loop
func _physics_process(dt: float) -> void:
	if dead:
		return
	if docked_station:
		var pt := docked_station.pad_transform()
		global_transform = Transform3D(docked_station.spinner.global_basis, pt.origin + docked_station.spinner.global_basis.y * 2.0)
		Sfx.set_engine(0.0, false, false)
		return
	_read_input(dt)
	if autopilot == "launch":
		_launch(dt)
	elif autopilot == "dock":
		_dock_autopilot(dt)
	else:
		_spin_assist(dt)
	_tick_cruise(dt)
	_aim_and_fire(dt)
	tick_systems(dt)
	fly(dt, input_vec.x, input_vec.y, input_vec.z, throttle_target)
	Game.state["missiles"] = missiles
	Game.state["hull"] = hull
	Sfx.set_engine(throttle, cruise > 0.5, true)
	_tick_shake(dt)
	if overheated and not _was_overheated:
		Sfx.play("warning")
	_was_overheated = overheated


func _read_input(dt: float) -> void:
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
	# mouse virtual stick (desktop): offset from the screen centre
	var vp := get_viewport().get_visible_rect().size
	var mp := get_viewport().get_mouse_position()
	var mouse_in := mp.x >= 0.0 and mp.y >= 0.0 and mp.x <= vp.x and mp.y <= vp.y
	if not Game.use_touch() and Main.mouse_flight and mouse_in and DisplayServer.window_is_focused():
		var m := mp - vp * 0.5
		var full := vp.y * 0.32
		var dz := vp.y * 0.03
		var mv := Vector2(m.x, m.y)
		if mv.length() > dz:
			mv = mv.normalized() * (mv.length() - dz) / full
			y += clampf(mv.x, -1, 1)
			p += clampf(-mv.y, -1, 1) * inv
	# touch stick: x = yaw + a bit of roll, y = pitch
	var ts: Vector2 = touch["stick"]
	if ts != Vector2.ZERO:
		y += ts.x
		r += ts.x * 0.35
		p += -ts.y * inv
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
	if Input.is_action_just_pressed("cruise"):
		toggle_cruise()
	if Input.is_action_just_pressed("target"):
		cycle_target()
	if Input.is_action_just_pressed("missile"):
		launch_missile()
	if Input.is_action_just_pressed("dock"):
		request_dock()
	if Input.is_action_just_pressed("jump"):
		World.inst.start_jump(int(Game.state.get("jump_target", -1)))
	if Input.is_action_just_pressed("pip_shields"):
		add_pip(0)
	if Input.is_action_just_pressed("pip_engines"):
		add_pip(1)
	if Input.is_action_just_pressed("pip_weapons"):
		add_pip(2)
	if Input.is_action_just_pressed("pip_reset"):
		pips = Vector3(2, 2, 2)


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
		Game.notify(World.inst._t("mass_" + ml), "warn")
		Sfx.play("warning")
		return
	_cruise_want = true
	Sfx.play("cruise_on")


func drop_cruise(forced: bool) -> void:
	_cruise_want = false
	if forced and cruise > 0.2:
		velocity = forward() * max_speed
		_shake = 0.6


func _tick_cruise(dt: float) -> void:
	if _cruise_want:
		var ml := World.inst.mass_lock()
		if ml != "":
			drop_cruise(true)
			Game.notify(World.inst._t("mass_" + ml), "warn")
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
	if Input.get_connected_joypads().size() > 0 and Input.get_joy_axis(0, JOY_AXIS_RIGHT_X) != 0.0:
		return 0.45
	return 0.2


func _aim_and_fire(dt: float) -> void:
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
	if hull < max_hull * 0.35:
		Sfx.play("alarm", -8.0)
	Sfx.play("shield_hit" if shield > 0.0 else "hull_hit", -2.0)
	if by and (by is AiShip or by is RemoteShip):
		World.inst.mark_combat()


func die(killer: Node) -> void:
	if dead:
		return
	dead = true
	var by: Node = killer if is_instance_valid(killer) else (last_attacker if is_instance_valid(last_attacker) else null)
	var was_wanted := bool(Game.state.get("wanted", false))
	World.inst.death_cause = "police" if (by is AiShip and (by as AiShip).faction == "police") 		or (was_wanted and by is RemoteShip) else "pirates"
	Game.state["wanted"] = false      # the law is satisfied (online the server clears it too)
	if is_instance_valid(last_attacker) and last_attacker is RemoteShip:
		Net.send_died((last_attacker as RemoteShip).net_id)
	else:
		Net.send_died(-1)
	World.inst.fx.explosion(global_position + forward() * 30.0, 50.0)
	Sfx.set_engine(0, false, false)
	World.inst.player_died.emit()


func _tick_shake(dt: float) -> void:
	_shake = maxf(0.0, _shake - dt * 1.6)
	var s := _shake * _shake * 0.06 + cruise * 0.004
	cam.h_offset = randf_range(-s, s)
	cam.v_offset = randf_range(-s, s)
	set_cockpit_alarm(World.inst.in_combat() or hull < max_hull * 0.3)


# ------------------------------------------------------------------ docking computer, spin assist, launch
func request_dock() -> void:
	if autopilot == "dock":
		autopilot = ""
		return
	var st := _nearest_station()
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


func _nearest_station() -> Station:
	var best: Station = null
	var bd := INF
	for st in World.inst.stations:
		var d := st.global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = st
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
		return
	var app := st.approach_point(1800.0)
	var mouth := st.slot_transform().origin
	var d_app := global_position.distance_to(app)
	var along := (global_position - mouth).dot(st.axis_out())
	var axis_off := ((global_position - mouth) - st.axis_out() * along).length()
	# final approach is sticky: once lined up we stay on it unless we drift far off the axis
	if _ap_final and (axis_off > 400.0 or along > 4000.0):
		_ap_final = false
	if not _ap_final and (d_app < 400.0 or (along > 300.0 and axis_off < 120.0)):
		_ap_final = true
	if not _ap_final:
		var a := _steer_to(app, Vector3.UP, dt)
		throttle_target = 1.0 if a < 0.5 else 0.3
		if d_app > 12000.0 and a < 0.2 and World.inst.mass_lock() == "":
			_cruise_want = true
		elif d_app < 12000.0:
			_cruise_want = false
	else:
		_cruise_want = false
		var target_pt := st.pad_transform().origin
		_steer_to(target_pt, st.spinner.global_basis.y, dt, 0.6)
		_spin_assist(dt, true)
		throttle_target = clampf(global_position.distance_to(mouth) / 1400.0, 0.32, 0.7)


func _spin_assist(dt: float, force := false) -> void:
	# near a slot and lined up with it: roll together with the station so the slot looks still
	for st in World.inst.stations:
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
