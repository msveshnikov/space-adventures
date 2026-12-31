extends Node
## --autotest: plays through the core loop and every system, writes renders/game/at_*.png and autotest.log.
## godot --path . -- --autotest --fresh   (add --touch / --lang=en for those variants)

var main: Main
var log_lines: PackedStringArray = []
var fails := 0
var out := ""


func _ready() -> void:
	main = get_parent()
	if Game.has_arg("--hitches"):
		_watch_hitches()
	out = ProjectSettings.globalize_path("res://renders/game/")
	DirAccess.make_dir_recursive_absolute(out)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func say(s: String) -> void:
	print("AUTOTEST ", s)
	log_lines.append(s)


func check(cond: bool, what: String) -> void:
	if cond:
		say("PASS " + what)
	else:
		fails += 1
		say("FAIL " + what)


func shot(n: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(out + "at_%s.png" % n)
	say("shot %s fps=%d draw_calls=%d" % [n, Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])


func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func until(cond: Callable, timeout: float, step := 0.2) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await wait(step)
		t += step
	return false


## The whole control (scaled parents included) lies inside the window.
func _on_screen(c: Control) -> bool:
	var vp := get_viewport().get_visible_rect().size
	var end := c.get_global_transform() * c.size
	return c.is_visible_in_tree() and end.x <= vp.x + 1.0 and end.y <= vp.y + 1.0


func w() -> World:
	return main.world


func p() -> PlayerShip:
	return main.world.player


func face(target: Vector3) -> void:
	var pl := p()
	pl.global_basis = Basis.looking_at((target - pl.global_position).normalized(), Vector3.UP)


func teleport_true(tp: Vector3, look_true: Vector3) -> void:
	var pl := p()
	pl.global_position = w().to_global_from_true(tp)
	w().recenter(true)
	face(w().to_global_from_true(look_true))
	pl.velocity = Vector3.ZERO


## The cockpit with the star on different sides (its direction in the ship's own axes).
func _cockpit_lights(tag: String) -> void:
	var star: Vector3 = w().sun.global_basis.z.normalized()
	var dirs := {"front": Vector3(0.45, 0.3, -0.85), "left": Vector3(-0.9, 0.4, 0.15), "right": Vector3(0.9, 0.4, 0.15),
		"behind": Vector3(0.15, 0.65, 0.75), "below": Vector3(-0.2, -0.85, 0.5)}
	for k in dirs:
		p().global_basis = Basis(Quaternion((dirs[k] as Vector3).normalized(), star))
		p().velocity = Vector3.ZERO
		await wait(0.5)
		await shot("70_cockpit_%s_light_%s" % [tag, k])


## The cockpit against a station, against the planet and with the alarm on: how much of the view it leaves.
func _cockpit_shots(tag: String) -> void:
	await wait(1.5)
	Game.state["tutorial_done"] = true
	Game.settings["third_person"] = false
	if w().docked_at:
		main.launch()
		await wait(1.0)
	main.hud.tut_panel.visible = false
	main.mouse_flight = false
	p().autopilot = ""
	p().throttle_target = 0.0
	var st: Station = w().stations[0]
	var st_true := w().true_pos(st)
	teleport_true(st_true + st.axis_out() * 2200.0 + Vector3(500, 300, 0), st_true)
	await wait(1.5)
	await shot("70_cockpit_%s_station" % tag)
	face(w().to_global_from_true(w().planets[0].true_pos))
	p().velocity = Vector3.ZERO
	await wait(1.0)
	await shot("70_cockpit_%s_planet" % tag)
	if Game.has_arg("--lights"):
		await _cockpit_lights(tag)
		return
	p().hull = p().max_hull * 0.2
	await wait(0.4)
	await shot("70_cockpit_%s_alarm" % tag)
	p().hull = p().max_hull
	await _name_shots(tag)
	Game.settings["third_person"] = true
	await wait(0.6)
	await shot("70_cockpit_%s_outside" % tag)
	Game.settings["third_person"] = false


## 0.2.61: the target's name on the right screen is whole, also a pilot's name of 20 characters; the power buttons
## stay clear of the left screen.
func _name_shots(tag: String) -> void:
	var hud: Hud = main.hud
	if Game.use_touch():
		var scr := hud._screen_rect(p().cam, hud._screens["SCREEN_left"])
		for b in main.touch._buttons:
			if str(b[0]).begins_with("pip"):
				var br: Rect2 = main.touch._rect(b[1])
				check(not br.intersects(scr), "power button %s is clear of the left screen" % b[0])
				# a phone's rounded corner (radius 0.195 of the height; 16:9 displays have smaller ones) must not cut it
				var sz: Vector2 = main.touch.size
				var rad := sz.y * (0.195 if sz.x / sz.y > 1.95 else 0.12)
				var d := Vector2(rad - br.position.x, rad - (sz.y - br.end.y))
				check(d.x <= 0.0 or d.y <= 0.0 or d.length() <= rad, "power button %s is clear of the rounded display corner" % b[0])
	var r := Rect2(Vector2.ZERO, Vector2((hud._scr_vp["SCREEN_right"] as SubViewport).size)).grow(-6.0 * hud.SCREEN_SS)
	var fs := int(maxf(r.size.y * 0.13, 11)) - 2
	var names := ["W".repeat(20), "Щ".repeat(20), "Капитан Александр 77", "Captain_Alexander_77", "Bo"]
	for id in Game.SHIPS:
		names.append(Game.name_of(Game.SHIPS[id]))
	for n in names:
		var fit := hud.name_fit(r, n, fs)
		var end: float = fit.x + ThemeDB.fallback_font.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fit.y)).x
		check(end <= r.position.x + r.size.x * 0.92 and fit.x >= r.position.x + r.size.x * 0.34 and fit.y >= fs * 0.45,
			"the name %s fits the right screen (size %d of %d)" % [n, int(fit.y), fs])
	for n in ["Капитан Александр 77", "W".repeat(20)]:
		var rs := RemoteShip.new()
		w().universe.add_child(rs)
		rs.process_mode = Node.PROCESS_MODE_DISABLED
		rs.setup_remote(9998, n, "cobra")
		rs.global_position = p().global_position - p().global_basis.z * 300.0 - p().global_basis.x * 60.0
		p().target = rs
		await wait(0.4)
		await shot("70_cockpit_%s_name%d" % [tag, 1 if n[0] == "W" else 0])
		p().target = null
		rs.queue_free()
	var npc := AiShip.new()
	npc.process_mode = Node.PROCESS_MODE_DISABLED
	w().universe.add_child(npc)
	npc.setup_ship("pirate_raider", "pirate")
	npc.global_position = p().global_position - p().global_basis.z * 300.0 - p().global_basis.x * 60.0
	p().target = npc
	await wait(0.4)
	await shot("70_cockpit_%s_npc" % tag)
	p().target = null
	npc.queue_free()


## Drive the player to kill `t`: keep the nose on the lead point, fire when roughly aligned.
func fight(t: Node3D, timeout: float) -> bool:
	var pl := p()
	pl.auto_input = true
	var tt := 0.0
	while tt < timeout:
		if not is_instance_valid(t) or (t as Ship).dead:
			pl.touch["fire"] = false
			pl.auto_input = false
			return true
		pl.target = t
		var d := pl.global_position.distance_to(t.global_position)
		if d > 1200.0:
			pl.global_position = t.global_position - (t.global_position - pl.global_position).normalized() * 700.0
		var lead := Ship.lead_point(pl.global_position, pl.velocity, t, 1700.0)
		face(lead)
		pl.throttle_target = 0.25
		pl.touch["fire"] = true
		if pl.locked and pl.missiles > 0 and randf() < 0.05:
			pl.launch_missile()
		pl.shield = pl.max_shield     # keep the test player alive while it shoots
		pl.hull = maxf(pl.hull, pl.max_hull * 0.5)
		await wait(0.1)
		tt += 0.1
	pl.touch["fire"] = false
	pl.auto_input = false
	return false


## --docktest: the docking computer from 5 start positions at stations of several systems (ring and mining kinds);
## every wall hit is counted. Runs 8x faster than real time (physics substeps scaled to match).
func _docktest() -> void:
	await wait(1.0)
	Engine.physics_ticks_per_second = 480
	Engine.max_physics_steps_per_frame = 40
	Engine.time_scale = 8.0
	Game.state["upgrades"]["docking_computer"] = 1
	var total := 0
	var bad := 0
	var dsys := [0, 1, 3]
	if Game.arg_value("--docksys") != "":   # 0.2.51: e.g. --docksys=50 (Aurora's spindle)
		dsys = []
		for s in Game.arg_value("--docksys", "0").split(","):
			dsys.append(int(s))
	for sid in dsys:
		if w().sys_id != sid:
			w().load_system(sid, "docked")
			await wait(1.0)
		for si in w().stations.size():
			for start in ["front_off", "side", "behind", "close_off", "front_far"]:
				if w().docked_at == null:
					w().dock(w().stations[si])
				main.launch()
				await wait(1.0)
				var st: Station = w().stations[si]
				var ax := st.axis_out()
				var sd := ax.cross(Vector3.UP).normalized()
				var c := w().true_pos(st)
				var pos: Vector3
				match start:
					"front_off": pos = c + ax * 6000.0 + sd * 800.0 + Vector3(0, 300, 0)
					"side": pos = c + sd * 2500.0 + ax * 200.0
					"behind": pos = c - ax * 3000.0 + Vector3(0, 200, 0)
					"close_off": pos = c + ax * (absf(st.slot_local.z) + 700.0) + sd * 220.0
					"front_far": pos = c + ax * 14000.0
				teleport_true(pos, c)
				await wait(0.2)
				var pl := p()
				pl.impacts = 0
				pl.shield = pl.max_shield
				pl.request_dock()
				var ok := await until(func(): return w().docked_at != null, 90.0, 0.25)
				total += 1
				var hits := pl.impacts
				if not ok or hits > 0:
					bad += 1
				say("DOCK sys=%d st=%d (%s) start=%s docked=%s wall_hits=%d" % [sid, si, st.data.get("kind", ""), start, ok, hits])
				check(ok and hits == 0, "docked cleanly: sys %d station %d from %s" % [sid, si, start])
	say("DOCKTEST %d runs, %d bad" % [total, bad])
	Engine.time_scale = 1.0
	get_tree().quit()


## --flickertest: flies at the Helios station from 4 km to 300 m and saves runs of consecutive frames to
## renders/flicker/ (texture shimmer and z-fighting show up as frame-to-frame noise; tools/flicker.py measures it).
## --planetflicker: every planet of a few systems seen from ~6 radii (far layer), slow drift, 5 frames each.
func _planetflicker() -> void:
	await wait(1.0)
	var dir := ProjectSettings.globalize_path("res://renders/flicker/")
	DirAccess.make_dir_recursive_absolute(dir)
	main.launch()
	await wait(1.0)
	for sid in ([1] if Game.has_arg("--pole") else [0, 1, 2, 5]):
		w().load_system(sid, "jump")
		await wait(1.0)
		for i in w().planets.size():
			var pl: Planet = w().planets[i]
			var c := pl.true_pos
			var pole := pl._tilt * Vector3.UP
			var from := c + (Vector3(0.3, 0.25, 1.0).normalized() * pl.radius * 6.0)
			if Game.has_arg("--pole"):
				from = c + (pole + pole.cross(Vector3.RIGHT).normalized() * 0.35).normalized() * pl.radius * 3.0
			teleport_true(from, c)
			await wait(0.4)
			p().velocity = p().global_basis.x * (0.0 if Game.has_arg("--pole") else 300.0)
			for f in 5:
				await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png(dir + "planet%d%d_%04d_%d.png" % [sid, i, int(pl.radius / 10.0), f])
			say("planet frames sys %d #%d %s r=%d" % [sid, i, str(pl.data.get("type", "")), int(pl.radius)])
	get_tree().quit()


func _flickertest() -> void:
	await wait(1.0)
	var dir := ProjectSettings.globalize_path("res://renders/flicker/")
	DirAccess.make_dir_recursive_absolute(dir)
	var tag := str(RenderingServer.get_current_rendering_method())
	main.launch()
	await wait(1.0)
	var st: Station = w().stations[0]
	var ax := st.axis_out()
	var sd := ax.cross(Vector3.UP).normalized()
	for dist: float in [4000.0, 2500.0, 1600.0, 1400.0, 900.0, 500.0, 300.0]:
		var c := w().true_pos(st)
		var off := sd * dist * 0.25 + Vector3(0, dist * 0.12, 0)
		teleport_true(c + ax * dist + off, c)
		var pl := p()
		pl.velocity = (w().to_global_from_true(c) - pl.global_position).normalized() * 120.0
		await wait(0.4)
		pl.velocity = -pl.global_basis.z * 120.0   # straight along the view: the sky stays put, only the station grows
		for i in 5:
			await get_tree().process_frame
			var img := get_viewport().get_texture().get_image()
			img.save_png(dir + "%s_%04d_%d.png" % [tag, int(dist), i])
		say("flicker frames at %d m" % int(dist))
	get_tree().quit()


## Mining in the Kordit belt: the reticle names the ore, lasers shatter a small ore rock into 2 t chunks,
## the scoop pulls them in, a big rock sheds chunks while its vein lasts.
func _mining() -> void:
	check(not w().fields.is_empty(), "Kordit has an asteroid belt")
	if w().fields.is_empty():
		return
	var af: AsteroidField = w().fields[0]
	var counts := {}
	for rk in af.rocks:
		counts[rk["ore"]] = int(counts.get(rk["ore"], 0)) + 1
	say("ore rocks: %s" % str(counts))
	check(counts.has("copper") and counts.has("titanium") and counts.has("uranium") and counts.has("iron"), "belt holds copper, titanium, uranium and iron")
	# a small copper (or any ore) rock near the belt edge
	var pick := -1
	for want in ["copper", "uranium", "titanium", "iron"]:
		for i in af.rocks.size():
			var rk: Dictionary = af.rocks[i]
			if rk["ore"] == want and float(rk["size"]) > 50.0 and float(rk["size"]) < 100.0:
				pick = i
				break
		if pick >= 0:
			break
	check(pick >= 0, "found a small ore rock")
	if pick < 0:
		return
	for k in Game.state["cargo"].keys():
		Game.state["cargo"][k] = mini(int(Game.state["cargo"][k]), 4)   # room in the hold
	var rk: Dictionary = af.rocks[pick]
	var ore: String = rk["ore"]
	var centre := af.to_global(rk["pos"])
	var away := (centre - af.global_position).normalized()
	teleport_true(w().true_pos(af) + af.basis * (rk["pos"] as Vector3) + away * 1500.0 + Vector3(0, 300, 0), w().true_pos(af) + af.basis * (rk["pos"] as Vector3))
	await wait(0.8)
	await shot("11b_ore_belt")
	teleport_true(w().true_pos(af) + af.basis * (rk["pos"] as Vector3) + away * (float(rk["radius"]) + 260.0), w().true_pos(af) + af.basis * (rk["pos"] as Vector3))
	face(af.to_global(rk["pos"]))
	await wait(0.8)
	face(af.to_global(rk["pos"]))
	await wait(0.3)
	check(not w().aim_rock.is_empty() and int(w().aim_rock["i"]) == pick, "reticle reads the rock's ore (%s)" % ore)
	await shot("11c_ore_rock")
	var loot0 := w().loot.size()
	var c0 := int(Game.state["cargo"].get(ore, 0))
	for n in 300:
		if rk["dead"]:
			break
		p().heat = 0.0
		p()._fire_cd = 0.0
		face(af.to_global(rk["pos"]))
		p().fire_lasers(p().forward())
		await get_tree().physics_frame
		await get_tree().physics_frame
	await wait(0.4)
	check(rk["dead"], "lasers shatter the ore rock")
	check(w().loot.size() > loot0, "ore chunks drop (%d)" % (w().loot.size() - loot0))
	await shot("11d_ore_chunks")
	var ok := await until(func(): return int(Game.state["cargo"].get(ore, 0)) > c0, 8.0)
	check(ok, "ore chunks scooped into the hold (%d t %s)" % [int(Game.state["cargo"].get(ore, 0)) - c0, ore])
	check((int(Game.state["cargo"].get(ore, 0)) - c0) % AsteroidField.CHUNK_T == 0, "chunks are %d t each" % AsteroidField.CHUNK_T)
	# a big ore rock sheds a chunk per CHUNK_DMG of laser damage
	for i in af.rocks.size():
		var big: Dictionary = af.rocks[i]
		if big["ore"] != "" and float(big["size"]) > AsteroidField.BREAK_SIZE and not big["dead"]:
			var l1 := w().loot.size()
			af.hit_rock(i, AsteroidField.CHUNK_DMG + 1.0, af.to_global(big["pos"]) + Vector3.UP * float(big["radius"]), Vector3.UP, true)
			check(w().loot.size() == l1 + 1 and not big["dead"], "big rock sheds a chunk and stays")
			af.hit_rock(i, 5.0, af.to_global(big["pos"]), Vector3.UP, false)
			check(w().loot.size() == l1 + 1, "other ships' shots don't mine")
			break


## The tab content is no wider than its scroll box (a long unwrapped line used to make it scroll sideways).
func _fits_width(c: Control) -> bool:
	var box := c.get_parent() as Control
	say("content min width %d, box %d" % [int(c.get_combined_minimum_size().x), int(box.size.x)])
	return c.get_combined_minimum_size().x <= box.size.x + 1.0


