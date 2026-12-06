class_name GalaxyMap
extends Control
## Galaxy map: 50 systems, jump lanes, jump-range circle, economy colours, security, visited marks, job targets.
## Opens zoomed on the current system; drag to pan, wheel / pinch / the +- buttons to zoom.
## Click a system: info panel with last known prices; "Set jump" stores the target, "JUMP" charges the drive in flight.
## Gamepad / TV remote: the D-pad (left stick, arrows) hops to the nearest system that way, A (OK) sets the jump and in
## flight a second A jumps, Y jumps at once, LB / RB zoom, X - whole galaxy, the right stick pans, B / Back closes.

signal closed

const ECON_COL := {"mining": Color(0.91, 0.55, 0.2), "industrial": Color(0.35, 0.67, 1.0), "agricultural": Color(0.43, 0.86, 0.43),
	"hightech": Color(0.78, 0.47, 1.0)}
const STAR_COL := {"yellow": Color(1, 0.9, 0.67), "red": Color(1, 0.55, 0.39), "blue": Color(0.67, 0.78, 1), "white": Color(0.94, 0.96, 1)}
const SEC_COL := [Color(0.24, 0.78, 1.0), Color(1.0, 0.75, 0.24), Color(1.0, 0.27, 0.24)]

var selected := -1
var canvas: Control
var info: VBoxContainer
var in_flight := false
var _rect := Rect2()
var _scale := 1.0
var _min := Vector2.ZERO
var _font: Font
var _center := Vector2.ZERO   # map point (ly) in the middle of the canvas
var _zoom := 1.0              # 1 = the whole galaxy fits
var _press := Vector2.INF
var _dragged := false
var _touches: Dictionary = {}
var _touch0 := Vector2.INF     # where the first finger went down (a tap selects, a drag pans)
var _root: Control
var _pad_hint: Label
var info_scroll: ScrollContainer
var actions: VBoxContainer     # route / jump under the scrolling info, always on screen
var back_btn: Button


