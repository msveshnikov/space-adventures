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
var chat: ChatPanel
var marks := true          # the names of the stations and other places; off in the store pictures
var _msgs: Array = []   # [label, time]
var _screens: Dictionary = {}
var _flash := 0.0
var _last_hull := 0.0
var _jump_frac := -1.0
var _font: Font
var radar_range := 8000.0
# radio transmissions from the strange things (Oddities): a panel that types the text out
var _tx_panel: PanelContainer
var _tx_title: Label
var _tx_text: Label
var _tx_queue: Array = []
var _tx_t := 0.0


func _ready() -> void:
	layer = 5
	_font = ThemeDB.fallback_font
	draw = Control.new()
	UiKit.full(draw)
	draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw.draw.connect(_draw_hud)
	add_child(draw)
	_cv = draw
	msg_box = UiKit.vbox(4)
	msg_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	msg_box.offset_top = 70
	msg_box.offset_left = -420
	msg_box.offset_right = 420
	msg_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	msg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(msg_box)
	# system · security · status · pilots: in the top-left corner, cut short (…) before the touch buttons on the right
	top_label = UiKit.label("", 20, UiKit.TEAL)
	top_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	top_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	top_label.clip_text = true
	top_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_label)
	_build_tutorial_panel()
	_build_transmission()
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
	_fit_tut_panel()
	get_viewport().size_changed.connect(_fit_tut_panel)
	tut_panel.custom_minimum_size = Vector2(UiKit.px(460), 0)
	var h := UiKit.hbox(12)
	var tr := TextureRect.new()
	tr.texture = load("res://assets/ui/portraits/instructor.jpg")
	tr.custom_minimum_size = Vector2(UiKit.px(84), UiKit.px(84))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	h.add_child(tr)
	var v := UiKit.vbox(4)
	v.add_child(UiKit.label(Game.name_of(Game.tutorial_data.get("instructor", {})), 18, UiKit.ORANGE))
	tut_text = UiKit.label("", 19)
	tut_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tut_text.custom_minimum_size = Vector2(UiKit.px(340), 0)
	v.add_child(tut_text)
	h.add_child(v)
	tut_panel.add_child(h)
	tut_panel.visible = false
	add_child(tut_panel)


## Off the rounded corners / camera hole of phones (same idea as the station screen margins).
## The status line sits in the top-left corner and the instructor's panel right under it.
func _fit_tut_panel() -> void:
	var vp := get_viewport().get_visible_rect().size
	var ins := UiKit.safe_insets(self)
	var edge := 16.0 if not (Game.use_touch() or Game.is_tv) else 0.035 * vp.x
	var left := maxf(edge, ins.x)
	var top := maxf(10.0, ins.y)
	var lh := top_label.get_combined_minimum_size().y
	top_label.offset_left = left
	top_label.offset_top = top
	top_label.offset_bottom = top + lh
	# the touch VIEW button starts at 67.5 % of the width
	top_label.offset_right = (vp.x * 0.665) if Game.use_touch() and not Game.is_tv else (vp.x - left)
	tut_panel.offset_left = left
	tut_panel.offset_top = top + lh + 6.0


func _build_transmission() -> void:
	_tx_panel = PanelContainer.new()
	_tx_panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.05, 0.02, 0.09, 0.85), Oddities.COL, 2))
	# on the left of the window, below the news column, so the middle of the view stays clear
	_tx_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_tx_panel.offset_left = 36
	_tx_panel.offset_right = 560
	_tx_panel.offset_top = 230
	_tx_panel.offset_bottom = 230
	_tx_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UiKit.vbox(6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tx_title = UiKit.label("", 20, Oddities.COL)
	v.add_child(_tx_title)
	_tx_text = UiKit.label("", 19, UiKit.TEXT)
	_tx_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tx_text.custom_minimum_size.x = 490
	v.add_child(_tx_text)
	_tx_panel.add_child(v)
	_tx_panel.visible = false
	add_child(_tx_panel)


## The open transmission, if any: [title, text] (the autotest reads it).
func transmission() -> Array:
	return [_tx_title.text, _tx_text.text] if _tx_panel.visible else []


func _tick_tx(dt: float) -> void:
	if _tx_panel.visible:
		_tx_t -= dt
		_tx_text.visible_ratio = minf(1.0, _tx_text.visible_ratio + dt * 45.0 / maxf(1.0, _tx_text.text.length()))
		if _tx_t < 0.6:
			_tx_panel.modulate.a = maxf(0.0, _tx_t / 0.6)
		if _tx_t <= 0.0:
			_tx_panel.visible = false
	if not _tx_panel.visible and not _tx_queue.is_empty():
		var m: Array = _tx_queue.pop_front()
		var claude: bool = m.size() > 2 and str(m[2]) == "claude"   # 0.2.53: Claude's own channel is coral
		_tx_title.text = ("✻ " if claude else "◈ ") + str(m[0])
		_tx_title.add_theme_color_override("font_color", Easter.COL if claude else Oddities.COL)
		_tx_panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.09, 0.04, 0.03, 0.88) if claude else Color(0.05, 0.02, 0.09, 0.85), Easter.COL if claude else Oddities.COL, 2))
		_tx_text.text = str(m[1])
		_tx_text.visible_ratio = 0.0
		_tx_t = 7.0 + str(m[1]).length() / 22.0
		_tx_panel.modulate.a = 1.0
		_tx_panel.visible = true
		Sfx.play("lock_beep", -8.0, 0.5)


