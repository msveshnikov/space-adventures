class_name GalaxyMap
extends Control
## Galaxy map: 20 systems, jump lanes, jump-range circle, economy colours, security, visited marks.
## Click a system: info panel with last known prices; "Set jump" stores the target, "JUMP" charges the drive in flight.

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


func _ready() -> void:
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
	root.offset_left = 16
	root.offset_top = 16
	root.offset_right = -16
	root.offset_bottom = -16
	add_child(root)
	canvas = Control.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.draw.connect(_draw_map)
	canvas.gui_input.connect(_on_input)
	root.add_child(canvas)
	var side := UiKit.panel()
	side.custom_minimum_size = Vector2(UiKit.px(340), 0)
	root.add_child(side)
	var sv := UiKit.vbox(6)
	side.add_child(sv)
	info = UiKit.vbox(4)
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sv.add_child(info)
	sv.add_child(UiKit.button(Game.t("back"), func(): closed.emit(), 22))


func open(flight: bool) -> void:
	in_flight = flight
	visible = true
	var jt := int(Game.state.get("jump_target", -1))
	selected = jt if jt >= 0 else int(Game.state["system"])
	_fill_info()
	canvas.queue_redraw()


func _layout() -> void:
	var xs: Array = []
	var ys: Array = []
	for s in Game.galaxy["systems"]:
		xs.append(float(s["map_pos"][0]))
		ys.append(float(s["map_pos"][1]))
	_min = Vector2(xs.min(), ys.min())
	var span := Vector2(xs.max() - xs.min(), ys.max() - ys.min())
	var avail := canvas.size - Vector2(160, 90)
	_scale = minf(avail.x / maxf(span.x, 1), avail.y / maxf(span.y, 1))
	_rect = Rect2(Vector2(50, 40), span * _scale)


func _p(s: Dictionary) -> Vector2:
	return _rect.position + (Vector2(float(s["map_pos"][0]), float(s["map_pos"][1])) - _min) * _scale


func _on_input(e: InputEvent) -> void:
	var pos := Vector2.INF
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pos = (e as InputEventMouseButton).position
	elif e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed:
		pos = (e as InputEventScreenTouch).position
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
		if id == int(Game.state.get("jump_target", -1)) and id != cur:
			canvas.draw_line(cp, p, UiKit.ORANGE, 3.0)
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
		info.add_child(row)
		if d > Game.stat("jump"):
			info.add_child(UiKit.label(Game.t("out_of_range"), 16, UiKit.RED))
