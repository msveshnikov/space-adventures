extends "res://scripts/trailer.gd"
## --storeshots: the eight clean pictures for the Google Play page, without the tutorial, news and touch buttons.
##   godot --path . --resolution 1920x1080 -- --storeshots --fresh --lang=en      (and --lang=ru)
## -> renders/play/raw_<lang>/<name>.png (a scene in motion gives name_0..name_5: tools/play_store.py picks one)
## --only=combat,map limits it to these scenes.

var out := ""


func snap(n: String) -> void:
	main.hud.top_label.visible = false
	main.hud.tut_panel.visible = false
	main.hud.msg_box.visible = false
	main.hud._tx_panel.modulate.a = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + n + ".png")
	print("STORESHOT ", n)


func _run() -> void:
	await get_tree().process_frame
	out = ProjectSettings.globalize_path("res://renders/play/raw_%s/" % Game.lang())
	DirAccess.make_dir_recursive_absolute(out)
	Game.settings["music"] = 0.0
	Game.settings["quality"] = "high"
	Game.settings["third_person"] = false
	Sfx.refresh_volume()
	Game.state["tutorial_done"] = true
	Game.state["tutorial"] = "done"
	Game.play_time = 5000.0
	Game.state["cash"] = 1648250
	var only := Game.arg_value("--only")
	for s in ["market", "ship", "map", "hero", "combat", "docking", "together", "landing"]:
		if only == "" or s in only.split(","):
			await call("_s_" + s)
	print("STORESHOT done")
	get_tree().quit()


func _fly(sys: int) -> void:
	if W().docked_at:
		main.launch()
		await wait(0.3)
	await go_system(sys)
	main.mouse_flight = false


func _s_market() -> void:
	await wait(1.0)
	Game.state["cargo"] = {"machinery": 6, "electronics": 3, "titanium": 4}
	main.station_ui.show_tab("market")
	await wait(0.6)
	main.station_ui.tut_box.visible = false
	await wait(0.3)
	await snap("market")


func _s_ship() -> void:
	main.station_ui.show_tab("shipyard")
	main.station_ui.open_ship_look("titan")
	main.station_ui._look_show("titan")
	await wait(2.0)
	await snap("ship")
	main.station_ui.close_ship_look()


func _s_map() -> void:
	main.open_map(false)
	await wait(0.6)
	for z in [1.0, 1.25]:
		main.gmap._zoom = z
		main.gmap._center = main.gmap._mid()
		main.gmap._layout()
		main.gmap.canvas.queue_redraw()
		await wait(0.5)
		await snap("map_%d" % int(z * 100))
	main.close_map()


## A Falcon cruising toward the ringed giant.
func _s_hero() -> void:
	await _fly(1)
	external(true)
	var pl: Planet = W().planets[0]
	var to_sun := (-pl.true_pos).normalized()
	var side := to_sun.cross(Vector3.UP).normalized()
	var start := pl.true_pos + (to_sun * 0.85 - side * 0.45 + Vector3.UP * 0.2).normalized() * pl.radius * 3.0
	var hdir := (pl.true_pos - start).normalized()
	hdir = (hdir + hdir.cross(Vector3.UP).normalized() * 0.18 - Vector3.UP * 0.05).normalized()
	var right := hdir.cross(Vector3.UP).normalized()
	var ship := spawn("falcon", "player", start, hdir, true)
	ship.basis = Basis.looking_at(hdir, Vector3.UP) * Basis(Vector3.FORWARD, 0.12)
	for i in 4:
		var th := deg_to_rad(30.0 + i * 12.0)
		cam_fn = func(_dt: float):
			plume(ship, 1.0)
			var cp := start + (-hdir * cos(th) + right * sin(th)) * (ship.radius * 3.4 + 8.0) + Vector3.UP * (ship.radius * 0.7)
			place(cp, (start + hdir * 10.0) - cp)
		await wait(0.6)
		await snap("hero_%d" % i)
	ship.queue_free()


