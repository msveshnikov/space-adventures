class_name AiShip
extends Ship
## NPC ships: traders on lanes, police patrols, pirates (brawler / wingman_strafe / ace_tail from ai.json),
## the training drone. Simple steering (no navmesh) with a forward ray to dodge rocks and stations.

var mode := "idle"
var ai_speed := 100.0
var beh: Dictionary = {}
var path: Array = []
var path_i := 0
var loop := false
var dock_station: Station = null
var hunt: Node3D = null
var is_provoked := false
var _state := "run"
var _state_t := 0.0
var _jink := Vector2.ZERO
var _avoid_t := 0.0
var _avoid := Vector3.ZERO
var _drone_t := 0.0
var _home := Vector3.ZERO
var _think := 0.0
var net_n := -1                 # shared pirates: our number for this pirate in the room (-1 = not sent yet)
var net_dmg: Dictionary = {}    # shared pirates: damage done by other pilots, net id -> hp
var _nf_t := 0.0


func setup_ship(id: String, fac: String) -> void:
	super.setup_ship(id, fac)
	beh = Game.ai.get("behaviour", {}).get(id, {})
	drift = 1.6
	pips = Vector3(2, 2, 2)


func hostile_to_player() -> bool:
	return faction == "pirate" or (is_provoked and faction == "police")


func set_lane(pts: Array, start_t: float, st: Station) -> void:
	mode = "lane"
	path = pts
	dock_station = st
	var seg := clampi(int(start_t * (pts.size() - 1)), 0, pts.size() - 2)
	var f := start_t * (pts.size() - 1) - seg
	position = (pts[seg] as Vector3).lerp(pts[seg + 1], f)
	path_i = seg + 1
	basis = Basis.looking_at(((pts[path_i] as Vector3) - position).normalized(), Vector3.UP)
	velocity = -basis.z * ai_speed


func set_patrol(pts: Array, start_t: float) -> void:
	mode = "patrol"
	path = pts
	loop = true
	path_i = int(start_t * pts.size()) % pts.size()
	position = pts[path_i]
	path_i = (path_i + 1) % pts.size()


func set_hunt(t: Node3D) -> void:
	mode = "hunt"
	hunt = t
	target = t


func set_hunt_pirates() -> void:
	mode = "hunt_pirates"


func set_drone() -> void:
	mode = "drone"
	_home = position
	shield = 0.0
	max_shield = 0.0


func provoked(by: Node3D) -> void:
	if faction == "trader":
		mode = "flee"
		hunt = by
	elif faction == "police":
		is_provoked = true
		mode = "hunt"
		hunt = by
		target = by


func calm() -> void:
	# the player is no longer wanted: stand down and leave
	is_provoked = false
	target = null
	mode = "flee"