func _on_message(text: String, kind: String) -> void:
	if text == "":
		return
	if kind == "odd" or kind == "claude":
		var parts := text.split("|", true, 1)
		_tx_queue.append([parts[0], parts[1] if parts.size() > 1 else "", kind])
		return
	if kind == "tutorial":
		show_tutorial_step()
		return
	if kind == "tutorial_bye":
		tut_text.text = text
		tut_panel.visible = true
		get_tree().create_timer(40.0).timeout.connect(func():
			if bool(Game.state.get("tutorial_done", false)):
				tut_panel.visible = false)
		return
	var col := UiKit.TEXT
	match kind:
		"danger": col = UiKit.RED
		"warn": col = UiKit.ORANGE
		"good", "reward": col = UiKit.GREEN
		"chat": col = Color(1.0, 0.95, 0.75)
	var l := UiKit.label(text, 26 if kind == "reward" else 22, col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # long news wrap inside the message column instead of running off-screen
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	msg_box.add_child(l)
	# rewards stay up longer and are pushed out last (scooping the loot right after a kill used to bury the bounty line)
	_msgs.append([l, 9.0 if kind == "reward" else (8.0 if kind == "chat" else 5.0), kind])
	while _msgs.size() > 4:
		var drop := 0
		for i in _msgs.size():
			if _msgs[i][2] != "reward":
				drop = i
				break
		(_msgs[drop][0] as Node).queue_free()
		_msgs.remove_at(drop)


func show_tutorial_step() -> void:
	if not Game.pad_mode_changed.is_connected(_on_pad_mode):
		Game.pad_mode_changed.connect(_on_pad_mode)
	var t := Game.tutorial_text()
	tut_panel.visible = t != ""
	if t != "":
		tut_text.text = t


## The tutorial hint names keys or gamepad buttons, whichever the player touched last.
func _on_pad_mode() -> void:
	if tut_panel.visible:
		show_tutorial_step()


func _process(dt: float) -> void:
	var rdt := dt / maxf(Engine.time_scale, 0.01)   # messages stay up as long in a fast-forwarded autoland (0.2.41)
	for i in range(_msgs.size() - 1, -1, -1):
		_msgs[i][1] -= rdt
		var l: Label = _msgs[i][0]
		if _msgs[i][1] < 1.0:
			l.modulate.a = maxf(0.0, _msgs[i][1])
		if _msgs[i][1] <= 0.0:
			l.queue_free()
			_msgs.remove_at(i)
	if world and world.player and is_instance_valid(world.player):
		var p := world.player
		_find_screens(p)   # right away, so a new cockpit never shows its bare screen material
		if p.hull < _last_hull - 0.5:
			_flash = 0.4
		_last_hull = p.hull
		var sec := str(world.sys.get("security_ru" if Game.lang() == "ru" else "security_id", ""))
		var status := ""
		if p.cruise > 0.05:
			status = "  ·  " + ("МАРШЕВЫЙ" if Game.lang() == "ru" else "CRUISE")
		if p.autopilot == "dock":
			status = "  ·  " + ("АВТОСТЫКОВКА" if Game.lang() == "ru" else "AUTO-DOCK")
		if bool(Game.state.get("wanted", false)):
			status += "  ·  " + ("РАЗЫСКИВАЕТСЯ" if Game.lang() == "ru" else "WANTED")
		var er := Contracts.errand()
		if not er.is_empty():
			status += "  ·  " + ("Марта: %s %s" if Game.lang() == "ru" else "Marta: %s %s") % [
				Contracts.station_name(int(er["sys"]), int(er["to_st"])), Contracts._clock(Contracts.errand_left())]
		var pb := int(Game.state.get("pending_bounty", 0))
		if pb > 0:
			status += "  ·  " + (("награды к получению: %s" if Game.lang() == "ru" else "bounties to collect: %s") % UiKit.money(pb))
		if Net.online:
			status += "  ·  " + (("пилотов рядом: %d" if Game.lang() == "ru" else "pilots here: %d") % world.remotes.size())
		top_label.text = "%s  ·  %s%s" % [Game.sys_name(world.sys_id), sec, status]
	_flash = maxf(0.0, _flash - dt)
	_fit_tut_panel()   # cheap; follows the touch setting and the window size
	_tick_tx(dt)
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
var _scr_vp: Dictionary = {}   # screen name -> SubViewport the screen's picture is drawn into
var _cv: CanvasItem            # canvas the drawing helpers paint on: the flat overlay or one screen's viewport
var _k := 1.0                  # line-width scale for the current canvas
const SCREEN_SS := 1.6         # screen viewports are drawn this much larger than they appear, then shown in 3D


## The cockpit screens show their gauges as a texture on the SCREEN_* meshes, so they tilt with the console
## (they used to be flat 2D drawn over the projected rectangle).
func _find_screens(p: PlayerShip) -> void:
	if _screens_owner == p and not _screens.is_empty():
		return
	_screens.clear()
	for sv in _scr_vp.values():
		if is_instance_valid(sv):
			(sv as Node).queue_free()
	_scr_vp.clear()
	_screens_owner = p
	if p.cockpit == null:
		return
	for mi in p.cockpit.find_children("SCREEN_*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		var sv := SubViewport.new()
		sv.disable_3d = true
		sv.transparent_bg = false
		sv.render_target_update_mode = SubViewport.UPDATE_ONCE
		sv.size = Vector2i(512, 220)
		var cv := Control.new()
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.size = Vector2(sv.size)
		cv.draw.connect(_draw_screen.bind(nm, cv))
		sv.add_child(cv)
		add_child(sv)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = sv.get_texture()
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		(mi as MeshInstance3D).material_override = m
		_screens[nm] = mi
		_scr_vp[nm] = sv


## Keeps each screen's viewport about SCREEN_SS times its size on the display, with the mesh's aspect.
func _fit_screens(cam: Camera3D) -> void:
	for nm in _screens:
		var mi: MeshInstance3D = _screens[nm]
		var sv: SubViewport = _scr_vp[nm]
		var ab := mi.get_aabb()
		var aspect := ab.size.x / maxf(maxf(ab.size.y, ab.size.z), 0.001)
		var w := clampf(_screen_rect(cam, mi).size.x * SCREEN_SS, 256.0, 1280.0)
		if absf(w - sv.size.x) > 40.0:
			sv.size = Vector2i(int(w), int(w / aspect))
			(sv.get_child(0) as Control).size = Vector2(sv.size)
		(sv.get_child(0) as Control).queue_redraw()
		sv.render_target_update_mode = SubViewport.UPDATE_ONCE   # only while the HUD is drawn (not docked)


## The camera behind the ship: shields/hull/energy + power, radar, speed/heat/missiles in three dark panels at the
## bottom centre (between the touch stick and the fire button on phones).
func _draw_flat_gauges(vp: Vector2, p: PlayerShip) -> void:
	var h := clampf(vp.y * 0.17, 90.0, 190.0)
	var ws: Array[float] = [h * 2.3, h * 1.7, h * 2.3]
	var gap := h * 0.08
	var x: float = (vp.x - (ws[0] + ws[1] + ws[2] + gap * 2.0)) * 0.5
	if Game.use_touch():
		x = maxf(x, vp.x * 0.272)   # right of the power buttons (they end at 26 %)
	var y := vp.y - h - maxf(10.0, UiKit.safe_insets(self).w)
	var names := ["SCREEN_left", "SCREEN_radar", "SCREEN_right"]
	for i in 3:
		var r := Rect2(x, y, ws[i], h)
		draw.draw_rect(r, Color(0.01, 0.045, 0.06, 0.72))
		draw.draw_rect(r, Color(UiKit.TEAL, 0.35), false, 1.5)
		match names[i]:
			"SCREEN_left": _draw_left(r.grow(-6.0), p)
			"SCREEN_radar": _draw_radar(r.grow(-4.0), p)
			"SCREEN_right": _draw_right(r.grow(-6.0), p)
		x += ws[i] + gap


func _draw_screen(nm: String, cv: Control) -> void:
	var r := Rect2(Vector2.ZERO, cv.size)
	cv.draw_rect(r, Color(0.01, 0.045, 0.06))
	if world == null or world.player == null or not is_instance_valid(world.player) or world.player.dead:
		return
	_cv = cv
	_k = SCREEN_SS
	# faint glass edge so the picture reads as a lit display
	cv.draw_rect(r.grow(-2.0 * _k), Color(UiKit.TEAL, 0.12), false, 2.0 * _k)
	var p := world.player
	match nm:
		"SCREEN_left": _draw_left(r.grow(-6.0 * _k), p)
		"SCREEN_radar": _draw_radar(r.grow(-4.0 * _k), p)
		"SCREEN_right": _draw_right(r.grow(-6.0 * _k), p)
	_cv = draw
	_k = 1.0


func _text(pos: Vector2, s: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	_cv.draw_string(_font, pos, s, align, w, size, col)


## The stations that get a name and an edge arrow on the glass (0.2.56). Up to three in the system: all of them.
## More: those with a job or Marta's errand here, and then the first station of every planet that has none of those.
func labelled_stations() -> Array:
	var all: Array = world.stations.filter(func(s): return is_instance_valid(s))
	if all.size() <= 3:
		return all
	var want := {}
	for c in Contracts.active():
		if str(c["type"]) == "delivery" and int(c["sys"]) == world.sys_id:
			want[int(c["station"])] = true
	var er := Contracts.errand()
	if not er.is_empty() and int(er["sys"]) == world.sys_id:
		want[int(er["to_st"])] = true
	var out := []
	var planets := {}
	for st in all:
		if want.has((st as Station).id):
			out.append(st)
			planets[int(st.data.get("planet", -1))] = true
	for st in all:
		var pl := int(st.data.get("planet", -1))
		if not out.has(st) and not planets.has(pl):
			out.append(st)
			planets[pl] = true
	return out


func _arrow_or_marker(cam: Camera3D, pos: Vector3, col: Color, label: String, shape: String, small := false) -> void:
	if not marks and shape == "diamond":
		return
	var vp := draw.size
	var behind := cam.is_position_behind(pos)
	var sp := cam.unproject_position(pos)
	var margin := 40.0
	var on := not behind and sp.x > margin and sp.x < vp.x - margin and sp.y > margin and sp.y < vp.y * 0.68
	if on:
		var s := 9.0 if small else 12.0
		if shape == "diamond":
			draw.draw_polyline(PackedVector2Array([sp + Vector2(0, -s), sp + Vector2(s, 0), sp + Vector2(0, s), sp + Vector2(-s, 0), sp + Vector2(0, -s)]), col, 2.0)
		else:
			draw.draw_arc(sp, s, 0, TAU, 20, col, 2.0)
		_text(sp + Vector2(s + 4.0, -8), label, 14 if small else 16, col)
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
		var k := 0.75 if small else 1.0
		var pts := PackedVector2Array([edge + Vector2.from_angle(a) * 16 * k, edge + Vector2.from_angle(a + 2.5) * 12 * k, edge + Vector2.from_angle(a - 2.5) * 12 * k])
		draw.draw_colored_polygon(pts, col)
		var lr := Rect2(edge + Vector2(-160, 28 * k - 14.0), Vector2(320, 17))   # wide enough for "Глубинный завод Кордит  55.6 км"
		var tries := 0
		while tries < 6 and _edge_labels.any(func(o: Rect2): return o.intersects(lr)):
			lr.position.y += 17.0
			tries += 1
		_edge_labels.append(lr)
		_text(lr.position + Vector2(0, 14.0), label, 13 if small else 15, col, HORIZONTAL_ALIGNMENT_CENTER, 320)


## Mining: what the asteroid under the reticle holds (and how close it is to cracking), and the floating ore chunks.
func _draw_ore(cam: Camera3D, c: Vector2, p: PlayerShip) -> void:
	var ru := Game.lang() == "ru"
	var ar: Dictionary = world.aim_rock
	if not ar.is_empty() and is_instance_valid(ar["field"]):
		var rk: Dictionary = (ar["field"] as AsteroidField).rock_at(int(ar["i"]))
		if not rk.is_empty() and not rk["dead"]:
			var ore: String = rk["ore"]
			var col: Color = AsteroidField.ui_tint(ore, UiKit.DIM)
			var txt := (("Руда: " if ru else "Ore: ") + Game.name_of(Game.goods_by_id[ore])) if ore != "" \
				else ("Пустая порода" if ru else "Barren rock")
			_text(c + Vector2(58, -6), txt, 16, col)
			_text(c + Vector2(58, 12), _fmt_dist(float(ar["dist"])), 14, col)
			var frac := -1.0
			if float(rk["size"]) <= AsteroidField.BREAK_SIZE:
				frac = 1.0 - float(rk["dmg"]) / float(rk["hp"])
			elif ore != "":
				frac = float(int(rk["veins"])) / float(clampi(int(float(rk["size"]) / 40.0), 3, 9))
				if int(rk["veins"]) <= 0:
					_text(c + Vector2(58, 38), "жила выработана" if ru else "vein exhausted", 14, UiKit.DIM)
					frac = -1.0
			if frac >= 0.0 and (frac < 0.999 or ore != ""):
				var br := Rect2(c + Vector2(58, 20), Vector2(90, 5))
				draw.draw_rect(br, Color(0, 0, 0, 0.45))
				draw.draw_rect(Rect2(br.position, Vector2(br.size.x * clampf(frac, 0, 1), br.size.y)), col)
	for lt in world.loot:
		if not is_instance_valid(lt) or not (lt as Loot).ore:
			continue
		var lp: Vector3 = (lt as Node3D).global_position
		var d := lp.distance_to(p.global_position)
		if d > 2500.0 or cam.is_position_behind(lp):
			continue
		var sp := cam.unproject_position(lp)
		var oc: Color = AsteroidField.ui_tint((lt as Loot).good, Color.WHITE)
		draw.draw_arc(sp, 9, 0, TAU, 16, oc, 2.0)
		_text(sp + Vector2(12, -6), "%d %s" % [(lt as Loot).tonnes, "т" if ru else "t"], 13, oc)


const DERELICT_COL := Color(1.0, 0.86, 0.3)


func _ship_name(t: Ship) -> String:
	if t.has_meta("callsign"):   # 0.2.53: Claude at Aurora, MaxSoft couriers
		return str(t.get_meta("callsign"))
	if t.has_meta("ace"):
		return ("Ас " if Game.lang() == "ru" else "Ace ") + str(t.get_meta("ace"))
	return Game.name_of(Game.SHIPS.get(t.ship_id, {}))


func _fmt_dist(m: float) -> String:
	if m < 1000.0:
		return "%d м" % int(m) if Game.lang() == "ru" else "%d m" % int(m)
	return ("%.1f км" if Game.lang() == "ru" else "%.1f km") % (m / 1000.0)


func _faction_color(s: Node3D) -> Color:
	if s is RemoteShip:
		return UiKit.RED if (s as RemoteShip).hostile_to_player() else Color(0.75, 1.0, 1.0)
	if s is AiShip:
		var a := s as AiShip
		if a.has_meta("callsign"):
			return Easter.COL
		if a.hostile_to_player():
			return UiKit.RED
		match a.faction:
			"police": return Color(0.4, 0.6, 1.0)
			"drone": return UiKit.ORANGE
		return Color(1.0, 0.85, 0.3)
	return UiKit.GREEN


# ------------------------------------------------------------------ draw
var _edge_labels: Array[Rect2] = []   # labels of this frame's off-screen arrows, so two arrows side by side don't overprint


func _draw_hud() -> void:
	_edge_labels.clear()
	if world == null or world.player == null or not is_instance_valid(world.player) or world.docked_at != null:
		return
	var p := world.player
	if p.dead:
		return
	var cam := p.cam
	_cv = draw
	_k = 1.0
	_find_screens(p)
	var vp := draw.size
	# damage flash
	if _flash > 0.0:
		draw.draw_rect(Rect2(Vector2.ZERO, vp), Color(1, 0.1, 0.05, _flash * 0.35))
	# ion storm: purple haze and static
	var storm := world.odd.storm if world.odd else 0.0
	if storm > 0.0:
		draw.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.45, 0.15, 0.75, 0.14 * storm))
		for i in int(40 * storm):
			var y := randf() * vp.y
			draw.draw_line(Vector2(randf() * vp.x * 0.5, y), Vector2(vp.x * (0.5 + randf() * 0.5), y), Color(0.85, 0.7, 1.0, randf() * 0.3 * storm), randf_range(1.0, 3.0))
	# --- reticle
	var c := cam.unproject_position(cam.global_position + p.forward() * 1000.0)
	var rc := UiKit.TEAL
	draw.draw_arc(c, 22, 0, TAU, 32, Color(rc, 0.7), 1.5)
	# laser charge around the reticle: drains as the guns heat up, empty (and red) the moment they cut out
	var charge := clampf(1.0 - p.heat, 0.0, 1.0)
	if p.overheated or charge < 0.999:
		var blink := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.012)
		var ccol := Color(UiKit.RED, blink) if p.overheated else Color(1.0, 0.85, 0.2).lerp(UiKit.RED, clampf(1.0 - charge * 1.6, 0, 1))
		draw.draw_arc(c, 50, PI * 0.75, PI * 0.25, 24, Color(0, 0, 0, 0.35), 5.0)
		if charge > 0.01:
			draw.draw_arc(c, 50, PI * 0.75, PI * 0.75 - PI * 0.5 * charge, 24, ccol, 5.0)
		if p.overheated:
			_text(c + Vector2(-80, 78), "ПЕРЕГРЕВ" if Game.lang() == "ru" else "OVERHEAT", 16, ccol, HORIZONTAL_ALIGNMENT_CENTER, 160)
	for k in 4:
		var d := Vector2.from_angle(k * PI / 2.0)
		draw.draw_line(c + d * 28, c + d * 40, rc, 2.0)
	draw.draw_circle(c, 2.0, rc)
	_draw_ore(cam, c, p)
	_draw_glass(c, vp, p)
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
		var tname := (t as RemoteShip).pilot if t is RemoteShip else _ship_name(t)
		_text(tp + Vector2(size + 8, -size), tname, 16, col)
		_text(tp + Vector2(size + 8, -size + 18), _fmt_dist(p.global_position.distance_to(t.global_position)), 15, col)
		if p.locked:
			_text(tp + Vector2(-40, size + 20), "ЗАХВАТ" if Game.lang() == "ru" else "LOCKED", 16, UiKit.RED, HORIZONTAL_ALIGNMENT_CENTER, 80)
	elif p.target and is_instance_valid(p.target):
		_arrow_or_marker(cam, p.target.global_position, UiKit.ORANGE, _fmt_dist(p.global_position.distance_to(p.target.global_position)), "circle")
	if world.surface:
		_draw_landing(cam, c, vp, p)
	else:
		_draw_space_marks(cam, c, p)
	# --- cockpit screens (drawn into their own viewports, shown on the console meshes); outside there is no
	# cockpit, so the same three gauges are drawn flat along the bottom of the screen
	if p.third_person:
		_draw_flat_gauges(vp, p)
	else:
		_fit_screens(cam)
	# --- jump charge
	if _jump_frac >= 0.0:
		var r := Rect2(vp.x * 0.35, vp.y * 0.55, vp.x * 0.3, 14)
		UiKit.bar(draw, r, _jump_frac, UiKit.TEAL, 24)
		_text(Vector2(vp.x * 0.35, vp.y * 0.55 - 8), ("Прыжок: %s" if Game.lang() == "ru" else "Jump: %s") % Game.sys_name(world.jump_target), 18, UiKit.TEAL)


