extends Node
## --trailer: scripted promo shots, recorded with Godot's Movie Maker and cut by blender/scripts/make_trailer.py.
##   godot --path . --write-movie renders/trailer/raw.avi --fixed-fps 30 -- --trailer --fresh
## (1080p needs a temporary override.cfg with window/size/window_{width,height}_override = 1920/1080)
## Every shot logs "TRAILER mark <name> frame=<n>" and renders/trailer/marks.json gets the frame ranges.
## Manual ships and the cinematic camera live under World.universe and are placed in true (system) coordinates.

var main: Main
var cine: Camera3D
var cam_fn := Callable()
var marks: Array = []
var _aim := Vector3.FORWARD
var _cpos := Vector3.ZERO
var _ext := false
var _t := 0.0                  # shot time (GDScript lambdas capture locals by value, so shots read this)


func _ready() -> void:
	main = get_parent()
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -50          # place the camera before World._process positions the planets for it
	_run.call_deferred()


func _process(dt: float) -> void:
	_t += dt
	if cam_fn.is_valid():
		cam_fn.call(dt)


# ------------------------------------------------------------------ helpers
func W() -> World:
	return main.world


func P() -> PlayerShip:
	return main.world.player


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func frame() -> int:
	return Engine.get_frames_drawn()


func mark(n: String) -> void:
	print("TRAILER mark %s frame=%d" % [n, frame()])
	marks.append({"name": n, "frame": frame()})


func end_mark() -> void:
	if not marks.is_empty():
		marks[-1]["end"] = frame()
	print("TRAILER end frame=%d" % frame())


func go_system(id: int) -> void:
	cam_fn = Callable()
	W().load_system(id, "jump")
	await get_tree().process_frame
	_calm_world()
	cine = Camera3D.new()
	cine.near = 0.5
	cine.far = 120000.0
	cine.fov = 58.0
	W().universe.add_child(cine)
	P().autopilot = ""
	main.hud.visible = true


func _calm_world() -> void:
	W()._pirate_cd = 1.0e9
	W()._police_due = -1.0


## External camera on/off. Outside, the (invisible) player rides with the camera so the floating origin,
## asteroid LOD and space dust follow it.
func external(on: bool) -> void:
	_ext = on
	var p := P()
	p.set_physics_process(not on)
	p.cockpit.visible = not on
	p.collision_layer = 0 if on else 2
	p.collision_mask = 0 if on else 3
	p.velocity = Vector3.ZERO
	p.auto_input = false
	p.touch["fire"] = false
	main.hud.visible = not on
	if on:
		cine.current = true
	else:
		p.cam.current = true


## Put the camera at a true position looking along dir (smoothed by the caller).
func place(pos: Vector3, dir: Vector3, up := Vector3.UP) -> void:
	cine.position = pos
	cine.basis = Basis.looking_at(dir.normalized(), up)
	if _ext:
		P().position = pos


func smooth_aim(want: Vector3, dt: float, k: float) -> Vector3:
	_aim = _aim.slerp(want.normalized(), 1.0 - exp(-k * dt)).normalized()
	return _aim


func spawn(id: String, fac: String, at: Vector3, dir: Vector3, manual: bool) -> AiShip:
	var ai := W().spawn_ai_near(id, fac, at)
	ai.basis = Basis.looking_at(dir.normalized(), Vector3.UP)
	if manual:
		ai.set_physics_process(false)
		ai.collision_layer = 0
		ai.collision_mask = 0
		ai.mode = "cine"
	return ai


func plume(s: Ship, k: float) -> void:
	for e in s.engines:
		var pl: MeshInstance3D = e[1]
		pl.scale = Vector3(1.0, 0.25 + k, 1.0)
		pl.position = Vector3(0, 0, float(e[2]) * 5.0 * (0.25 + k) * 0.5)


func tag(s: Node3D, text: String) -> void:
	var t := Label3D.new()
	t.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	t.no_depth_test = true
	t.fixed_size = true
	t.pixel_size = 0.0012
	t.font_size = 30
	t.outline_size = 8
	t.modulate = Color(0.6, 0.95, 1.0)
	t.text = text
	t.position = Vector3(0, 10.0, 0)
	s.add_child(t)