# ------------------------------------------------------------------ loop
func _physics_process(dt: float) -> void:
	if dead or World.inst == null or World.inst.player == null:
		return
	var w := World.inst
	_think -= dt
	var desired := Vector3.ZERO
	var thr := 0.6
	var fire_at: Node3D = null
	match mode:
		"lane":
			var r := _follow(dt)
			desired = r[0]
			thr = r[1]
		"patrol":
			var pir := _nearest_faction("pirate", float(beh.get("engage_km", 10)) * 1000.0)
			if pir:
				target = pir
				var r2 := _attack(pir, dt)
				desired = r2[0]
				thr = r2[1]
				fire_at = r2[2]
			else:
				var r3 := _follow(dt)
				desired = r3[0]
				thr = 0.5
		"hunt_pirates":
			var p2 := _nearest_faction("pirate", 25000.0)
			if p2:
				target = p2
				var r4 := _attack(p2, dt)
				desired = r4[0]
				thr = r4[1]
				fire_at = r4[2]
			else:
				desired = forward()
				thr = 0.4
		"hunt":
			if hunt == null or not is_instance_valid(hunt) or (hunt is Ship and (hunt as Ship).dead) or (hunt is PlayerShip and w.docked_at != null):
				var prey := _other_prey() if faction == "pirate" else null
				if prey:
					set_hunt(prey)
				else:
					mode = "flee"
			else:
				if hull < max_hull * float(beh.get("flee_hull", 0.2)) and faction == "pirate":
					mode = "flee"
				var foe: Node3D = hunt
				if faction == "police":
					# a pirate in the way is shot first
					var pir2 := _nearest_faction("pirate", 1500.0)
					if pir2 and pir2.global_position.distance_to(global_position) < hunt.global_position.distance_to(global_position):
						foe = pir2
				target = foe
				var r5 := _attack(foe, dt)
				desired = r5[0]
				thr = r5[1]
				fire_at = r5[2]
		"scan":
			# a police scan (0.2.34): hold station 400 m behind the pilot
			if hunt == null or not is_instance_valid(hunt) or (hunt is Ship and (hunt as Ship).dead):
				mode = "patrol"
			else:
				var spot: Vector3 = hunt.global_position + hunt.global_basis.z * 400.0
				var to_spot := spot - global_position
				if to_spot.length() > 120.0:
					desired = to_spot.normalized()
					thr = clampf(to_spot.length() / 900.0, 0.25, 1.0)
				else:
					desired = -hunt.global_basis.z
					thr = clampf((hunt as Ship).speed() / maxf(max_speed, 1.0), 0.0, 1.0)
		"flee":
			var away := forward()
			if hunt and is_instance_valid(hunt):
				away = (global_position - hunt.global_position).normalized()
			desired = away
			thr = 1.0
			boost_mult = 1.25
			if w.player.global_position.distance_to(global_position) > 22000.0:
				w.ships.erase(self)
				queue_free()
				return
		"drone":
			_drone_t += dt
			var home := w.to_global_from_true(_home)
			var tgt := home + Vector3(sin(_drone_t * 0.3) * 300.0, sin(_drone_t * 0.5) * 80.0, sin(_drone_t * 0.6) * 150.0)
			desired = (tgt - global_position).normalized()
			thr = 0.25
		_:
			desired = forward()
			thr = 0.3
	desired = _avoidance(desired, dt)
	var lp := global_basis.inverse() * desired
	var pitch := clampf(lp.y * 3.0, -1, 1)
	var yaw := clampf(lp.x * 3.0, -1, 1)
	if lp.z > 0.2:
		yaw = 1.0 if lp.x >= 0 else -1.0
	var roll := clampf(-yaw * 0.5, -1, 1)
	if _state == "jink":
		pitch = _jink.y
		yaw = _jink.x
	tick_systems(dt)
	fly(dt, pitch, yaw, roll, thr)
	if fire_at:
		_try_fire(fire_at, dt)


# ------------------------------------------------------------------ behaviours
func _follow(dt: float) -> Array:
	if path.is_empty():
		return [forward(), 0.3]
	var w := World.inst
	var p := w.to_global_from_true(path[path_i])
	var d := global_position.distance_to(p)
	if d < 400.0:
		path_i += 1
		if path_i >= path.size():
			if loop:
				path_i = 0
			elif mode == "lane":
				mode = "docking"
				return [forward(), 0.3]
		p = w.to_global_from_true(path[mini(path_i, path.size() - 1)])
	var thr := clampf(ai_speed / max_speed, 0.2, 1.0)
	if mode == "docking" or (mode == "lane" and path_i >= path.size()):
		return _dock_run()
	return [(p - global_position).normalized(), thr]


func _dock_run() -> Array:
	var st := dock_station
	if st == null or not is_instance_valid(st):
		return [forward(), 0.3]
	var mouth := st.slot_transform().origin
	var app := st.approach_point(1500.0)
	var rel := global_position - mouth
	var along := rel.dot(st.axis_out())
	var off := (rel - st.axis_out() * along).length()
	if along > 1400.0 or off > 150.0:
		return [(app - global_position).normalized(), 0.6]
	if global_position.distance_to(st.pad_transform().origin) < 80.0 or along < -60.0:
		World.inst.trader_docked(self)
		return [forward(), 0.0]
	return [(st.pad_transform().origin - global_position).normalized(), 0.35]


func _nearest_faction(fac: String, r: float) -> Node3D:
	var best: Node3D = null
	var bd := r
	for s in World.inst.ships:
		if is_instance_valid(s) and (s as AiShip).faction == fac and not (s as Ship).dead and not (s is NetPirate):
			var d := (s as Node3D).global_position.distance_to(global_position)
			if d < bd:
				bd = d
				best = s
	if fac == "pirate" and is_provoked == false:
		pass
	return best