func _draw_radar(r: Rect2, p: PlayerShip) -> void:
	var c := r.get_center() + Vector2(0, r.size.y * 0.05)
	var rx := r.size.x * 0.46
	var ry := r.size.y * 0.36
	var col := Color(UiKit.TEAL, 0.55)
	for k in [1.0, 0.66, 0.33]:
		_ellipse(c, rx * k, ry * k, col, 1.2)
	_cv.draw_line(c - Vector2(rx, 0), c + Vector2(rx, 0), Color(col, 0.3), 1.0 * _k)
	_cv.draw_line(c - Vector2(0, ry), c + Vector2(0, ry), Color(col, 0.3), 1.0 * _k)
	_cv.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6) * _k, c + Vector2(5, 5) * _k, c + Vector2(-5, 5) * _k]), UiKit.TEAL)
	for k in 8:
		var ang := TAU * k / 8.0
		_cv.draw_line(c, c + Vector2(cos(ang) * rx, sin(ang) * ry), Color(col, 0.18), 1.0 * _k)
	var sw := fmod(Time.get_ticks_msec() / 1000.0 * 1.6, TAU)
	_cv.draw_line(c, c + Vector2(cos(sw) * rx, sin(sw) * ry), Color(UiKit.TEAL, 0.55), 2.0 * _k)
	var any_enemy := world.enemies_near(4000.0) > 0
	radar_range = 4000.0 if any_enemy else 12000.0
	var inv := p.global_basis.inverse()
	var items: Array = []
	if world.surface:
		radar_range = 12000.0
		items.append([world.surface.threshold(), UiKit.GREEN, false, 5.0])
		items.append([Vector3(0, 0, PlanetSurface.DOOR_Z), UiKit.GREEN, false, 4.0])
	for s in ([] if world.surface else world.ships):
		if is_instance_valid(s):
			items.append([(s as Node3D).global_position, _faction_color(s), s == p.target, 3.5])
	for rs in ([] if world.surface else world.remotes.values()):
		if is_instance_valid(rs):
			items.append([(rs as Node3D).global_position, UiKit.RED if (rs as RemoteShip).hostile_to_player() else Color(0.75, 1.0, 1.0), rs == p.target, 4.0])
	for st in ([] if world.surface else world.stations):
		items.append([st.global_position, UiKit.GREEN, false, 5.0])
	for lt in ([] if world.surface else world.loot):
		if is_instance_valid(lt):
			items.append([(lt as Node3D).global_position, Color.WHITE, false, 2.5])
	for d in ([] if world.surface else world.derelicts):
		if not d["active"]:
			items.append([world.to_global_from_true(d["pos"]), DERELICT_COL, false, 4.5])
	if world.pbase and world.pbase.core() and not world.surface:
		items.append([world.to_global_from_true(world.pbase.marker_pos()), UiKit.RED, false, 6.0])
	if world.odd and not world.surface:
		for s in world.odd.sites:
			if not s["done"]:
				items.append([world.to_global_from_true(s["pos"]), Oddities.COL, false, 5.0])
		for i in int(14 * world.odd.storm):   # the storm blinds the scanner with ghost blips
			var a := randf() * TAU
			var rr := sqrt(randf())
			_cv.draw_rect(Rect2(c + Vector2(cos(a) * rx * rr, sin(a) * ry * rr) - Vector2(2, 2) * _k, Vector2(4, 4) * _k), Color(0.85, 0.6, 1.0, randf()))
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
		_cv.draw_line(base, blip, Color(bc, 0.6), 1.0 * _k)
		var bs: float = it[3] * _k
		_cv.draw_rect(Rect2(blip - Vector2(bs, bs), Vector2(bs * 2, bs * 2)), bc)
		if it[2]:
			_cv.draw_rect(Rect2(blip - Vector2(bs + 3, bs + 3), Vector2(bs * 2 + 6, bs * 2 + 6)), UiKit.ORANGE, false, 1.5 * _k)
	_text(r.position + Vector2(r.size.x * 0.05, r.size.y * 0.14), _fmt_dist(radar_range), int(maxf(r.size.y * 0.1, 10)), UiKit.DIM)


