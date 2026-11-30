class_name Hud
extends CanvasLayer
## Flight HUD drawn in 2D but aligned to the cockpit's SCREEN_* meshes (projected each frame):
## left screen = shield/hull/energy + pips, middle = 3D radar, right = speed/throttle/heat/missiles/target.
## On the glass: reticle, lock bracket, lead marker, target/nav markers with off-screen arrows.

var world: World
var draw: Control
var msg_box: VBoxContainer
var tut_panel: PanelContainer
var tut_text: Label
var top_label: Label
var _msgs: Array = []   # [label, time]
var _screens: Dictionary = {}
var _flash := 0.0
var _last_hull := 0.0
var _jump_frac := -1.0
var _font: Font
var radar_range := 8000.0


func _ready() -> void:
	layer = 5
	_font = ThemeDB.fallback_font
	draw = Control.new()
	UiKit.full(draw)
	draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw.draw.connect(_draw_hud)
	add_child(draw)
	msg_box = UiKit.vbox(4)
	msg_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	msg_box.offset_top = 70
	msg_box.offset_left = -420
	msg_box.offset_right = 420
	msg_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	msg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(msg_box)
	top_label = UiKit.label("", 20, UiKit.TEAL)
	top_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top_label.offset_left = -400
	top_label.offset_right = 400
	top_label.offset_top = 14
	top_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(top_label)
	_build_tutorial_panel()
	Game.message.connect(_on_message)


func bind(w: World) -> void:
	world = w
	w.jump_state.connect(func(s: String, t: float):
		_jump_frac = t if s == "charging" else -1.0)


func _build_tutorial_panel() -> void:
	tut_panel = UiKit.panel()
	tut_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	tut_panel.offset_left = 16
	tut_panel.offset_top = 16
	tut_panel.custom_minimum_size = Vector2(520, 0)
	var h := UiKit.hbox(12)
	var tr := TextureRect.new()
	tr.texture = load("res://assets/ui/portraits/instructor.jpg")
	tr.custom_minimum_size = Vector2(96, 96)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	h.add_child(tr)
	var v := UiKit.vbox(4)
	v.add_child(UiKit.label(Game.name_of(Game.tutorial_data.get("instructor", {})), 18, UiKit.ORANGE))
	tut_text = UiKit.label("", 19)
	tut_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tut_text.custom_minimum_size = Vector2(380, 0)
	v.add_child(tut_text)
	h.add_child(v)
	tut_panel.add_child(h)
	tut_panel.visible = false
	add_child(tut_panel)