## Pirates are dark: they stand out against the bright side of the blue planet. The bolts are placed by hand.
func _s_combat() -> void:
	await _fly(0)
	external(false)
	main.hud.marks = false
	var p := P()
	var pl: Planet = W().planets[0]
	var light: Vector3 = W().sun.global_basis.z.normalized().rotated(Vector3.UP, 0.7)
	p.position = pl.true_pos + (light + Vector3.UP * 0.25).normalized() * pl.radius * 2.3
	W().recenter(true)
	var fwd := (pl.true_pos - p.position).normalized().rotated(Vector3.UP, 0.16)
	p.basis = Basis.looking_at(fwd, Vector3.UP)
	var rgt := fwd.cross(Vector3.UP).normalized()
	var up := rgt.cross(fwd)
	p.missiles = 4
	var foes: Array = []
	for i in 3:
		var at: Vector3 = p.position + fwd * ([46.0, 70.0, 96.0][i]) + rgt * ([1.0, -27.0, 34.0][i]) + up * ([3.0, 16.0, 19.0][i])
		var e := spawn(["pirate_raider", "pirate_interceptor", "pirate_raider"][i], "pirate", at, (rgt * [0.9, 0.5, -0.8][i] - fwd * [0.5, 0.8, 0.5][i] + up * 0.15).normalized(), true)
		plume(e, 1.0)
		invulnerable(e)
		foes.append(e)
	p.auto_input = true
	p.throttle_target = 0.0
	p.target = foes[0]
	foes[0].max_hull = 100.0
	foes[0].max_shield = 100.0
	var aim: Vector3 = ((foes[0] as Node3D).global_position - p.global_position).normalized()
	cam_fn = func(_dt: float):
		p.velocity = Vector3.ZERO
		p.basis = Basis.looking_at(aim, Vector3.UP)
		p.shield = p.max_shield * 0.7
		p.heat = 0.45
		foes[0].hull = 45.0
		foes[0].shield = 30.0
	await wait(2.0)
	var o := p.global_position
	var blue := Color(0.3, 0.85, 1.0)
	var red := Color(1.0, 0.35, 0.15)
	for i in 5:
		Engine.time_scale = 0.05
		for sd in [-1.0, 1.0]:
			W().proj.bolt(o + aim * 16.0 + rgt * sd * 2.6 - up * 2.0, (aim * 44.0 - (aim * 16.0 + rgt * sd * 2.6 - up * 2.0)).normalized() * 1700.0, null, 0.0, blue)
		for k in 2:
			var f: Vector3 = (foes[1 + k] as Node3D).global_position
			W().proj.bolt(f, (o + rgt * ([-13.0, 15.0][k]) + up * 5.0 - f).normalized() * 1700.0, null, 0.0, red)
		if i > 1:
			W().fx.shield_flash((foes[0] as Node3D).global_position - aim * 4.0, 5.0)
		await wait(0.004 + i * 0.002)
		W().proj.process_mode = Node.PROCESS_MODE_DISABLED      # frozen, and thinner: so close they are fat blobs
		for b in W().proj._bolts:
			var nd := b["node"] as Node3D
			nd.global_basis = nd.global_basis * Basis.from_scale(Vector3(0.3, 0.3, 0.8) if nd.global_position.distance_to(o) < 44.0 else Vector3(0.7, 0.7, 1.6))
		Engine.time_scale = 0.001
		await snap("combat_%d" % i)
		Engine.time_scale = 1.0
		W().proj.process_mode = Node.PROCESS_MODE_INHERIT
		await wait(0.5)
	p.auto_input = false
	cam_fn = Callable()
	main.hud.marks = true