func _ellipse(c: Vector2, rx: float, ry: float, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 41:
		var a := TAU * i / 40.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	_cv.draw_polyline(pts, col, w * _k)


const SHIP_ICON := [Vector2(0, -1), Vector2(0.22, -0.35), Vector2(0.3, 0.1), Vector2(0.75, 0.45), Vector2(0.8, 0.75),
	Vector2(0.35, 0.7), Vector2(0.28, 1.0), Vector2(-0.28, 1.0), Vector2(-0.35, 0.7), Vector2(-0.8, 0.75),
	Vector2(-0.75, 0.45), Vector2(-0.3, 0.1), Vector2(-0.22, -0.35), Vector2(0, -1)]


func _icon(kind: String, c: Vector2, s: float, col: Color) -> void:
	match kind:
		"shield":
			_cv.draw_polyline(PackedVector2Array([c + Vector2(-s, -s * 0.8), c + Vector2(0, -s), c + Vector2(s, -s * 0.8),
				c + Vector2(s * 0.8, s * 0.3), c + Vector2(0, s), c + Vector2(-s * 0.8, s * 0.3), c + Vector2(-s, -s * 0.8)]), col, 2.0)
		"hull":
			_cv.draw_rect(Rect2(c - Vector2(s, s * 0.7), Vector2(s * 2, s * 1.4)), col, false, 2.0 * _k)
			_cv.draw_line(c - Vector2(s, 0), c + Vector2(s, 0), col, 1.5 * _k)
		"energy":
			for k in 2:
				var o := Vector2(-s * 0.6 + k * s * 0.8, 0)
				_cv.draw_polyline(PackedVector2Array([c + o + Vector2(-s * 0.4, -s * 0.7), c + o + Vector2(s * 0.3, 0), c + o + Vector2(-s * 0.4, s * 0.7)]), col, 2.5 * _k)
		"heat":
			_cv.draw_line(c + Vector2(0, -s), c + Vector2(0, s * 0.4), col, 3.0 * _k)
			_cv.draw_circle(c + Vector2(0, s * 0.6), s * 0.38, col)
		"laser":   # gun barrel firing a bolt to the upper right
			_cv.draw_line(c + Vector2(-s, s * 0.7), c + Vector2(-s * 0.2, -s * 0.1), col, 3.5 * _k)
			_cv.draw_line(c + Vector2(s * 0.1, -s * 0.4), c + Vector2(s, -s * 1.1), col, 2.0 * _k)
			_cv.draw_circle(c + Vector2(-s * 0.05, -s * 0.25), s * 0.22, col)
		"engine":   # exhaust flame pointing down
			_cv.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.6, -s * 0.6), c + Vector2(s * 0.6, -s * 0.6),
				c + Vector2(s * 0.3, s * 0.1), c + Vector2(0, s), c + Vector2(-s * 0.3, s * 0.1)]), col)
		"missile":
			_cv.draw_line(c + Vector2(-s, s * 0.6), c + Vector2(s, -s * 0.6), col, 3.0 * _k)
			_cv.draw_colored_polygon(PackedVector2Array([c + Vector2(s, -s * 0.6), c + Vector2(s * 0.45, -s * 0.55), c + Vector2(s * 0.75, -s * 0.15)]), col)