func invulnerable(s: Ship) -> void:
	s.max_hull = 1.0e6
	s.hull = 1.0e6
	s.max_shield = 1.0e6
	s.shield = 1.0e6


## Smooth path through a list of true points (Catmull-Rom handles); sample with path_at.
func make_path(pts: Array) -> Curve3D:
	var c := Curve3D.new()
	c.bake_interval = 2.0
	for i in pts.size():
		var a: Vector3 = pts[maxi(i - 1, 0)]
		var b: Vector3 = pts[mini(i + 1, pts.size() - 1)]
		var t := (b - a) / 6.0
		c.add_point(pts[i], -t, t)
	return c


func path_at(c: Curve3D, off: float) -> Vector3:
	return c.sample_baked(clampf(off, 0.0, c.get_baked_length()), true)


func path_dir(c: Curve3D, off: float) -> Vector3:
	return (path_at(c, off + 6.0) - path_at(c, off - 6.0)).normalized()


## Banked orientation along the path: roll into the turn.
func path_basis(c: Curve3D, off: float, up: Vector3) -> Basis:
	var d := path_dir(c, off)
	var d2 := path_dir(c, off + 60.0)
	var turn := d.cross(d2).dot(up)
	var b := Basis.looking_at(d, up)
	return b * Basis(Vector3.FORWARD, clampf(-turn * 9.0, -0.9, 0.9))