## The slot of the home station from the cockpit, over the living planet.
func _s_docking() -> void:
	await _fly(0)
	external(false)
	var st := W().stations[0]
	var p := P()
	p.autopilot = ""
	p.throttle_target = 0.0
	for i in 3:
		var d: float = [620.0, 900.0, 1250.0][i]
		cam_fn = func(_dt: float):
			p.global_position = st.approach_point(d)
			p.global_basis = Basis.looking_at(-st.axis_out(), Vector3.UP)
			p.velocity = Vector3.ZERO
		await wait(0.8)
		main.hud.draw.visible = false      # the name and the frame lie over the slot
		await snap("docking_%d" % i)
		main.hud.draw.visible = true
	cam_fn = Callable()


## Two other pilots fly with us and talk.
func _s_together() -> void:
	await _fly(0)
	external(true)
	var st := W().stations[0]
	var pl: Planet = W().planets[0]
	var c := W().true_pos(st)
	var away := (c - pl.true_pos).normalized()
	var cp := c + away.rotated(Vector3.UP, 0.5) * 1500.0 + Vector3.UP * 180.0
	var look := (c - cp).normalized().rotated(Vector3.UP, -0.12)
	var right := look.cross(Vector3.UP).normalized()
	var me := spawn("cobra", "player", cp + look * 40.0 - Vector3.UP * 11.0 - right * 2.0, look, true)
	var made: Array = [me]
	for d: Array in [["Nova", "falcon", 95.0, -34.0, 6.0, "follow"], ["Orion", "barracuda", 130.0, 46.0, 14.0, "coming"]]:
		var r := RemoteShip.new()
		W().universe.add_child(r)
		r.setup_remote(9000 + made.size(), d[0], d[1])
		r.process_mode = Node.PROCESS_MODE_DISABLED
		r.position = cp + look * float(d[2]) + right * float(d[3]) + Vector3.UP * float(d[4])
		r.basis = Basis.looking_at(look, Vector3.UP) * Basis(Vector3.FORWARD, 0.1 * signf(d[3]))
		r.show_phrase(Chat.text(d[5]))
		r.bubble.visible = true
		for l in [r.tag, r.bubble]:
			l.font_size = int(l.font_size * 1.35)
			l.offset *= 1.35
		made.append(r)
	cam_fn = func(_dt: float):
		for s in made:
			plume(s, 1.0)
		place(cp, look)
	await wait(1.0)
	await snap("together")
	for s in made:
		s.queue_free()
	cam_fn = Callable()


## Down on the planets: the approach gates of the green world from the cockpit, and two alien ones from outside.
func _s_landing() -> void:
	for d: Array in [["terran", false], ["jungle", true]]:
		var port: Spaceport = null
		for sy in Game.galaxy["systems"]:
			for pl in Game.system_data(int(sy["id"])).get("planets", []):
				if port == null and bool(pl.get("spaceport", false)) and str(pl["type"]) == d[0]:
					cam_fn = Callable()
					await _fly(int(sy["id"]))
					external(false)
					for st in W().stations:
						if st is Spaceport and (st as Spaceport).biome() == d[0]:
							port = st
		if port == null:
			continue
		Game.settings["third_person"] = d[1]
		W().enter_surface(port, false)
		var p := P()
		p.auto_input = true
		await wait(0.8)
		for i in 2:
			if d[1]:
				var z: float = [2600.0, 1900.0][i]
				p.global_position = Vector3(-500, W().surface.ground_at(-500, z) + 70.0, z)
				p.global_basis = Basis.looking_at(Vector3(0.12, -0.1, -1).normalized(), Vector3.UP)
			else:
				var z: float = [1500.0, 900.0][i]
				p.global_position = Vector3(0, W().surface.path_y(z), z)
				p.global_basis = Basis.looking_at(Vector3(0, -0.07, -1).normalized(), Vector3.UP)
			p.velocity = p.forward() * 90.0
			await wait(0.5)
			main.hud.draw.visible = not d[1]
			await snap("landing_%s_%d" % [d[0], i])
			main.hud.draw.visible = true
		p.auto_input = false
	Game.settings["third_person"] = false