## 50 systems, station jobs (delivery, scouting, hunting an ace), a derelict in a far system.
func _touch(i: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = at
	e.pressed = down
	main.gmap._on_input(e)


func _drag(i: int, at: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = at
	e.relative = rel
	main.gmap._on_input(e)


## Galaxy map on a phone: one finger drags the map, two fingers moved together pan, pinching zooms.
func _map_touch() -> void:
	var gm: GalaxyMap = main.gmap
	var mid: Vector2 = gm.canvas.size * 0.5
	gm._zoom_by(3.0, mid)
	var c0: Vector2 = gm._center
	var sel0 := gm.selected
	_touch(0, mid, true)
	for k in 10:
		_drag(0, mid + Vector2(20 * (k + 1), 0), Vector2(20, 0))
	_touch(0, mid + Vector2(200, 0), false)
	check(gm._center.x < c0.x - 1.0 and gm.selected == sel0, "map: one-finger drag pans, no selection")
	var c1: Vector2 = gm._center
	var a := mid - Vector2(100, 0)
	var b := mid + Vector2(100, 0)
	_touch(0, a, true)
	_touch(1, b, true)
	for k in 8:
		a += Vector2(0, 15)
		_drag(0, a, Vector2(0, 15))
		b += Vector2(0, 15)
		_drag(1, b, Vector2(0, 15))
	check(gm._center.y < c1.y - 1.0, "map: two fingers moved together pan")
	var z0: float = gm._zoom
	for k in 6:
		a -= Vector2(15, 0)
		_drag(0, a, Vector2(-15, 0))
		b += Vector2(15, 0)
		_drag(1, b, Vector2(15, 0))
	_touch(0, a, false)
	_touch(1, b, false)
	check(gm._zoom > z0 * 1.2, "map: pinch zooms in")
	var r: Rect2 = gm._root.get_global_rect()
	check(r.position.x >= gm.size.x * 0.035 and r.end.y <= gm.size.y * 0.965, "map: margins clear the screen corners")
	await wait(0.2)


func _jobs_and_deep() -> void:
	check(Game.galaxy["systems"].size() == 100, "galaxy has 100 systems")
	var deep: Array = []
	for s in Game.galaxy["systems"]:
		if bool(s.get("deep", false)):
			deep.append(int(s["id"]))
	check(deep.size() >= 10, "far systems in the galaxy (%d)" % deep.size())
	check(str(Game.system_brief(1)["name_en"]) == "Kordit" and int(Game.system_brief(1)["security"]) == 1, "old systems unchanged")
	main.station_ui.show_tab("jobs")
	await wait(0.4)
	var offs := Contracts.offers(w().sys_id, int(Game.state["station"]))
	check(offs.size() >= 2, "job offers at the station (%d)" % offs.size())
	await shot("14b_jobs")
	check(_fits_width(main.station_ui.content), "jobs tab: no sideways scrolling")
	var su: StationUi = main.station_ui
	check(su._tab_btns[-1].get_global_rect().end.y <= su.launch_btn.get_global_rect().position.y + 1.0, "all tab buttons fit above LAUNCH")
	# 0.2.45 sidebar: the station picture shows above its name, and the name is not cut short
	check(su._hero.size.y >= (su._hero.get_child(2) as Control).get_combined_minimum_size().y + UiKit.px(12), "station picture visible above the name")
	check(su._hero_img.texture != null, "station picture loaded")
	check(su.header.get_line_count() == 1 and su.header.get_visible_line_count() == 1, "station name on one line")
	var far: int = deep[0]
	Contracts.active().clear()
	Contracts.take({"id": "t_scout", "type": "scout", "sys": far, "reward": 3000, "from": 1})
	Contracts.take({"id": "t_hunt", "type": "hunt", "sys": far, "ace": 0, "reward": 7000, "from": 1})
	Contracts.take({"id": "t_del", "type": "delivery", "sys": 1, "station": 0, "good": "medicine", "qty": 3, "reward": 2000, "from": 0})
	check(Contracts.active().size() == 3, "three jobs taken")
	check(not Contracts.take(offs[0]), "no fourth job")
	await _jobs_scroll()
	Game.state["cargo"] = {"medicine": 3}   # a hold full of random loot would take less than 3 t
	var cash0 := int(Game.state["cash"])
	Contracts.on_dock(1, 0)
	check(int(Game.state["cash"]) == cash0 + 2000 and int(Game.state["cargo"].get("medicine", 0)) == 0, "delivery handed over and paid")
	main.open_map(false)
	await wait(0.6)
	await shot("06b_galaxy_jobs")
	main.gmap._zoom_by(0.2, main.gmap.canvas.size * 0.5)
	await wait(0.3)
	await shot("06c_galaxy_whole")
	await _map_touch()
	main.close_map()
	# fly to the far system
	main.launch()
	await wait(2.0)
	w().load_system(far, "jump")
	await wait(1.5)
	await shot("16a_far_arrival")
	check(not w().derelicts.is_empty(), "derelict in the far system")
	if not w().derelicts.is_empty():
		var d: Dictionary = w().derelicts[0]
		var n0 := w().loot.size()
		teleport_true(d["pos"] + Vector3(0, 300, 3000), d["pos"])
		await wait(1.5)
		check(bool(d["active"]) and w().loot.size() >= n0 + 3, "derelict gives up its cargo (%d pods)" % (w().loot.size() - n0))
		await shot("16b_derelict")
		var c0 := Game.cargo_used()
		var lt: Loot = w().loot[w().loot.size() - 1]
		teleport_true(w().true_pos(lt) + Vector3(0, 0, 20), w().true_pos(lt))
		await wait(0.6)
		check(Game.cargo_used() > c0, "salvage scooped")
	for s in w().ships.duplicate():   # send the wreck's guards away
		if is_instance_valid(s) and (s as AiShip).faction == "pirate" and not (s is BaseGun):
			w().ships.erase(s)
			(s as Node).queue_free()
	# the hunted ace
	w()._hunt_t = 31.0
	await wait(1.0)
	var ace: AiShip = null
	for s in w().ships:
		if is_instance_valid(s) and (s as Node).has_meta("job"):
			ace = s
	check(ace != null, "hunted ace showed up")
	if ace:
		check(ace.max_hull > float(Game.SHIPS[ace.ship_id]["hull"]) * 1.5, "ace is tougher")
		var pb0 := int(Game.state["pending_bounty"])
		teleport_true(w().true_pos(ace) + Vector3(0, 0, 600), w().true_pos(ace))
		p().target = ace
		await wait(0.5)
		await shot("16c_ace")
		if not await fight(ace, 60.0):
			ace.take_damage(99999, p(), ace.global_position)
		await wait(0.5)
		check(int(Game.state["pending_bounty"]) >= pb0 + 7000, "hunt reward added to the bounties")
		check(Contracts.hunt_here(far).is_empty(), "hunt job closed")
	for s in w().ships.duplicate():
		if is_instance_valid(s) and (s as AiShip).faction == "pirate" and not (s is BaseGun):
			w().ships.erase(s)
			(s as Node).queue_free()
	var bt0 := int(Game.state.get("bounty_total", 0))
	w().dock(w().stations[0])
	await wait(1.0)
	check(Contracts.active().is_empty(), "scouting job done on docking")
	check(int(Game.state.get("bounty_total", 0)) > bt0, "bounties paid and counted")
	check(main.station_ui._toast.visible, "payout shown on the station screen")
	main.station_ui.show_tab("bounties")
	await wait(0.3)
	await shot("16d_far_station")
	await _pardons()
	await _jobs_and_marks()
	await _marta_errand()
	await _autodock_planet()
	await _oddities()
	await _ship_shop()
	await _features_034()
	w().load_system(1, "docked")
	main._on_docked(w().docked_at)
	await wait(1.0)


## Finger scrolling of the Jobs tab: a drag that starts on a "Drop" button scrolls the list and drops nothing,
## a tap on the same button still works.
func _jobs_scroll() -> void:
	var su: StationUi = main.station_ui
	su.show_tab("jobs")
	await wait(0.3)
	var fill: Array = []
	while su._scroll_max().y < 400.0 and fill.size() < 40:   # big screens: make the list longer than the box
		var c := Control.new()
		c.custom_minimum_size = Vector2(10, 80)
		su.content.add_child(c)
		fill.append(c)
		await get_tree().process_frame
	await get_tree().process_frame
	var btn: Button = null
	for n in su.content.find_children("*", "Button", true, false):
		if (n as Button).text in ["Отказаться", "Drop"] and su._sc.get_global_rect().encloses((n as Button).get_global_rect()):
			btn = n
			break
	check(btn != null, "jobs tab: a Drop button on screen")
	if btn == null:
		return
	var xf := get_viewport().get_final_transform()
	var at: Vector2 = btn.get_global_rect().get_center()
	var n0 := Contracts.active().size()
	su._sc.scroll_vertical = 0
	_ftouch(xf * at, true)
	await get_tree().process_frame
	for k in 12:
		_fdrag(xf * (at - Vector2(0, 25 * (k + 1))), xf.basis_xform(Vector2(0, -25)), xf.basis_xform(Vector2(0, -1500)))
		await get_tree().process_frame
	var dragged := su._sc.scroll_vertical
	_ftouch(xf * (at - Vector2(0, 300)), false)
	await wait(0.6)
	check(dragged > 150, "jobs list scrolls under a finger (%d px)" % dragged)
	check(su._sc.scroll_vertical > dragged, "and keeps gliding after the finger lets go (%d px)" % su._sc.scroll_vertical)
	check(Contracts.active().size() == n0, "a drag that starts on Drop drops nothing")
	# a plain tap on the button still presses it
	su._fling = Vector2.ZERO
	su._sc.scroll_vertical = 0
	await get_tree().process_frame
	var keep: Array = Contracts.active().duplicate(true)
	at = btn.get_global_rect().get_center()
	_ftouch(xf * at, true)
	await get_tree().process_frame
	_ftouch(xf * at, false)
	await wait(0.3)
	check(Contracts.active().size() == n0 - 1, "a tap on Drop still drops the job")
	Contracts.active().clear()
	Contracts.active().append_array(keep)
	for c in fill:
		if is_instance_valid(c):
			c.queue_free()
	su.show_tab("jobs")
	await wait(0.2)


func _pad(button: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
	await get_tree().process_frame


func _axis(axis: JoyAxis, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = axis
	e.axis_value = v
	Input.parse_input_event(e)


func _gamepad() -> void:
	var su: StationUi = main.station_ui
	get_viewport().gui_release_focus()
	await _pad(JOY_BUTTON_DPAD_DOWN)
	check(Game.pad_mode, "a gamepad button switches the menus to the gamepad")
	await wait(0.2)
	var fo := get_viewport().gui_get_focus_owner()
	check(fo != null and su.is_ancestor_of(fo), "the station screen has a focused button for the D-pad (%s)" % str(fo))
	# open the market with A on its tab button; A on a row's "+" adds a ton and keeps the focus, A on BUY buys (0.2.39)
	(su._tabs["market"] as Button).grab_focus()
	await _pad(JOY_BUTTON_A)
	await wait(0.2)
	check(su.tab == "market", "A presses the focused tab button")
	var plus: Button = null
	for b in su.content.find_children("*", "Button", true, false):
		if (b as Button).has_meta("qty_plus") and not (b as Button).disabled and su._max_buy(int(Game.state["system"]), str(b.get_meta("qty_plus"))) > 0:
			plus = b
			break
	check(plus != null, "a + button in the market")
	if plus:
		var gid := str(plus.get_meta("qty_plus"))
		su._set_qty(gid, 0)
		plus.grab_focus()
		await _pad(JOY_BUTTON_A)
		await wait(0.2)
		check(su._m_sel == gid and int(su._m_qty.get(gid, 0)) == 1, "A on + selects the good and sets 1 t (%s %s)" % [su._m_sel, str(su._m_qty.get(gid))])
		fo = get_viewport().gui_get_focus_owner()
		check(fo == plus, "the focus stays on + (%s)" % str(fo))
		await _pad(JOY_BUTTON_DPAD_RIGHT)
		fo = get_viewport().gui_get_focus_owner()
		check(fo == su._f_buy, "D-pad right goes from + to BUY (%s in %s)" % [str(fo.get_path()) if fo else "-", "su=%s idx=%d plus=%s" % [str(su.get_path()), fo.get_index() if fo else -1, str(plus.get_path()) if is_instance_valid(plus) else "freed"]])
		var used := Game.cargo_used()
		su._f_buy.grab_focus()
		await _pad(JOY_BUTTON_A)
		await wait(0.2)
		check(Game.cargo_used() == used + 1, "A on BUY buys the ton (%d -> %d)" % [used, Game.cargo_used()])
		fo = get_viewport().gui_get_focus_owner()
		check(fo != null and is_instance_valid(fo) and su.is_ancestor_of(fo), "after the market is rebuilt a button has the focus (%s)" % str(fo))
		await shot("18a_pad_market")
	# Y launches
	await _pad(JOY_BUTTON_Y)
	await wait(4.0)
	check(main.state == "flight" and w().docked_at == null, "Y launches from the station")
	# the left stick steers, the right stick moves the throttle
	_axis(JOY_AXIS_LEFT_X, 1.0)
	await wait(0.2)
	check(p().input_vec.y > 0.5, "left stick right yaws (%.2f)" % p().input_vec.y)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	await wait(0.2)
	var inv := -1.0 if bool(Game.settings.get("invert_y", false)) else 1.0
	check(p().input_vec.x * inv > 0.5, "left stick up pitches the nose up (%.2f)" % p().input_vec.x)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	p().throttle_target = 0.2
	_axis(JOY_AXIS_RIGHT_Y, -1.0)
	await wait(0.5)
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	check(p().throttle_target > 0.4, "right stick up opens the throttle (%.2f)" % p().throttle_target)
	await shot("18b_pad_flight")
	# nothing pressed, the mouse cursor left in a corner: no turning on a TV (no mouse there) or with the gamepad in hand
	var mf := Main.mouse_flight
	Main.mouse_flight = true
	get_viewport().warp_mouse(Vector2(8, 8))
	Game.is_tv = true
	await wait(0.2)
	check(Vector2(p().input_vec.x, p().input_vec.y).length() < 0.01, "TV: the ship does not turn by itself (%s)" % str(p().input_vec))
	Game.is_tv = false
	for i in 6:   # the warp's own mouse motion switches pad_mode off; set it again once the motion has passed
		Game.pad_mode = true
		await get_tree().physics_frame
	check(Vector2(p().input_vec.x, p().input_vec.y).length() < 0.01, "gamepad: a mouse left off-centre does not steer (%s)" % str(p().input_vec))
	Main.mouse_flight = mf
	# Select -> galaxy map: D-pad hops between systems, A sets the jump, B closes
	await _pad(JOY_BUTTON_BACK)
	await wait(0.3)
	check(main.state == "map" and main.gmap.visible, "Select opens the galaxy map")
	var sel0: int = main.gmap.selected
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	if main.gmap.selected == sel0:
		await _pad(JOY_BUTTON_DPAD_LEFT)
	check(main.gmap.selected != sel0, "the D-pad selects another system (%d -> %d)" % [sel0, main.gmap.selected])
	var jt0 := int(Game.state.get("jump_target", -1))
	Game.state["jump_target"] = -1   # a first A only sets the jump (A on the set target would jump)
	if main.gmap.selected == int(Game.state["system"]):
		await _pad(JOY_BUTTON_DPAD_UP)
	await _pad(JOY_BUTTON_A)
	check(int(Game.state.get("jump_target", -1)) == main.gmap.selected, "A sets the jump target (was %d)" % jt0)
	await shot("18c_pad_map")
	Game.state["jump_target"] = jt0
	await _pad(JOY_BUTTON_B)
	await wait(0.2)
	check(main.state == "flight" and not main.gmap.visible, "B closes the map")
	# Start -> pause with the focus on Resume, B resumes
	await _pad(JOY_BUTTON_START)
	await wait(0.2)
	fo = get_viewport().gui_get_focus_owner()
	check(main.state == "pause" and fo != null and main.overlay.is_ancestor_of(fo), "Start pauses, Resume has the focus")
	await shot("18d_pad_pause")
	await _pad(JOY_BUTTON_B)
	await wait(0.2)
	check(main.state == "flight" and not get_tree().paused, "B resumes")
	# Android Back: flight -> pause -> flight
	main._on_back()
	await wait(0.2)
	check(main.state == "pause", "Back pauses the flight")
	main._on_back()
	await wait(0.2)
	check(main.state == "flight", "Back again resumes")
	p().throttle_target = 0.0
	Game.pad_mode = false
	await wait(0.3)
	check(Game.back_pressed() and not Game.back_pressed(), "a Back that arrives twice (key + notification) counts once")
	w().load_system(w().sys_id, "docked", 0)
	main._on_docked(w().docked_at)
	await wait(0.5)


func _ftouch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = at
	e.pressed = down
	Input.parse_input_event(e)


func _fdrag(at: Vector2, rel: Vector2, vel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = at
	e.relative = rel
	e.velocity = vel
	Input.parse_input_event(e)


## Strange things far from home: every kind of oddity is placed in front of the ship, identified up close, scanned or
## caught, and leaves what it should (money for the institute, a pod, pirates, containers, the next Echo system...).
func _oddities() -> void:
	var od: Oddities = w().odd
	Game.state.erase("odd")
	main.launch()
	await wait(0.5)
	w().load_system(24, "jump")
	await wait(1.0)
	_clear_pirates()
	var P := w().true_pos(p())
	var fwd := p().forward()
	var side := fwd.cross(Vector3.UP).normalized()
	# 1. unknown until close
	var gs := od._add_site("ghost", P + fwd * 6000.0)
	await wait(0.2)
	check(od.label(gs) in ["Неопознанный сигнал", "Unknown signal"], "an oddity shows as an unknown signal far away")
	teleport_true(gs["pos"] - fwd * 2000.0, gs["pos"])
	await wait(0.3)
	check(bool(gs["revealed"]) and od.label(gs) in ["Корабль-призрак", "Ghost ship"], "and says what it is within 2.5 km")
	teleport_true(gs["pos"] - fwd * 420.0 + Vector3(0, 90, 0), gs["pos"])
	await wait(0.6)
	await _aim(gs["pos"])
	await shot("17a_odd_ghost")
	check(not od.scanning().is_empty(), "scanning the ghost ship (%s)" % str(od.scanning()))
	await until(func(): return bool(gs["done"]), 10.0)
	check(bool(gs["done"]), "ghost ship scanned")
	var t1: Array = main.hud.transmission()
	check(not t1.is_empty() or not main.hud._tx_queue.is_empty(), "a transmission tells what was found")
	await wait(0.5)
	await shot("17b_odd_transmission")
	_clear_pirates()
	for pd in od._pods:
		teleport_true(pd["pos"] - fwd * 30.0, pd["pos"])
		await wait(0.3)
	check(od._pods.is_empty(), "escape pods (if any) scooped")
	# 2. the crystal runs away, then lets itself be taken
	var cs := od._add_site("artifact", P + side * 5000.0)
	teleport_true(cs["pos"] - side * 1500.0, cs["pos"])
	await wait(0.4)
	await _aim(cs["pos"])
	await shot("17c_odd_crystal")
	var blinks := int(cs["blinks"])
	for k in 4:
		if int(cs["blinks"]) == 0:
			break
		var at: Vector3 = cs["pos"]
		teleport_true(at - side * 600.0, at)
		await until(func(): return (cs["pos"] as Vector3).distance_to(at) > 2000.0, 3.0, 0.1)   # (a slow frame can delay the tick)
		check((cs["pos"] as Vector3).distance_to(at) > 2000.0, "the object blinks away when you come close (%d left)" % int(cs["blinks"]))
	var pay1 := int(Oddities.st()["pay"])
	teleport_true(cs["pos"] - side * 100.0, cs["pos"])
	await wait(0.3)
	check(bool(cs["done"]) and int(Oddities.st()["pay"]) > pay1 and blinks >= 2, "and is caught after it stops (%d blinks)" % blinks)
	var cs2 := od._add_site("artifact", P + side * 3000.0)
	od.on_shot(cs2)
	check(bool(cs2["done"]), "shooting the object makes it vanish")
	# 3. living lights
	var sw := od._add_site("swarm", P - side * 6000.0)
	teleport_true(sw["pos"] - fwd * 900.0 + Vector3(0, 150, 0), sw["pos"])
	await wait(1.0)
	await _aim(sw["pos"])
	await shot("17d_odd_swarm")
	var pay2 := int(Oddities.st()["pay"])
	await until(func(): return bool(sw["done"]), 12.0)
	check(bool(sw["done"]) and int(Oddities.st()["pay"]) > pay2, "living lights observed and paid for")
	# 4. the distress call that is a trap
	var tr := od._add_site("trap", P + fwd * 9000.0)
	teleport_true(tr["pos"] - fwd * 300.0, tr["pos"])
	await wait(0.4)
	await _aim(tr["pos"])
	await shot("17e_odd_trap")
	check(od.label(tr) in ["Сигнал бедствия", "Distress call"], "the trap passes for a distress call")
	var n0 := 0
	for x in w().ships:
		if is_instance_valid(x) and (x as AiShip).faction == "pirate":
			n0 += 1
	await until(func(): return bool(tr["done"]), 8.0)
	var n1 := 0
	for x in w().ships:
		if is_instance_valid(x) and (x as AiShip).faction == "pirate":
			n1 += 1
	check(n1 > n0, "the trap springs: pirates (%d -> %d)" % [n0, n1])
	_clear_pirates()
	# 5. smugglers' cache
	var ca := od._add_site("cache", P - fwd * 9000.0)
	var l0 := w().loot.size()
	teleport_true(ca["pos"] - fwd * 2500.0, ca["pos"])
	await wait(0.4)
	check(w().loot.size() >= l0 + 4, "the cache floats its containers (%d)" % (w().loot.size() - l0))
	teleport_true(ca["pos"] - fwd * 600.0, ca["pos"])
	await wait(0.4)
	await _aim(ca["pos"])
	await shot("17f_odd_cache")
	od._timers.clear()
	# 6. the Echo: a beacon points to the next system, which gets a beacon of its own
	var ec := od._add_site("echo", P + Vector3(0, 3000, 0) + side * 4000.0)
	teleport_true(ec["pos"] - side * 500.0 + Vector3(0, 60, 0), ec["pos"])
	await wait(0.6)
	await _aim(ec["pos"])
	await shot("17g_odd_echo")
	await until(func(): return bool(ec["done"]), 10.0)
	var nxt := Oddities.echo_system()
	check(Oddities.echo_step() == 1 and nxt >= 0 and nxt != 24, "Echo beacon 1 points to %s" % Game.sys_name(nxt))
	check(Game.distance_ly(24, nxt) <= Game.stat("jump") + 0.01, "the next Echo system is one jump away (%.1f ly)" % Game.distance_ly(24, nxt))
	check(Oddities.journal().size() >= 2, "the log of oddities fills up (%d)" % Oddities.journal().size())
	w().load_system(nxt, "jump")
	await wait(0.5)
	var has_echo := false
	for x in w().odd.sites:
		has_echo = has_echo or x["kind"] == "echo"
	check(has_echo, "the next system holds the next beacon")
	main.open_map(false)
	await wait(0.6)
	await shot("17h_odd_map")
	main.close_map()
	await wait(0.3)
	# 7. events with no site: ion storm, a voice, a misjump
	_clear_pirates()
	od = w().odd
	var sh0 := p().shield
	od._storm_start()
	await wait(4.0)
	check(od.storm > 0.5 and p().shield < sh0, "ion storm: static and failing shields (%.0f -> %.0f)" % [sh0, p().shield])
	await shot("17i_odd_storm")
	var l1 := w().loot.size() + Game.cargo_used()
	od._storm_t = 25.5
	# half a second of game time is left; a slow frame (capped physics steps) can stretch it past a fixed real second
	await until(func(): return od._storm_t < 0.0, 5.0, 0.1)
	await wait(0.2)
	check(od._storm_t < 0.0 and w().loot.size() + Game.cargo_used() >= l1 + 6, "the storm passes and leaves crystals (t=%.1f, loot+cargo %d -> %d, hold %d/%d)" % [
		od._storm_t, l1, w().loot.size() + Game.cargo_used(), Game.cargo_used(), int(Game.stat("cargo"))])
	main.hud._tx_queue.clear()
	od._hail()
	await wait(0.3)
	check(not main.hud.transmission().is_empty() or not main.hud._tx_queue.is_empty(), "a strange voice on the comms")
	var jp: Vector3 = w().markers.get("jump_in", Vector3.ZERO)
	var ns := od.sites.size()
	od._misjump()
	await wait(0.3)
	check(w().true_pos(p()).distance_to(jp) > 20000.0 and od.sites.size() == ns + 1, "misjump: thrown far, a signal nearby")
	# 8. the Gate
	var gsys := w().sys_id
	Oddities.st()["echo"] = 4
	Oddities.st()["echo_sys"] = gsys
	w().load_system(gsys, "jump")
	await wait(0.5)
	od = w().odd
	var gate: Dictionary = {}
	for x in od.sites:
		if x["kind"] == "gate":
			gate = x
	check(not gate.is_empty(), "the Gate stands where the last beacon pointed")
	if not gate.is_empty():
		var gn: Node3D = gate["node"]
		var ax := -gn.global_basis.z
		teleport_true(gate["pos"] + ax * 1900.0 + Vector3(0, 200, 0), gate["pos"])
		await wait(0.6)
		await _aim(gate["pos"])
		await shot("17j_odd_gate")
		var j0 := Game.stat("jump")
		teleport_true(gate["pos"] + ax * 200.0, gate["pos"])
		await wait(2.0)
		await _aim(gate["pos"])
		await shot("17k_odd_gate_wakes")
		check(bool(Oddities.st()["resonator"]) and Game.stat("jump") > j0 + 1.9, "the Gate gives the resonator (+2 ly: %.1f -> %.1f)" % [j0, Game.stat("jump")])
		await until(func(): return w().sys_id != gsys, 8.0)
		check(w().sys_id != gsys, "and throws you to another system (%s)" % Game.sys_name(w().sys_id))
	# 9. the institute pays at the next docking
	var cash0 := int(Game.state["cash"])
	var due := int(Oddities.st()["pay"])
	w().dock(w().stations[0])
	await wait(0.4)
	check(due > 0 and int(Game.state["cash"]) >= cash0 + due and int(Oddities.st()["pay"]) == 0, "the institute pays %s for the finds" % UiKit.money(due))
	main.station_ui.show_tab("jobs")
	await wait(0.4)
	await shot("17l_odd_journal")
	Game.state.erase("odd")


## Point the ship at a true position and hold still (for screenshots of what is there).
func _aim(tp: Vector3) -> void:
	p().throttle = 0.0
	p().throttle_target = 0.0
	p().velocity = Vector3.ZERO
	face(w().to_global_from_true(tp))
	await get_tree().process_frame
	face(w().to_global_from_true(tp))


## Docking computer with the planet between the ship and the station (Cyncas B, where a pilot hit the planet):
## the straight line to the slot dips below the crash height, the route must go round.
func _autodock_planet() -> void:
	w().load_system(24, "jump")
	await wait(1.0)
	var st: Station = w().stations[1]
	var pl: Planet = w().planets[1]
	var S := w().true_pos(st)
	var C := pl.true_pos
	var d := (C - S).normalized()
	var e := d.cross(Vector3.UP).normalized()
	var P := S + d * 13430.0 - e * 13540.0 + e.cross(d) * 3730.0  # 19.4 km out, ~2 km up, just over the horizon
	var t0 := clampf((C - P).dot((S - P).normalized()), 0.0, P.distance_to(S))
	var straight := (P + (S - P).normalized() * t0).distance_to(C) - pl.radius
	say("autodock test: start %.0f m from the station, straight line would pass %.0f m above the surface" % [P.distance_to(S), straight])
	teleport_true(P, S)
	_clear_pirates()
	await wait(0.3)
	p().request_dock()
	check(p().autopilot == "dock", "docking computer engaged behind the planet")
	Engine.time_scale = 4.0
	var min_alt := INF
	var hull0 := p().hull
	var t_real := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t_real < 120000 and w().docked_at == null:
		await get_tree().process_frame
		min_alt = minf(min_alt, w().true_pos(p()).distance_to(pl.true_pos) - pl.radius)
		n += 1
		if n % 20 == 0:
			_clear_pirates()
		if n == 240:
			Engine.time_scale = 1.0
			await shot("12b_autodock_round_planet")
			Engine.time_scale = 4.0
	Engine.time_scale = 1.0
	check(min_alt > pl.radius * 0.015 + 500.0, "docking computer goes round the planet (lowest %.0f m above it)" % min_alt)
	check(w().docked_at == st, "docked at the station behind the planet (%.0f s)" % ((Time.get_ticks_msec() - t_real) / 1000.0))
	check(p().hull >= hull0 - 1.0, "no planet crash on the way")
	if w().docked_at == null:
		w().dock(st)
	await wait(0.5)


func _clear_pirates() -> void:
	for s in w().ships.duplicate():
		if is_instance_valid(s) and (s as AiShip).faction == "pirate" and not (s is BaseGun):
			w().ships.erase(s)
			(s as Node).queue_free()


## 0.2.55, getting out of WANTED: stray hits on a patrol fighting pirates are no crime, hits on a patrol in peace
## time are; the Bounties tab sells the fine; a pirate base clears it too (Marta's errand: in _marta_errand).
func _pardons() -> void:
	w().load_system(1, "docked")
	main._on_docked(w().docked_at)
	await wait(1.0)
	main.launch()
	await wait(2.5)
	var sec0 = w().sys.get("security", 2)
	w().sys["security"] = 0
	for s in w().ships.duplicate():
		if is_instance_valid(s) and (s as AiShip).faction == "pirate" and not (s is BaseGun):
			w().ships.erase(s)
			(s as Node).queue_free()
	await wait(0.2)
	Game.state["wanted"] = false
	w()._lawful_hits = 0.0
	var pal := w().spawn_ai_near("police", "police", w().true_pos(p()) + p().forward() * 700.0)
	pal.set_hunt_pirates()
	for k in 3:
		w()._on_ai_hit(pal, p())
	check(not bool(Game.state.get("wanted", false)) and pal.mode == "hunt_pirates" and w()._lawful_hits < 1.0,
		"three stray hits on a patrol fighting pirates: no crime, it keeps fighting")
	var cop := w().spawn_ai_near("police", "police", w().true_pos(p()) + p().forward() * 900.0 + p().global_basis.x * 300.0)
	check(not w().friendly_fire(cop), "a patrol in peace time is not in a fight")
	for k in 3:
		w()._on_ai_hit(cop, p())
	check(bool(Game.state.get("wanted", false)), "three hits on a patrol in peace time: wanted")
	for s in [pal, cop]:
		w().ships.erase(s)
		(s as Node).queue_free()
	# the fine on the Bounties tab
	Game.state["cash"] = maxi(int(Game.state["cash"]), World.FINE + 2000)
	var c0 := int(Game.state["cash"])
	w().dock(w().stations[0])
	await wait(1.0)
	main._clear_overlay()
	main.station_ui.show_tab("bounties")
	await wait(0.4)
	var fb: Button = main.station_ui.fine_btn
	check(fb != null and not fb.disabled, "Bounties tab: the fine for a wanted pilot")
	await shot("63_fine")
	if fb:
		fb.pressed.emit()
	await wait(0.4)
	check(not bool(Game.state.get("wanted", false)) and int(Game.state["cash"]) == c0 - World.FINE, "fine paid: no longer wanted")
	check(main.station_ui.fine_btn == null, "the fine card is gone")
	Game.state["wanted"] = true
	check(w().pardon("base") and not bool(Game.state.get("wanted", false)), "a pirate base clears it")
	check(not w().pardon("fine"), "no pardon for a pilot who is not wanted")
	w().sys["security"] = sec0


## 0.2.56: a crowded system names one station per planet plus the job stations; a delivery paid on docking shows
## its own window before Marta's call, and "Great!" goes on to her.
func _jobs_and_marks() -> void:
	var sid := -1
	for s in Game.galaxy["systems"]:
		var i := int(s["id"])
		var sts: Array = Game.system_data(i).get("stations", [])
		if Contracts.hops_from_home(i) >= Contracts.ERRAND_HOPS and sts.size() >= 4 and Game.space_stations(i).size() == sts.size() \
				and int(sts[0].get("planet", -1)) == int(sts[1].get("planet", -2)):
			sid = i
			break
	check(sid >= 0, "a far system with 4+ stations, two round one planet")
	if sid < 0:
		return
	var n: int = Game.system_data(sid)["stations"].size()
	var planets := {}
	for s in Game.system_data(sid)["stations"]:
		planets[int(s.get("planet", -1))] = true
	Game.state["contracts"] = []
	Game.state["errand"] = {}
	Game.state["errand_cool"] = {}
	Game.state["cargo"] = {}
	w().load_system(sid, "docked", 0)
	main._on_docked(w().docked_at)
	await wait(0.5)
	main.station_ui._marta_close()
	var hud = main.hud
	var named: Array = hud.labelled_stations()
	check(named.size() == planets.size() and named.has(w().stations[0]) and not named.has(w().stations[1]),
		"%d stations: %d named, one per planet" % [n, named.size()])
	var good: String = Game.goods_by_id.keys()[0]
	Game.state["contracts"] = [{"id": "at_jobwin", "type": "delivery", "sys": sid, "station": 1, "good": good, "qty": 2, "reward": 1234}]
	named = hud.labelled_stations()
	check(named.has(w().stations[1]) and not named.has(w().stations[0]) and named.size() == planets.size(),
		"the job's station is named instead of its planet's first one")
	main.launch()
	await wait(1.0)
	await shot("64_station_marks")
	# dock at the job's station with the goods aboard: the job window first, then Marta
	Game.state["cargo"] = {good: 2}
	Game.cargo_changed.emit()
	var c0 := int(Game.state["cash"])
	w().load_system(sid, "docked", 1)
	Game.state["jobs_paid"] = []
	Contracts.on_dock(sid, 1)
	main._on_docked(w().docked_at)
	await wait(1.0)
	var ui: StationUi = main.station_ui
	check(int(Game.state["cash"]) == c0 + 1234 and Contracts.active().is_empty(), "the delivery is paid")
	check(ui.marta_dlg != null and main.overlay == ui.marta_dlg and str(ui.marta_dlg.get_meta("marta")) == "jobs",
		"the job window comes before Marta")
	await shot("65_jobs_done")
	if ui.marta_dlg != null and ui.marta_dlg.has_meta("ok"):
		(ui.marta_dlg.get_meta("ok") as Button).pressed.emit()
	await wait(0.5)
	check(ui.marta_dlg != null and main.overlay == ui.marta_dlg and str(ui.marta_dlg.get_meta("marta")) == "offer",
		"then Marta calls with her errand")
	if ui.marta_dlg:
		(ui.marta_dlg.get_meta("on_cancel") as Callable).call()
	await wait(0.3)
	check(main.overlay == null, "and her window closes")
	Game.state["errand_cool"] = {}


## Marta's urgent errand in a system 3+ jumps out: offer, take, fly, hand over; then ambush, deadline and leaving.
func _marta_errand() -> void:
	var sid := -1
	for s in Game.galaxy["systems"]:
		var i := int(s["id"])
		if Contracts.hops_from_home(i) >= Contracts.ERRAND_HOPS and Game.system_data(i).get("stations", []).size() >= 2:
			sid = i
			break
	check(sid >= 0, "a far system with two stations for Marta")
	if sid < 0:
		return
	check(Contracts.hops_from_home(1) < Contracts.ERRAND_HOPS, "no errands near home")
	Game.state["errand"] = {}
	Game.state["errand_cool"] = {}
	Game.state["cargo"] = {}
	Game.cargo_changed.emit()
	w().load_system(sid, "docked", 0)
	main._on_docked(w().docked_at)
	await wait(1.0)
	var ui: StationUi = main.station_ui
	check(ui.marta_dlg != null and main.overlay == ui.marta_dlg and ui.marta_yes != null and not ui.marta_yes.disabled
		and not ui._margin.visible, "Marta calls with an errand, in a window of her own over the hangar")
	await shot("16e_marta_offer")
	var say: Label = ui.marta_dlg.get_meta("text")
	var story := say.text
	(ui.marta_dlg.get_meta("more") as Button).pressed.emit()
	await wait(0.3)
	check(say.text != story and say.text.contains(Contracts.station_name(sid, int(ui._offer["to_st"]))), "Tell me more: the route, the clock, the danger")
	await shot("16e2_marta_more")
	(ui.marta_dlg.get_meta("more") as Button).pressed.emit()
	check(say.text == story, "and back to her call")
	var o: Dictionary = ui._offer.duplicate()
	check(int(o.get("reward", 0)) >= 10000, "errand pays well (%d)" % int(o.get("reward", 0)))
	ui._marta_take()
	await wait(0.3)
	check(main.overlay == null and ui._margin.visible and ui.tut_box.visible, "taking it closes her window, the station is back")
	var e := Contracts.errand()
	check(not e.is_empty() and int(Game.state["cargo"].get(str(o["good"]), 0)) == int(o["qty"]), "errand load in the hold")
	check(Contracts.errand_offer(sid, 0).is_empty(), "one errand at a time")
	main.launch()
	await wait(2.5)
	var dest: Station = w().stations[int(o["to_st"])]
	check(w().nav_target == dest, "nav marker on the errand station")
	check(main.hud.top_label.text.contains("Марта" if Game.lang() == "ru" else "Marta"), "errand timer on the HUD")
	e["ambush"] = false
	Game.state["pending_bounty"] = 0
	var cash0 := int(Game.state["cash"])
	teleport_true(w().true_pos(dest) + dest.axis_out() * 900.0, w().true_pos(dest))
	await wait(0.5)
	Game.state["wanted"] = true     # 0.2.55: Marta gets a wanted pilot off the hook
	w().dock(dest)
	await wait(1.0)
	check(int(Game.state["cash"]) == cash0 + int(o["reward"]) and Contracts.errand().is_empty(), "errand paid on arrival")
	check(ui.marta_dlg != null and str(ui.marta_dlg.get_meta("marta")) == "thanks", "Marta says thanks")
	check(not bool(Game.state.get("wanted", false)) and ui.marta_dlg != null
		and (ui.marta_dlg.get_meta("text") as Label).text.contains("розыск" if Game.lang() == "ru" else "wanted"),
		"Marta's errand clears the wanted pilot, and she says so")
	await shot("16f_marta_thanks")
	ui._marta_close()
	await wait(0.3)
	# a second one: the ambush, then the clock runs out
	Contracts.errand_take(o)
	main.launch()
	await wait(2.0)
	var e2 := Contracts.errand()
	e2["ambush"] = true
	e2["undock_t"] = Game.play_time - 30.0
	var n0 := 0
	for s in w().ships:
		if is_instance_valid(s) and (s as AiShip).faction == "pirate":
			n0 += 1
	await wait(0.5)
	var n1 := 0
	for s in w().ships:
		if is_instance_valid(s) and (s as AiShip).faction == "pirate":
			n1 += 1
	check(bool(e2.get("ambushed", false)) and n1 > n0, "pirates ambush the errand (%d -> %d)" % [n0, n1])
	e2["deadline"] = Game.play_time - 1.0
	await wait(0.3)
	check(Contracts.errand().is_empty(), "errand fails when time is up")
	for s in w().ships.duplicate():
		if is_instance_valid(s) and (s as AiShip).faction == "pirate" and not (s is BaseGun):
			w().ships.erase(s)
			(s as Node).queue_free()
	# a third one is lost by leaving the system
	Contracts.errand_take(o)
	w().load_system(1, "jump")
	await wait(0.5)
	check(Contracts.errand().is_empty(), "errand fails when you leave the system")
	Game.state["cargo"] = {}
	Game.cargo_changed.emit()


## The ship market: buy the Falcon and the Titan (the player's ship node is rebuilt with their guns), the 3D look,
## the missile fabricator, slower pirate shields, the hold blocks a smaller ship, other pilots see the new model,
## then back to the Sparrow for the rest of the test.
## 0.2.34: galaxy news, the black market and police scans, the pirate base, paint schemes.
func _features_034() -> void:
	# ---- 0.2.35: an emptied station hold refills to the system's normal stock (and a glut drains back)
	var sk := "stock:0:machinery"
	var norm := int(Game.system_data(0)["market"]["goods"]["machinery"]["stock"])
	var keep = Game.market_offsets.get(sk)
	var keep1 = Game.market_offsets.get("stock:1:machinery")
	Game.market_offsets[sk] = 0
	Game.regen_stock(25 * 60.0)
	var half := Game.stock(0, "machinery")
	Game.regen_stock(30 * 60.0)
	var full_back := not Game.market_offsets.has(sk) and Game.stock(0, "machinery") == norm
	Game.market_offsets["stock:1:machinery"] = 300
	for i in 60:
		Game.regen_stock(60.0)
	var drained := Game.stock(1, "machinery")
	check(half > norm * 0.4 and half < norm * 0.6 and full_back and drained < 120 and drained > 11,
		"stock refills: Helios machinery 0 -> %d t in 25 min -> %d t (normal %d); a 300 t glut in Kordit -> %d t in an hour" % [half, Game.stock(0, "machinery"), norm, drained])
	if keep != null:
		Game.market_offsets[sk] = keep
	Game.market_offsets.erase("stock:1:machinery")
	if keep1 != null:
		Game.market_offsets["stock:1:machinery"] = keep1
	say("0.2.34 features")
	# ---- news: the clock gives 2-3 stories; pinned ones move prices and pirates
	Game.news_override = []
	var real := Game.news()
	var ok_news := real.size() >= 2
	for e in real:
		ok_news = ok_news and int(e["sys"]) >= 0 and int(e["sys"]) < Game.galaxy["systems"].size() and int(e["ends"]) > Game.news_now()
	check(ok_news, "galaxy news from the clock: %d stories (%s)" % [real.size(), ", ".join(PackedStringArray(real.map(func(e): return "%s@%d" % [e["kind"], e["sys"]])))])
	Game.news_override = [{"kind": "pirates", "sys": 33, "ends": Game.news_now() + 600, "id": "x"}]
	var med0 := Game.price(0, "medicine")
	var iron0 := Game.price(0, "iron")
	Game.news_override = [{"kind": "shortage", "sys": 0, "good": "medicine", "ends": Game.news_now() + 4000, "id": "t0"},
		{"kind": "glut", "sys": 0, "good": "iron", "ends": Game.news_now() + 1500, "id": "t1"},
		{"kind": "pirates", "sys": 20, "ends": Game.news_now() + 600, "id": "t2"}]
	check(Game.price(0, "medicine") > med0 * 1.3 and Game.price(0, "iron") < iron0 * 0.7,
		"news move prices: medicine %.0f -> %.0f, iron %.0f -> %.0f" % [med0, Game.price(0, "medicine"), iron0, Game.price(0, "iron")])
	check(Game.pirate_outbreak(20) and not Game.pirate_outbreak(0), "pirate outbreak flagged for its system")
	w().load_system(0, "docked")
	main._on_docked(w().docked_at)
	await wait(0.8)
	var su = main.station_ui
	su.show_tab("news")
	await wait(0.4)
	await shot("19a_news")
	var cards := 0
	for c in su.content.get_children():
		if c.has_meta("news"):
			cards += 1
	check(cards == 3, "the News tab shows the three stories (%d cards)" % cards)
	# ---- the black market: weapons are banned in Helios, still sell there at x1.4
	Game.state["cargo"] = {"weapons": 6}
	su.show_tab("market")
	await wait(0.4)
	await shot("19b_black_market")
	var bp := Game.black_price(0, "weapons")
	var c0 := int(Game.state["cash"])
	Game.sell("weapons", 1)
	check(Game.is_illegal(0, "weapons") and int(Game.state["cash"]) - c0 == bp and bp > Game.sell_price(0, "weapons") * 1.3,
		"black market: banned weapons sell for %d (legal price %d)" % [bp, Game.sell_price(0, "weapons")])
	# ---- customs at docking
	w().scan_force = true
	main.launch()
	await wait(3.0)
	c0 = int(Game.state["cash"])
	w().dock(w().stations[0])
	main._on_docked(w().docked_at)
	await wait(0.5)
	check(int(Game.state["cargo"].get("weapons", 0)) == 0 and int(Game.state["cash"]) < c0, "customs confiscate contraband and fine (%d cr)" % (c0 - int(Game.state["cash"])))
	w().scan_force = false
	# ---- a police patrol scans the hold in flight
	Game.state["cargo"] = {"weapons": 3}
	main.launch()
	await wait(4.0)
	p().throttle = 0.0
	p().throttle_target = 0.0
	p().velocity = Vector3.ZERO
	var tp := w().true_pos(p())
	var cop := w().spawn_ai_near("police", "police", tp)
	cop.set_patrol([tp + p().forward() * 1400.0 + Vector3(0, 200, 0), tp + p().forward() * 1400.0 + Vector3(2000, 200, 0)], 0.0)
	w()._scan_cd = 0.0
	check(await until(func(): return w().scan_ship == cop, 4.0), "a police patrol starts scanning the hold")
	await until(func(): return w().scan_frac > 0.4, 8.0)
	await shot("19c_police_scan")
	c0 = int(Game.state["cash"])
	check(await until(func(): return int(Game.state["cargo"].get("weapons", 0)) == 0, 12.0) and int(Game.state["cash"]) < c0 and not bool(Game.state.get("wanted", false)),
		"the scan finds the weapons: confiscated and fined, not wanted")
	# running from a scan makes you wanted
	Game.state["cargo"] = {"weapons": 2}
	w()._scan_cd = 0.0
	check(await until(func(): return w().scan_ship != null, 6.0), "the next scan starts")
	p().global_position = cop.global_position + (p().global_position - cop.global_position).normalized() * 6000.0
	await until(func(): return bool(Game.state.get("wanted", false)), 3.0)
	check(bool(Game.state.get("wanted", false)) and w().scan_ship == null, "running from a scan: wanted")
	Game.state["wanted"] = false
	Game.state["cargo"] = {}
	w().ships.erase(cop)
	cop.queue_free()
	# ---- the pirate base in Nador Prime (with the pinned outbreak there: bounties x1.5)
	var bd: Dictionary = Game.state.get("base_down", {})
	bd.erase("20")
	Game.state["base_down"] = bd
	w().load_system(20, "docked")
	main._on_docked(w().docked_at)
	await wait(0.5)
	var pb: PirateBase = w().pbase
	check(pb != null and pb.core() != null and pb.turrets_alive() == 4, "Nador Prime has a pirate base: citadel + 4 turrets")
	if pb == null:
		return
	main.launch()
	await wait(3.0)
	_clear_pirates()
	pb = w().pbase
	var core := pb.core()
	# the player 1.4 km out, looking at the citadel
	var bt := pb.marker_pos()
	var t1: BaseGun = pb.parts[1]
	var out := (w().true_pos(t1) - bt).normalized()
	teleport_true(bt + out * 1500.0 + Vector3(0, 250, 0), bt)
	p().auto_input = true
	await wait(0.3)
	await shot("19d_pirate_base")
	var h0 := core.hull
	core.take_damage(800.0, p(), core.global_position)
	check(core.hull == h0, "the citadel's shield holds while turrets stand")
	var fired := await until(func():
		p().shield = p().max_shield
		p().hull = p().max_hull
		for b in w().proj._bolts:
			if b["owner"] is BaseGun:
				return true
		return false, 6.0, 0.1)
	check(fired, "the base turrets fire at the player")
	var pend0 := int(Game.state["pending_bounty"])
	for i in range(1, pb.parts.size()):
		var t: BaseGun = pb.parts[i]
		if is_instance_valid(t) and not t.dead:
			t.take_damage(99999.0, p(), t.global_position)
		await wait(0.2)
	check(pb.turrets_alive() == 0 and int(Game.state["pending_bounty"]) - pend0 == int(4 * PirateBase.TURRET_BOUNTY * 1.5),
		"four turrets destroyed: %d cr bounty (x1.5 outbreak)" % (int(Game.state["pending_bounty"]) - pend0))
	var chief := await until(func():
		for s in w().ships:
			if is_instance_valid(s) and (s as AiShip).has_meta("ace") and (s as AiShip).ship_id == "pirate_interceptor":
				return true
		return false, 3.0)
	check(chief, "the base chief flies out when the shield falls")
	await shot("19e_shield_down")
	_clear_pirates()
	var loot0 := w().loot.size()
	pend0 = int(Game.state["pending_bounty"])
	if is_instance_valid(core) and not core.dead:
		core.take_damage(99999.0, p(), core.global_position)
	await wait(1.0)
	check(not PirateBase.alive_in(20) and w().loot.size() - loot0 >= 10 and int(Game.state["pending_bounty"]) - pend0 == int(PirateBase.CORE_BOUNTY * 1.5),
		"the citadel falls: bounty %d, %d spoils, rebuilt in %d min" % [int(Game.state["pending_bounty"]) - pend0, w().loot.size() - loot0, PirateBase.down_for(20) / 60])
	await shot("19f_base_destroyed")
	p().auto_input = false
	_clear_pirates()
	# ---- co-op: another pilot's hit on a part lands on our copy
	bd = Game.state.get("base_down", {})
	bd.erase("20")
	w().load_system(20, "docked")
	main._on_docked(w().docked_at)
	await wait(0.3)
	var t2: BaseGun = w().pbase.parts[2]
	var hh := t2.hull + t2.shield
	Net.base_hit.emit(7, 2, 50.0)
	check(t2.hull + t2.shield == hh - 50.0, "co-op: another pilot's hit on a turret lands here")
	Game.state["base_down"] = {"20": int(Time.get_unix_time_from_system())}
	# ---- paint schemes
	w().load_system(0, "docked")
	main._on_docked(w().docked_at)
	await wait(0.6)
	Game.state["paints"] = []
	Game.state["paint"] = "factory"
	su._y_sec = "paint"
	su.show_tab("shipyard")
	await wait(0.3)
	var paint_card: Control = su.content.find_child("Paint_crimson", true, false)
	if paint_card:
		su._sc.ensure_control_visible(paint_card)
	await wait(0.3)
	await shot("19g_paints")
	check(_fits_width(su.content), "the shipyard fits the panel: no sideways scroll")
	var cp := int(Game.state["cash"])
	check(Game.choose_paint("crimson") and Game.owns_paint("crimson") and cp - int(Game.state["cash"]) == 2500, "buy the Crimson paint")
	check(p().paint_id == "crimson" and not p()._paint_slots.is_empty(), "the player's ship wears it (%d painted surfaces)" % p()._paint_slots.size())
	cp = int(Game.state["cash"])
	Game.choose_paint("factory")
	Game.choose_paint("crimson")
	check(int(Game.state["cash"]) == cp and p().paint_id == "crimson", "a paint bought once is free to put back on")
	su.open_ship_look(str(Game.state["ship"]))
	await wait(1.2)
	check(su.look_view.ship.paint_id == "crimson", "the 3D look shows the ship in its paint")
	await shot("19h_paint_look")
	su.close_ship_look()
	var rs := RemoteShip.new()
	w().universe.add_child(rs)
	rs.setup_remote(999, "Tester", "cobra")
	rs.apply_state({"p": [0, 0, 0], "q": [0, 0, 0, 1], "v": [0, 0, 0], "pt": "gold"}, w())
	check(rs.paint_id == "gold", "another pilot's ship shows their paint")
	rs.queue_free()
	Game.news_override = []


## 0.2.58: the name field stays above an on-screen keyboard (it covers up to 60 % of a phone's screen).
func _name_screen() -> void:
	var got := {"n": ""}
	main._set_overlay(Screens.pilot_name(func(n: String): got["n"] = n, main._clear_overlay, main._clear_overlay, "This name is taken by another pilot"))
	await wait(0.4)
	await shot("22_pilot_name")
	var le := main.overlay.get_meta("field") as LineEdit
	if Game.use_touch() or Game.is_mobile():
		var end := (le.get_global_transform() * le.size).y / get_viewport().get_visible_rect().size.y
		check(end < 0.38, "the name field is above an on-screen keyboard (its lower edge at %d %% of the screen)" % int(end * 100))
	check(_on_screen(le), "the name field is on the screen")
	le.text = "A"
	le.text_submitted.emit("A")
	check(got["n"] == "", "a one-letter name is not sent")
	le.text = "Hawk"
	le.text_submitted.emit("Hawk")
	check(got["n"] == "Hawk", "Done on the keyboard signs the pilot in")
	main._clear_overlay()


## 0.2.60: signing in with a code from another device (the server side: tools/link_check.sh).
func _finger(i: int, at: Vector2, down: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = i
	t.position = get_viewport().get_screen_transform() * at
	t.pressed = down
	Input.parse_input_event(t)
	await wait(0.15)


func _press_key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await wait(0.1)


func _last_message() -> String:
	return (main.hud._msgs[-1][0] as Label).text if not main.hud._msgs.is_empty() else ""


## 0.2.62: the ready-made phrases: the CHAT button, the panel, what the others see, the pause menu for the gamepad.
func _phrases() -> void:
	var skip: bool = bool(Game.state.get("tutorial_done", false))
	Game.state["tutorial_done"] = true
	if main.state == "title":
		main._start_world()
		await wait(1.0)
	if w().docked_at:
		main.launch()
		await wait(1.0)
	main.hud.tut_panel.visible = false
	main.mouse_flight = false
	var pl := p()
	var auto := pl.auto_input
	pl.auto_input = false
	pl.autopilot = ""
	pl.throttle_target = 0.0
	var st: Station = w().stations[0]
	teleport_true(w().true_pos(st) + st.axis_out() * 2200.0 + Vector3(500, 300, 0), w().true_pos(st))
	pl.velocity = Vector3.ZERO
	await wait(0.6)
	var panel: ChatPanel = main.hud.chat
	var ru := Game.lang() == "ru"
	Net.names = {}
	panel.toggle()
	check(not ChatPanel.is_open, "phrases: nobody to talk to, the panel stays closed")
	Net.online = true
	Net.names = {9998: "Капитан Александр 77"}
	Net._said = []
	var q := pl.global_basis.get_rotation_quaternion()
	var at := w().true_pos(pl) + pl.forward() * 160.0 + pl.global_basis.x * 28.0 + pl.global_basis.y * 12.0
	var state := {"t": "s", "id": 9998, "p": [at.x, at.y, at.z], "q": [q.x, q.y, q.z, q.w], "v": [0, 0, 0], "sh": 100, "hu": 100, "dk": false, "th": 0.3, "ship": "cobra", "pt": "factory"}
	w()._on_net_state(9998, state)
	await wait(0.4)
	if Game.use_touch():
		var tc: TouchControls = main.touch
		var cr := Rect2()
		for b in tc._buttons:
			if b[0] == "chat":
				cr = tc._rect(b[1])
		for b in tc._buttons:
			if b[0] != "chat":
				check(not cr.intersects(tc._rect(b[1])), "CHAT is clear of %s" % b[0])
			check(b[0] in ["view", "map", "pause"] or not panel._panel().intersects(tc._rect(b[1])), "the phrases are clear of %s" % b[0])
		await _finger(0, tc.size * Vector2(0.4, 0.5), true)      # the thumb steers, over what will be the panel
		check(tc._stick_id == 0, "a finger on the stick")
		await _finger(1, cr.get_center(), true)
		await _finger(1, cr.get_center(), false)
		check(ChatPanel.is_open, "CHAT opens the phrases")
		await shot("71_chat_panel")
		await _finger(1, panel._cell(1).get_center(), true)
		await _finger(1, panel._cell(1).get_center(), false)
		check(not ChatPanel.is_open and _last_message().ends_with(Chat.text("follow")), "the second finger picks a phrase (%s)" % _last_message())
		check(tc._stick_id == 0, "the thumb still steers")
		await _finger(0, tc.size * Vector2(0.4, 0.5), false)
	else:
		await _press_key(KEY_ENTER)
		check(ChatPanel.is_open, "Enter opens the phrases")
		await shot("71_chat_panel")
		var pips: Vector3 = pl.pips
		await _press_key(KEY_2)
		check(not ChatPanel.is_open and _last_message().ends_with(Chat.text("follow")), "key 2 says the second phrase (%s)" % _last_message())
		check(pl.pips == pips, "the key did not move the power")
		await _press_key(KEY_ENTER)
		var heat: float = pl.heat
		for down in [true, false]:
			var mb := InputEventMouseButton.new()
			mb.button_index = MOUSE_BUTTON_LEFT
			mb.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			mb.position = get_viewport().get_screen_transform() * panel._cell(4).get_center()
			mb.global_position = mb.position
			mb.pressed = down
			Input.parse_input_event(mb)
			await wait(0.25)
		check(not ChatPanel.is_open and _last_message().ends_with(Chat.text("coming")), "a click says a phrase (%s)" % _last_message())
		check(pl.heat <= heat, "the click did not fire the lasers")
		await _press_key(KEY_ENTER)
		await _press_key(KEY_ESCAPE)
		check(not ChatPanel.is_open and main.state == "flight", "Esc closes the phrases, not the game")
	for i in Chat.PHRASES.size():
		check(panel.phrase_size(i) >= 13, "the phrase %s is readable (%d)" % [Chat.PHRASES[i][0], panel.phrase_size(i)])
	Net._on_message({"t": "say", "id": 9998, "name": "Капитан Александр 77", "p": "follow"})
	w()._on_net_state(9998, state)
	await wait(0.4)
	var r: RemoteShip = w().remotes.get(9998)
	check(r != null and r.bubble.visible and r.bubble.text.contains(Chat.text("follow")), "the phrase stands over the ship of the pilot")
	check(_last_message() == "Капитан Александр 77: " + Chat.text("follow"), "and in the news (%s)" % _last_message())
	await shot("71b_chat_heard")
	var n: int = main.hud._msgs.size()
	Net._on_message({"t": "say", "id": 9998, "name": "X", "p": "future"})
	check(main.hud._msgs.size() == n, "a phrase of a newer version is left out")
	Net._said = []
	var sent := 0
	for i in 6:
		sent += int(Net.say("hello"))
	check(sent == Net.SAY_MAX, "no more than %d phrases in a row (%d)" % [Net.SAY_MAX, sent])
	Net._said = []
	main.open_pause()
	await wait(0.4)
	await shot("71c_chat_pause")
	check(_on_screen(main.overlay.get_meta("box")), "the pause menu fits the screen")
	var pad := Game.pad_mode
	Game.pad_mode = true
	main._open_phrases()
	await wait(0.4)
	var fo := get_viewport().gui_get_focus_owner()
	check(fo is Button and (fo as Button).text == Chat.text("hello"), "the gamepad starts on the first phrase")
	check(_on_screen(main.overlay.get_meta("box")), "the phrases in the pause menu fit the screen")
	await shot("71d_chat_pad")
	await _pad(JOY_BUTTON_A)
	await wait(0.3)
	check(main.state == "flight" and not get_tree().paused and _last_message().ends_with(Chat.text("hello")), "A says it and flies on (%s)" % _last_message())
	Game.pad_mode = pad
	Net._on_message({"t": "left", "id": 9998, "name": ""})
	check(Net.others() == 0, "the pilot left: nobody to talk to")
	Net.online = false
	Net._said = []
	pl.auto_input = auto
	Game.state["tutorial_done"] = skip


func _link_screens() -> void:
	var got := {"n": "", "login": false}
	main._set_overlay(Screens.pilot_name(func(_n: String): pass, main._clear_overlay, main._clear_overlay, "", func(): got["login"] = true))
	await wait(0.4)
	var lb := main.overlay.get_meta("login") as Button
	check(_on_screen(lb), "the name window offers to sign in with a code")
	await shot("22b_name_login")
	lb.pressed.emit()
	check(got["login"], "the button opens the code window")
	main._set_overlay(Screens.enter_code(func(n: String): got["n"] = n, main._clear_overlay))
	await wait(0.4)
	await shot("22c_enter_code")
	var le := main.overlay.get_meta("field") as LineEdit
	check(_on_screen(le), "the code field is on the screen")
	if Game.use_touch() or Game.is_mobile():
		var end := (le.get_global_transform() * le.size).y / get_viewport().get_visible_rect().size.y
		check(end < 0.38, "the code field is above an on-screen keyboard (%d %%)" % int(end * 100))
	le.text_submitted.emit("")
	le.text = "1234 567"
	le.text_submitted.emit(le.text)
	check(got["n"] == "" and (main.overlay.get_meta("error") as Label).visible, "a short code is not sent")
	le.text = "1234 5678"
	le.text_submitted.emit(le.text)
	check(got["n"] == "12345678", "the code is sent as 8 digits")
	main._set_overlay(Screens.link_code(main._clear_overlay))
	Net.link_code.emit("04829175", 1800)
	await wait(0.8)
	check((main.overlay.get_meta("label") as Label).text == "0482 9175", "the code is shown in two groups")
	check(_on_screen(main.overlay.get_meta("focus")), "the code window fits the screen")
	await shot("22d_link_code")
	Net.link_code.emit("04829175", 0)
	await wait(0.8)
	check((main.overlay.get_meta("label") as Label).text == "—", "an expired code disappears")
	var had := Net.key
	Net.key = "x"
	main._set_overlay(Screens.settings(main._clear_overlay, func(): pass, func(): pass))
	await wait(0.4)
	await shot("22e_settings_link")
	Net.key = had
	main._clear_overlay()


## 0.2.58: another pilot 250 ms away with late and bunched packets flies without stops and leaps (NetTrack).
func _smooth_remote() -> void:
	var tr := NetTrack.new()
	var path := func(ms: float) -> Vector3: return Vector3(sin(ms * 0.0006) * 400.0, 0, cos(ms * 0.0006) * 400.0)
	var late := [250, 262, 255, 700, 600, 500, 400, 300, 251, 270, 258, 266, 320, 252, 259, 261, 254, 280, 257, 263]
	var sent := 0
	var ok := true
	var last := Vector3.ZERO
	for i in 1200:
		var now := i * 1000.0 / 60.0
		while sent * 100.0 + late[sent % 20] <= now:
			var ts := sent * 100.0
			var p0: Vector3 = path.call(ts)
			tr.push(now, ts, p0, Quaternion.IDENTITY, ((path.call(ts + 1.0) as Vector3) - p0) * 1000.0)
			sent += 1
		tr.advance(now, 1.0 / 60.0)
		var v := (tr.pos - last).length() * 60.0
		last = tr.pos
		if i > 300 and (v < 240.0 * 0.6 or v > 240.0 * 1.5):
			ok = false
	check(ok and sent > 150, "a pilot on a bad 250 ms link flies smoothly (steady speed, no stops or leaps)")


func _ship_shop() -> void:
	say("ship shop")
	w().load_system(0, "docked")
	main._on_docked(w().docked_at)
	await wait(0.8)
	Game.state["cargo"] = {}
	Game.add_cash(1500000)
	main.station_ui._y_sec = "ships"
	main.station_ui.show_tab("shipyard")
	await wait(0.4)
	await shot("18a_ship_shop")
	var su = main.station_ui
	var net := int(Game.SHOP["falcon"]["price"]) - su._trade_in("sparrow")
	var cash0 := int(Game.state["cash"])
	su._buy_ship("falcon", net)
	await wait(0.3)
	check(str(Game.state["ship"]) == "falcon" and int(Game.state["cash"]) == cash0 - net, "buy the Falcon (part exchange)")
	check(p().ship_id == "falcon" and p().lasers.size() == 4 and p().cam.current, "the player flies the Falcon: four cannons, own camera")
	check(is_equal_approx(p().max_shield, roundf(Game.upgrade_value("shields") * 1.6)), "Falcon shield x1.6")
	main.launch()
	await wait(2.5)
	var bolts0: int = w().proj._bolts.size()
	p().fire_lasers(p().forward())
	check(w().proj._bolts.size() - bolts0 == 4, "Falcon fires four bolts")
	await shot("18b_falcon_flight")
	w().dock(w().stations[0])
	main._on_docked(w().docked_at)
	await wait(0.5)
	# the 3D look at a ship in the yard
	su.open_ship_look("titan")
	await wait(1.0)
	check(su.look != null and su.look_view.ship != null and su.look_view.ship.ship_id == "titan" and su.look_view.ship.lasers.size() == 6,
		"the yard shows the Titan in 3D (six guns)")
	await wait(1.5)   # the swoop settles
	await shot("18f_look_titan")
	check(get_viewport().disable_3d, "the hangar is not drawn behind the 3D look")
	# a finger drag turns the ship (the yard's list scrolling must not eat it)
	var lv: ShipViewer = su.look_view
	var c := lv.get_global_rect().get_center()
	var yaw0 := lv.yaw
	var tch := InputEventScreenTouch.new()
	tch.index = 0
	tch.position = c
	tch.pressed = true
	Input.parse_input_event(tch)
	for k in 6:
		var dr := InputEventScreenDrag.new()
		dr.index = 0
		dr.position = c + Vector2(40 * (k + 1), 0)
		dr.relative = Vector2(40, 0)
		Input.parse_input_event(dr)
		await get_tree().process_frame
	check(absf(lv.yaw - yaw0) > 1.0, "a finger drag turns the ship in the 3D look (%.2f rad)" % absf(lv.yaw - yaw0))
	tch.pressed = false
	Input.parse_input_event(tch)
	await wait(0.2)
	check(absf(lv.yaw_vel) > 0.3, "a flick leaves the ship spinning")
	su._look_step(-1)
	await wait(0.6)
	check(su._look_id == "corvette" and su.look_view.ship.ship_id == "corvette", "the 3D look steps to the Corvette")
	await shot("18g_look_corvette")
	su.close_ship_look()
	await wait(0.2)
	check(su.look == null and not get_viewport().disable_3d, "the 3D look closes, the hangar is drawn again")
	net = int(Game.SHOP["titan"]["price"]) - su._trade_in("falcon")
	su._buy_ship("titan", net)
	await wait(0.3)
	check(p().ship_id == "titan" and p().lasers.size() == 6, "Titan: six cannons")
	check(int(Game.stat("missile_slots")) == int(Game.upgrade_value("missiles")) + 18, "Titan: eighteen more missile racks")
	main.launch()
	await wait(2.5)
	p().missiles = 0
	p().fab_t = Game.ship_mod("missile_fab", 0.0) - 0.3
	await wait(0.8)
	check(p().missiles == 1, "the Titan's fabricator builds a missile in flight")
	w().dock(w().stations[0])
	main._on_docked(w().docked_at)
	await wait(0.5)
	Game.state["cargo"] = {"iron": int(Game.stat("cargo"))}
	check(su._ship_blocker("falcon", 0, true) != "", "a full hold blocks a smaller ship")
	Game.state["cargo"] = {}
	var rs := RemoteShip.new()
	w().universe.add_child(rs)
	rs.setup_remote(9999, "Test", "barracuda")
	check(rs.ship_id == "barracuda" and rs.lasers.size() == 4, "other pilots see the Barracuda model")
	rs.queue_free()
	var pir := AiShip.new()
	pir.process_mode = Node.PROCESS_MODE_DISABLED   # only its systems are ticked here, by hand
	w().universe.add_child(pir)
	pir.setup_ship("pirate_raider", "pirate")
	pir.take_damage(pir.max_shield * 0.5, null, pir.global_position)
	pir.tick_systems(4.0)
	check(pir.shield < pir.max_shield * 0.51, "a hit pirate waits 5 s before its shield recharges")
	pir.tick_systems(1.5)
	var sh0: float = pir.shield
	pir.tick_systems(1.0)
	check(pir.shield - sh0 < pir.max_shield * 0.04, "and then recharges at half the player's rate")
	pir.queue_free()
	Game.state["ship"] = "mule"
	check(su._ship_ids()[0] == "mule" and not "mule" in Game.SHOP_ORDER, "an owner of a retired ship still sees it in the yard")
	Game.state["ship"] = "titan"
	main.station_ui.show_tab("shipyard")
	await wait(0.4)
	await shot("18c_titan_owned")
	net = int(Game.SHOP["sparrow"]["price"]) - su._trade_in("titan")
	cash0 = int(Game.state["cash"])
	su._buy_ship("sparrow", net)
	await wait(0.3)
	check(p().ship_id == "sparrow" and int(Game.state["cash"]) == cash0 - net and net < 0, "back to the Sparrow: the yard pays the difference")
	await _phrases()
	await _name_screen()
	await _link_screens()
	_smooth_remote()
	# a newer version on the server: the update offer
	Net.latest = "9.9.9"
	check(Net.update_available(), "a newer version is offered")
	Net.latest = "0.0.1"
	check(not Net.update_available(), "an older version is not")
	Net.latest = ""
	main._set_overlay(Screens.update("9.9.9", func(): pass, main._clear_overlay))
	await wait(0.4)
	await shot("18d_update_offer")
	main._clear_overlay()
	# other pilots and a fresh SOS on the galaxy map (the map opens on the SOS system)
	Net.where = {3: ["Julka", "Max"], 1: ["SpaceCow"]}
	Net.sos = {"sys": 3, "name": "Julka", "ms": Time.get_ticks_msec()}
	Game.state["jump_target"] = -1
	main.open_map(false)
	await wait(0.6)
	check(main.gmap.selected == 3, "the map opens on the SOS system")
	await shot("18e_map_pilots_sos")
	main.close_map()
	Net.where = {}
	Net.sos = {}



## 0.2.36: a planet's spaceport. The docking computer flies down into the atmosphere (entry glow), the autoland
## follows the glide path to the runway, the ship taxis into the hangar and docks; the planetary market is cheaper;
## a save made in the hangar loads there; take-off climbs back to orbit. Then the tower (no computer) and every
## biome's look on the approach.
func _port_of(sys_id: int) -> Spaceport:
	for st in w().stations:
		if st is Spaceport and int(st.data["planet"]) >= 0 and sys_id == w().sys_id:
			return st as Spaceport
	return null


func _landing() -> void:
	Game.state["tutorial_done"] = true
	Game.state["upgrades"]["docking_computer"] = 1
	if w().docked_at:
		main.launch()
		await wait(1.0)
	w().load_system(0, "jump")
	await wait(1.0)
	var sp := _port_of(0)
	check(sp != null, "Helios has a spaceport (%s)" % (Game.name_of(sp.data) if sp else "-"))
	if sp == null:
		return
	var R := sp.planet_radius()
	var S := w().true_pos(sp)
	var side := sp.up.cross(Vector3.UP).normalized()
	teleport_true(S + sp.up * (R * 0.6) + side * R * 0.5, S)
	_clear_pirates()
	await wait(0.5)
	await shot("40_spaceport_from_orbit")
	check(sp.planet.beacon != null and sp.planet.beacon.visible, "spaceport beacon shown on the planet")
	Main.mouse_flight = false
	face(sp.global_position)
	p().request_dock()
	check(p().autopilot == "port", "docking computer heads for the spaceport (%s)" % p().autopilot)
	Engine.time_scale = 3.0
	var got_entry := false
	var t_real := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_real < 90000 and w().surface == null:
		await get_tree().process_frame
		if w().entry_t > 0.6 and not got_entry:
			got_entry = true
			Engine.time_scale = 1.0
			await shot("41_entry_plasma")
			Engine.time_scale = 3.0
		_clear_pirates()
	Engine.time_scale = 1.0
	check(got_entry, "atmospheric entry seen")
	check(w().surface != null, "on the planet: surface built (%.0f s)" % ((Time.get_ticks_msec() - t_real) / 1000.0))
	if w().surface == null:
		w().enter_surface(sp, false)
		p().autopilot = "land"
	check(p().autopilot == "land", "autoland takes over after the entry")
	check(not w().universe.visible and w().mass_lock() == "planet", "space set aside, no jump from the ground")
	await wait(1.0)
	await shot("42_approach")
	# 0.2.41: no test speed-up here - the autoland fast-forwards itself, and the whole run is timed
	Engine.time_scale = 1.0
	var shot_s := [3000.0, 900.0]
	var hull0 := p().hull
	var touched := false
	var max_warp := 1.0
	var phase := {}
	t_real = Time.get_ticks_msec()
	var t_game := 0.0
	while Time.get_ticks_msec() - t_real < 90000 and w().docked_at == null and w().surface:
		await get_tree().process_frame
		max_warp = maxf(max_warp, Engine.time_scale)
		if p().autopilot == "land" and p().global_position.z < 1300.0 and not phase.has("near"):
			phase["near"] = (Time.get_ticks_msec() - t_real) / 1000.0
		if not shot_s.is_empty() and p().global_position.z < float(shot_s[0]) and p().autopilot == "land":
			await shot("43_glide_%d" % int(shot_s[0]))
			shot_s.pop_front()
		if Engine.get_physics_frames() % 120 == 0 and w().surface:
			var ai := w().surface.approach_info(p())
			say("  ap=%s s=%.0f lat=%.0f vert=%.0f alt=%.0f vs=%.1f v=%.0f/%.0f fwd=%s" % [p().autopilot, ai["s"], ai["lat"],
				ai["vert"], ai["alt"], ai["vs"], ai["speed"], ai["v_target"], str(p().forward().snapped(Vector3.ONE * 0.01))])
		if p().autopilot == "taxi" and not touched:
			touched = true
			phase["touch"] = (Time.get_ticks_msec() - t_real) / 1000.0
			check(Engine.time_scale < 1.05, "the touchdown itself is in real time (x%.1f)" % Engine.time_scale)
			await get_tree().create_timer(0.4, true, false, true).timeout
			await shot("44_touchdown")
	var land_s := (Time.get_ticks_msec() - t_real) / 1000.0
	check(touched, "touchdown on the runway")
	check(max_warp > 3.0, "the autoland fast-forwards far out and on the taxiway (up to x%.1f)" % max_warp)
	check(Engine.time_scale == 1.0 or w().docked_at == null, "real time again in the hangar (x%.1f)" % Engine.time_scale)
	say("autoland from the surface spawn to the hangar: %.1f s real (1.3 km out at %.1f s, touchdown at %.1f s, %d fps)" % [land_s,
		float(phase.get("near", -1)), float(phase.get("touch", -1)), Engine.get_frames_per_second()])
	check(p().hull >= hull0 - 1.0, "no ground hit on the way down (hull %.0f -> %.0f)" % [hull0, p().hull])
	check(w().docked_at == sp, "taxied into the hangar and docked (%.0f s)" % ((Time.get_ticks_msec() - t_real) / 1000.0))
	if w().docked_at == null:
		return
	await wait(5.5)
	check(Game.at_spaceport() and Game.spread() < 0.035, "planetary market: half the spread (%.3f)" % Game.spread())
	await shot("45_spaceport_market")
	# a save in the hangar loads in the hangar
	Game.save_game()
	w().load_system(0, "docked", sp.id)
	main._on_docked(w().docked_at)
	await wait(1.0)
	check(w().surface != null and w().docked_at is Spaceport, "loaded docked at the spaceport")
	sp = w().docked_at as Spaceport
	# take-off: out of the hangar, down the runway, climb to orbit
	main.launch()
	await wait(2.0)
	check(p().autopilot == "takeoff", "take-off roll")
	await wait(4.0)
	await shot("46_takeoff_roll")
	Engine.time_scale = 3.0
	# 0.2.41: the sky darkens on the way up, a veil comes up at the top, then clears in orbit
	var climb_shots := [1300.0, 2050.0, 2450.0]
	var t_up := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_up < 60000 and w().surface != null:
		await get_tree().process_frame
		if not climb_shots.is_empty() and w().surface and p().global_position.y > float(climb_shots[0]):
			Engine.time_scale = 1.0
			await shot("46b_climb_%d" % int(climb_shots[0]))
			if float(climb_shots[0]) > 2000.0 and float(climb_shots[0]) < 2300.0:
				check(w()._plasma.visible and w()._plasma_k > 0.2 and p().fov_add > 5.0, "punching out: the blue shock glow and a wider view (%.2f, fov +%.0f)" % [w()._plasma_k, p().fov_add])
			if float(climb_shots[0]) > 2400.0:
				check(w()._exit_fade.visible and w()._exit_fade.color.a > 0.2, "the veil comes up at the top of the climb (%.2f)" % w()._exit_fade.color.a)
			climb_shots.pop_front()
			Engine.time_scale = 3.0
	var ok := w().surface == null
	Engine.time_scale = 1.0
	check(ok, "climbed back to orbit")
	if ok:
		await wait(0.3)
		await shot("46c_orbit_veil")
		check(p()._cine_t >= 0.0 and p().model.visible, "the fly-by shot runs after the climb out")
		await wait(1.0)
		await shot("46d_flyby")
		await wait(1.0)
		check(not w()._exit_fade.visible, "the veil clears in orbit")
		await wait(2.5)
		# slow frames once left these waits 0.05 s short of the shot's 4.2 s: wait for its end (0.2.61)
		check(await until(func(): return p()._cine_t < 0.0 and p().model.visible == p().third_person and absf(p().fov_add) < 1.0, 2.0), "the fly-by ends in the pilot's own view")
	if ok:
		var alt := w().true_pos(p()).distance_to(sp.planet.true_pos) - R
		check(alt > R * 0.05 and p().autopilot == "", "in orbit above the spaceport (%.0f m up)" % alt)
		await wait(1.0)
		await shot("47_back_in_orbit")
	# without the computer: the tower lands the ship only inside the gates
	var dc := Game.upgrade_level("docking_computer")
	Game.state["upgrades"]["docking_computer"] = 0
	p().auto_input = false
	if w().surface:
		w().leave_surface()
	w().enter_surface(sp, false)
	await wait(0.5)
	p().request_dock()
	check(p().autopilot == "", "no computer: no autoland far out (%s)" % p().autopilot)
	var sf := w().surface
	p().global_position = Vector3(0, sf.path_y(2500.0), 2500.0)
	p().global_basis = Basis.looking_at(Vector3(0, -0.1, -1).normalized(), Vector3.UP)
	p().velocity = p().forward() * 110.0
	await wait(0.3)
	p().request_dock()
	check(p().autopilot == "land", "no computer: the tower lands the ship inside the gates")
	await shot("48_tower_ils")
	await _ground_hit()
	p().hull = p().max_hull
	Game.state["upgrades"]["docking_computer"] = maxi(dc, 1)
	w().leave_surface()
	await wait(0.5)
	await _biome_tour(["desert", "ocean", "ice", "volcanic", "crystal", "jungle", "toxic"])
	w().load_system(0, "docked")
	main._on_docked(w().docked_at)
	await wait(0.5)



## 0.2.51: fifty more systems: the Azure Concord round Aurora far to the east, the Wild Bridge and the Wild Heart.
func _second_galaxy() -> void:
	var regions := {}
	for s in Game.galaxy["systems"]:
		var r := str(s.get("region", "home"))
		regions[r] = int(regions.get(r, 0)) + 1
	check(Game.galaxy["systems"].size() == 100 and int(regions.get("concord", 0)) == 35 and int(regions.get("wilds", 0)) == 15,
		"100 systems: 50 old, 35 in the Concord, 15 wild (%s)" % str(regions))
	check(Game.sys_name(50) in ["Аврора", "Aurora"], "system 50 is Aurora (%s)" % Game.sys_name(50))
	if w().docked_at:
		main.launch()
		await wait(1.0)
	w().load_system(50, "docked")
	main._on_docked(w().docked_at)
	await wait(1.0)
	var st: Station = w().docked_at
	check(st != null and str(st.data.get("kind", "")) == "spindle", "docked at Aurora's spindle station")
	await shot("60_aurora_docked")
	main.launch()
	await wait(1.5)
	var c := w().true_pos(st)
	teleport_true(c + st.axis_out() * 2600.0 + st.axis_out().cross(Vector3.UP).normalized() * 1400.0 + Vector3(0, 500, 0), c)
	_clear_pirates()
	await wait(0.8)
	await shot("60b_aurora_spindle")
	var dc0 := int(Game.state["upgrades"].get("docking_computer", 0))
	Game.state["upgrades"]["docking_computer"] = maxi(dc0, 1)
	p().request_dock()
	Engine.time_scale = 4.0
	var ok := await until(func(): return w().docked_at != null, 60.0, 0.25)
	Engine.time_scale = 1.0
	Game.state["upgrades"]["docking_computer"] = dc0
	check(ok, "the autopilot docks in the spindle's slot")
	main._clear_overlay()   # Marta's call, if she rings on docking
	main.open_map(false)
	await wait(0.8)
	await shot("61_galaxy_map_concord")
	main.gmap._zoom = 1.0
	main.gmap._center = main.gmap._mid()
	main.gmap._layout()
	main.gmap.canvas.queue_redraw()
	await wait(0.5)
	await shot("61b_galaxy_map_all")
	main.close_map()
	await _easter_eggs()
	# the Wild Heart: a pirate citadel there
	check(PirateBase.has_base(95) and str(Game.system_brief(95).get("region", "")) == "wilds", "a pirate base in the Wild Heart")
	w().load_system(0, "docked")
	main._on_docked(w().docked_at)
	await wait(0.5)


## 0.2.53: Claude at Aurora (hail, meeting, gift, no harm from shots), a MaxSoft courier in the MaxSoft system, the renamed systems.
func _easter_eggs() -> void:
	check(Game.sys_name(51) in ["Опус", "Opus"] and Game.sys_name(54) in ["Сонет", "Sonnet"] and Game.sys_name(56) in ["Хайку", "Haiku"]
		and Game.sys_name(53) in ["МаксСофт", "MaxSoft"], "systems named Opus, Sonnet, Haiku, MaxSoft")
	if w().docked_at:
		main.launch()
		await wait(1.0)
	# the docking tests at Aurora fly past Claude and may already have met it: start this part from scratch
	Easter.st()["met"] = false
	(Game.state.get("paints", []) as Array).erase("claude")
	w().load_system(Easter.AURORA, "jump")
	await wait(0.5)
	var cl: AiShip = w().egg.claude
	check(cl != null and is_instance_valid(cl) and str(cl.get_meta("callsign", "")) == "Claude" and cl.paint_id == "claude", "Claude's coral Falcon circles the Aurora Spire")
	check(await until(func(): return w().nav_target == cl, 15.0), "Claude's hail points the nav marker at the Falcon")
	var cash0 := int(Game.state["cash"])
	main.hud._tx_queue.clear()
	main.hud._tx_panel.visible = false
	var cp := w().true_pos(cl)
	teleport_true(cp + Vector3(0, 120, 700), cp)
	_clear_pirates()
	await until(func():
		if not Easter.met():   # Claude keeps flying: stay next to it while slow frames catch up
			teleport_true(w().true_pos(cl) + Vector3(0, 120, 700), w().true_pos(cl))
		return Easter.met(), 10.0)
	check(Easter.met() and Game.owns_paint("claude") and int(Game.state["cash"]) >= cash0 + Easter.GIFT, "meeting Claude: the coral paint and %d cr" % Easter.GIFT)
	p().target = cl
	await wait(6.0)
	Game.settings["third_person"] = true
	cp = w().true_pos(cl)
	var sun := cp.normalized()   # the star is at the origin: stand on its side, so the Falcon is lit
	teleport_true(cp - sun * 70.0 + Vector3(0, 8, 0), cp)
	p().velocity = cl.velocity
	await wait(0.2)
	await shot("62_claude_meeting")
	var wanted0 := bool(Game.state.get("wanted", false))
	cl.hull = cl.max_hull * 0.4
	cl.hit.emit(cl, p())
	check(cl.hull == cl.max_hull and bool(Game.state.get("wanted", false)) == wanted0, "a shot at Claude: no harm, no crime")
	check(Game.choose_paint("claude") and Game.paint() == "claude", "the Claude paint can be applied once given")
	var pp := w().true_pos(p())
	teleport_true(pp, pp + pp.normalized() * 1000.0)   # facing away from the star: the hull in full light
	await wait(0.4)
	await shot("62b_claude_paint")
	Game.settings["third_person"] = false
	Game.choose_paint("factory")
	# MaxSoft: always one courier in the MaxSoft system
	w().load_system(Easter.MAXSOFT, "jump")
	main.hud._tx_queue.clear()
	main.hud._tx_panel.visible = false
	await wait(0.5)
	var cou: AiShip = null
	for s in w().ships:
		if is_instance_valid(s) and s.has_meta("courier"):
			cou = s
	check(cou != null, "a MaxSoft courier flies in the MaxSoft system")
	if cou:
		var c0 := int(Easter.st()["courier"])
		teleport_true(w().true_pos(cou) + Vector3(0, 80, 600), w().true_pos(cou))
		_clear_pirates()
		await wait(1.0)
		check(int(Easter.st()["courier"]) == c0 + 1, "the MaxSoft courier talks when you come close")
		await wait(1.0)
		await shot("62c_maxsoft_courier")
	check(Game.name_of(w().stations[0].data) in ["Студия MaxSoft", "MaxSoft Studio"], "the MaxSoft Studio station")
	# 0.2.54: Haiku had two traders built inside each other: 1 fps from collision solving
	w().load_system(56, "jump")
	await wait(3.0)
	var phys := 0.0
	for i in 5:
		await wait(0.3)
		phys = maxf(phys, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	check(phys < 50.0, "Haiku: AI ships pass through each other, physics %.1f ms a step" % phys)


## The approach to a spaceport on each biome: screenshots (49_*) and fps. --landshots adds low and high views.
func _biome_tour(biomes: Array) -> void:
	for biome in biomes:
		var sid := -1
		for sy in Game.galaxy["systems"]:
			for pl in Game.system_data(int(sy["id"])).get("planets", []):
				if bool(pl.get("spaceport", false)) and str(pl["type"]) == biome:
					sid = int(sy["id"])
					break
			if sid >= 0:
				break
		if sid < 0:
			check(false, "a spaceport on a %s planet" % biome)
			continue
		w().load_system(sid, "jump")
		await wait(0.8)
		var bp: Spaceport = null
		for st in w().stations:
			if st is Spaceport and (st as Spaceport).biome() == biome:
				bp = st
		if Game.has_arg("--landshots"):
			# the spaceport (its beacon) seen from orbit: it must sit on land
			var R := bp.planet_radius()
			var S := w().true_pos(bp)
			teleport_true(S + bp.up * (R * 0.6) + bp.up.cross(Vector3.UP).normalized() * R * 0.5, S)
			_clear_pirates()
			await wait(0.5)
			await shot("49_%s_orbit" % biome)
		var t0 := Time.get_ticks_msec()
		var bstyle := str(bp.data.get("style", "standard"))
		w().enter_surface(bp, false)
		check(w().surface != null and w().surface.biome == biome, "%s surface built (%d ms)" % [biome, Time.get_ticks_msec() - t0])
		if bstyle == "concord":
			check(w().surface.model.scene_file_path.ends_with("spaceport_concord.gltf"), "%s: a Concord port has the Concord buildings" % biome)
		p().auto_input = true
		await wait(1.0)
		await shot("49_%s_approach" % biome)
		p().global_position = Vector3(0, w().surface.path_y(1400.0), 1400.0)
		p().global_basis = Basis.looking_at(Vector3(0, -0.1, -1).normalized(), Vector3.UP)
		p().velocity = p().forward() * 90.0
		await wait(0.6)
		await shot("49_%s_final" % biome)
		if Game.has_arg("--landshots"):
			# low over the land, looking across it (trees, ground texture), and the view out of a climb; chase camera
			Game.settings["third_person"] = true
			p().global_position = Vector3(-900, w().surface.ground_at(-900, 2600) + 60.0, 2600)
			p().global_basis = Basis.looking_at(Vector3(-0.6, -0.12, -1).normalized(), Vector3.UP)
			p().velocity = p().forward() * 60.0
			await wait(0.6)
			await shot("49_%s_low" % biome)
			p().global_position = Vector3(300, w().surface.ground_at(300, 5000) + 700.0, 5000)
			p().global_basis = Basis.looking_at(Vector3(0.5, -0.35, -1).normalized(), Vector3.UP)
			await wait(0.6)
			await shot("49_%s_high" % biome)
			Game.settings["third_person"] = false
		await wait(2.0)
		say("  %s fps on the final approach: %d (draw calls %d, primitives %d)" % [biome, Engine.get_frames_per_second(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		p().auto_input = false
		w().leave_surface()
		await wait(0.3)


## --surfperf: fps on the final approach of each biome with parts of the land hidden in turn (finding what costs).
## 0.2.47: report every frame longer than 150 ms (what the player feels as a freeze), with what was going on.
func _watch_hitches() -> void:
	var t := Time.get_ticks_usec()
	while true:
		await get_tree().process_frame
		var n := Time.get_ticks_usec()
		var ms := (n - t) / 1000
		t = n
		if ms > 150 and is_instance_valid(main) and main.get("world") != null:
			var wd: Node = main.get("world")
			print("AUTOTEST HITCH %d ms surface=%s entry=%.1f prep=%s" % [ms, wd.get("surface") != null, wd.get("entry_t"), wd.get("_prep") != null])


## 0.2.47: the cost of the first draw of every material of a surface, one at a time on a small quad before the camera.
func _matwarm() -> void:
	if w().docked_at:
		main.launch()
		await wait(1.0)
	var biome := Game.arg_value("--biome", "volcanic")
	var sp: Spaceport = null
	for sid in Game.galaxy["systems"].size():
		for pl in Game.system_data(sid).get("planets", []):
			if bool(pl.get("spaceport", false)) and str(pl["type"]) == biome and sp == null:
				w().load_system(sid, "jump")
				await wait(0.8)
				for st in w().stations:
					if st is Spaceport and (st as Spaceport).biome() == biome:
						sp = st
	var sf := PlanetSurface.new()
	sf.build(sp)
	var items := []   # [label, material, mesh, multimesh?]
	var seen := {}
	for n in sf.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		var mm := false
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		elif n is MultiMeshInstance3D:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh
			mm = true
		if mesh == null:
			continue
		var gi := n as GeometryInstance3D
		for si in mesh.get_surface_count():
			var mat: Material = gi.material_override
			if mat == null and n is MeshInstance3D:
				mat = (n as MeshInstance3D).get_active_material(si)
			if mat == null:
				mat = mesh.surface_get_material(si)
			if mat == null:
				continue
			var key := str(mat.get_rid().get_id()) if mat is ShaderMaterial else (mat as Material).get_class()
			if mat is BaseMaterial3D:
				key = "%s|%d" % [mm, (mat as BaseMaterial3D).get_rid().get_id()]
			if seen.has(key):
				continue
			seen[key] = true
			items.append(["%s %s %s" % [n.name, mat.resource_name, "MM" if mm else ""], mat, mesh, mm])
	var cam := get_viewport().get_camera_3d()
	print("AUTOTEST MAT %d materials" % items.size())
	for it in items:
		var node: GeometryInstance3D
		if it[3]:
			var m := MultiMesh.new()
			m.transform_format = MultiMesh.TRANSFORM_3D
			m.use_colors = true
			m.mesh = it[2]
			m.instance_count = 1
			m.set_instance_transform(0, Transform3D(Basis().scaled(Vector3.ONE * 0.01), Vector3.ZERO))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = m
			node = mmi
		else:
			var q := QuadMesh.new()
			q.size = Vector2(0.2, 0.2)
			var mi := MeshInstance3D.new()
			mi.mesh = q
			node = mi
		node.material_override = it[1]
		add_child(node)
		node.global_transform = cam.global_transform.translated_local(Vector3(0, 0, -2.0))
		var worst := 0
		var t := Time.get_ticks_usec()
		for i in 3:
			await get_tree().process_frame
			var nn := Time.get_ticks_usec()
			worst = maxi(worst, (nn - t) / 1000)
			t = nn
		print("AUTOTEST MAT %5d ms  %s" % [worst, it[0]])
		node.queue_free()
	sf.free()


## 0.2.47: which part of a fresh surface costs the long first frame (shader compiles): reveal them one by one.
func _surfwarm() -> void:
	if w().docked_at:
		main.launch()
		await wait(1.0)
	var biome := Game.arg_value("--biome", "volcanic")
	var sid := -1
	for sy in Game.galaxy["systems"]:
		for pl in Game.system_data(int(sy["id"])).get("planets", []):
			if bool(pl.get("spaceport", false)) and str(pl["type"]) == biome and sid < 0:
				sid = int(sy["id"])
	w().load_system(sid, "jump")
	await wait(0.8)
	for pass_i in 2:
		await _surfwarm_pass(biome, pass_i)
		w().leave_surface()
		await wait(1.5)


func _surfwarm_pass(biome: String, pass_i: int) -> void:
	for st in w().stations:
		if st is Spaceport and (st as Spaceport).biome() == biome:
			w().enter_surface(st, false)
	var sf := w().surface
	p().auto_input = true
	var groups := {"terrain": [], "water": [], "port": [], "props": [], "clouds": [], "other": []}
	for c in sf.get_children():
		if not c is Node3D:
			continue
		var g := "other"
		if c.name == "Terrain":
			g = "terrain"
		elif c.name == "Water":
			g = "water"
		elif c == sf.model:
			g = "port"
		elif c is MultiMeshInstance3D:
			g = "props"
		elif c is MeshInstance3D and (c as MeshInstance3D).mesh is QuadMesh:
			g = "clouds"
		groups[g].append(c)
		(c as Node3D).visible = false
	p().global_position = Vector3(0, sf.path_y(1400.0), 1400.0)
	p().global_basis = Basis.looking_at(Vector3(0, -0.1, -1).normalized(), Vector3.UP)
	p().velocity = Vector3.ZERO
	for g in ["env", "terrain", "water", "port", "props", "clouds", "other"]:
		for c in groups.get(g, []):
			(c as Node3D).visible = true
		var worst := 0
		var t := Time.get_ticks_usec()
		for i in 4:
			await get_tree().process_frame
			var n := Time.get_ticks_usec()
			worst = maxi(worst, (n - t) / 1000)
			t = n
		print("AUTOTEST WARM pass %d %s %s: worst frame %d ms" % [pass_i, biome, g, worst])


func _perf_log(tag: String, secs: int) -> void:
	for i in secs:
		await wait(1.0)
		say("SYSPERF %s t=%d fps=%d proc=%.1fms phys=%.1fms nodes=%d draws=%d prims=%d ships=%d" % [tag, i,
			Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), w().ships.size()])
		say("SYSPERF   active=%d pairs=%d islands=%d" % [Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
			Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)])


func _sysperf(sid: int) -> void:
	if w().docked_at:
		main.launch()
		await wait(1.0)
	if w().surface:
		w().leave_surface()
	w().load_system(sid, "jump")
	await _perf_log("%d arrive" % sid, 3)
	if Game.has_arg("--arriveonly"):
		return
	if Game.has_arg("--pership"):
		var all: Array = w().ships.duplicate()
		for s in all:
			if is_instance_valid(s):
				s.set_physics_process(false)
		for s in all:
			if not is_instance_valid(s):
				continue
			s.set_physics_process(true)
			await wait(0.6)
			var a := s as AiShip
			say("SYSPERF ship %s %s %s mode=%s phys=%.1fms pos=%s v=%.0f path=%d/%d" % [a.name, a.faction, a.ship_type if "ship_type" in a else "", a.mode,
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, str(w().true_pos(a).round()), a.velocity.length(), a.path_i, a.path.size()])
			s.set_physics_process(false)
		return
	if Game.has_arg("--bisect"):
		for s in w().ships:
			if is_instance_valid(s):
				s.set_physics_process(false)
		await _perf_log("%d no-ai" % sid, 2)
		w().set_physics_process(false)
		await _perf_log("%d no-ai no-world" % sid, 2)
		p().set_physics_process(false)
		await _perf_log("%d nothing" % sid, 2)
		for s in w().ships:
			if is_instance_valid(s):
				s.set_physics_process(true)
		w().set_physics_process(true)
		p().set_physics_process(true)
		return
	var ports: Array = []
	for st in w().stations:
		if st is Spaceport:
			ports.append(st.id)
	for pid in ports:
		w().load_system(sid, "docked", pid)
		var st: Station = w().stations[pid]
		main._on_docked(w().docked_at)
		await wait(1.5)
		main.launch()
		Engine.time_scale = 3.0
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 90000 and w().surface != null:
			await wait(0.5)
		Engine.time_scale = 1.0
		await _perf_log("%d port%d %s" % [sid, st.id, (st as Spaceport).biome()], 10)


func _surfperf() -> void:
	if w().docked_at:
		main.launch()
		await wait(1.0)
	for biome in ["volcanic", "ocean", "terran"]:
		var sid := -1
		for sy in Game.galaxy["systems"]:
			for pl in Game.system_data(int(sy["id"])).get("planets", []):
				if bool(pl.get("spaceport", false)) and str(pl["type"]) == biome and sid < 0:
					sid = int(sy["id"])
		w().load_system(sid, "jump")
		await wait(0.8)
		for st in w().stations:
			if st is Spaceport and (st as Spaceport).biome() == biome:
				w().enter_surface(st, false)
		var sf := w().surface
		p().auto_input = true
		for part in ["all", "clouds", "water", "props", "port", "terrain", "everything"]:
			for c in sf.get_children():
				var hide := false
				match part:
					"clouds": hide = c is MeshInstance3D and (c as MeshInstance3D).mesh is QuadMesh
					"water": hide = c.name == "Water"
					"props": hide = c is MultiMeshInstance3D or (c is MeshInstance3D and (c as MeshInstance3D).mesh is QuadMesh) or c.name == "Water"
					"port": hide = c == sf.model or c is MultiMeshInstance3D or (c is MeshInstance3D and (c as MeshInstance3D).mesh is QuadMesh) or c.name == "Water"
					"terrain", "everything": hide = c is Node3D
				if c is Node3D:
					(c as Node3D).visible = not hide
			p().global_position = Vector3(0, sf.path_y(1400.0), 1400.0)
			p().global_basis = Basis.looking_at(Vector3(0, -0.1, -1).normalized(), Vector3.UP)
			p().velocity = Vector3.ZERO
			await wait(2.5)
			say("PERF %s hide=%s fps=%d draws=%d prims=%d" % [biome, part, Engine.get_frames_per_second(),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		w().leave_surface()
		await wait(0.3)



func _ground_hit() -> void:
	var sf := w().surface
	sf._ground_warn = 0.0
	# a hard landing off the runway: damage, no crash through the ground
	p().autopilot = ""
	Main.mouse_flight = false   # a real cursor resting over the window must not steer the ship off the ground
	p().global_position = Vector3(400, sf.ground_at(400, 3000) + sf.hover + 12.0, 3000)
	p().global_basis = Basis.looking_at(Vector3(0, -0.6, -1).normalized(), Vector3.UP)
	p().velocity = p().forward() * 70.0
	p().throttle = 0.6
	p().throttle_target = 0.6
	p().shield = 0.0
	var h1 := p().hull
	var y_start := p().global_position.y - sf.ground_at(400, 3000)
	await until(func(): return p().hull < h1, 3.0, 0.05)
	await wait(0.3)
	say("  ground hit: started %.1f m up, now %.1f m, v=%s" % [y_start, p().global_position.y - sf.ground_at(p().global_position.x, p().global_position.z), str(p().velocity.snapped(Vector3.ONE))])
	check(p().hull < h1 and not p().dead and p().global_position.y > sf.ground_at(p().global_position.x, p().global_position.z),
		"ground hit hurts, the ship stays above the ground (hull %.0f -> %.0f)" % [h1, p().hull])
	await shot("48b_ground_hit")


func _run() -> void:
	if Game.has_arg("--docktest"):
		await _docktest()
		return
	if Game.has_arg("--planetflicker"):
		await _planetflicker()
		return
	if Game.has_arg("--flickertest"):
		await _flickertest()
		return
	if Game.has_arg("--matwarm"):
		await wait(1.5)
		await _matwarm()
		get_tree().quit()
		return
	if Game.has_arg("--surfwarm"):
		await wait(1.5)
		await _surfwarm()
		get_tree().quit()
		return
	if Game.has_arg("--surfperf"):
		await wait(1.5)
		await _surfperf()
		get_tree().quit()
		return
	if Game.has_arg("--groundtest"):
		await wait(1.5)
		if w().docked_at:
			main.launch()
			await wait(1.0)
		w().load_system(0, "jump")
		await wait(0.8)
		w().enter_surface(_port_of(0), false)
		await wait(0.5)
		await _ground_hit()
		get_tree().quit()
		return
	if Game.has_arg("--uishots"):
		# the market and the galaxy map, for working on their look
		await wait(1.5)
		Game.state["tutorial_done"] = true
		Game.state["cargo"]["titanium"] = 6
		main.station_ui.show_tab("market")
		await wait(0.5)
		await shot("50_market")
		main.station_ui._m_cat = "ore"
		main.station_ui.show_tab("market")
		await wait(0.3)
		await shot("50_market_ores")
		main.station_ui._m_cat = "all"
		main.station_ui.show_tab("market")
		await wait(0.3)
		main.station_ui._select_good("uranium")
		main.station_ui._set_qty("uranium", 5)
		await wait(0.3)
		await shot("50b_market_cash_limit")
		main.station_ui._m_cat = "all"
		Game.state["jump_target"] = 1
		main.open_map(true)
		await wait(0.8)
		await shot("51_galaxy_map")
		main.gmap.selected = int(Game.state["system"])
		main.gmap._fill_info()
		main.gmap.canvas.queue_redraw()
		await wait(0.5)
		await shot("51b_galaxy_map_here")
		main.close_map()
		main._set_overlay(Screens.captured(1240, {"iron": 8, "uranium": 2, "electronics": 3}, false, "falcon", func(): pass))
		await wait(0.6)
		await shot("52_captured")
		main._set_overlay(Screens.captured(3100, {"weapons": 4}, true, "cobra", func(): pass))
		await wait(0.6)
		await shot("52b_arrested")
		main._clear_overlay()
		Game.add_cash(40000)
		Game.state["upgrades"]["engine"] = 2
		Game.state["upgrades"]["hyperdrive"] = 1
		Game.state["upgrades"]["shields"] = 3
		Game.state["upgrades"]["docking_computer"] = 1
		main.station_ui.show_tab("shipyard")
		await wait(0.8)
		await shot("53_shipyard")
		main.station_ui._sc.scroll_vertical = 400
		await wait(0.4)
		await shot("53a_shipyard_down")
		main.station_ui._y_sec = "ships"
		main.station_ui.show_tab("shipyard")
		await wait(0.5)
		await shot("53b_shipyard_ships")
		main.station_ui._y_sec = "paint"
		main.station_ui.show_tab("shipyard")
		await wait(0.5)
		await shot("53c_shipyard_paint")
		# 0.2.41: Marta's call in a window of its own
		var su: StationUi = main.station_ui
		var fo := {"sys": 0, "from_st": 0, "to_st": 1, "km": 259.0, "scen": 0, "good": "medicine", "qty": 4, "reward": 11500, "time": 279.0}
		su._show_marta(Screens.marta(fo, 0, false, Contracts.errand_story(fo), func(): pass, su._marta_close))
		await wait(0.6)
		await shot("54_marta_offer")
		(su.marta_dlg.get_meta("more") as Button).pressed.emit()
		await wait(0.3)
		await shot("54a_marta_more")
		main._clear_overlay()
		fo["scen"] = 4
		fo["good"] = "weapons"
		fo["qty"] = 3
		su._show_marta(Screens.marta(fo, 2, false, Contracts.errand_story(fo), func(): pass, su._marta_close))
		await wait(0.6)
		await shot("54b_marta_hold_full")
		main._clear_overlay()
		su._show_marta(Screens.marta(fo, 0, true, "Успел! Станция спасена — спасибо, пилот. Перевела тебе 11 500 кр.", func(): pass, su._marta_close))
		await wait(0.6)
		await shot("54c_marta_thanks")
		main._clear_overlay()
		# 0.2.42: every station and spaceport has a green marker (Cordite: the second station is behind the planet)
		var cord := -1
		for sy in Game.galaxy["systems"]:
			if Game.sys_name(int(sy["id"])) in ["Кордит", "Cordite"]:
				cord = int(sy["id"])
		main.launch()
		await wait(1.0)
		w().load_system(cord if cord >= 0 else 0, "jump")
		await wait(1.5)
		_clear_pirates()
		await shot("55_station_markers")
		var far_st: Node3D = w().stations[w().stations.size() - 1]
		await _aim(w().true_pos(far_st))
		await shot("55b_station_markers_aim")
		get_tree().quit()
		return
	if Game.has_arg("--chattest"):   # 0.2.62: the phrases for other pilots
		await wait(1.5)
		await _phrases()
		say("DONE fails=%d" % fails)
		get_tree().quit(1 if fails else 0)
		return
	if Game.has_arg("--nettest"):   # 0.2.58: the name screen and the smooth motion of other pilots
		await _name_screen()
		await _link_screens()
		_smooth_remote()
		say("done, fails=%d" % fails)
		get_tree().quit(1 if fails else 0)
		return
	if Game.arg_value("--sysperf") != "":   # e.g. --sysperf=56,50: frame times on arrival and after a spaceport take-off
		await wait(1.5)
		for s in Game.arg_value("--sysperf").split(","):
			await _sysperf(int(s))
		get_tree().quit()
		return
	if Game.has_arg("--eastertest"):   # 0.2.53: the easter eggs alone
		await wait(1.5)
		Game.state["tutorial_done"] = true
		main.hud.tut_panel.visible = false
		await _easter_eggs()
		say("DONE fails=%d" % fails)
		get_tree().quit()
		return
	if Game.has_arg("--cockpitshots"):   # the view from the cockpit alone; --tag=name goes into the file names
		await _cockpit_shots(Game.arg_value("--tag", "now"))
		say("DONE fails=%d" % fails)
		get_tree().quit()
		return
	if Game.has_arg("--mapshots"):   # 0.2.51: the galaxy map whole and round the current system
		await wait(1.5)
		main.open_map(false)
		await wait(0.8)
		await shot("61_galaxy_map_here")
		for z in [1.0, 2.5]:
			main.gmap._zoom = z
			main.gmap._center = main.gmap._mid()
			main.gmap._layout()
			main.gmap.canvas.queue_redraw()
			await wait(0.5)
			await shot("61b_galaxy_map_zoom%d" % int(z * 10))
		get_tree().quit()
		return
	if Game.has_arg("--bountyshots"):
		await _bounty_shots()
		get_tree().quit()
		return
	if Game.has_arg("--padtest"):   # the gamepad / TV remote part alone (starts docked)
		await wait(1.5)
		await _gamepad()
		say("DONE fails=%d" % fails)
		get_tree().quit()
		return
	if Game.has_arg("--jobshots"):
		await _job_shots()
		get_tree().quit()
		return
	if Game.has_arg("--bankshots"):
		await _bank_shots()
		get_tree().quit()
		return
	if Game.has_arg("--landshots"):
		await wait(1.5)
		if w().docked_at:
			main.launch()
			await wait(1.0)
		await _biome_tour(Array(Game.arg_value("--biomes", "terran,desert,ocean,ice,volcanic").split(",")))
		get_tree().quit()
		return
	if Game.has_arg("--oddtest"):
		await wait(1.5)
		await _oddities()
		say("DONE fails=%d" % fails)
		get_tree().quit()
		return
	if Game.has_arg("--landtest"):
		await wait(1.5)
		Game.add_cash(60000)
		await _landing()
		say("DONE fails=%d" % fails)
		get_tree().quit(1 if fails > 0 else 0)
		return
	var t0 := Time.get_ticks_msec()
	say("start lang=%s touch=%s quality_low=%s" % [Game.lang(), Game.use_touch(), Game.low_quality()])
	await wait(1.5)
	# ---- 1. docked at Helios: station UI, market, shipyard
	# music survives quick track changes (title -> Play -> docked, all inside one 2 s crossfade)
	Sfx.music("music_flight")
	await wait(0.3)
	Sfx.music("music_menu")
	await wait(2.6)
	check(Sfx._music_a.playing and Sfx._music_a.volume_db > -30.0 and not Sfx._music_b.playing, "music plays after quick track changes")
	for mood in ["music_menu", "music_flight", "music_combat"]:
		check(Sfx.music_variants(mood).size() == 2, "two tracks for %s" % mood)
	check(Sfx.music_file() in Sfx.music_variants("music_menu"), "a menu track is playing (%s)" % Sfx.music_file())
	check(w().docked_at != null and w().sys_id == 0, "start docked at Helios")
	check(main.station_ui.visible, "station UI visible")
	await shot("01_market")
	check(_on_screen(main.station_ui.launch_btn), "launch button inside the screen")
	var cash0 := int(Game.state["cash"])
	var bought := Game.buy("iron", 2)
	check(bought == 2 and int(Game.state["cash"]) < cash0, "buy 2 t iron")
	check(Game.sell("iron", 2) == 2, "sell iron back")
	# 0.2.41: + stops where the money (or hold space, or stock) runs out, and the market says which
	var msu = main.station_ui
	main.station_ui.show_tab("market")
	await wait(0.2)
	var msid := int(Game.state["system"])
	var ulim: Array = msu._buy_limit(msid, "uranium")
	var uexp := mini(mini(Game.stock(msid, "uranium"), Game.cargo_free()), int(Game.state["cash"]) / Game.buy_price(msid, "uranium"))
	check(int(ulim[0]) == uexp and msu._max_buy(msid, "uranium") == uexp, "buy limit = min(stock, hold space, cash / price) (%d, %s)" % [int(ulim[0]), str(ulim[1])])
	msu._select_good("uranium")
	msu._set_qty("uranium", int(msu._m_qty.get("uranium", 0)) + 999)
	check(int(msu._m_qty["uranium"]) == maxi(uexp, int(Game.state["cargo"].get("uranium", 0))), "+ past the cap stays at the cap")
	check(msu._f_limit != null and msu._f_limit.text != "", "the footer says what caps the purchase (%s)" % (msu._f_limit.text if msu._f_limit else ""))
	if Game.use_touch():
		# 0.2.42: a finger dragged along a quantity slider takes it all the way (the list's finger scroll used to
		# take over after 14 px and leave the slider short)
		msu._select_good("iron")
		var isl: HSlider = msu._m_rows["iron"][1]
		msu._sc.ensure_control_visible(isl)
		await wait(0.3)
		var xf := get_viewport().get_final_transform() * isl.get_global_transform_with_canvas()
		var a0 := xf * Vector2(isl.size.x * 0.1, isl.size.y * 0.5)
		var a1 := xf * Vector2(isl.size.x * 1.15, isl.size.y * 0.5 + 6.0)
		var ev := InputEventScreenTouch.new()
		ev.index = 0
		ev.position = a0
		ev.pressed = true
		Input.parse_input_event(ev)
		await get_tree().process_frame
		for k in range(1, 13):
			var dr := InputEventScreenDrag.new()
			dr.index = 0
			dr.position = a0.lerp(a1, k / 12.0)
			dr.relative = (a1 - a0) / 12.0
			dr.velocity = (a1 - a0) * 4.0
			Input.parse_input_event(dr)
			await get_tree().process_frame
		var up := InputEventScreenTouch.new()
		up.index = 0
		up.position = a1
		up.pressed = false
		Input.parse_input_event(up)
		await wait(0.2)
		check(int(msu._m_qty["iron"]) == int(isl.max_value) and int(isl.max_value) > 1,
			"a finger drags the quantity slider to the end (%d / %d)" % [int(msu._m_qty["iron"]), int(isl.max_value)])
		await shot("01b_market_slider_drag")
		msu._set_qty("iron", 0)
	main.station_ui.show_tab("shipyard")
	await shot("02_shipyard")
	Game.add_cash(60000)
	for id in ["missiles", "docking_computer", "laser"]:
		var lv := Game.upgrade_level(id)
		main.station_ui._buy_upgrade(id, int(Game.upgrades_by_id[id]["levels"][lv + 1]["price"]))
		check(Game.upgrade_level(id) == lv + 1, "upgrade " + id)
	main.station_ui._buy_missile(450)
	main.station_ui._buy_missile(450)
	check(int(Game.state["missiles"]) == 2, "buy 2 missiles")
	main.station_ui.show_tab("services")
	await shot("03_services")
	# the dock: damage, low fuel, empty racks -> one "service everything" press fixes all of it
	Game.state["hull"] = Game.stat("hull") * 0.4
	Game.state["fuel_ly"] = 2.5
	Game.state["missiles"] = 0
	main.station_ui.show_tab("services")
	await wait(0.3)
	await shot("03b_services_needed")
	var cash_dock := int(Game.state["cash"])
	main.station_ui._service_all()
	check(float(Game.state["hull"]) >= Game.stat("hull") - 0.01 and float(Game.state["fuel_ly"]) >= Game.stat("jump") - 0.01
		and int(Game.state["missiles"]) == int(Game.stat("missile_slots")) and int(Game.state["cash"]) < cash_dock, "service everything: hull, fuel, missiles")
	# short of money: the hull is patched as far as the cash goes, nothing goes negative
	Game.state["hull"] = Game.stat("hull") * 0.5
	var keep_cash := int(Game.state["cash"])
	Game.state["cash"] = 300
	main.station_ui._service_all()
	check(int(Game.state["cash"]) >= 0 and float(Game.state["hull"]) > Game.stat("hull") * 0.5 and float(Game.state["hull"]) < Game.stat("hull"),
		"service on a small budget: part of the hull (%.0f, %d cr left)" % [float(Game.state["hull"]), int(Game.state["cash"])])
	Game.state["cash"] = keep_cash
	Game.state["hull"] = Game.stat("hull")
	main.station_ui.show_tab("services")
	await wait(0.3)
	await shot("03c_services_ready")
	main.station_ui.show_tab("market")
	# ---- 2. launch
	main.launch()
	Main.mouse_flight = false
	await wait(4.5)
	check(w().docked_at == null, "launched")
	check(p().global_position.distance_to(w().stations[0].global_position) > 150.0, "left the hangar")
	await shot("04_launch")
	await until(func(): return str(Game.state["tutorial"]) != "undock", 6.0)
	if str(Game.state["tutorial"]) == "undock":
		teleport_true(w().true_pos(w().stations[0]) + w().stations[0].axis_out() * 1200.0, w().markers["tutorial_beacon"])
		await wait(0.5)
	check(str(Game.state["tutorial"]) == "beacon", "tutorial: undock done")
	# ---- 3. beacon + training drone
	var b: Vector3 = w().markers["tutorial_beacon"]
	teleport_true(b - (b - w().true_pos(w().stations[0])).normalized() * 1200.0, b)
	await until(func(): return str(Game.state["tutorial"]) == "target", 5.0)
	check(str(Game.state["tutorial"]) == "target", "tutorial: beacon reached")
	await wait(0.5)
	check(w().tutorial_drone != null, "training drone spawned")
	if w().tutorial_drone:
		teleport_true(w().true_pos(w().tutorial_drone) - Vector3(0, 0, 500), w().true_pos(w().tutorial_drone))
		await wait(0.3)
		await shot("05_drone")
		check(await fight(w().tutorial_drone, 40.0), "training drone destroyed")
	check(str(Game.state["tutorial"]) == "jump", "tutorial: target done")
	# ---- 4. hyperjump to Kordit
	Game.state["jump_target"] = 1
	main.open_map(true)
	await wait(0.6)
	await shot("06_galaxy_map")
	# a system with a lot of text (prices, pilots, SOS, jobs): the text scrolls, Back and JUMP stay on the screen
	for i in 30:
		main.gmap.info.add_child(UiKit.label("filler line %d of a very long system description" % i, 16))
	await wait(0.3)
	check(_on_screen(main.gmap.back_btn) and main.gmap.actions.get_child_count() > 0 and _on_screen(main.gmap.actions),
		"galaxy map: Back and the jump buttons stay on screen under a long text")
	await shot("06e_galaxy_long_info")
	main.close_map()
	# the hyperdrive needs only 5 km from a station (the cruise drive still drops at 9 km)
	var st0_true: Vector3 = w().true_pos(w().stations[0])
	var out0: Vector3 = w().stations[0].axis_out()
	teleport_true(st0_true + out0 * 6000.0, st0_true + out0 * 30000.0)
	await wait(0.3)
	check(w().can_jump(1) == "" and w().mass_lock() == "station", "jump allowed 6 km from a station, cruise still locked (%s / %s)" % [w().can_jump(1), w().mass_lock()])
	teleport_true(st0_true + out0 * 4000.0, st0_true + out0 * 30000.0)
	await wait(0.2)
	check(w().can_jump(1) != "", "no jump 4 km from a station")
	# the camera behind the ship: the model shows, the cockpit hides, the gauges go flat; back to the cockpit
	teleport_true(st0_true + out0 * 5000.0, st0_true + out0 * 30000.0)
	Game.settings["third_person"] = true
	await wait(0.4)
	check(p().third_person and p().model.visible and not p().cockpit.visible and p().cam.position.z > 5.0, "third-person view: ship shown, camera behind")
	await shot("06d_third_person")
	if Game.use_touch():
		var pr: Rect2 = main.touch._rect(main.touch._buttons.filter(func(b): return b[0] == "pip_reset")[0][1])
		check(pr.end.x < main.hud.draw.size.x * 0.272, "power buttons end left of the outside gauges (%s)" % str(pr))
	var tl: Rect2 = main.hud.top_label.get_global_rect()
	var vw: float = main.hud.top_label.get_viewport_rect().size.x
	check(tl.position.x < vw * 0.06 and (not Game.use_touch() or tl.end.x <= vw * 0.675 + 1.0), "the system line is top-left, clear of the touch buttons (%s)" % str(tl))
	main.touch._press("view", true)
	# a slow frame on a busy machine once left 0.2 s too short: wait for the view itself (0.2.55)
	check(await until(func(): return not p().third_person and not p().model.visible and p().cockpit.visible, 2.0),
		"the VIEW button goes back to the cockpit")
	await wait(0.3)
	await _name_shots("full")
	# power distribution from the touch buttons
	p().pips = Vector3(2, 2, 2)
	main.touch._press("pip0", true)
	main.touch._press("pip0", true)
	check(int(p().pips.x) == 4 and int(p().pips.x + p().pips.y + p().pips.z) == 6, "touch power buttons: shields to 4 (%s)" % str(p().pips))
	main.touch._press("pip_reset", true)
	check(p().pips == Vector3(2, 2, 2), "touch power reset")
	# the throttle slider never pins the throttle unless a finger is on it (hidden on desktop it did: W / S did nothing)
	var tv0: bool = main.touch.visible
	for vis in [false, true]:
		main.touch.visible = vis
		p().throttle_target = 0.8
		await wait(0.2)
		check(float(p().touch["throttle"]) < 0.0 and absf(p().throttle_target - 0.8) < 0.01, "touch slider (shown: %s) leaves the throttle alone (%.2f)" % [vis, p().throttle_target])
	main.touch.visible = tv0
	teleport_true(st0_true + out0 * 15000.0, st0_true + out0 * 30000.0)
	await wait(0.3)
	# taps on the galaxy map opened in flight must not reach the JUMP / CRUISE buttons under it (0.2.50)
	main.open_map(true)
	await get_tree().process_frame
	var tc: TouchControls = main.touch
	var tv := tc.visible
	tc.visible = true
	var taps: Array = []
	for bn in [3, 4]:   # CRUISE, JUMP
		var ev := InputEventScreenTouch.new()
		ev.index = 7 + bn
		ev.position = tc._rect(tc._buttons[bn][1]).get_center()
		ev.pressed = true
		tc._input(ev)
		taps.append(ev)
	check(tc._held.is_empty() and w().jump_charge < 0.0 and not p()._cruise_want, "taps on the open galaxy map do not press CRUISE / JUMP under it (%s)" % str(tc._held.values()))
	for ev in taps:
		var up := (ev as InputEventScreenTouch).duplicate() as InputEventScreenTouch
		up.pressed = false
		tc._input(up)
	tc.visible = tv
	main.close_map()
	await get_tree().process_frame
	var ck := w()._t(PlayerShip.cruise_lock_key("planet"))
	check(ck != w()._t("mass_planet") and (ck.contains("маршев") or ck.contains("cruise")), "a planet holds back the cruise drive, not the jump: %s" % ck)
	check(w().start_jump(1), "jump charge started")
	await wait(2.5)
	await shot("07_jump_charge")
	await until(func(): return w().in_tunnel, 4.0)
	if Game.has_arg("--jumpframes"):
		var jd := ProjectSettings.globalize_path("res://renders/jumpframes/")
		DirAccess.make_dir_recursive_absolute(jd)
		for fi in 260:
			await get_tree().process_frame
			get_viewport().get_texture().get_image().save_jpg(jd + "f%03d_%s.jpg" % [fi, "T" if w().in_tunnel else "S"], 0.7)
		get_tree().quit()
		return
	await wait(0.6)
	await shot("08_hyperspace")
	await until(func(): return w().sys_id == 1 and not w().in_tunnel, 10.0)
	check(w().sys_id == 1, "arrived in Kordit")
	check(str(Game.state["tutorial"]) == "sell", "tutorial: jump done")
	check(w()._hyper != null and p().fov_add > 6.0, "dropping out: the tunnel runs on and the view eases back (fov +%.0f)" % p().fov_add)
	await wait(0.35)
	await shot("08b_drop_out")
	await wait(1.6)
	# a slow first frame in the new system once left 1.6 s too short: wait for the tunnel itself (0.2.61)
	check(await until(func(): return w()._hyper == null and absf(p().fov_add) < 1.0, 2.0), "the arrival tunnel is gone, the view is back to 75 degrees")
	await shot("09_kordit_arrival")
	# ---- 5. pirates
	Game.state["tutorial_done"] = true   # allow pirates for the test (tutorial resumes below)
	w().spawn_pirates(false)
	await wait(1.0)
	var pirates: Array = []
	for s in w().ships:
		if is_instance_valid(s) and (s as AiShip).faction == "pirate":
			pirates.append(s)
	check(pirates.size() > 0, "pirates spawned (%d)" % pirates.size())
	if not pirates.is_empty():
		var pr: Node3D = pirates[0]
		teleport_true(w().true_pos(pr) - (w().true_pos(pr) - w().true_pos(p())).normalized() * -600.0, w().true_pos(pr))
		face(pr.global_position)
		await wait(1.0)
		p().target = pr
		await wait(1.2)
		await shot("10_combat")
		# guns run hot: the laser charge (dashboard + reticle arc) must read empty the moment they cut out
		p().heat = 0.5
		var fired := 0
		for i in 60:
			if p().fire_lasers(p().forward()):
				fired += 1
			p()._fire_cd = 0.0
			if p().overheated:
				break
		check(p().overheated and p().heat >= 1.0, "lasers overheat at zero charge (%d shots)" % fired)
		check(not p().fire_lasers(p().forward()), "no shots while overheated")
		await shot("10b_overheat")
		var kills0 := int(Game.state["kills"])
		for prt in pirates:
			await fight(prt, 45.0)
		check(int(Game.state["kills"]) > kills0, "pirates destroyed (%d kills)" % (int(Game.state["kills"]) - kills0))
		check(int(Game.state["pending_bounty"]) > 0, "bounty pending")
		await wait(0.5)
		await shot("11_explosion")
	# ---- 5b. the law: a wanted player gets a police squad, pirates stay away, the police stand down when cleared
	var sec0 = w().sys.get("security", 2)
	w().sys["security"] = 0
	Game.state["wanted"] = true
	var n0: int = w().police_on_player().size()
	w().police_squad()
	await wait(0.6)
	var cops: Array = w().police_on_player()
	check(cops.size() >= n0 + 3, "police squad hunts the wanted player (%d)" % cops.size())
	check(cops.size() > 0 and (cops[0] as AiShip).hostile_to_player(), "police hostile to a wanted player")
	check(w().law_active(), "law active while wanted")
	await shot("11b_police")
	Game.state["wanted"] = false
	w().tick_law(2.0)
	check(w().police_on_player().is_empty(), "police stand down when wanted is cleared")
	w().sys["security"] = sec0
	# ---- 6. loot
	await wait(0.5)
	if not w().loot.is_empty():
		var lt: Loot = w().loot[0]
		var c0 := Game.cargo_used()
		teleport_true(w().true_pos(lt) + Vector3(0, 0, 20), w().true_pos(lt))
		await wait(0.5)
		check(Game.cargo_used() > c0, "loot scooped")
	else:
		say("no loot dropped (random)")
	await _mining()
	# ---- 7. docking computer to Kordit Deep Works
	Game.state["tutorial_done"] = false
	var st := w().stations[0]
	teleport_true(w().true_pos(st) + st.axis_out() * 6000.0 + Vector3(800, 300, 0), w().true_pos(st))
	await wait(0.3)
	p().request_dock()
	check(p().autopilot == "dock", "docking computer engaged")
	await wait(6.0)
	await shot("12_docking_approach")
	var ok := await until(func(): return w().docked_at != null, 90.0, 0.5)
	check(ok, "docked by computer")
	if not ok:
		w().dock(st)
	await wait(1.0)
	check(int(Game.state["pending_bounty"]) == 0, "bounty paid on docking")
	# ---- 8. tutorial trade steps: sell machinery -> buy ore -> refuel -> (jump home) -> sell -> goodbye
	Game.sell("machinery", 99)
	await wait(0.3)
	check(str(Game.state.get("tutorial")) == "buy", "tutorial: machinery sold, now buy ore")
	check(main.station_ui.tut_box.visible, "instructor shown in the station")
	await shot("13_kordit_market")
	check(_on_screen(main.station_ui.launch_btn), "launch button inside the screen at Kordit Deep Works")
	Game.state["fuel_ly"] = 1.0
	Game.buy("titanium", 10)
	await wait(0.3)
	check(str(Game.state.get("tutorial")) == "fuel", "tutorial: ore bought, now refuel")
	check(main.station_ui.tab == "services", "station screen opens the fuel tab for the tutorial")
	await shot("13b_tutorial_fuel")
	Game.state["fuel_ly"] = Game.stat("jump")
	Game.money_changed.emit()
	await wait(0.2)
	check(str(Game.state.get("tutorial")) == "return", "tutorial: refuelled, now fly home")
	Game.state["tutorial"] = "sell_home"
	w().load_system(0, "docked")
	main._on_docked(w().docked_at)
	await wait(1.0)
	var cash_t := int(Game.state["cash"])
	say("tut=%s docked=%s sys=%d good=%s cargo=%s" % [Game.state.get("tutorial"), w().docked_at != null, w().sys_id, Game.state.get("tut_good"), Game.state["cargo"]])
	Game.sell("titanium", 99)
	await wait(0.3)
	say("after tut=%s cargo=%s" % [Game.state.get("tutorial"), Game.state["cargo"]])
	check(bool(Game.state.get("tutorial_done", false)), "tutorial complete after selling the ore at home")
	check(int(Game.state["cash"]) - cash_t >= 1000, "training bonus paid")
	check(main.station_ui.tut_bye.visible, "instructor says goodbye")
	await shot("13c_tutorial_bye")
	w().load_system(1, "docked")
	main._on_docked(w().docked_at)
	await wait(1.0)
	main.station_ui.show_tab("bounties")
	await wait(0.3)
	await shot("14_ranks")
	check(_fits_width(main.station_ui.content), "bounties tab: no sideways scrolling")
	var rp := Game.rank_progress("combat")
	check(int(rp[3]) > int(rp[1]) and str(rp[4]) != "", "combat rank shows the next rank")
	# the bank: savings are safe from the ransom
	var cash_b := int(Game.state["cash"])
	var bank_b := int(Game.state["bank"])
	Game.state["cash"] = 20000
	Game.state["bank"] = 80000
	check(Game.ransom_now() == 6000, "ransom is 30% of the cash on board, the bank is safe")
	Game.state["cash"] = 0
	check(Game.ransom_now() == 500, "empty pockets: the 500 cr minimum comes from the bank")
	Game.state["cash"] = 20000
	main.station_ui.show_tab("bank")
	await wait(0.3)
	main.station_ui._move(10000)
	check(int(Game.state["cash"]) == 10000 and int(Game.state["bank"]) == 90000, "deposit moves money to the bank")
	main.station_ui.show_tab("bank")
	await wait(0.3)
	await shot("14b_bank")
	check(_fits_width(main.station_ui.content), "bank tab: no sideways scrolling")
	Game.state["cash"] = cash_b
	Game.state["bank"] = bank_b
	await _jobs_and_deep()
	await _second_galaxy()
	await _landing()
	# ---- 9. save / load
	var cash_s := int(Game.state["cash"])
	Game.save_game()
	Game.state["cash"] = 1
	check(Game.load_game() and int(Game.state["cash"]) == cash_s, "save/load keeps cash")
	# ---- 10. crash into a rock -> rescued: ship, upgrades and money kept, only the cargo is gone
	main.launch()
	await wait(4.0)
	Game.add_cargo("iron", 3)
	var money_c := int(Game.state["cash"]) + int(Game.state["bank"])
	var lv_c := Game.upgrade_level("laser")
	p().shield = 0
	p().take_damage(99999, null, p().global_position, true)
	await wait(3.0)
	await shot("15a_crashed")
	check(main.overlay != null and bool(main.overlay.get_meta("crashed", false)), "crash shows the rescue screen, not pirates")
	check(int(Game.state["cash"]) + int(Game.state["bank"]) == money_c, "no fine for a crash")
	check(Game.upgrade_level("laser") == lv_c and lv_c > 0, "upgrades kept after a crash")
	check(Game.cargo_used() == 0, "cargo lost in the crash")
	if main.overlay:
		var btc := main.overlay.find_children("*", "Button", true, false)
		(btc[-1] as Button).pressed.emit()
	await wait(1.5)
	check(w().docked_at != null, "towed to the station after the crash")
	# ---- 10a. shot down by pirates -> captured: the ship is lost, the upgrades stay
	Game.state["ship"] = "falcon"
	Game.state["upgrades"]["laser"] = 2
	Game.state["cargo"] = {"iron": 8, "uranium": 2, "electronics": 3}
	main.launch()
	await wait(4.0)
	var money0 := int(Game.state["cash"]) + int(Game.state["bank"])
	var prt := w().spawn_ai_near("pirate_raider", "pirate", w().true_pos(p()) + p().forward() * 500.0)
	p().shield = 0
	p().take_damage(99999, prt, p().global_position)
	await wait(3.0)
	await shot("15_captured")
	check(main.state == "captured", "captured screen")
	check(int(Game.state["cash"]) + int(Game.state["bank"]) < money0, "ransom paid")
	check(str(Game.state["ship"]) == "sparrow" and Game.upgrade_level("laser") == 2, "ship lost, upgrades kept (%s, laser %d)" % [Game.state["ship"], Game.upgrade_level("laser")])
	if main.overlay:
		var btns := main.overlay.find_children("*", "Button", true, false)
		(btns[-1] as Button).pressed.emit()
	await wait(1.5)
	check(w().docked_at != null, "respawned docked")
	check(main.overlay == null or not bool(main.overlay.get_meta("arrested", false)), "pirate capture is not an arrest")
	# ---- 10b. shot down by the police while wanted -> arrested
	main.launch()
	await wait(4.0)
	Game.state["wanted"] = true
	var cop := w().spawn_ai_near("police", "police", w().true_pos(p()) + p().forward() * 500.0)
	p().shield = 0
	p().take_damage(99999, cop, p().global_position)
	await wait(3.0)
	await shot("15b_arrested")
	check(main.overlay != null and bool(main.overlay.get_meta("arrested", false)), "arrested by the police screen")
	check(not bool(Game.state.get("wanted", false)), "wanted cleared after arrest")
	if main.overlay:
		var btns2 := main.overlay.find_children("*", "Button", true, false)
		(btns2[-1] as Button).pressed.emit()
	await wait(1.5)
	check(w().docked_at != null, "released at the station")
	# ---- 10c. gamepad / TV remote: station menus, launch, flight sticks, galaxy map, pause, Back
	await _gamepad()
	# ---- 11. pause + settings + title
	main.launch()
	await wait(4.0)
	main.open_pause()
	await wait(0.4)
	await shot("16_pause")
	main._settings(false)
	await wait(0.4)
	await shot("16b_settings")
	main._clear_overlay()
	main._resume()
	await wait(0.3)
	main.show_title()
	await wait(1.0)
	await shot("17_title")
	say("DONE fails=%d time=%.0fs" % [fails, (Time.get_ticks_msec() - t0) / 1000.0])
	var f := FileAccess.open(out + "autotest.log", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines))
	get_tree().quit(1 if fails > 0 else 0)


## --bountyshots (0.2.43): the Bounties tab after its concept - a payout on docking, then bounties still to collect,
## with a made-up leaderboard (the player in it below the top five) - and the trade chip.
## The bank and the dock services tabs in a few states (0.2.44).
## 0.2.46: the Jobs and News tabs after concept/ui/jobs.png and news.png.
func _job_shots() -> void:
	await wait(1.5)
	w().load_system(1, "docked")
	main._on_docked(w().docked_at)
	await wait(1.0)
	var ui = main.station_ui
	if ui.marta_dlg:
		ui._marta_close()
	Game.state["tutorial_done"] = true
	ui.tut_box.visible = false
	ui.show_tab("jobs")
	await wait(0.4)
	await shot("59_jobs_empty")
	check(_fits_width(ui.content), "jobs tab, nothing taken: no sideways scrolling")
	var offs := Contracts.offers(1, int(Game.state.get("station", 0)))
	check(offs.size() >= 2, "job offers to take (%d)" % offs.size())
	for c in offs.slice(0, 2):
		Contracts.take(c)
	Game.state["cargo"] = {str(offs[0].get("good", "iron")): 3}
	Game.state["errand"] = {"sys": 1, "from_st": 0, "to_st": 1, "good": "medicine", "qty": 4, "reward": 7400, "scen": 0,
		"km": 2400.0, "time": 300.0, "deadline": Game.play_time + 200.0, "undock_t": -1.0, "ambush": false}
	ui.show_tab("jobs")
	await wait(0.4)
	await shot("59b_jobs_taken")
	check(_fits_width(ui.content), "jobs tab with jobs and an errand: no sideways scrolling")
	ui._sc.scroll_vertical = 10000
	await wait(0.3)
	await shot("59c_jobs_bottom")
	Game.state["errand"] = {}
	Game.news_override = [{"kind": "shortage", "sys": 1, "good": "medicine", "ends": Game.news_now() + 4000, "id": "t0"},
		{"kind": "glut", "sys": 0, "good": "iron", "ends": Game.news_now() + 1500, "id": "t1"},
		{"kind": "pirates", "sys": 20, "ends": Game.news_now() + 600, "id": "t2"}]
	ui.show_tab("news")
	await wait(0.4)
	await shot("60_news")
	check(_fits_width(ui.content), "news tab: no sideways scrolling")
	ui._sc.scroll_vertical = 10000
	await wait(0.3)
	await shot("60b_news_bottom")
	Game.news_override = []


func _bank_shots() -> void:
	await wait(1.5)
	w().load_system(1, "docked")
	main._on_docked(w().docked_at)
	await wait(1.0)
	var ui = main.station_ui
	Game.state["cash"] = 18450
	Game.state["bank"] = 64200
	ui.show_tab("bank")
	ui.tut_box.visible = false
	await wait(0.4)
	await shot("57_bank")
	check(_fits_width(ui.content), "bank tab: no sideways scrolling")
	ui._sc.scroll_vertical = 10000
	await wait(0.3)
	await shot("57b_bank_bottom")
	Game.state["hull"] = Game.stat("hull") * 0.45
	Game.state["fuel_ly"] = Game.stat("jump") * 0.3
	Game.state["missiles"] = 0
	ui.show_tab("services")
	ui.tut_box.visible = false
	await wait(0.4)
	await shot("58_services_needed")
	check(_fits_width(ui.content), "services tab: no sideways scrolling")
	ui._sc.scroll_vertical = 10000
	await wait(0.3)
	await shot("58b_services_bottom")
	ui._service_all()
	ui.show_tab("services")
	ui.tut_box.visible = false
	await wait(0.4)
	await shot("58c_services_ready")
	check(_fits_width(ui.content), "services tab, all done: no sideways scrolling")
	Game.state["cash"] = 300
	Game.state["hull"] = Game.stat("hull") * 0.5
	ui.show_tab("services")
	ui.tut_box.visible = false
	await wait(0.4)
	await shot("58d_services_short")
	check(_fits_width(ui.content), "services tab, short of cash: no sideways scrolling")
	Game.state["cash"] = 60000
	ui._buy_upgrade("missiles", int(Game.upgrades_by_id["missiles"]["levels"][Game.upgrade_level("missiles") + 1]["price"]))
	Game.state["missiles"] = 1
	Game.state["fuel_ly"] = 0.0
	ui.show_tab("services")
	ui.tut_box.visible = false
	await wait(0.4)
	await shot("58e_services_racks")
	check(_fits_width(ui.content), "services tab with racks: no sideways scrolling")
	Game.state["cash"] = 0
	ui.show_tab("bank")
	ui.tut_box.visible = false
	await wait(0.4)
	await shot("57c_bank_empty_pockets")
	check(_fits_width(ui.content), "bank tab, empty pockets: no sideways scrolling")


func _bounty_shots() -> void:
	await wait(1.5)
	w().load_system(1, "docked")
	main._on_docked(w().docked_at)
	await wait(1.0)
	Game.state["kills"] = 7
	Game.state["bounty_total"] = 41560
	Game.state["trade_profit"] = 6716
	var was_online := Net.online
	var was_pilot := Net.pilot
	Net.online = true
	Net.pilot = "Maxim"
	var kills: Array = []
	var profit: Array = []
	var names := ["Kestrel", "Orlov", "Vega", "Rourke", "Space Cow", "Julka", "Maxim",
		"ريان", "qaswedftgvcxzsdfrop.", "крутая бомба", "Harrison b.", "Joe", "fenix", "alaca", "hawk7", "Kanishak lamba", "avatar premium", "wwwwwwwwwwww", "Nova", "Pike"]
	for i in names.size():
		kills.append({"name": names[i], "v": 142 - i * 7})
		profit.append({"name": names[names.size() - 1 - i], "v": 1980000 - i * 98000})
	Net.top = {"kills": kills, "profit": profit}
	Net.pilots_total = 23
	Game.state["bounty_paid_here"] = 39400
	main.station_ui.show_tab("bounties")
	main.station_ui.tut_box.visible = false
	await wait(0.4)
	await shot("56_bounties_paid")
	check(_fits_width(main.station_ui.content), "bounties tab: no sideways scrolling")
	Game.state["bounty_paid_here"] = 0
	Game.state["pending_bounty"] = 12400
	main.station_ui._lb_key = "kills"
	main.station_ui.show_tab("bounties")
	main.station_ui.tut_box.visible = false
	await wait(0.4)
	await shot("56b_bounties_pending")
	main.station_ui._sc.scroll_vertical = 10000
	await wait(0.3)
	await shot("56c_bounties_bottom")
	main.station_ui._lb_key = "profit"
	Game.state["pending_bounty"] = 0
	Net.online = was_online
	Net.pilot = was_pilot