func _on_message(text: String, kind: String) -> void:
	if text == "":
		return
	if kind == "tutorial":
		tut_text.text = text
		tut_panel.visible = true
		return
	var col := UiKit.TEXT
	match kind:
		"danger": col = UiKit.RED
		"warn": col = UiKit.ORANGE
		"good": col = UiKit.GREEN
	var l := UiKit.label(text, 22, col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	msg_box.add_child(l)
	_msgs.append([l, 5.0])
	while _msgs.size() > 4:
		(_msgs[0][0] as Node).queue_free()
		_msgs.remove_at(0)


func show_tutorial_step() -> void:
	if bool(Game.state.get("tutorial_done", false)):
		tut_panel.visible = false
		return
	var step := str(Game.state.get("tutorial", ""))
	for s in Game.tutorial_data.get("steps", []):
		if str(s["id"]) == step:
			var t := str(s["ru" if Game.lang() == "ru" else "en"])
			if Game.lang() == "ru" and s.has("hint_ru"):
				t += "\n" + str(s["hint_ru"])
			tut_text.text = t
			tut_panel.visible = true


func _process(dt: float) -> void:
	for i in range(_msgs.size() - 1, -1, -1):
		_msgs[i][1] -= dt
		var l: Label = _msgs[i][0]
		if _msgs[i][1] < 1.0:
			l.modulate.a = maxf(0.0, _msgs[i][1])
		if _msgs[i][1] <= 0.0:
			l.queue_free()
			_msgs.remove_at(i)
	if world and world.player and is_instance_valid(world.player):
		var p := world.player
		if p.hull < _last_hull - 0.5:
			_flash = 0.4
		_last_hull = p.hull
		var sec := str(world.sys.get("security_ru" if Game.lang() == "ru" else "security_id", ""))
		var status := ""
		if p.cruise > 0.05:
			status = "  ·  " + ("МАРШЕВЫЙ" if Game.lang() == "ru" else "CRUISE")
		if p.autopilot == "dock":
			status = "  ·  " + ("АВТОСТЫКОВКА" if Game.lang() == "ru" else "AUTO-DOCK")
		top_label.text = "%s  ·  %s%s" % [Game.sys_name(world.sys_id), sec, status]
	_flash = maxf(0.0, _flash - dt)
	draw.queue_redraw()


# ------------------------------------------------------------------ helpers
func _screen_rect(cam: Camera3D, mi: MeshInstance3D) -> Rect2:
	var ab := mi.get_aabb()
	var r := Rect2()
	var first := true
	for i in 8:
		var c := ab.position + Vector3(ab.size.x * (i & 1), ab.size.y * ((i >> 1) & 1), ab.size.z * ((i >> 2) & 1))
		var sp := cam.unproject_position(mi.global_transform * c)
		if first:
			r = Rect2(sp, Vector2.ZERO)
			first = false
		else:
			r = r.expand(sp)
	return r


var _screens_owner: Object = null


func _find_screens(p: PlayerShip) -> void:
	if _screens_owner == p and not _screens.is_empty():
		return
	_screens.clear()
	_screens_owner = p
	for mi in p.cockpit.find_children("SCREEN_*", "MeshInstance3D", true, false):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.01, 0.045, 0.06)
		(mi as MeshInstance3D).material_override = m
		_screens[String(mi.name)] = mi