## Segmented bar; green → yellow → red along it (reversed: red at the empty end), all red while `alarm`.
func _grad_bar(r: Rect2, frac: float, segments: int, reverse := false, alarm := false) -> void:
	_cv.draw_rect(r, Color(0, 0, 0, 0.45))
	var gap := 2.0
	var w := (r.size.x - gap * (segments - 1)) / segments
	var f := clampf(frac, 0, 1)
	var n := int(floor(f * segments + 0.001)) if reverse else int(ceil(f * segments))
	for i in segments:
		var t := float(i) / maxf(segments - 1, 1)
		if reverse:
			t = 1.0 - t
		var c := Color(0.3, 1.0, 0.4).lerp(Color(1.0, 0.85, 0.2), clampf(t * 2.0, 0, 1)).lerp(Color(1.0, 0.25, 0.15), clampf(t * 2.0 - 1.0, 0, 1))
		if alarm:
			c = Color(1.0, 0.25, 0.15)
		_cv.draw_rect(Rect2(r.position.x + i * (w + gap), r.position.y, w, r.size.y), c if i < n else Color(c, 0.12))


func _draw_left(r: Rect2, p: PlayerShip) -> void:
	# ship hologram (hull state tints it)
	var ic := Vector2(r.position.x + r.size.x * 0.17, r.get_center().y)
	var isz := r.size.y * 0.3
	var hf := p.hull / maxf(p.max_hull, 1)
	var hc := UiKit.TEAL.lerp(UiKit.RED, clampf(1.0 - hf * 1.4, 0, 1))
	var pts := PackedVector2Array()
	for v in SHIP_ICON:
		pts.append(ic + v * isz)
	_cv.draw_colored_polygon(pts, Color(hc, 0.14))
	_cv.draw_polyline(pts, hc, 2.0 * _k)
	_cv.draw_line(ic + Vector2(0, -isz * 0.6), ic + Vector2(0, isz * 0.8), Color(hc, 0.5), 1.0 * _k)
	if p.shield > 0.0:
		_cv.draw_arc(ic, isz * 1.05, -PI * 0.8, -PI * 0.2, 20, Color(UiKit.TEAL, 0.25 + 0.6 * p.shield / maxf(p.max_shield, 1)), 2.0 * _k)
	# bars with icons
	var x0 := r.position.x + r.size.x * 0.36
	var bw := r.size.x * 0.46
	var bh := maxf(9.0, r.size.y * 0.13)
	var rows := [["shield", p.shield / maxf(p.max_shield, 1), UiKit.TEAL], ["hull", hf, UiKit.GREEN if hf > 0.35 else UiKit.RED],
		["energy", p.energy / maxf(p.max_energy, 1), Color(1, 0.82, 0.25)]]
	for i in rows.size():
		var yy := r.position.y + r.size.y * (0.2 + i * 0.27)
		_icon(rows[i][0], Vector2(x0 - r.size.x * 0.05, yy + bh * 0.5), bh * 0.55, rows[i][2])
		UiKit.bar(_cv, Rect2(x0 + r.size.x * 0.02, yy, bw, bh), rows[i][1], rows[i][2], 14)
	# power distribution at the right edge: shields / engines / lasers, one column of pips each, an icon under it
	var icons := ["shield", "engine", "laser"]
	for k in 3:
		var cx := r.position.x + r.size.x * (0.86 + k * 0.045)
		var cw := r.size.x * 0.028
		_icon(icons[k], Vector2(cx + cw * 0.5, r.position.y + r.size.y * 0.2), minf(r.size.y * 0.07, r.size.x * 0.018), UiKit.ORANGE)
		for j in 4:
			var on := j < int(p.pips[k])
			_cv.draw_rect(Rect2(cx, r.position.y + r.size.y * (0.71 - j * 0.12), cw, r.size.y * 0.09), UiKit.ORANGE if on else Color(UiKit.ORANGE, 0.15))


