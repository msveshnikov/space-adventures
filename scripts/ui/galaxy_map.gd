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
const ECON_ICON := {"mining": "pick", "industrial": "factory", "agricultural": "leaf", "hightech": "chip"}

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
var _fx: Control               # the animated marks over the map (redrawn every frame; the map itself only on changes)


func _ready() -> void:
	Net.where_changed.connect(func():
		if visible:
			_fill_info()
			canvas.queue_redraw())
	theme = UiKit.theme()
	UiKit.full(self)
	_font = ThemeDB.fallback_font
	# the map covers the whole screen: the station or space behind it need not be rendered (0.2.41, phones)
	visibility_changed.connect(func():
		if is_inside_tree():
			get_viewport().disable_3d = visible)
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
	_fx = Control.new()
	UiKit.full(_fx)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	canvas.add_child(_fx)
	# 0.2.39 (concept/ui/galaxy_map.png): the title tab top left, the zoom column bottom left above the legend
	var tp := PanelContainer.new()
	tp.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.3, 0.13, 0.02, 0.95), UiKit.ORANGE, 2, 8, 0.45))
	tp.position = Vector2(10, 10)
	tp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := UiKit.hbox(10)
	var ti := TextureRect.new()
	ti.texture = UiKit.pictogram("galaxy", UiKit.px(28), Color(1, 0.8, 0.55))
	ti.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	th.add_child(ti)
	th.add_child(UiKit.label("КАРТА ГАЛАКТИКИ" if Game.lang() == "ru" else "GALAXY MAP", 24, Color(1, 0.88, 0.7)))
	tp.add_child(th)
	canvas.add_child(tp)
	var zb := UiKit.vbox(6)
	zb.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	zb.grow_vertical = Control.GROW_DIRECTION_BEGIN
	zb.offset_left = 10
	zb.offset_bottom = -UiKit.px(62)
	for z in [["plus", 1.4], ["minus", 1.0 / 1.4], ["target", 0.0]]:
		var f: float = z[1]
		var b := Button.new()
		b.icon = UiKit.pictogram(z[0], UiKit.px(24), UiKit.TEAL)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(UiKit.px(48), UiKit.px(48))
		b.focus_mode = Control.FOCUS_ALL
		b.tooltip_text = ("Вся галактика" if Game.lang() == "ru" else "Whole galaxy") if f == 0.0 else ""
		b.pressed.connect(func():
			Sfx.play("ui_click")
			if f == 0.0:
				_zoom = 1.0
				_center = _mid()
				canvas.queue_redraw()
			else:
				_zoom_by(f, canvas.size * 0.5))
		zb.add_child(b)
	canvas.add_child(zb)
	var side := UiKit.panel()
	side.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.02, 0.07, 0.11, 0.9), UiKit.TEAL, 2, 10, 0.25))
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
	_fx.queue_redraw()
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


## 0.2.51: the regions' names, big and faint under the stars: the old worlds round Helios, the Azure Concord far to
## the east and the Wild Heart between them.
const REGIONS := {"home": ["СТАРЫЕ МИРЫ", "THE OLD WORLDS", Color(0.55, 0.75, 1.0)],
	"concord": ["ЛАЗУРНОЕ СОДРУЖЕСТВО", "THE AZURE CONCORD", Color(0.3, 0.95, 0.85)],
	"wilds": ["ДИКИЙ ПЕРЕШЕЕК", "THE WILD BRIDGE", Color(1.0, 0.45, 0.35)]}
var _region_at := {}