func _text(pos: Vector2, s: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw.draw_string(_font, pos, s, align, w, size, col)


func _arrow_or_marker(cam: Camera3D, pos: Vector3, col: Color, label: String, shape: String) -> void:
	var vp := draw.size
	var behind := cam.is_position_behind(pos)
	var sp := cam.unproject_position(pos)
	var margin := 40.0
	var on := not behind and sp.x > margin and sp.x < vp.x - margin and sp.y > margin and sp.y < vp.y * 0.62
	if on:
		var s := 12.0
		if shape == "diamond":
			draw.draw_polyline(PackedVector2Array([sp + Vector2(0, -s), sp + Vector2(s, 0), sp + Vector2(0, s), sp + Vector2(-s, 0), sp + Vector2(0, -s)]), col, 2.0)
		else:
			draw.draw_arc(sp, s, 0, TAU, 20, col, 2.0)
		_text(sp + Vector2(16, -8), label, 16, col)
	else:
		var c := Vector2(vp.x * 0.5, vp.y * 0.36)
		var d := (sp - c)
		if behind:
			d = -d
		if d.length() < 1.0:
			d = Vector2(0, -1)
		d = d.normalized()
		var edge := c + d * minf(vp.x * 0.42, vp.y * 0.3)
		var a := d.angle()
		var pts := PackedVector2Array([edge + Vector2.from_angle(a) * 16, edge + Vector2.from_angle(a + 2.5) * 12, edge + Vector2.from_angle(a - 2.5) * 12])
		draw.draw_colored_polygon(pts, col)
		_text(edge + Vector2(-60, 28), label, 15, col, HORIZONTAL_ALIGNMENT_CENTER, 120)


func _fmt_dist(m: float) -> String:
	if m < 1000.0:
		return "%d м" % int(m) if Game.lang() == "ru" else "%d m" % int(m)
	return ("%.1f км" if Game.lang() == "ru" else "%.1f km") % (m / 1000.0)


func _faction_color(s: Node3D) -> Color:
	if s is AiShip:
		var a := s as AiShip
		if a.hostile_to_player():
			return UiKit.RED
		match a.faction:
			"police": return Color(0.4, 0.6, 1.0)
			"drone": return UiKit.ORANGE
		return Color(1.0, 0.85, 0.3)
	return UiKit.GREEN


# ------------------------------------------------------------------ draw
func _draw_hud() -> void:
	if world == null or world.player == null or not is_instance_valid(world.player) or world.docked_at != null:
		return
	var p := world.player
	if p.dead:
		return
	var cam := p.cam
	_find_screens(p)
	var vp := draw.size
	# damage flash
	if _flash > 0.0:
		draw.draw_rect(Rect2(Vector2.ZERO, vp), Color(1, 0.1, 0.05, _flash * 0.35))
	# --- reticle
	var c := cam.unproject_position(cam.global_position + p.forward() * 1000.0)
	var rc := UiKit.TEAL
	draw.draw_arc(c, 22, 0, TAU, 32, Color(rc, 0.7), 1.5)
	for k in 4:
		var d := Vector2.from_angle(k * PI / 2.0)
		draw.draw_line(c + d * 28, c + d * 40, rc, 2.0)
	draw.draw_circle(c, 2.0, rc)
	# --- target
	if p.target and is_instance_valid(p.target) and not cam.is_position_behind(p.target.global_position):
		var tp := cam.unproject_position(p.target.global_position)
		var col := UiKit.RED if p.locked else UiKit.ORANGE
		var size := lerpf(70.0, 26.0, p.lock)
		for k in 4:
			var sx := -1.0 if k % 2 == 0 else 1.0
			var sy := -1.0 if k < 2 else 1.0
			var corner := tp + Vector2(sx, sy) * size
			draw.draw_line(corner, corner - Vector2(sx * 14, 0), col, 3.0)
			draw.draw_line(corner, corner - Vector2(0, sy * 14), col, 3.0)
		if p.has_lead and not cam.is_position_behind(p.lead_pos):
			var lp := cam.unproject_position(p.lead_pos)
			draw.draw_arc(lp, 9, 0, TAU, 16, col, 2.0)
			draw.draw_line(tp, lp, Color(col, 0.35), 1.0)
		var t := p.target as Ship
		_text(tp + Vector2(size + 8, -size), Game.name_of(Game.SHIPS.get(t.ship_id, {})), 16, col)
		_text(tp + Vector2(size + 8, -size + 18), _fmt_dist(p.global_position.distance_to(t.global_position)), 15, col)
		if p.locked:
			_text(tp + Vector2(-40, size + 20), "ЗАХВАТ" if Game.lang() == "ru" else "LOCKED", 16, UiKit.RED, HORIZONTAL_ALIGNMENT_CENTER, 80)
	elif p.target and is_instance_valid(p.target):
		_arrow_or_marker(cam, p.target.global_position, UiKit.ORANGE, _fmt_dist(p.global_position.distance_to(p.target.global_position)), "circle")
	# --- hostile markers (other enemies)
	for s in world.ships:
		if is_instance_valid(s) and s != p.target and (s as AiShip).hostile_to_player():
			var sp: Vector3 = (s as Node3D).global_position
			if not cam.is_position_behind(sp) and sp.distance_to(p.global_position) < 12000.0:
				var q := cam.unproject_position(sp)
				draw.draw_rect(Rect2(q - Vector2(7, 7), Vector2(14, 14)), Color(UiKit.RED, 0.7), false, 1.5)
	# --- nav target (station / tutorial marker)
	var nav_pos := Vector3.INF
	var nav_name := ""
	var step := str(Game.state.get("tutorial", ""))
	if not bool(Game.state.get("tutorial_done", false)) and step in ["beacon", "target"] and world.markers.has("tutorial_beacon") and world.sys_id == 0:
		nav_pos = world.to_global_from_true(world.markers["tutorial_beacon" if step == "beacon" else "tutorial_target"])
		nav_name = "Маяк" if Game.lang() == "ru" else "Beacon"
	elif world.nav_target and is_instance_valid(world.nav_target):
		nav_pos = world.nav_target.global_position
		nav_name = Game.name_of((world.nav_target as Station).data) if world.nav_target is Station else ""
	elif not world.stations.is_empty():
		nav_pos = world.stations[0].global_position
		nav_name = Game.name_of(world.stations[0].data)
	if nav_pos != Vector3.INF:
		_arrow_or_marker(cam, nav_pos, UiKit.GREEN, "%s  %s" % [nav_name, _fmt_dist(p.global_position.distance_to(nav_pos))], "diamond")
	# --- cockpit screens
	if _screens.has("SCREEN_left"):
		_draw_left(_screen_rect(cam, _screens["SCREEN_left"]), p)
	if _screens.has("SCREEN_radar"):
		_draw_radar(_screen_rect(cam, _screens["SCREEN_radar"]), p)
	if _screens.has("SCREEN_right"):
		_draw_right(_screen_rect(cam, _screens["SCREEN_right"]), p)
	# --- jump charge
	if _jump_frac >= 0.0:
		var r := Rect2(vp.x * 0.35, vp.y * 0.55, vp.x * 0.3, 14)
		UiKit.bar(draw, r, _jump_frac, UiKit.TEAL, 24)
		_text(Vector2(vp.x * 0.35, vp.y * 0.55 - 8), ("Прыжок: %s" if Game.lang() == "ru" else "Jump: %s") % Game.sys_name(world.jump_target), 18, UiKit.TEAL)


func _draw_left(r: Rect2, p: PlayerShip) -> void:
	var pad := r.size.x * 0.06
	var x := r.position.x + pad
	var w := r.size.x * 0.6
	var y := r.position.y + r.size.y * 0.2
	var h := maxf(8.0, r.size.y * 0.1)
	var fs := int(clampf(r.size.y * 0.11, 11, 18))
	var rows := [[Game.t("shield"), p.shield / maxf(p.max_shield, 1), UiKit.TEAL], [Game.t("hull"), p.hull / maxf(p.max_hull, 1), UiKit.GREEN if p.hull > p.max_hull * 0.35 else UiKit.RED],
		[Game.t("energy"), p.energy / maxf(p.max_energy, 1), Color(1, 0.85, 0.3)]]
	for i in rows.size():
		var yy := y + i * r.size.y * 0.27
		_text(Vector2(x, yy), str(rows[i][0]), fs, UiKit.DIM)
		UiKit.bar(draw, Rect2(x, yy + 4, w, h), rows[i][1], rows[i][2], 14)
	# pips S E W
	var px := r.position.x + r.size.x * 0.75
	var labels := ["S", "E", "W"] if Game.lang() != "ru" else ["Щ", "Д", "О"]
	for k in 3:
		var cx := px + k * r.size.x * 0.075
		for j in 4:
			var on := j < int(p.pips[k])
			var rr := Rect2(cx, r.position.y + r.size.y * (0.72 - j * 0.14), r.size.x * 0.05, r.size.y * 0.1)
			draw.draw_rect(rr, UiKit.ORANGE if on else Color(UiKit.ORANGE, 0.15))
		_text(Vector2(cx, r.position.y + r.size.y * 0.95), labels[k], fs - 2, UiKit.DIM)


func _draw_radar(r: Rect2, p: PlayerShip) -> void:
	var c := r.get_center() + Vector2(0, r.size.y * 0.05)
	var rx := r.size.x * 0.46
	var ry := r.size.y * 0.36
	var col := Color(UiKit.TEAL, 0.55)
	for k in [1.0, 0.66, 0.33]:
		_ellipse(c, rx * k, ry * k, col, 1.2)
	draw.draw_line(c - Vector2(rx, 0), c + Vector2(rx, 0), Color(col, 0.3), 1.0)
	draw.draw_line(c - Vector2(0, ry), c + Vector2(0, ry), Color(col, 0.3), 1.0)
	draw.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(5, 5), c + Vector2(-5, 5)]), UiKit.TEAL)
	var any_enemy := world.enemies_near(4000.0) > 0
	radar_range = 4000.0 if any_enemy else 12000.0
	var inv := p.global_basis.inverse()
	var items: Array = []
	for s in world.ships:
		if is_instance_valid(s):
			items.append([(s as Node3D).global_position, _faction_color(s), s == p.target, 3.5])
	for st in world.stations:
		items.append([st.global_position, UiKit.GREEN, false, 5.0])
	for lt in world.loot:
		if is_instance_valid(lt):
			items.append([(lt as Node3D).global_position, Color.WHITE, false, 2.5])
	for it in items:
		var rel: Vector3 = inv * ((it[0] as Vector3) - p.global_position)
		var dist := rel.length()
		var k := clampf(dist / radar_range, 0.0, 1.0)
		var flat := Vector2(rel.x, rel.z)
		if flat.length() > 0.001:
			flat = flat.normalized() * k
		var base := c + Vector2(flat.x * rx, flat.y * ry)
		var hgt := clampf(rel.y / radar_range, -1, 1) * ry * 0.9
		var blip := base - Vector2(0, hgt)
		var bc: Color = it[1]
		if dist > radar_range:
			bc = Color(bc, 0.45)
		draw.draw_line(base, blip, Color(bc, 0.6), 1.0)
		var bs: float = it[3]
		draw.draw_rect(Rect2(blip - Vector2(bs, bs), Vector2(bs * 2, bs * 2)), bc)
		if it[2]:
			draw.draw_rect(Rect2(blip - Vector2(bs + 3, bs + 3), Vector2(bs * 2 + 6, bs * 2 + 6)), UiKit.ORANGE, false, 1.5)
	_text(r.position + Vector2(r.size.x * 0.05, r.size.y * 0.14), _fmt_dist(radar_range), int(clampf(r.size.y * 0.1, 10, 16)), UiKit.DIM)