func _draw_right(r: Rect2, p: PlayerShip) -> void:
	var fs := int(maxf(r.size.y * 0.13, 11))
	# speed arc gauge
	var gc := Vector2(r.position.x + r.size.x * 0.22, r.position.y + r.size.y * 0.46)
	var gr := r.size.y * 0.3
	var spd := p.speed()
	var top := maxf(p.max_speed, 1.0)
	var frac := clampf(spd / top, 0, 1) if spd < top * 1.5 else 1.0
	_cv.draw_arc(gc, gr, PI * 0.8, PI * 2.2, 36, Color(UiKit.TEAL, 0.2), r.size.y * 0.06)
	_cv.draw_arc(gc, gr, PI * 0.8, PI * 0.8 + PI * 1.4 * frac, 36, UiKit.TEAL if p.cruise < 0.1 else Color(0.6, 0.85, 1.0), r.size.y * 0.06)
	var big := str(int(spd)) if spd < 1000.0 else ("%.1f" % (spd / 1000.0))
	var unit := ("м/с" if spd < 1000.0 else "км/с") if Game.lang() == "ru" else ("m/s" if spd < 1000.0 else "km/s")
	_text(gc + Vector2(-gr, fs * 0.45), big, int(fs * 1.7), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, gr * 2.0)
	_text(gc + Vector2(-gr, fs * 1.5), unit, fs - 2, UiKit.DIM, HORIZONTAL_ALIGNMENT_CENTER, gr * 2.0)
	# missiles
	var my := r.position.y + r.size.y * 0.9
	_icon("missile", Vector2(r.position.x + r.size.x * 0.08, my - fs * 0.4), fs * 0.55, UiKit.TEAL)
	_text(Vector2(r.position.x + r.size.x * 0.13, my), "%02d" % p.missiles, int(fs * 1.25), Color.WHITE)
	_text(Vector2(r.position.x + r.size.x * 0.27, my), "%d/%d %s" % [Game.cargo_used(), int(Game.stat("cargo")), "т" if Game.lang() == "ru" else "t"], fs - 3, UiKit.DIM)
	# laser charge: full = cold guns, empty = overheated (they cut out exactly at zero and come back at the tick mark)
	var hx := r.position.x + r.size.x * 0.5
	var hy := r.position.y + r.size.y * 0.66
	var lcol := UiKit.RED if p.overheated else UiKit.ORANGE
	_icon("laser", Vector2(hx, hy + r.size.y * 0.06), r.size.y * 0.09, lcol)
	var lr := Rect2(hx + r.size.x * 0.04, hy, r.size.x * 0.36, maxf(9.0, r.size.y * 0.13))
	_grad_bar(lr, 1.0 - p.heat, 12, true, p.overheated)
	var ready_x := lr.position.x + lr.size.x * 0.55
	_cv.draw_line(Vector2(ready_x, lr.position.y - 3), Vector2(ready_x, lr.end.y + 3), Color(1, 1, 1, 0.6), 1.5 * _k)
	if p.overheated:
		var blink := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.012)
		_text(Vector2(lr.position.x, hy - 4), "ПЕРЕГРЕВ" if Game.lang() == "ru" else "OVERHEAT", fs - 3, Color(UiKit.RED, blink))
	else:
		_text(Vector2(lr.position.x, hy - 4), "ЛАЗЕР" if Game.lang() == "ru" else "LASER", fs - 4, UiKit.DIM)
	# throttle
	var tr := Rect2(r.position.x + r.size.x * 0.93, r.position.y + r.size.y * 0.12, r.size.x * 0.035, r.size.y * 0.76)
	_cv.draw_rect(tr, Color(0, 0, 0, 0.5))
	var tf := clampf(p.throttle_target, 0, 1)
	_cv.draw_rect(Rect2(tr.position.x, tr.end.y - tr.size.y * tf, tr.size.x, tr.size.y * tf), UiKit.TEAL)
	# target box
	if p.target and is_instance_valid(p.target):
		var t := p.target as Ship
		var tx := hx
		var ty := r.position.y + r.size.y * 0.2
		var tname := (t as RemoteShip).pilot if t is RemoteShip else _ship_name(t)
		var fit := name_fit(r, tname, fs - 2)
		_text(Vector2(fit.x, ty), tname, int(fit.y), _faction_color(t))
		if t is RemoteShip:
			return
		UiKit.bar(_cv, Rect2(tx, ty + 6 * _k, r.size.x * 0.36, 6 * _k), t.shield / maxf(t.max_shield, 1), UiKit.TEAL, 10)
		UiKit.bar(_cv, Rect2(tx, ty + 16 * _k, r.size.x * 0.36, 6 * _k), t.hull / maxf(t.max_hull, 1), UiKit.GREEN, 10)