func _ready() -> void:
	Net.where_changed.connect(func():
		if visible:
			_fill_info()
			canvas.queue_redraw())
	theme = UiKit.theme()
	UiKit.full(self)
	_font = ThemeDB.fallback_font
	var bg := TextureRect.new()
	bg.texture = load("res://assets/textures/sky/sky_nebula.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.modulate = Color(0.45, 0.45, 0.55)
	UiKit.full(bg)
	add_child(bg)
	var root := UiKit.hbox(12)
	UiKit.full(root)
	add_child(root)
	_root = root
	_fit()
	get_viewport().size_changed.connect(_fit)
	canvas = Control.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.draw.connect(_draw_map)
	canvas.gui_input.connect(_on_input)
	canvas.clip_contents = true
	root.add_child(canvas)
	var zb := UiKit.hbox(6)
	zb.position = Vector2(8, 8)
	for z in [["+", 1.4], ["−", 1.0 / 1.4]]:
		var b := UiKit.button(z[0], func(): _zoom_by(z[1], canvas.size * 0.5), 24, 48)
		zb.add_child(b)
	zb.add_child(UiKit.button("Вся галактика" if Game.lang() == "ru" else "Whole galaxy", func():
		_zoom = 1.0
		_center = _mid()
		canvas.queue_redraw(), 18))
	canvas.add_child(zb)
	var side := UiKit.panel()
	side.custom_minimum_size = Vector2(UiKit.px(340), 0)
	root.add_child(side)
	var sv := UiKit.vbox(6)
	side.add_child(sv)
	# the system's text (prices, pilots, SOS, jobs) scrolls; the route / jump buttons and Back stay pinned at the
	# bottom, so a long text can no longer push Back off the screen
	info_scroll = ScrollContainer.new()
	info_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sv.add_child(info_scroll)
	info = UiKit.vbox(4)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_scroll.add_child(info)
	actions = UiKit.vbox(6)
	sv.add_child(actions)
	_pad_hint = UiKit.label("", 15, UiKit.DIM)
	_pad_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sv.add_child(_pad_hint)
	back_btn = UiKit.button(Game.t("back"), func(): closed.emit(), 22)
	sv.add_child(back_btn)


## Margins clear the rounded corners and the camera cut-out of phones (safe area), at least 5% (sides) and 4% (top, bottom) of the screen, like the station screen.
func _fit() -> void:
	var sz := get_viewport().get_visible_rect().size
	var ins := UiKit.safe_insets(self)
	_root.offset_left = maxf(sz.x * 0.05, ins.x)
	_root.offset_right = -maxf(sz.x * 0.05, ins.z)
	_root.offset_top = maxf(sz.y * 0.04, ins.y)
	_root.offset_bottom = -maxf(sz.y * 0.04, ins.w)


func open(flight: bool) -> void:
	in_flight = flight
	visible = true
	_fit()
	_touches.clear()
	var jt := int(Game.state.get("jump_target", -1))
	selected = jt if jt >= 0 else int(Game.state["system"])
	var sos := Net.recent_sos()
	if jt < 0 and not sos.is_empty() and int(sos["sys"]) != int(Game.state["system"]):
		selected = int(sos["sys"])     # a fresh SOS: the map opens on it, one press sets the course
	Net.request_where()
	_where_t = 8.0
	# start around the current system, about 50 ly across
	var b := _bounds()
	_zoom = maxf(1.0, b.size.x / 50.0)
	var cs := Game.system_brief(int(Game.state["system"]))
	_center = Vector2(float(cs["map_pos"][0]), float(cs["map_pos"][1]))
	_fill_info()
	canvas.queue_redraw()


func _input(e: InputEvent) -> void:
	if not visible:
		return
	var dir := Vector2.ZERO
	if e.is_action_pressed("ui_left", true):
		dir = Vector2.LEFT
	elif e.is_action_pressed("ui_right", true):
		dir = Vector2.RIGHT
	elif e.is_action_pressed("ui_up", true):
		dir = Vector2.UP
	elif e.is_action_pressed("ui_down", true):
		dir = Vector2.DOWN
	if dir != Vector2.ZERO:
		get_viewport().set_input_as_handled()
		_hop(dir)
		return
	if e.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_pad_accept(false)
		return
	if e is InputEventJoypadButton and (e as InputEventJoypadButton).pressed:
		var handled := true
		match (e as InputEventJoypadButton).button_index:
			JOY_BUTTON_Y:
				_pad_accept(true)
			JOY_BUTTON_X:
				_zoom = 1.0
				_center = _mid()
				canvas.queue_redraw()
			JOY_BUTTON_LEFT_SHOULDER:
				_zoom_by(1.0 / 1.4, _p(Game.system_brief(selected)) if selected >= 0 else canvas.size * 0.5)
			JOY_BUTTON_RIGHT_SHOULDER:
				_zoom_by(1.4, _p(Game.system_brief(selected)) if selected >= 0 else canvas.size * 0.5)
			_:
				handled = false
		if handled:
			get_viewport().set_input_as_handled()


var _where_t := 0.0


func _process(dt: float) -> void:
	if not visible:
		return
	_where_t -= dt
	if _where_t <= 0.0:
		_where_t = 8.0
		Net.request_where()
	if not Net.recent_sos().is_empty() or not Net.where.is_empty():
		canvas.queue_redraw()
	var v := Input.get_vector("stick_roll_left", "stick_roll_right", "stick_throttle_up", "stick_throttle_down", 0.2)
	if v != Vector2.ZERO:
		_pan(-v * canvas.size.y * 0.8 * dt)
	var hint := ""
	if Game.pad_mode:
		var ru := Game.lang() == "ru"
		hint = ("Крестовина — выбор системы, A (OK) — проложить прыжок" if ru else "D-pad - pick a system, A (OK) - set the jump")
		if in_flight:
			hint += (", ещё раз A или Y — прыжок" if ru else ", A again or Y - jump")
		hint += (". LB/RB — масштаб, X — вся галактика, B — назад." if ru else ". LB/RB zoom, X whole galaxy, B back.")
	if _pad_hint.text != hint:
		_pad_hint.text = hint


## Gamepad: select the nearest system roughly in direction `dir` (screen = map axes) from the selected one.
func _hop(dir: Vector2) -> void:
	var from := selected if selected >= 0 else int(Game.state["system"])
	var fs := Game.system_brief(from)
	var fp := Vector2(float(fs["map_pos"][0]), float(fs["map_pos"][1]))
	var best := -1
	var bs := INF
	for s in Game.galaxy["systems"]:
		var id := int(s["id"])
		if id == from:
			continue
		var to := Vector2(float(s["map_pos"][0]), float(s["map_pos"][1])) - fp
		var d := to.length()
		if d < 0.001:
			continue
		var c := to.normalized().dot(dir)
		if c < 0.45:
			continue
		var score := d * (1.0 + 2.5 * (1.0 - c))
		if score < bs:
			bs = score
			best = id
	if best < 0:
		return
	selected = best
	Sfx.play("ui_click")
	var p := _p(Game.system_brief(best))
	if not Rect2(Vector2(60, 60), canvas.size - Vector2(120, 120)).has_point(p):
		var bsd := Game.system_brief(best)
		_center = Vector2(float(bsd["map_pos"][0]), float(bsd["map_pos"][1]))
	_fill_info()
	canvas.queue_redraw()


## A / OK: set the jump to the selected system; in flight, A on the already set target (or Y) jumps.
func _pad_accept(jump_now: bool) -> void:
	var cur := int(Game.state["system"])
	if selected < 0 or selected == cur:
		return
	var can_jump := in_flight and Game.distance_ly(cur, selected) <= Game.stat("jump")
	if can_jump and (jump_now or int(Game.state.get("jump_target", -1)) == selected):
		Game.state["jump_target"] = selected
		closed.emit()
		World.inst.start_jump(selected)
		return
	Game.state["jump_target"] = selected
	Sfx.play("ui_click")
	canvas.queue_redraw()
	_fill_info()


func _bounds() -> Rect2:
	var r := Rect2()
	var first := true
	for s in Game.galaxy["systems"]:
		var p := Vector2(float(s["map_pos"][0]), float(s["map_pos"][1]))
		if first:
			r = Rect2(p, Vector2.ZERO)
			first = false
		else:
			r = r.expand(p)
	return r


func _mid() -> Vector2:
	return _bounds().get_center()


func _layout() -> void:
	var b := _bounds()
	var avail := canvas.size - Vector2(160, 90)
	_scale = minf(avail.x / maxf(b.size.x, 1), avail.y / maxf(b.size.y, 1)) * _zoom
	if _center == Vector2.ZERO:
		_center = b.get_center()


func _p(s: Dictionary) -> Vector2:
	return canvas.size * 0.5 + (Vector2(float(s["map_pos"][0]), float(s["map_pos"][1])) - _center) * _scale


func _zoom_by(f: float, at: Vector2) -> void:
	_layout()
	var before := _center + (at - canvas.size * 0.5) / _scale
	_zoom = clampf(_zoom * f, 1.0, 8.0)
	_layout()
	_center = before - (at - canvas.size * 0.5) / _scale
	canvas.queue_redraw()


func _pan(rel: Vector2) -> void:
	_center -= rel / maxf(_scale, 0.001)
	canvas.queue_redraw()


func _on_input(e: InputEvent) -> void:
	var pos := Vector2.INF
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(1.15, mb.position)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(1.0 / 1.15, mb.position)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press = mb.position
				_dragged = false
			else:
				if not _dragged and _press != Vector2.INF:
					pos = mb.position
				_press = Vector2.INF
	elif e is InputEventMouseMotion and _press != Vector2.INF and _touches.is_empty():
		var mm := e as InputEventMouseMotion
		if _dragged or mm.position.distance_to(_press) > 10.0:
			_dragged = true
			_pan(mm.relative)
	elif e is InputEventScreenTouch:
		var st := e as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 1:
				_touch0 = st.position
				_dragged = false
			else:
				_dragged = true   # a second finger: never a tap
		else:
			_touches.erase(st.index)
	elif e is InputEventScreenDrag:
		# phones: the emulated mouse can't pan here (a finger is down), so touch drags do it themselves
		var sd := e as InputEventScreenDrag
		if _touches.size() >= 2 and _touches.has(sd.index):
			# two fingers: pinch zooms around their midpoint, moving them together pans (the midpoint moves by half)
			var other := Vector2.ZERO
			for k in _touches:
				if k != sd.index:
					other = _touches[k]
					break
			var d0 := (_touches[sd.index] as Vector2).distance_to(other)
			var d1 := sd.position.distance_to(other)
			if d0 > 10.0:
				_zoom_by(d1 / d0, (sd.position + other) * 0.5)
			_pan(sd.relative * 0.5)
			_dragged = true
		elif _touches.size() == 1:
			# one finger: drag pans once it has moved a little (a short touch is still a tap that selects)
			if _dragged or sd.position.distance_to(_touch0) > 12.0:
				_dragged = true
				_pan(sd.relative)
		_touches[sd.index] = sd.position
	elif e is InputEventMagnifyGesture:
		_zoom_by((e as InputEventMagnifyGesture).factor, (e as InputEventMagnifyGesture).position)
	if pos == Vector2.INF:
		return
	var best := -1
	var bd := 40.0
	for s in Game.galaxy["systems"]:
		var d := _p(s).distance_to(pos)
		if d < bd:
			bd = d
			best = int(s["id"])
	if best >= 0:
		selected = best
		Sfx.play("ui_click")
		_fill_info()
		canvas.queue_redraw()


func _draw_map() -> void:
	_layout()
	var cur := int(Game.state["system"])
	var rng := Game.stat("jump")
	var by := {}
	for s in Game.galaxy["systems"]:
		by[int(s["id"])] = s
	var jobs := Contracts.targets()
	var news := {}
	for e in Game.news():
		news[int(e["sys"])] = (news.get(int(e["sys"]), []) as Array) + [str(e["kind"])]
	# jump range
	var cp := _p(by[cur])
	canvas.draw_arc(cp, rng * _scale, 0, TAU, 64, Color(UiKit.ORANGE, 0.8), 2.0)
	for l in Game.galaxy["lanes"]:
		var a: Dictionary = by[int(l[0])]
		var b: Dictionary = by[int(l[1])]
		var d := float(l[2])
		var col := Color(UiKit.TEAL, 0.55) if d <= rng else Color(UiKit.TEAL, 0.15)
		canvas.draw_line(_p(a), _p(b), col, 2.0 if d <= rng else 1.0)
	for s in Game.galaxy["systems"]:
		var id := int(s["id"])
		var p := _p(s)
		var sc: Color = SEC_COL[int(s["security"])]
		canvas.draw_circle(p, 16, Color(sc, 0.12))
		canvas.draw_circle(p, 7, STAR_COL.get(str(s["star"]), Color.WHITE))
		canvas.draw_rect(Rect2(p + Vector2(10, -16), Vector2(10, 10)), ECON_COL.get(str(s["economy"]), Color.WHITE))
		var name := Game.name_of(s)
		var visited: bool = Game.state["visited"].has(id)
		canvas.draw_string(UiKit.bold(), p + Vector2(24, -4), name, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.px(18), UiKit.TEXT if visited else UiKit.DIM)
		if id == cur:
			canvas.draw_arc(p, 14, 0, TAU, 24, UiKit.GREEN, 2.5)
		if id == selected:
			canvas.draw_arc(p, 20, 0, TAU, 24, UiKit.ORANGE, 3.0)
		if jobs.has(id):
			var jc := p + Vector2(-20, -20)
			canvas.draw_colored_polygon(PackedVector2Array([jc + Vector2(0, -8), jc + Vector2(8, 0), jc + Vector2(0, 8), jc + Vector2(-8, 0)]), Color(1.0, 0.86, 0.3))
		if bool(s.get("deep", false)):
			canvas.draw_arc(p, 11, 0, TAU, 20, Color(1.0, 0.3, 0.25, 0.5), 1.0)
		if news.has(id):
			# news: a green up-arrow (shortage), a teal down-arrow (glut), a red warning triangle (pirates)
			var nx := p + Vector2(24, 10)
			for kind in news[id]:
				var col: Color = {"shortage": UiKit.GREEN, "glut": UiKit.TEAL, "pirates": UiKit.RED}.get(kind, UiKit.TEXT)
				var tri := PackedVector2Array([nx + Vector2(0, -7), nx + Vector2(7, 6), nx + Vector2(-7, 6)]) if kind != "glut" else 					PackedVector2Array([nx + Vector2(0, 7), nx + Vector2(7, -6), nx + Vector2(-7, -6)])
				canvas.draw_colored_polygon(tri, col)
				if kind == "pirates":
					canvas.draw_string(UiKit.bold(), nx + Vector2(-2.5, 5), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.px(11), Color.BLACK)
				nx.x += 17
		if PirateBase.has_base(id):
			# a pirate base: a red crossed square (grey while it is being rebuilt)
			var bc := p + Vector2(-24, 2)
			var up := PirateBase.down_for(id) == 0
			var bcol := Color(1.0, 0.25, 0.2) if up else Color(0.5, 0.5, 0.55)
			canvas.draw_rect(Rect2(bc - Vector2(7, 7), Vector2(14, 14)), Color(bcol, 0.25))
			canvas.draw_rect(Rect2(bc - Vector2(7, 7), Vector2(14, 14)), bcol, false, 2.0)
			canvas.draw_line(bc - Vector2(5, 5), bc + Vector2(5, 5), bcol, 2.0)
			canvas.draw_line(bc + Vector2(-5, 5), bc + Vector2(5, -5), bcol, 2.0)
		if id == Oddities.echo_system():
			canvas.draw_arc(p, 24, 0, TAU, 32, Color(Oddities.COL, 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.005)), 2.0)
			canvas.draw_string(UiKit.bold(), p + Vector2(-34, -14), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.px(26), Oddities.COL)
		if id == int(Game.state.get("jump_target", -1)) and id != cur:
			canvas.draw_line(cp, p, UiKit.ORANGE, 3.0)
		var pilots: Array = Net.where.get(id, [])
		if not pilots.is_empty():
			# other pilots here: a little ship and how many
			var q := p + Vector2(-30, 14)
			canvas.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -8), q + Vector2(6, 6), q + Vector2(-6, 6)]), Color(0.75, 1.0, 1.0))
			canvas.draw_string(UiKit.bold(), q + Vector2(9, 6), str(pilots.size()), HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.px(16), Color(0.75, 1.0, 1.0))
		var sos := Net.recent_sos()
		if not sos.is_empty() and int(sos["sys"]) == id:
			var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
			canvas.draw_arc(p, 28 + 6 * k, 0, TAU, 32, Color(UiKit.RED, 0.5 + 0.5 * k), 3.0)
			canvas.draw_string(UiKit.bold(), p + Vector2(-26, 40), "SOS", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.px(18), UiKit.RED)
	# legend
	var y := canvas.size.y - 36
	var x := 20.0
	for k in ECON_COL:
		canvas.draw_rect(Rect2(x, y - 12, 12, 12), ECON_COL[k])
		var nm: String = {"mining": "добывающая", "industrial": "промышленная", "agricultural": "аграрная", "hightech": "высокотехн."}[k] if Game.lang() == "ru" else str(k)
		canvas.draw_string(_font, Vector2(x + 18, y), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.px(16), UiKit.DIM)
		x += UiKit.px(160)