func _ellipse(c: Vector2, rx: float, ry: float, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 41:
		var a := TAU * i / 40.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw.draw_polyline(pts, col, w)


func _draw_right(r: Rect2, p: PlayerShip) -> void:
	var fs := int(clampf(r.size.y * 0.12, 11, 20))
	var x := r.position.x + r.size.x * 0.06
	var y := r.position.y + r.size.y * 0.3
	var spd := p.speed()
	var s := ("%d м/с" % int(spd)) if spd < 1000.0 else ("%.1f км/с" % (spd / 1000.0))
	if Game.lang() != "ru":
		s = ("%d m/s" % int(spd)) if spd < 1000.0 else ("%.1f km/s" % (spd / 1000.0))
	_text(Vector2(x, y), s, fs + 6, UiKit.TEAL)
	# throttle (vertical bar)
	var tr := Rect2(r.position.x + r.size.x * 0.88, r.position.y + r.size.y * 0.15, r.size.x * 0.05, r.size.y * 0.7)
	draw.draw_rect(tr, Color(0, 0, 0, 0.5))
	var tf := clampf(p.throttle_target, 0, 1)
	draw.draw_rect(Rect2(tr.position.x, tr.end.y - tr.size.y * tf, tr.size.x, tr.size.y * tf), UiKit.TEAL)
	# heat
	var hy := r.position.y + r.size.y * 0.55
	_text(Vector2(x, hy), Game.t("heat"), fs - 2, UiKit.DIM)
	UiKit.bar(draw, Rect2(x, hy + 4, r.size.x * 0.45, maxf(7.0, r.size.y * 0.09)), p.heat, UiKit.RED if p.overheated else UiKit.ORANGE, 10)
	# missiles + cargo
	var my := r.position.y + r.size.y * 0.86
	_text(Vector2(x, my), "%s %d" % ["Ракеты:" if Game.lang() == "ru" else "Missiles:", p.missiles], fs - 2, UiKit.TEXT)
	_text(Vector2(r.position.x + r.size.x * 0.45, my), "%d/%d т" % [Game.cargo_used(), int(Game.stat("cargo"))] if Game.lang() == "ru" else "%d/%d t" % [Game.cargo_used(), int(Game.stat("cargo"))], fs - 2, UiKit.DIM)
	# target box
	if p.target and is_instance_valid(p.target):
		var t := p.target as Ship
		var tx := r.position.x + r.size.x * 0.52
		var ty := r.position.y + r.size.y * 0.24
		_text(Vector2(tx, ty), Game.name_of(Game.SHIPS.get(t.ship_id, {})), fs - 2, _faction_color(t))
		UiKit.bar(draw, Rect2(tx, ty + 6, r.size.x * 0.3, 6), t.shield / maxf(t.max_shield, 1), UiKit.TEAL, 8)
		UiKit.bar(draw, Rect2(tx, ty + 15, r.size.x * 0.3, 6), t.hull / maxf(t.max_hull, 1), UiKit.GREEN, 8)