## 0.2.61: where the target's name starts on the right screen and its font size. A short name stands over the bars; a
## long one (a pilot's can have 20 characters) first moves left, up to the speed arc, then gets smaller: it always ends
## before the throttle bar.
func name_fit(r: Rect2, s: String, size: int) -> Vector2:
	var end := r.position.x + r.size.x * 0.915
	var left := r.position.x + r.size.x * 0.345
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	while w > end - left and size > 6:
		size -= 1
		w = _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return Vector2(clampf(end - w, left, r.position.x + r.size.x * 0.5), size)


## Holographic glass frame like the concept: bracket arcs around the view, heading ruler on top, pitch ticks.
func _draw_glass(c: Vector2, vp: Vector2, p: PlayerShip) -> void:
	var col := Color(UiKit.TEAL, 0.55)
	var rx := vp.y * 0.36
	var ry := vp.y * 0.26
	for side in [-1.0, 1.0]:
		var pts := PackedVector2Array()
		for i in 21:
			var a := lerpf(-0.55, 0.55, i / 20.0)
			pts.append(c + Vector2(side * cos(a) * rx, sin(a) * ry))
		draw.draw_polyline(pts, col, 2.0)
		for k in 7:
			var a2 := lerpf(-0.45, 0.45, k / 6.0)
			var q := c + Vector2(side * cos(a2) * rx, sin(a2) * ry)
			draw.draw_line(q, q + Vector2(-side * (10.0 if k == 3 else 5.0), 0), col, 1.5)
	# heading ruler
	var fwd := p.forward()
	var heading := atan2(fwd.x, -fwd.z)
	var y := c.y - ry * 1.12
	var w := rx * 1.3
	draw.draw_line(Vector2(c.x - w, y), Vector2(c.x + w, y), Color(col, 0.4), 1.0)
	var step := deg_to_rad(10.0)
	var px_per_rad := w / 0.9
	var start: float = floorf((heading - 0.9) / step) * step
	var a: float = start
	while a <= heading + 0.9:
		var x: float = c.x + (a - heading) * px_per_rad
		var major := int(round(rad_to_deg(a))) % 30 == 0
		draw.draw_line(Vector2(x, y), Vector2(x, y - (10.0 if major else 5.0)), col, 1.5)
		a += step
	draw.draw_colored_polygon(PackedVector2Array([Vector2(c.x, y + 2), Vector2(c.x - 5, y + 9), Vector2(c.x + 5, y + 9)]), UiKit.TEAL)
	_text(Vector2(c.x - 40, y - 14), "%03d" % int(fposmod(rad_to_deg(heading), 360.0)), 14, col, HORIZONTAL_ALIGNMENT_CENTER, 80)

## Everything that points into space (other ships, the nav target, signals, the pirate base): not on a planet.
const PORT_COL := Color(0.45, 1.0, 0.75)


func _draw_space_marks(cam: Camera3D, c: Vector2, p: PlayerShip) -> void:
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
	var nav_node: Node3D = null
	var step := str(Game.state.get("tutorial", ""))
	if not bool(Game.state.get("tutorial_done", false)) and step in ["beacon", "target"] and world.markers.has("tutorial_beacon") and world.sys_id == 0:
		nav_pos = world.to_global_from_true(world.markers["tutorial_beacon" if step == "beacon" else "tutorial_target"])
		nav_name = "Маяк" if Game.lang() == "ru" else "Beacon"
	elif world.nav_target and is_instance_valid(world.nav_target):
		nav_pos = world.nav_target.global_position
		nav_node = world.nav_target
		nav_name = Game.name_of((world.nav_target as Station).data) if world.nav_target is Station else str(world.nav_target.get_meta("callsign", ""))
	elif not world.stations.is_empty():
		nav_pos = world.stations[0].global_position
		nav_node = world.stations[0]
		nav_name = Game.name_of(world.stations[0].data)
	if nav_pos != Vector3.INF:
		_arrow_or_marker(cam, nav_pos, UiKit.GREEN, "%s  %s" % [nav_name, _fmt_dist(p.global_position.distance_to(nav_pos))], "diamond")
	# --- every other station and spaceport (0.2.42): a smaller green marker, at any range and behind a planet too,
	# so a second station (an errand or a job there) can be found without hunting round the planet.
	# 0.2.56: in a system with more than three, only one per planet and the job stations get a name and an edge
	# arrow; the rest (a second dock or works round the same planet) are a bare small diamond when on screen.
	var named := labelled_stations()
	for st in world.stations:
		if st != nav_node and is_instance_valid(st):
			var col := PORT_COL if st is Spaceport else Color(UiKit.GREEN, 0.8)
			if named.has(st):
				_arrow_or_marker(cam, st.global_position, col,
					"%s  %s" % [Game.name_of(st.data), _fmt_dist(p.global_position.distance_to(st.global_position))], "diamond", true)
			elif not cam.is_position_behind(st.global_position):
				var q := cam.unproject_position(st.global_position)
				if Rect2(Vector2(40, 40), draw.size - Vector2(80, 80)).has_point(q):
					var s := 7.0
					draw.draw_polyline(PackedVector2Array([q + Vector2(0, -s), q + Vector2(s, 0), q + Vector2(0, s), q + Vector2(-s, 0),
						q + Vector2(0, -s)]), Color(col, 0.55), 1.5)
	# --- distress signals (derelicts in the deep)
	for d in world.derelicts:
		if not d["active"]:
			var dp: Vector3 = world.to_global_from_true(d["pos"])
			_arrow_or_marker(cam, dp, DERELICT_COL, "%s  %s" % ["SOS", _fmt_dist(p.global_position.distance_to(dp))], "circle")
	# --- the pirate base (0.2.34) and a police scan of the hold
	if world.pbase and world.pbase.core():
		var bp: Vector3 = world.to_global_from_true(world.pbase.marker_pos())
		_arrow_or_marker(cam, bp, UiKit.RED, "%s  %s" % [world.pbase.label(), _fmt_dist(p.global_position.distance_to(bp))], "circle")
	if world.scan_ship and is_instance_valid(world.scan_ship):
		var sd := world.scan_ship.global_position.distance_to(p.global_position)
		var scol := Color(0.45, 0.65, 1.0) if sd < world.SCAN_NEAR else UiKit.RED
		var sr := Rect2(c.x - 150, c.y + 126, 300, 12)
		UiKit.bar(draw, sr, world.scan_frac, scol, 20)
		_text(Vector2(c.x - 150, c.y + 118), ("Досмотр полиции: %d%%  ·  %s" if Game.lang() == "ru" else "Police scan: %d%%  ·  %s") % [int(world.scan_frac * 100.0), _fmt_dist(sd)], 16, scol)
	# --- strange signals (Oddities): purple, nameless until you come close
	if world.odd:
		for s in world.odd.sites:
			if not s["done"]:
				var op: Vector3 = world.to_global_from_true(s["pos"])
				_arrow_or_marker(cam, op, Oddities.COL, "%s  %s" % [world.odd.label(s), _fmt_dist(p.global_position.distance_to(op))], "diamond")
		var sc := world.odd.scanning()
		if not sc.is_empty():
			var br := Rect2(c.x - 150, c.y + 92, 300, 12)
			UiKit.bar(draw, br, float(sc["frac"]), Oddities.COL, 20)
			_text(Vector2(c.x - 150, c.y + 84), ("Сканирование: %s  %d%%" if Game.lang() == "ru" else "Scanning: %s  %d%%") % [sc["name"], int(float(sc["frac"]) * 100.0)], 16, Oddities.COL)