## A slalom through an asteroid field: hop between big rocks ahead, passing each one close on alternating sides.
func slalom(f: AsteroidField, seed_: int, hops: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var rk: Array = f.rocks
	var up := f.normal
	var best := 0
	var bc := -1.0
	for k in 160:
		var i := rng.randi() % rk.size()
		var pi: Vector3 = rk[i]["pos"]
		var c := 0.0
		for j in rk.size():
			var d := (rk[j]["pos"] as Vector3).distance_to(pi)
			if d < 1500.0:
				c += float(rk[j]["radius"]) / maxf(d, 100.0)
		if c > bc:
			bc = c
			best = i
	var cur: Vector3 = rk[best]["pos"]
	var h := up.cross(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()).normalized()
	if h.length() < 0.5:
		h = up.cross(Vector3.RIGHT).normalized()
	cur = cur - h * 700.0
	var pts: Array = [cur]
	var used := {}
	var sgn := 1.0
	for k in hops:
		var bi := -1
		var bs := 1.0e9
		for j in rk.size():
			if used.has(j):
				continue
			var v: Vector3 = (rk[j]["pos"] as Vector3) - cur
			var fw := v.dot(h)
			if fw < 220.0 or fw > 1400.0:
				continue
			var lat := (v - h * fw).length()
			if lat > fw * 0.7:
				continue
			var s := fw + lat * 1.2 - float(rk[j]["radius"]) * 4.0
			if s < bs:
				bs = s
				bi = j
		var wp: Vector3
		if bi >= 0:
			used[bi] = true
			var rp: Vector3 = rk[bi]["pos"]
			var side := h.cross(up).normalized()
			if k % 3 == 2:
				side = (side * 0.4 + up * sgn).normalized()
			wp = rp + side * sgn * (float(rk[bi]["radius"]) * 1.25 + 28.0)
			sgn = -sgn
		else:
			wp = cur + h * 600.0
		h = (h * 0.55 + (wp - cur).normalized() * 0.45).normalized()
		cur = wp
		pts.append(wp)
	pts.append(cur + h * 900.0)
	var out: Array = []
	for p in pts:
		out.append(f.transform * (p as Vector3))
	return out


## How close a path comes to the rocks (for picking a clean seed).
func path_clearance(f: AsteroidField, c: Curve3D) -> float:
	var worst := 1.0e9
	var inv := f.transform.affine_inverse()
	var L := c.get_baked_length()
	var off := 0.0
	while off < L:
		var p := inv * path_at(c, off)
		for r in f.rocks:
			var d := (r["pos"] as Vector3).distance_to(p) - float(r["radius"])
			worst = minf(worst, d)
		off += 15.0
	return worst


func belt_path(seed0: int) -> Curve3D:
	var f := W().fields[0]
	var best: Curve3D = null
	var bw := -1.0e9
	for s in range(seed0, seed0 + 12):
		var c := make_path(slalom(f, s, 9))
		var cl := path_clearance(f, c)
		if cl > bw:
			bw = cl
			best = c
		if cl > 12.0:
			break
	print("TRAILER belt path clearance %.0f m, length %.0f m" % [bw, best.get_baked_length()])
	return best


func nearest_pirate(from: Vector3) -> AiShip:
	var best: AiShip = null
	var bd := 1.0e9
	for s in W().ships:
		if is_instance_valid(s) and (s as AiShip).faction == "pirate" and not (s as Ship).dead:
			var d := (s as Node3D).position.distance_to(from)
			if d < bd:
				bd = d
				best = s
	return best


# ------------------------------------------------------------------ the shots
func _run() -> void:
	await get_tree().process_frame
	Game.settings["music"] = 0.0
	Game.settings["quality"] = "high"
	Sfx.refresh_volume()
	Game.state["tutorial_done"] = true
	Game.state["tutorial"] = "done"
	main.launch()
	await wait(0.3)
	await go_system(1)          # Kordit: ringed gas giant, asteroid belt, pirates
	await shot_opening()
	await shot_belt_chase()
	await shot_belt_cockpit()
	await shot_police()
	await shot_dogfight()
	await shot_cockpit_combat()
	await go_system(0)          # Helios: the home station over a living world
	await shot_station()
	await shot_docking()
	await shot_planet()
	await shot_jump()           # -> Cynauru
	await shot_finale()
	var dir := ProjectSettings.globalize_path("res://renders/trailer/")
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir + "marks.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(marks, " "))
	f.close()
	print("TRAILER done")
	get_tree().quit()


func shot_opening() -> void:
	# glamour orbit around the Sparrow cruising toward the ringed giant
	external(true)
	var pl: Planet = W().planets[0]
	var to_sun := (-pl.true_pos).normalized()
	var side := to_sun.cross(Vector3.UP).normalized()
	var cdir := (to_sun * 0.85 - side * 0.45 + Vector3.UP * 0.2).normalized()
	var start := pl.true_pos + cdir * pl.radius * 3.0
	var hdir := (pl.true_pos - start).normalized()
	hdir = (hdir + hdir.cross(Vector3.UP).normalized() * 0.18 - Vector3.UP * 0.05).normalized()
	var right := hdir.cross(Vector3.UP).normalized()
	var hero := spawn("sparrow", "player", start, hdir, true)
	_t = 0.0
	cam_fn = func(dt: float):
		hero.position = start + hdir * 60.0 * _t
		hero.basis = Basis.looking_at(hdir, Vector3.UP) * Basis(Vector3.FORWARD, sin(_t * 0.7) * 0.08)
		plume(hero, 1.0)
		var th := deg_to_rad(lerpf(95.0, 28.0, smoothstep(0.0, 7.5, _t)))
		var off := (-hdir * cos(th) + right * sin(th)) * lerpf(24.0, 34.0, _t / 7.5) + Vector3.UP * lerpf(2.0, 7.0, _t / 7.5)
		var cp := hero.position + off
		place(cp, (hero.position + hdir * 6.0) - cp)
	await wait(0.2)
	mark("opening")
	await wait(7.5)
	end_mark()
	hero.queue_free()


func shot_belt_chase() -> void:
	external(true)
	var f := W().fields[0]
	var c := belt_path(11)
	var up := f.normal
	var hero := spawn("sparrow", "player", path_at(c, 60.0), path_dir(c, 60.0), true)
	var cam_off := 26.0
	_aim = path_dir(c, 0.0)
	_t = 0.0
	cam_fn = func(dt: float):
		var off := 60.0 + 210.0 * _t
		hero.position = path_at(c, off)
		hero.basis = path_basis(c, off, up)
		plume(hero, 1.3)
		var cp := path_at(c, off - cam_off) + up * 6.0
		var want := (hero.position + path_dir(c, off) * 50.0) - cp
		place(cp, smooth_aim(want, dt, 5.0), up)
	await wait(0.3)
	mark("belt_chase")
	await wait(8.0)
	end_mark()
	hero.queue_free()


func shot_belt_cockpit() -> void:
	external(false)
	var f := W().fields[0]
	var c := belt_path(41)
	var up := f.normal
	var p := P()
	p.set_physics_process(false)
	p.collision_layer = 0
	p.collision_mask = 0
	_t = 0.0
	cam_fn = func(dt: float):
		var off := 190.0 * _t
		p.position = path_at(c, off)
		p.basis = path_basis(c, off, up)
		p.velocity = path_dir(c, off) * 190.0
		p.throttle = 0.9
		Sfx.set_engine(0.9, false, true)
	await wait(0.3)
	mark("belt_cockpit")
	await wait(7.0)
	end_mark()
	p.set_physics_process(true)
	p.collision_layer = 2
	p.collision_mask = 3


func shot_police() -> void:
	external(true)
	var pl: Planet = W().planets[0]
	var to_sun := (-pl.true_pos).normalized()
	var side := to_sun.cross(Vector3.UP).normalized()
	var cdir := (to_sun * 0.8 + side * 0.5 - Vector3.UP * 0.1).normalized()
	var cam0 := pl.true_pos + cdir * pl.radius * 2.25
	var look := (pl.true_pos - cam0).normalized()
	var right := look.cross(Vector3.UP).normalized()
	var fdir := (look - right * 0.18).normalized()
	var lead0 := cam0 - fdir * 330.0 + right * 22.0 + Vector3.UP * 6.0
	var ships: Array = []
	var offs := [Vector3.ZERO, Vector3(-28, -4, 30), Vector3(30, 3, 34)]
	for o in offs:
		var b := Basis.looking_at(fdir, Vector3.UP)
		ships.append(spawn("police", "police", lead0 + b * (o as Vector3), fdir, true))
	_aim = (look + right * 0.3).normalized()
	_t = 0.0
	cam_fn = func(dt: float):
		var t := _t
		for i in ships.size():
			var s: AiShip = ships[i]
			s.position += fdir * 160.0 * dt
			s.basis = Basis.looking_at(fdir, Vector3.UP) * Basis(Vector3.FORWARD, sin(t * 1.3 + i) * 0.06)
			plume(s, 1.2)
		var to_l := ((ships[0] as Node3D).position - cam0).normalized()
		var want := to_l if to_l.dot(look) > -0.3 else look
		place(cam0, smooth_aim(want, dt, 2.2))
	await wait(0.2)
	mark("police")
	await wait(5.0)
	end_mark()
	for s in ships:
		(s as Node).queue_free()


func shot_dogfight() -> void:
	external(true)
	var st := W().stations[0]
	var pl: Planet = W().planets[0]
	var base := W().true_pos(st) + st.axis_out() * 3500.0 + (pl.true_pos - W().true_pos(st)).normalized() * 1500.0
	var fdir := (pl.true_pos - base).normalized()
	var right := fdir.cross(Vector3.UP).normalized()
	var hero := spawn("sparrow", "player", base, fdir, false)
	var wing := spawn("sparrow", "player", base + right * 120.0 - fdir * 60.0, fdir, false)
	invulnerable(hero)
	invulnerable(wing)
	tag(hero, "★ Nova")
	tag(wing, "★ Orion")
	var pirates: Array = []
	var ids := ["pirate_raider", "pirate_interceptor", "pirate_hulk", "pirate_raider"]
	for i in ids.size():
		var at := base + fdir * (900.0 + i * 120.0) + right * (i * 160.0 - 240.0) + Vector3.UP * (i * 40.0 - 60.0)
		var pr := spawn(ids[i], "pirate", at, -fdir, false)
		pr.hull = pr.max_hull * 0.35
		pr.shield = pr.max_shield * 0.3
		pr.set_hunt(hero if i % 2 == 0 else wing)
		pirates.append(pr)
	hero.set_hunt(pirates[0])
	wing.set_hunt(pirates[1])
	for k in 2:
		var cop := spawn("police", "police", base - fdir * 1200.0 + right * (k * 200.0 - 100.0), fdir, false)
		cop.set_hunt_pirates()
	_cpos = base - fdir * 40.0 + Vector3.UP * 10.0
	_aim = fdir
	var retarget := func(s: AiShip):
		invulnerable(s)
		if s.mode != "hunt" or s.hunt == null or not is_instance_valid(s.hunt) or (s.hunt as Ship).dead:
			var np := nearest_pirate(s.position)
			if np:
				s.set_hunt(np)
	cam_fn = func(dt: float):
		retarget.call(hero)
		retarget.call(wing)
		var want_p := hero.position + hero.global_basis.z * 34.0 + hero.global_basis.y * 9.0
		_cpos = _cpos.lerp(want_p, 1.0 - exp(-5.0 * dt))
		var look_at := hero.position + hero.forward() * 120.0
		if hero.target and is_instance_valid(hero.target):
			look_at = hero.position.lerp((hero.target as Node3D).position, 0.35)
		place(_cpos, smooth_aim(look_at - _cpos, dt, 4.0), hero.global_basis.y)
	await wait(1.5)
	mark("dogfight")
	await wait(11.0)
	end_mark()


func shot_cockpit_combat() -> void:
	# the fight goes on; now from the cockpit, guns blazing
	cam_fn = Callable()
	for s in W().ships:
		if is_instance_valid(s) and (s as AiShip).faction == "player":
			(s as Node).queue_free()
	await get_tree().process_frame
	var p := P()
	for s in W().ships:
		if is_instance_valid(s) and (s as AiShip).faction == "pirate":
			(s as Node).queue_free()
	await get_tree().process_frame
	external(false)
	var fwd := p.forward()
	var rgt := fwd.cross(Vector3.UP).normalized()
	var pr: AiShip = null
	for i in 3:
		var at := p.position + fwd * (520.0 + i * 160.0) + rgt * (i * 140.0 - 120.0) + Vector3.UP * (i * 50.0 - 30.0)
		var e := spawn(["pirate_raider", "pirate_interceptor", "pirate_raider"][i], "pirate", at, -fwd, false)
		e.bounty = [1200, 1500, 1100][i]
		if pr == null:
			pr = e
	p.basis = Basis.looking_at((pr.position - p.position).normalized(), Vector3.UP)
	p.auto_input = true
	p.throttle_target = 0.35
	for s in W().ships:
		if is_instance_valid(s) and (s as AiShip).faction == "pirate":
			(s as AiShip).set_hunt(p)
			(s as AiShip).hull = (s as AiShip).max_hull * 0.45
	cam_fn = func(dt: float):
		p.shield = p.max_shield
		p.hull = p.max_hull
		var t := nearest_pirate(p.position)
		if t == null:
			p.touch["fire"] = false
			return
		p.target = t
		if p.position.distance_to(t.position) > 800.0:
			p.position = t.position - (t.position - p.position).normalized() * 420.0
		var lead := Ship.lead_point(p.global_position, p.velocity, t, 1700.0)
		var want := Basis.looking_at((lead - p.global_position).normalized(), p.global_basis.y)
		p.global_basis = p.global_basis.slerp(want, 1.0 - exp(-5.0 * dt)).orthonormalized()
		p.touch["fire"] = p.forward().angle_to((lead - p.global_position).normalized()) < 0.12
	await wait(0.6)
	mark("cockpit_combat")
	await wait(9.0)
	end_mark()
	p.auto_input = false
	p.touch["fire"] = false


func shot_station() -> void:
	external(true)
	var st := W().stations[0]
	var pl: Planet = W().planets[0]
	var c := W().true_pos(st)
	var away := (c - pl.true_pos).normalized()
	var r := 1600.0
	_t = 0.0
	cam_fn = func(dt: float):
		var t := _t
		var d := away.rotated(Vector3.UP, 0.35 + t * 0.045)
		var cp := c + d * r * (1.0 - t * 0.02) + Vector3.UP * (260.0 - t * 12.0)
		var tgt := c + (pl.true_pos - c).normalized() * 300.0
		place(cp, tgt - cp)
	await wait(0.3)
	mark("station")
	await wait(7.0)
	end_mark()


func shot_docking() -> void:
	external(false)
	var st := W().stations[0]
	var p := P()
	p.global_position = st.approach_point(1250.0)
	p.global_basis = Basis.looking_at(-st.axis_out(), st.spinner.global_basis.y)
	p.velocity = -st.axis_out() * 60.0
	W().recenter(true)
	p.autopilot = "dock"
	cam_fn = Callable()
	await wait(0.4)
	mark("docking")
	await wait(8.0)
	end_mark()
	p.autopilot = ""
	if W().docked_at != null:
		main.launch()
		await wait(0.5)
		p = P()
		p.autopilot = ""


func shot_planet() -> void:
	external(true)
	var pl: Planet = W().planets[0]
	var r := pl.radius
	var to_sun := (-pl.true_pos).normalized()
	var n0 := to_sun.cross(Vector3.UP).normalized()
	var axis := n0.cross(to_sun).normalized()      # rotating n0 about this axis moves it toward the sun
	var alt := r * 0.16
	var ang := 0.55
	var w := 520.0 / (r + alt)
	var hero := spawn("sparrow", "player", pl.true_pos + n0 * (r + alt), to_sun, true)
	_t = 0.0
	cam_fn = func(dt: float):
		ang = 0.55 - w * _t
		var n := n0.rotated(axis, ang)
		var fw := n.cross(axis).normalized()
		if fw.dot(to_sun) > 0.0:
			fw = -fw
		var cp := pl.true_pos + n * (r + alt)
		var hn := n0.rotated(axis, ang - 48.0 / (r + alt))
		hero.position = pl.true_pos + hn * (r + alt - 14.0)
		var hf := hn.cross(axis).normalized()
		if hf.dot(fw) < 0.0:
			hf = -hf
		hero.basis = Basis.looking_at(hf, hn) * Basis(Vector3.FORWARD, sin(ang * 40.0) * 0.15)
		plume(hero, 1.3)
		place(cp, (fw - n * 0.32).normalized(), n)
	await wait(0.3)
	mark("planet")
	await wait(7.0)
	end_mark()
	hero.queue_free()


func shot_jump() -> void:
	external(false)
	var p := P()
	var st := W().stations[0]
	p.position = W().true_pos(st) + Vector3(0, 26000, 0) + (W().true_pos(st)).normalized() * -8000.0
	p.basis = Basis.looking_at(Vector3(0.3, 0.15, -1).normalized(), Vector3.UP)
	p.velocity = p.forward() * 150.0
	p.throttle_target = 0.7
	W().recenter(true)
	cam_fn = Callable()
	await wait(0.3)
	W().jump_target = 2
	W().jump_charge = 1.6
	Sfx.play("jump_charge")
	mark("jump")
	var ok := false
	for i in 400:
		await get_tree().process_frame
		if W().sys_id == 2:
			ok = true
			break
	if ok:
		_calm_world()
		var np := P()
		var gp: Planet = W().planets[0]
		np.basis = Basis.looking_at((gp.true_pos - np.position).normalized(), Vector3.UP)
		np.velocity = np.forward() * 200.0
		np.throttle_target = 0.6
		cine = Camera3D.new()
		cine.near = 0.5
		cine.far = 120000.0
		cine.fov = 58.0
		W().universe.add_child(cine)
	await wait(4.0)
	end_mark()


func shot_finale() -> void:
	external(true)
	var pl: Planet = W().planets[0]
	var to_sun := (-pl.true_pos).normalized()
	var side := to_sun.cross(Vector3.UP).normalized()
	var cdir := (to_sun * 0.55 - side * 0.75 + Vector3.UP * 0.25).normalized()
	var cam0 := pl.true_pos + cdir * pl.radius * 2.7
	var look := (pl.true_pos - cam0).normalized()
	var right := look.cross(Vector3.UP).normalized()
	look = (look - right * 0.12 + Vector3.UP * 0.06).normalized()
	var hdir := (look + right * 0.06).normalized()
	var a := spawn("sparrow", "player", cam0 - look * 40.0 - right * 12.0 - Vector3.UP * 5.0, hdir, true)
	var b := spawn("sparrow", "player", cam0 - look * 70.0 + right * 20.0 - Vector3.UP * 1.0, hdir, true)
	_aim = look
	_t = 0.0
	cam_fn = func(dt: float):
		var t := _t
		a.position += hdir * 95.0 * dt
		b.position += hdir * 95.0 * dt
		plume(a, 1.0)
		plume(b, 1.0)
		place(cam0 + look * 4.0 * t, smooth_aim(look, dt, 1.0))
	await wait(0.2)
	mark("finale")
	await wait(9.0)
	end_mark()