func _draw_regions(fs: int) -> void:
	if _region_at.is_empty():
		var sums := {}
		for s in Game.galaxy["systems"]:
			var r := str(s.get("region", "home"))
			var mp: Array = s["map_pos"]
			if not sums.has(r):
				sums[r] = [Vector2.ZERO, 0, INF]
			sums[r][0] += Vector2(float(mp[0]), float(mp[1]))
			sums[r][1] += 1
			sums[r][2] = minf(sums[r][2], float(mp[1]))
		for r in sums:
			var c: Vector2 = sums[r][0] / float(sums[r][1])
			# above the region's top row of stars (the bridge's label in its middle)
			_region_at[r] = Vector2(c.x, c.y if r == "wilds" else float(sums[r][2]) - 6.0)
	if _region_at.size() < 2:
		return   # one region only: nothing to tell apart
	var ru := Game.lang() == "ru"
	var size := int(clampf(_scale * 2.6, float(fs), float(fs) * 2.6))
	for r in _region_at:
		if not REGIONS.has(r):
			continue
		var t: String = REGIONS[r][0 if ru else 1]
		var at := _p({"map_pos": [_region_at[r].x, _region_at[r].y]})
		var w := UiKit.bold().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		canvas.draw_string(UiKit.bold(), at - Vector2(w * 0.5, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(REGIONS[r][2], 0.22))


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
	_zoom = clampf(_zoom * f, 1.0, 14.0)   # 0.2.51: the galaxy is twice as wide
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
	# jump range: a faint disc in a dashed teal ring (0.2.39, as in the concept)
	var cp := _p(by[cur])
	var rr := rng * _scale
	canvas.draw_circle(cp, rr, Color(UiKit.TEAL, 0.05))
	var dash := int(clampf(rr / 6.0, 24.0, 120.0))
	for k in dash:
		var a0 := k * TAU / dash
		canvas.draw_arc(cp, rr, a0, a0 + TAU / dash * 0.55, 4, Color(UiKit.TEAL, 0.75), 2.0, true)
	# lanes: a wide faint glow under a thin bright line; the ones within range brighter
	for l in Game.galaxy["lanes"]:
		var a: Dictionary = by[int(l[0])]
		var b: Dictionary = by[int(l[1])]
		var d := float(l[2])
		var ok := d <= rng
		canvas.draw_line(_p(a), _p(b), Color(UiKit.TEAL, 0.12 if ok else 0.05), 6.0 if ok else 4.0, true)
		canvas.draw_line(_p(a), _p(b), Color(0.6, 0.95, 1.0, 0.75) if ok else Color(UiKit.TEAL, 0.22), 1.6 if ok else 1.0, true)
	# 0.2.41: only the systems on screen, drawn in passes by kind (all halos, all cores, all badges, all plates, all
	# names) so the renderer can batch them - one system at a time it was ~1100 draw calls a frame. The animated
	# marks (you-are-here pulse, SOS, the Echo) are on _fx, which redraws every frame on its own.
	var jtg := int(Game.state.get("jump_target", -1))
	if jtg >= 0 and jtg != cur and by.has(jtg):
		canvas.draw_line(cp, _p(by[jtg]), UiKit.ORANGE, 3.0)   # the plotted jump, even to a system off screen
	var glow := UiKit.glow_texture()
	var fs := UiKit.px(17)
	var plate := UiKit.panel_style(Color(0.01, 0.04, 0.07, 0.78), Color(UiKit.TEAL, 0.28), 1, 4)
	var plate_cur := UiKit.panel_style(Color(0.08, 0.05, 0.01, 0.85), Color(1.0, 0.8, 0.3, 0.8), 1, 4)
	var view := Rect2(Vector2.ZERO, canvas.size).grow(60.0)
	var vis: Array = []
	for s in Game.galaxy["systems"]:
		if view.has_point(_p(s)):
			vis.append(s)
	_draw_regions(fs)
	for s in vis:
		var stc: Color = STAR_COL.get(str(s["star"]), Color.WHITE)
		canvas.draw_texture_rect(glow, Rect2(_p(s) - Vector2(22, 22), Vector2(44, 44)), false, Color(stc, 0.85))
	for s in vis:
		var p := _p(s)
		canvas.draw_circle(p, 6.5, STAR_COL.get(str(s["star"]), Color.WHITE))
		canvas.draw_circle(p, 3.2, Color(1, 1, 1, 0.95))
	for s in vis:
		if int(s["security"]) > 0:
			canvas.draw_arc(_p(s), 10, 0, TAU, 20, Color(SEC_COL[int(s["security"])], 0.45), 1.2, true)
	var br := 11.0 * UiKit.scale()
	for s in vis:   # badge bodies, then their pictograms (one texture per economy)
		UiKit.draw_hex_body(canvas, _p(s) + Vector2(20, -20), br, ECON_COL.get(str(s["economy"]), Color.WHITE))
	for s in vis:
		UiKit.draw_hex_icon(canvas, _p(s) + Vector2(20, -20), br, ECON_COL.get(str(s["economy"]), Color.WHITE), ECON_ICON.get(str(s["economy"]), "star"))
	var plates: Array = []   # name plates go on top of every star and lane, the current and selected ones last
	for s in vis:
		var id := int(s["id"])
		var p := _p(s)
		plates.append([id, Game.name_of(s), p, Game.state["visited"].has(id)])
		if id == cur:
			# you are here: a gold ring and a chevron above (the pulsing halo is on _fx)
			canvas.draw_arc(p, 13, 0, TAU, 28, Color(1.0, 0.8, 0.35), 2.5, true)
			var ch := p + Vector2(0, -24)
			canvas.draw_colored_polygon(PackedVector2Array([ch + Vector2(-8, -9), ch + Vector2(8, -9), ch + Vector2(0, 2)]), Color(1.0, 0.75, 0.3))
		if id == selected:
			canvas.draw_arc(p, 19, 0, TAU, 32, Color(UiKit.ORANGE, 0.35), 7.0, true)
			canvas.draw_arc(p, 19, 0, TAU, 32, UiKit.ORANGE, 2.5, true)
		if jobs.has(id):
			var jc := p + Vector2(-20, -20)
			canvas.draw_colored_polygon(PackedVector2Array([jc + Vector2(0, -8), jc + Vector2(8, 0), jc + Vector2(0, 8), jc + Vector2(-8, 0)]), Color(1.0, 0.86, 0.3))
		if bool(s.get("deep", false)):
			canvas.draw_arc(p, 11, 0, TAU, 20, Color(1.0, 0.3, 0.25, 0.5), 1.0)
		if news.has(id):
			# news: a green up-arrow (shortage), a teal down-arrow (glut), a red warning triangle (pirates)
			var nx := p + Vector2(-26, -18)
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
		if id == Easter.AURORA:
			# 0.2.53: Claude lives here - a small coral asterisk and the name under the star
			var cq := p + Vector2(0, 30)
			for k in 4:
				var dv := Vector2.from_angle(PI * k / 4.0) * 7.0
				canvas.draw_line(cq - dv, cq + dv, Easter.COL, 2.2, true)
			canvas.draw_string(UiKit.bold(), cq + Vector2(11, 6), "Claude", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.px(13), Easter.COL)
		if id == Oddities.echo_system():
			canvas.draw_string(UiKit.bold(), p + Vector2(-34, -14), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.px(26), Oddities.COL)
		var pilots: Array = Net.where.get(id, [])
		if not pilots.is_empty():
			# other pilots here: a little ship and how many
			var q := p + Vector2(-30, 14)
			canvas.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -8), q + Vector2(6, 6), q + Vector2(-6, 6)]), Color(0.75, 1.0, 1.0))
			canvas.draw_string(UiKit.bold(), q + Vector2(9, 6), str(pilots.size()), HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.px(16), Color(0.75, 1.0, 1.0))
		var sos := Net.recent_sos()
		if not sos.is_empty() and int(sos["sys"]) == id:
			canvas.draw_string(UiKit.bold(), p + Vector2(-26, 40), "SOS", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.px(18), UiKit.RED)
	var on_top: Array = []
	var below: Array = []
	for pl in plates:
		(on_top if int(pl[0]) == cur or int(pl[0]) == selected else below).append(pl)
	# 0.2.51: with 100 systems a zoomed-out map would be a mess of names: a plate that would cover one already placed
	# is left out (the current and selected ones go first, then the visited ones); zooming in brings them all back
	var taken: Array = []
	below.sort_custom(func(a, b): return bool(a[3]) and not bool(b[3]))
	for group in [on_top, below]:
		var keep: Array = []
		for pl in group:
			var tw := UiKit.bold().get_string_size(pl[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var rc := Rect2(pl[2] + Vector2(14, 8), Vector2(tw + 16, fs + 8))
			var clash := false
			if group == below:
				for t in taken:
					if (t as Rect2).grow(3.0).intersects(rc):
						clash = true
						break
			if not clash:
				taken.append(rc)
				keep.append(pl)
		group.assign(keep)
	for group in [below, on_top]:
		var rects: Array = []
		for pl in group:
			var tw := UiKit.bold().get_string_size(pl[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			rects.append(Rect2(pl[2] + Vector2(14, 8), Vector2(tw + 16, fs + 8)))
		for i in group.size():
			canvas.draw_style_box(plate_cur if group == on_top else plate, rects[i])
		for i in group.size():
			var pl: Array = group[i]
			canvas.draw_string(UiKit.bold(), rects[i].position + Vector2(8, fs * 0.95 + 2), pl[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
				Color(1, 0.92, 0.7) if group == on_top else (UiKit.TEXT if pl[3] else UiKit.DIM))
	# legend (economy badges) bottom left, the jump range top right, a frame round it all
	var ru := Game.lang() == "ru"
	var lh := float(UiKit.px(44))
	var lfs := UiKit.px(15)
	var items: Array = []
	var lw := 16.0
	for k in ECON_COL:
		var nm: String = {"mining": "добывающая", "industrial": "промышленная", "agricultural": "аграрная", "hightech": "высокотехн."}[k] if ru else \
			{"mining": "Mining", "industrial": "Industrial", "agricultural": "Agricultural", "hightech": "High tech"}[k]
		var w := _font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x
		items.append([k, nm, w])
		lw += lh * 0.7 + w + 18.0
	var lr := Rect2(10, canvas.size.y - lh - 10, lw, lh)
	canvas.draw_style_box(UiKit.panel_style(Color(0.01, 0.04, 0.07, 0.82), Color(UiKit.TEAL, 0.45), 1, 6), lr)
	var x := lr.position.x + 12.0
	for it in items:
		UiKit.draw_hex_badge(canvas, Vector2(x + lh * 0.3, lr.get_center().y), lh * 0.3, ECON_COL[it[0]], ECON_ICON[it[0]])
		canvas.draw_string(_font, Vector2(x + lh * 0.7, lr.get_center().y + lfs * 0.35), it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, UiKit.TEXT)
		x += lh * 0.7 + float(it[2]) + 18.0
	var jt := ("ДАЛЬНОСТЬ ПРЫЖКА  %.1f св. лет" if ru else "JUMP RANGE  %.1f ly") % rng
	var jw := _font.get_string_size(jt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x + lh + 24.0
	var jr := Rect2(canvas.size.x - jw - 10, 10, jw, lh)   # top right, across from the title
	if jr.position.x > UiKit.px(300):
		canvas.draw_style_box(UiKit.panel_style(Color(0.01, 0.04, 0.07, 0.82), Color(UiKit.TEAL, 0.45), 1, 6), jr)
		var jc := Vector2(jr.position.x + lh * 0.5 + 4, jr.get_center().y)
		for k in 10:
			canvas.draw_arc(jc, lh * 0.28, k * TAU / 10, k * TAU / 10 + TAU / 20, 3, UiKit.TEAL, 1.5, true)
		canvas.draw_string(_font, Vector2(jc.x + lh * 0.5, jr.get_center().y + lfs * 0.35), jt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, UiKit.TEAL)
	canvas.draw_style_box(UiKit.glow_style(Color(0, 0, 0, 0), Color(UiKit.TEAL, 0.7), 2, 10, 0.0), Rect2(Vector2(1, 1), canvas.size - Vector2(2, 2)))


## The animated marks: the pulsing halo over the current system, the Echo's ring, a fresh SOS.
func _draw_fx() -> void:
	var t := Time.get_ticks_msec()
	var cs := Game.system_brief(int(Game.state["system"]))
	var glow := UiKit.glow_texture()
	var p := _p(cs)
	var k := 0.5 + 0.5 * sin(t * 0.004)
	_fx.draw_texture_rect(glow, Rect2(p - Vector2(34, 34), Vector2(68, 68)), false, Color(1.0, 0.75, 0.3, 0.3 + 0.25 * k))
	var echo := Oddities.echo_system()
	if echo >= 0:
		_fx.draw_arc(_p(Game.system_brief(echo)), 24, 0, TAU, 32, Color(Oddities.COL, 0.6 + 0.4 * sin(t * 0.005)), 2.0)
	var sos := Net.recent_sos()
	if not sos.is_empty():
		var k2 := 0.5 + 0.5 * sin(t * 0.008)
		_fx.draw_arc(_p(Game.system_brief(int(sos["sys"]))), 28 + 6 * k2, 0, TAU, 32, Color(UiKit.RED, 0.5 + 0.5 * k2), 3.0)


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
	# 0.2.39: a header with the economy hex badge, then pictogram rows (concept/ui/galaxy_map.png)
	var econ := str(s.get("economy", ""))
	var ecol: Color = ECON_COL.get(econ, Color.WHITE)
	var hd := UiKit.hbox(10)
	var badge := Control.new()
	badge.custom_minimum_size = Vector2(UiKit.px(46), UiKit.px(46))
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.draw.connect(func(): UiKit.draw_hex_badge(badge, badge.size * 0.5, badge.size.y * 0.46, ecol, ECON_ICON.get(econ, "star")))
	hd.add_child(badge)
	var nv := UiKit.vbox(0)
	nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nl0 := UiKit.label(Game.name_of(s).to_upper(), 26, UiKit.ORANGE)
	nl0.add_theme_font_override("font", UiKit.bold())
	nl0.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nv.add_child(nl0)
	nv.add_child(UiKit.label(str(s.get("economy_ru" if ru else "economy", "")), 16, ecol))
	hd.add_child(nv)
	info.add_child(hd)
	info.add_child(_sep())
	var d := Game.distance_ly(cur, selected)
	var sec: String = ["Центр (мирно)", "Окраина", "Дикий космос"][int(s["security"])] if ru else ["Core (safe)", "Frontier", "Wild space"][int(s["security"])]
	match str(s.get("region", "home")):   # 0.2.51: the second civilisation and the wild bridge to it
		"concord":
			sec = (["Содружество (мирно)", "Окраина Содружества", "Дикий рубеж"] if ru else ["Concord (safe)", "Concord frontier", "Concord rim (wild)"])[int(s["security"])]
		"wilds":
			sec = "Дикий перешеек" if ru else "Wild bridge"
	for line in [["shield", Game.t("security"), sec, SEC_COL[int(s["security"])]],
		["route", Game.t("distance"), ("%.1f %s" % [d, Game.t("ly")]) if selected != cur else ("вы здесь" if ru else "you are here"), UiKit.GREEN if d <= Game.stat("jump") else UiKit.RED],
		["planet", "Планет / станций" if ru else "Planets / stations", "%d / %d" % [int(s["planets"]), int(s["stations"])], UiKit.TEXT]]:
		var h := UiKit.hbox(8)
		var ic := TextureRect.new()
		ic.texture = UiKit.pictogram(line[0], UiKit.px(22), Color(UiKit.TEAL, 0.9))
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		h.add_child(ic)
		var a := UiKit.label(line[1], 17, UiKit.DIM)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(a)
		h.add_child(UiKit.label(line[2], 17, line[3] if selected != cur or line[0] != "route" else UiKit.GREEN))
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
	info.add_child(_sep())
	info.add_child(UiKit.label(Game.t("last_prices").to_upper(), 17, UiKit.TEAL))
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
			var gi := TextureRect.new()
			gi.texture = StationUi.good_icon(id)
			gi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			gi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			gi.custom_minimum_size = Vector2(UiKit.px(26), UiKit.px(26))
			h2.add_child(gi)
			var a2 := UiKit.label(Game.name_of(g), 16, UiKit.TEXT)
			a2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			a2.clip_text = true
			h2.add_child(a2)
			var bl2 := UiKit.label(str(buyp), 16, UiKit.DIM)
			bl2.custom_minimum_size.x = UiKit.px(50)
			bl2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			h2.add_child(bl2)
			var sl2 := UiKit.label(str(sellp), 16, col)
			sl2.custom_minimum_size.x = UiKit.px(50)
			sl2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			h2.add_child(sl2)
			info.add_child(h2)
		info.add_child(UiKit.label(("купить / продать; зелёное — выгодно везти отсюда" if ru else "buy / sell; green = profitable from here"), 14, UiKit.DIM))
	if selected != cur:
		var rb := UiKit.big_button(Game.t("set_route"), func():
			Game.state["jump_target"] = selected
			canvas.queue_redraw()
			_fill_info(), UiKit.TEAL, "route", 18)
		rb.custom_minimum_size.y = UiKit.px(46)
		actions.add_child(rb)
		if in_flight:
			var jb := UiKit.big_button(Game.t("jump_to"), func():
				Game.state["jump_target"] = selected
				closed.emit()
				World.inst.start_jump(selected), UiKit.ORANGE, "jump", 22)
			jb.disabled = d > Game.stat("jump")
			actions.add_child(jb)
		if d > Game.stat("jump"):
			actions.add_child(UiKit.label(Game.t("out_of_range"), 16, UiKit.RED))


func _sep() -> Control:
	var r := ColorRect.new()
	r.color = Color(UiKit.TEAL, 0.3)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