func _attack(t: Node3D, dt: float) -> Array:
	var style := str(beh.get("style", "brawler"))
	var to := t.global_position - global_position
	var dist := to.length()
	var lead := Ship.lead_point(global_position, velocity, t, 1250.0)
	var to_lead := (lead - global_position).normalized()
	_state_t -= dt
	if dist > float(beh.get("engage_km", 8)) * 1000.0 * 2.5 and faction == "pirate":
		return [to.normalized(), 1.0, null]
	match style:
		"wingman_strafe":
			if _state == "break":
				if _state_t <= 0.0:
					_state = "run"
				return [_avoid if _avoid != Vector3.ZERO else forward(), 1.0, null]
			if dist < 260.0:
				_state = "break"
				_state_t = 3.0
				var side := forward().cross(Vector3.UP).normalized() * (1.0 if randf() < 0.5 else -1.0)
				_avoid = (side + Vector3.UP * randf_range(-0.5, 0.5)).normalized()
				return [_avoid, 1.0, null]
			return [to_lead, 1.0 if dist > 900.0 else 0.7, t]
		"ace_tail":
			var t_fwd := (t as Node3D).global_basis.z * -1.0
			var behind := t.global_position - t_fwd * 380.0
			if _state == "jink":
				if _state_t <= 0.0:
					_state = "run"
				return [forward(), 1.0, null]
			if t is PlayerShip and (t as PlayerShip).target == self and (t as PlayerShip).lock > 0.6 and randf() < dt * 0.8:
				_state = "jink"
				_state_t = 1.4
				_jink = Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()
				return [forward(), 1.0, null]
			if dist > 900.0:
				return [(behind - global_position).normalized(), 1.0, null]
			return [to_lead, 0.65, t]
		_:
			# brawler: straight in, hold ~350 m
			var thr := 1.0 if dist > 700.0 else (0.3 if dist > 300.0 else 0.0)
			return [to_lead, thr, t]


func _try_fire(t: Node3D, dt: float) -> void:
	_nf_t -= dt
	if not is_instance_valid(t):
		return
	var dist := global_position.distance_to(t.global_position)
	if dist > 2200.0:
		return
	var skill := float(beh.get("aim_skill", 0.5))
	var lead := Ship.lead_point(global_position, velocity, t, 1250.0)
	var to_lead := (lead - global_position).normalized()
	var ang := rad_to_deg(forward().angle_to(to_lead))
	var tol := 4.0 + (1.0 - skill) * 8.0
	if ship_id == "pirate_hulk":
		tol = 28.0   # turret
	if ang < tol:
		var err := deg_to_rad((1.0 - skill) * 3.5)
		var dir := to_lead.rotated(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf_range(-err, err))
		if ship_id == "pirate_hulk":
			dir = to_lead.rotated(Vector3.UP, randf_range(-err, err) * 2.0)
		if fire_lasers(dir) and net_n >= 0 and Net.online and _nf_t <= 0.0:
			_nf_t = 0.25
			Net.send_npc_fire(net_n, World.inst.true_pos(lasers[0]) if not lasers.is_empty() else World.inst.true_pos(self), dir)
	if bool(beh.get("uses_missiles", false)) and missiles > 0 and dist < 2500.0 and ang < 12.0 and randf() < dt * 0.12:
		fire_missile(t)


## A pirate whose prey docked, died or left looks for another: our pilot if it is flying, else another pilot in
## the system (shared pirates) within 6 km.
func _other_prey() -> Node3D:
	var w := World.inst
	if hunt != w.player and is_instance_valid(w.player) and not w.player.dead and w.docked_at == null:
		return w.player
	var best: Node3D = null
	var bd := 6000.0
	for r in w.remotes.values():
		if is_instance_valid(r) and r != hunt and not (r as Ship).dead:
			var d := (r as Node3D).global_position.distance_to(global_position)
			if d < bd:
				bd = d
				best = r
	return best


func _avoidance(desired: Vector3, dt: float) -> Vector3:
	_avoid_t -= dt
	if _avoid_t <= 0.0:
		_avoid_t = 0.25
		_avoid = Vector3.ZERO
		var look := maxf(velocity.length() * 2.5, 250.0)
		var q := PhysicsRayQueryParameters3D.create(global_position, global_position + forward() * look, 1)
		var res := get_world_3d().direct_space_state.intersect_ray(q)
		if not res.is_empty():
			var n: Vector3 = res["normal"]
			_avoid = (n + global_basis.y * 0.3).normalized()
	if _avoid != Vector3.ZERO:
		return (desired + _avoid * 1.5).normalized()
	return desired