## 0.2.36 on a planet: the runway / hangar marker and a small ILS: the cross shows where the glide path is
## (needles centred = on it), with height, distance, speed against the landing speed and the sink rate.
func _draw_landing(cam: Camera3D, c: Vector2, vp: Vector2, p: PlayerShip) -> void:
	var sf := world.surface
	var ru := Game.lang() == "ru"
	var info := sf.approach_info(p)
	var ap := p.autopilot
	if ap == "taxi":
		var door := Vector3(0, sf.hover + 4.0, PlanetSurface.DOOR_Z)
		_arrow_or_marker(cam, door, UiKit.GREEN, ("Ангар  %s" if ru else "Hangar  %s") % _fmt_dist(p.global_position.distance_to(door)), "diamond")
	elif ap != "takeoff":
		var th := sf.threshold()
		_arrow_or_marker(cam, th, UiKit.GREEN, ("ВПП  %s" if ru else "Runway  %s") % _fmt_dist(p.global_position.distance_to(th)), "diamond")
	var col := UiKit.TEAL
	# phones: the touch buttons fill the right side, so the ILS goes left of the crosshair (readouts further left)
	var left := Game.use_touch()
	var box := Rect2(c.x - 270 if left else c.x + 150, c.y - 30, 120, 120)
	if ap != "taxi" and ap != "takeoff" and float(info["s"]) > -100.0:
		draw.draw_rect(box, Color(0, 0.05, 0.08, 0.35))
		draw.draw_rect(box, Color(col, 0.6), false, 1.5)
		var bc := box.get_center()
		for k in [-2, -1, 1, 2]:
			draw.draw_circle(bc + Vector2(k * 24, 0), 2.5, Color(col, 0.6))
			draw.draw_circle(bc + Vector2(0, k * 24), 2.5, Color(col, 0.6))
		# lateral: runway centreline relative to the ship, vertical: glide path relative to the ship
		var scale_l := 24.0 / maxf(25.0, float(info["s"]) * 0.02)
		var scale_v := 24.0 / maxf(8.0, float(info["s"]) * 0.006)
		var lx := clampf(-float(info["lat"]) * scale_l, -55.0, 55.0)
		var vy := clampf(float(info["vert"]) * scale_v, -55.0, 55.0)
		var ok := absf(lx) < 26.0 and absf(vy) < 26.0
		var nc := UiKit.GREEN if ok else UiKit.ORANGE
		draw.draw_line(Vector2(bc.x + lx, box.position.y + 6), Vector2(bc.x + lx, box.end.y - 6), nc, 3.0)
		draw.draw_line(Vector2(box.position.x + 6, bc.y + vy), Vector2(box.end.x - 6, bc.y + vy), nc, 3.0)
		draw.draw_line(bc - Vector2(10, 0), bc + Vector2(10, 0), Color.WHITE, 2.0)
		draw.draw_line(bc - Vector2(0, 10), bc + Vector2(0, 10), Color.WHITE, 2.0)
		_text(box.position + Vector2(0, -8), "ILS", 15, col)
	var tx := box.position.x - 172 if left else box.end.x + 12
	var ty := box.position.y + 14
	var spd := float(info["speed"])
	var vt := float(info["v_target"])
	var scol := UiKit.GREEN if absf(spd - vt) < 20.0 else UiKit.ORANGE
	var vs := float(info["vs"])
	var alt := float(info["alt"])
	_text(Vector2(tx, ty), ("ВЫС  %d м" if ru else "ALT  %d m") % int(maxf(alt, 0.0)), 16, col)
	if ap != "taxi" and ap != "takeoff":
		_text(Vector2(tx, ty + 20), ("ДО ВПП  %s" if ru else "TO RWY  %s") % _fmt_dist(maxf(float(info["s"]), 0.0)), 16, col)
		_text(Vector2(tx, ty + 40), ("СКОР  %d / %d" if ru else "SPD  %d / %d") % [int(spd), int(vt)], 16, scol)
	else:
		_text(Vector2(tx, ty + 20), ("СКОР  %d м/с" if ru else "SPD  %d m/s") % int(spd), 16, col)
	var sink_bad := vs < -14.0 and alt < 80.0 and ap != "takeoff"
	_text(Vector2(tx, ty + 60), ("ВЕРТ  %+.0f м/с" if ru else "V/S  %+.0f m/s") % vs, 16, UiKit.RED if sink_bad else col)
	var mode := ""
	match ap:
		"land": mode = "АВТОПОСАДКА" if ru else "AUTOLAND"
		"taxi": mode = "РУЛЕНИЕ" if ru else "TAXI"
		"takeoff": mode = "ВЗЛЁТ" if ru else "TAKEOFF"
		_: mode = ("РУЧНОЕ  ·  %s — автопосадка" if ru else "MANUAL  ·  %s - autoland") % world.dock_key()
	_text(Vector2(c.x - 200, c.y + 110), mode, 18, UiKit.GREEN if ap != "" else col, HORIZONTAL_ALIGNMENT_CENTER, 400)
	if sink_bad:
		var blink := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.015)
		_text(Vector2(c.x - 200, c.y + 134), "ВЫРАВНИВАЙ!" if ru else "PULL UP!", 20, Color(UiKit.RED, blink), HORIZONTAL_ALIGNMENT_CENTER, 400)