func _fill_info() -> void:
	for c in info.get_children():
		c.queue_free()
	for c in actions.get_children():
		c.queue_free()
	if selected < 0:
		return
	var ru := Game.lang() == "ru"
	var s := Game.system_brief(selected)
	var cur := int(Game.state["system"])
	info.add_child(UiKit.label(Game.name_of(s), 28, UiKit.ORANGE))
	var d := Game.distance_ly(cur, selected)
	var sec: String = ["Центр (мирно)", "Окраина", "Дикий космос"][int(s["security"])] if ru else ["Core (safe)", "Frontier", "Wild space"][int(s["security"])]
	for line in [[Game.t("economy"), str(s.get("economy_ru" if ru else "economy", ""))], [Game.t("security"), sec],
		[Game.t("distance"), "%.1f %s" % [d, Game.t("ly")]], ["Планет / станций" if ru else "Planets / stations", "%d / %d" % [int(s["planets"]), int(s["stations"])]]]:
		var h := UiKit.hbox(6)
		var a := UiKit.label(line[0] + ":", 18, UiKit.DIM)
		a.custom_minimum_size.x = UiKit.px(130)
		h.add_child(a)
		h.add_child(UiKit.label(line[1], 18, SEC_COL[int(s["security"])] if line[0] == Game.t("security") else UiKit.TEXT))
		info.add_child(h)
	if bool(s.get("deep", false)):
		var dl := UiKit.label("Дальняя система: богатые астероиды, обломки, пиратские асы." if ru else "Far system: rich asteroids, derelicts, pirate aces.", 15, UiKit.ORANGE)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(dl)
	# 0.2.36: planets you can land on
	var ports: Array = []
	for st in Game.system_data(selected).get("stations", []):
		if str(st.get("kind", "")) == "spaceport":
			ports.append(Game.name_of(st))
	if not ports.is_empty():
		var pl0 := UiKit.label(("Космодромы: %s" if ru else "Spaceports: %s") % ", ".join(PackedStringArray(ports)), 15, UiKit.GREEN)
		pl0.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(pl0)
	if selected == Oddities.echo_system():
		var el := UiKit.label(("? Сюда ведёт «Эхо»: %s." if ru else "? The Echo leads here: %s.") % (("Врата" if ru else "the Gate") if Oddities.echo_step() >= 4 else ("маяк" if ru else "a beacon")), 15, Oddities.COL)
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(el)
	for e in Game.news():
		if int(e["sys"]) == selected:
			var tx := Game.news_text(e)
			var ncol: Color = {"shortage": UiKit.GREEN, "glut": UiKit.TEAL, "pirates": UiKit.RED}.get(str(e["kind"]), UiKit.TEXT)
			var nl := UiKit.label("%s — %s (%s)" % [tx[0], tx[1], Game.news_left(e)], 15, ncol)
			nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.add_child(nl)
	if PirateBase.has_base(selected):
		var left := PirateBase.down_for(selected)
		var bl := UiKit.label((("Пиратская база: 4 турели, цитадель, главарь. Награда %s" if ru else "Pirate base: 4 turrets, a citadel, the chief. Bounty %s") % UiKit.money(PirateBase.CORE_BOUNTY)) if left == 0 else
			(("Пиратская база разрушена, отстроят через %d ч %02d мин" if ru else "Pirate base destroyed, rebuilt in %dh %02dm") % [left / 3600, (left % 3600) / 60]), 15, UiKit.RED if left == 0 else UiKit.DIM)
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(bl)
	var pilots: Array = Net.where.get(selected, [])
	if not pilots.is_empty():
		var pl := UiKit.label(("Пилоты здесь: %s" if ru else "Pilots here: %s") % ", ".join(PackedStringArray(pilots.slice(0, 6))), 15, Color(0.75, 1.0, 1.0))
		pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(pl)
	var sos := Net.recent_sos()
	if not sos.is_empty() and int(sos["sys"]) == selected:
		var mins := int((Time.get_ticks_msec() - int(sos["ms"])) / 60000)
		var sl := UiKit.label(("SOS: на %s напали пираты (%d мин назад). Летите на помощь — награда за пиратов ваша." if ru else
			"SOS: %s is under pirate attack (%d min ago). Fly to help - the bounties are yours.") % [str(sos["name"]), mins], 15, UiKit.RED)
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(sl)
	for c in Contracts.active():
		if int(c["sys"]) == selected:
			var jl := UiKit.label("◆ " + Contracts.describe(c), 15, Color(1.0, 0.86, 0.3))
			jl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.add_child(jl)
	info.add_child(UiKit.label(Game.t("last_prices") + ":", 18, UiKit.TEAL))
	var kp: Dictionary = Game.state.get("known_prices", {}).get(str(selected), {})
	if kp.is_empty():
		var l := UiKit.label(Game.t("no_prices"), 16, UiKit.DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(l)
	else:
		var here: Dictionary = Game.state.get("known_prices", {}).get(str(cur), {})
		for g in Game.economy["goods"]:
			var id := str(g["id"])
			if not kp.has(id):
				continue
			var sellp := int(kp[id][1])
			var buyp := int(kp[id][0])
			var col := UiKit.TEXT
			if here.has(id) and selected != cur:
				var buy_here := int(here[id][0])
				col = UiKit.GREEN if sellp > buy_here * 1.25 else (UiKit.RED if sellp < buy_here * 0.9 else UiKit.TEXT)
			var h2 := UiKit.hbox(6)
			var a2 := UiKit.label(Game.name_of(g), 16, UiKit.DIM)
			a2.custom_minimum_size.x = UiKit.px(150)
			h2.add_child(a2)
			h2.add_child(UiKit.label("%d / %d" % [buyp, sellp], 16, col))
			info.add_child(h2)
		info.add_child(UiKit.label(("купить / продать; зелёное — выгодно везти отсюда" if ru else "buy / sell; green = profitable from here"), 14, UiKit.DIM))
	if selected != cur:
		var row := UiKit.hbox(8)
		row.add_child(UiKit.button(Game.t("set_route"), func():
			Game.state["jump_target"] = selected
			canvas.queue_redraw()
			_fill_info(), 18))
		if in_flight:
			var jb := UiKit.accent_button(Game.t("jump_to"), func():
				Game.state["jump_target"] = selected
				closed.emit()
				World.inst.start_jump(selected), 20)
			jb.disabled = d > Game.stat("jump")
			row.add_child(jb)
		actions.add_child(row)
		if d > Game.stat("jump"):
			actions.add_child(UiKit.label(Game.t("out_of_range"), 16, UiKit.RED))
