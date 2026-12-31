class_name StationUi
extends Control
## Docked screen over the hangar view: Market, Shipyard, Repair & fuel, Bank, Bounties & ranks, Galaxy map, LAUNCH.

signal launch
signal open_map
signal dialog_open(c: Control)   # Marta's window: Main shows it as the overlay
signal dialog_close

var station: Station
var tab := "market"
var _top_asked := -100.0
var content: VBoxContainer
var header: Label
var header_sys: Label
var launch_btn: Button
var _st_kind: Label       # "Orbital ring" / "Mining station" / "Spaceport" under the name
var _hero: Control        # the station picture behind the name
var _hero_img: TextureRect
var _cash_l: Label
var _bank_l: Label
var _cargo_l: Label
const LEFT_W := 250
const SIDE_TABS := [["market", "cart"], ["shipyard", "hangar"], ["services", "pump"], ["bank", "bank"], ["jobs", "clipboard"],
	["news", "news"], ["bounties", "skull"]]
const HERO_H := 128
var _tabs: Dictionary = {}
var _margin: MarginContainer
var tut_box: PanelContainer
var tut_text: Label
var tut_bye: Button
var _toast: Label
var marta_yes: Button
var _hp: Control
var _tv: VBoxContainer
var _tab_btns: Array[Button] = []
var _left_h := 0.0
var marta_no: Button
var _offer: Dictionary = {}
var marta_dlg: Control
var fine_btn: Button      # "Pay the fine" on the Bounties tab while wanted (0.2.55)
var _toast_id := 0
# finger scrolling of the tab content (see _input)
var _sc: ScrollContainer
var _fd := false          # a finger went down on the content
var _fdrag := false       # ... and has moved far enough to be a scroll, not a tap
var _facc := Vector2.ZERO
var _fpos := Vector2.ZERO # scroll position as a float (whole pixels would drop slow drags)
var _fling := Vector2.ZERO
var _pad_hint: Label


func _ready() -> void:
	theme = UiKit.theme()
	Net.top_changed.connect(func():
		if visible and tab == "bounties":
			show_tab(tab))
	pass   # size and scale: _fit_margins()
	var shade := ColorRect.new()
	shade.color = Color(0, 0.02, 0.04, 0.35)
	UiKit.full(shade)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var margin := MarginContainer.new()
	UiKit.full(margin)
	_margin = margin
	_fit_margins()
	get_viewport().size_changed.connect(_fit_margins)
	add_child(margin)
	var root := UiKit.hbox(16)
	margin.add_child(root)
	# left column (0.2.45, after concept/ui/bank.png - one sidebar for every tab): the station card with its picture,
	# tab buttons with pictograms, the big orange LAUNCH
	var left := UiKit.vbox(8)
	left.custom_minimum_size = Vector2(UiKit.px(LEFT_W), 0)
	root.add_child(left)
	_hp = _station_card()
	left.add_child(_hp)
	# tab buttons scroll if the screen is too short for all of them; LAUNCH stays pinned at the bottom
	var tsc := ScrollContainer.new()
	tsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tsc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tsc.follow_focus = true
	left.add_child(tsc)
	var tv := UiKit.vbox(8)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tsc.add_child(tv)
	_tv = tv
	for t in SIDE_TABS:
		var b := _side_button(Game.t(t[0]), t[1], func(): show_tab(t[0]))
		_tabs[t[0]] = b
		tv.add_child(b)
		_tab_btns.append(b)
	var gb := _side_button(Game.t("galaxy"), "galaxy", func(): open_map.emit())
	tv.add_child(gb)
	_tab_btns.append(gb)
	var lb := UiKit.big_button(Game.t("launch"), func(): launch.emit(), UiKit.ORANGE, "rocket", 30)
	lb.add_theme_stylebox_override("normal", UiKit.glow_style(Color(0.55, 0.22, 0.03, 0.97), Color(1.0, 0.62, 0.25), 3, 10, 0.5))
	lb.add_theme_stylebox_override("hover", UiKit.glow_style(Color(0.7, 0.3, 0.05, 1.0), Color(1.0, 0.8, 0.5), 3, 10, 0.7))
	lb.add_theme_stylebox_override("focus", UiKit.glow_style(Color(0, 0, 0, 0), Color(1.0, 0.95, 0.8), 3, 10, 0.7))
	lb.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88))
	lb.icon = UiKit.pictogram("rocket", UiKit.px(34), Color(1.0, 0.92, 0.8))
	launch_btn = lb
	lb.custom_minimum_size = Vector2(0, UiKit.px(60))
	left.add_child(lb)
	_pad_hint = UiKit.label("Y — взлёт · Select — карта" if Game.lang() == "ru" else "Y - launch · Select - map", 15, UiKit.DIM)
	_pad_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pad_hint.visible = Game.pad_mode
	left.add_child(_pad_hint)
	Game.pad_mode_changed.connect(func(): _pad_hint.visible = Game.pad_mode)
	# right: content
	var cp := UiKit.panel()
	cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(cp)
	var cv := UiKit.vbox(8)
	cp.add_child(cv)
	# rewards and other news that arrive while docking (the flight HUD is hidden here)
	_toast = UiKit.label("", 22, UiKit.GREEN)
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.visible = false
	cv.add_child(_toast)
	cv.add_child(_build_tutor())
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.follow_focus = true   # gamepad focus on a lower row scrolls it into view
	cv.add_child(sc)
	_sc = sc
	content = UiKit.vbox(6)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(content)
	# 0.2.39: a strip pinned under the scrolling content (the market's hold gauge and Buy / Sell)
	footer = UiKit.hbox(10)
	footer.visible = false
	cv.add_child(footer)
	Game.money_changed.connect(_refresh_header)
	Game.cargo_changed.connect(_refresh_header)
	Game.message.connect(func(text: String, kind: String):
		if kind == "tutorial":
			_refresh_tutor()
		elif kind in ["reward", "warn", "danger", "chat"]:
			_show_toast(text, kind)
		elif kind == "tutorial_bye":
			tut_text.text = text
			tut_bye.visible = true
			tut_box.visible = true)


## Finger scrolling for the tab content (the long Jobs list above all). Godot's own drag-to-scroll in a ScrollContainer
## works only where the engine sees a touchscreen and never when the finger lands on a button or a job card, so on the
## phone the list did not move. A drag past a few pixels scrolls (with a fling on release); it also cancels the press
## of the button under the finger, so scrolling over "Take" does not take the job.
func _input(e: InputEvent) -> void:
	if not visible or _sc == null or _look_open():
		return   # (the 3D look covers the tab: its fingers turn the ship, they must not scroll the hidden list)
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.index != 0:
			return
		if t.pressed:
			# a finger that lands on a quantity slider drags the slider, not the list (0.2.42: the scroll took over
			# after 14 px and ate the slider's mouse motion, so it stopped short of the end)
			_fd = _sc.get_global_rect().has_point(t.position) and not _on_slider(t.position)
			_fdrag = false
			_facc = Vector2.ZERO
			_fling = Vector2.ZERO
		else:
			_fd = false
			_fdrag = false
	elif e is InputEventScreenDrag and _fd:
		var d := e as InputEventScreenDrag
		if d.index != 0:
			return
		var k := maxf(scale.x, 0.01)
		_facc += d.relative
		if not _fdrag:
			if _facc.length() < UiKit.px(14):
				return
			_fdrag = true
			_fpos = Vector2(_sc.scroll_horizontal, _sc.scroll_vertical)
			_cancel_presses(content)
			_fpos -= (_facc - d.relative) / k
		_fpos -= d.relative / k
		_fpos = _fpos.clamp(Vector2.ZERO, _scroll_max())
		_sc.scroll_horizontal = int(roundf(_fpos.x))
		_sc.scroll_vertical = int(roundf(_fpos.y))
		_fling = -d.velocity / k
	elif e is InputEventMouseMotion and _fdrag:
		# the mouse emulated from the finger: keep it from re-arming the button under it or scrolling a second time
		get_viewport().set_input_as_handled()


## Is this screen point on (or just around) one of the market's quantity sliders?
func _on_slider(pt: Vector2) -> bool:
	for id in _m_rows:
		var o = _m_rows[id][1]   # (untyped: the rows of a market left for another tab hold freed sliders)
		if not is_instance_valid(o):
			continue
		var sl := o as HSlider
		if sl.is_visible_in_tree():
			var r := sl.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, sl.size)
			if r.grow(UiKit.px(8)).has_point(pt):
				return true
	return false


func _process(dt: float) -> void:
	if _look_open():
		look_view.pad_input(dt)
		return
	if _fd or _fling.length() < 30.0 or not visible or _sc == null:
		_fling = Vector2.ZERO if not _fd else _fling
		return
	_fpos = (_fpos + _fling * dt).clamp(Vector2.ZERO, _scroll_max())
	_sc.scroll_horizontal = int(roundf(_fpos.x))
	_sc.scroll_vertical = int(roundf(_fpos.y))
	_fling *= exp(-4.0 * dt)


func _scroll_max() -> Vector2:
	return Vector2(maxf(0.0, _sc.get_h_scroll_bar().max_value - _sc.size.x), maxf(0.0, _sc.get_v_scroll_bar().max_value - _sc.size.y))


## Drop the half-made press of every button under `n` (disabling a button clears its press; it is enabled right back).
func _cancel_presses(n: Node) -> void:
	for c in n.get_children():
		if c is BaseButton and not (c as BaseButton).disabled:
			(c as BaseButton).disabled = true
			(c as BaseButton).disabled = false
		_cancel_presses(c)


func _show_toast(text: String, kind: String) -> void:
	# several news at once (bounties paid + a job done) stack up, the newest last
	var lines := Array(_toast.text.split("
", false)) if _toast.visible else []
	lines.append(text)
	_toast.text = "
".join(lines.slice(maxi(0, lines.size() - 3)))
	_toast.add_theme_color_override("font_color", UiKit.GREEN if kind in ["reward", "chat"] else (UiKit.ORANGE if kind == "warn" else UiKit.RED))
	_toast.visible = true
	_toast_id += 1
	var id := _toast_id
	get_tree().create_timer(8.0).timeout.connect(func():
		if id == _toast_id:
			_toast.visible = false)
	if visible and tab == "bounties":
		show_tab("bounties")


## The instructor while docked: the current step (or her goodbye) above the tab content.
func _build_tutor() -> Control:
	tut_box = PanelContainer.new()
	var sb := UiKit.panel_style(Color(0.12, 0.07, 0.02, 0.85), UiKit.ORANGE, 2)
	tut_box.add_theme_stylebox_override("panel", sb)
	var h := UiKit.hbox(12)
	var tr := TextureRect.new()
	tr.texture = load("res://assets/ui/portraits/instructor.jpg")
	tr.custom_minimum_size = Vector2(UiKit.px(64), UiKit.px(64))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	h.add_child(tr)
	var v := UiKit.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UiKit.label(Game.name_of(Game.tutorial_data.get("instructor", {})), 17, UiKit.ORANGE))
	tut_text = UiKit.label("", 18)
	tut_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(tut_text)
	h.add_child(v)
	tut_bye = UiKit.button("Спасибо, Марта!" if Game.lang() == "ru" else "Thanks, Marta!", func():
		tut_box.visible = false, 18)
	tut_bye.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tut_bye.visible = false
	h.add_child(tut_bye)
	tut_box.add_child(h)
	tut_box.visible = false
	return tut_box


func _refresh_tutor() -> void:
	if tut_box == null or tut_bye.visible:
		return
	var t := Game.tutorial_text()
	tut_box.visible = t != ""
	tut_text.text = t
	if visible and tab != _tutor_tab() and _tutor_tab() != "":
		show_tab(_tutor_tab())


## The tab the current tutorial step is about.
func _tutor_tab() -> String:
	match str(Game.state.get("tutorial", "")):
		"sell", "buy", "sell_home": return "market"
		"fuel": return "services"
	return ""


## Keep the panels off the rounded screen corners and the camera cut-out: 5 % of the width at the sides, 4 % of the
## height at the top and bottom, or the OS safe area if it is larger.
func _fit_margins() -> void:
	if _margin == null:
		return
	var vp := get_viewport().get_visible_rect().size
	# narrower than the layout needs (16:9 / 4:3 screens with the big touch UI): scale the whole screen down evenly
	# instead of pushing the market buttons off the right edge; wide phones (20:9) stay at 1
	var k := minf(1.0, vp.x / float(UiKit.px(1220)))
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = vp / k
	scale = Vector2(k, k)
	var sz := vp / k
	var ins := UiKit.safe_insets(self) / k
	_margin.add_theme_constant_override("margin_left", int(maxf(sz.x * 0.05, ins.x)))
	_margin.add_theme_constant_override("margin_right", int(maxf(sz.x * 0.05, ins.z)))
	_margin.add_theme_constant_override("margin_top", int(maxf(sz.y * 0.04, ins.y)))
	_margin.add_theme_constant_override("margin_bottom", int(maxf(sz.y * 0.04, ins.w)))
	_left_h = sz.y - maxf(sz.y * 0.04, ins.y) - maxf(sz.y * 0.04, ins.w)
	_fit_left.call_deferred()


## Short screens (phones with the big touch UI): the seven tab buttons shrink so all of them fit between the station
## header and LAUNCH, instead of the last one (Galaxy map) hiding below the fold of the scroll box.
func _fit_left() -> void:
	if _tab_btns.is_empty() or _hp == null or _left_h <= 0.0:
		return
	await get_tree().process_frame   # let the wrapped station name settle into its one or two lines
	var avail := _left_h
	var n := _tab_btns.size()
	var launch_h := launch_btn.get_combined_minimum_size().y
	# the card without its picture; on short screens the picture gives up height first (down to a strip), then the buttons
	var card_rest := maxf(_hp.size.y, _hp.get_combined_minimum_size().y) - _hero.custom_minimum_size.y
	var hero_full := float(UiKit.px(HERO_H))
	var hero_min: float = (_hero.get_child(2) as Control).get_combined_minimum_size().y + UiKit.px(18)   # the text, and a strip of picture above it
	var need := n * float(UiKit.px(34)) + (n - 1) * 4.0
	var room := avail - card_rest - hero_full - launch_h - 16.0
	var hero_h := hero_full if room >= need else maxf(minf(hero_min, hero_full), hero_full - (need - room))
	_hero.custom_minimum_size.y = hero_h
	room = avail - card_rest - hero_h - launch_h - 16.0
	var full_h := float(UiKit.px(48))
	var full := n * full_h + (n - 1) * 8.0
	var sep := 8 if room >= full else 4
	_tv.add_theme_constant_override("separation", sep)
	var per := minf(full_h, floorf((room - (n - 1) * sep) / n))
	var wmax := float(UiKit.px(LEFT_W))
	for b in _tab_btns:
		var fs := UiKit.px(19)
		b.set_meta("isz", int(clampf(per - 22.0, 14.0, UiKit.px(26))))   # (the button keeps 8 px of margin above and below)
		_side_icon(b, b == _tabs.get(tab))
		b.custom_minimum_size.y = per
		b.add_theme_font_size_override("font_size", fs)
		while fs > 11 and (b.get_combined_minimum_size().y > per or b.get_combined_minimum_size().x > wmax):
			fs -= 1
			b.add_theme_font_size_override("font_size", fs)


func open(st: Station) -> void:
	station = st
	visible = true
	tut_bye.visible = false
	_refresh_header()
	var tt := _tutor_tab() if not bool(Game.state.get("tutorial_done", false)) else ""
	show_tab(tt if tt != "" else tab)
	_refresh_tutor()
	_marta()
	_fit_left.call_deferred()   # the header just got this station's name (one or two lines)


## Marta calls in far systems: her thanks for a finished errand, or a new urgent one - since 0.2.41 in a window of
## its own (Screens.marta, after concept/ui/dialogue.png) instead of the strip over the tabs.
## Since 0.2.56 the jobs this docking paid come first, in a window of their own: Marta's call used to cover the
## "Job done!" toasts, and a pilot who brought 20 t somewhere never saw that it counted.
func _marta() -> void:
	var jobs: Array = Game.state.get("jobs_paid", [])
	Game.state.erase("jobs_paid")
	var says := str(Game.state.get("marta_says", ""))
	var next := Callable()
	if says != "":
		Game.state["marta_says"] = ""
		var paid: Dictionary = Game.state.get("marta_paid", {})
		Game.state.erase("marta_paid")
		next = func(): _show_marta(Screens.marta(paid, 0, true, says, func(): pass, _marta_close))
	elif station != null:
		_offer = Contracts.errand_offer(int(Game.state["system"]), station.id)
		if not _offer.is_empty():
			var o := _offer
			next = func():
				_show_marta(Screens.marta(o, int(o["qty"]) - Game.cargo_free(), false, Contracts.errand_story(o), _marta_take, func():
					Contracts.errand_decline(o)
					_marta_close()))
				Sfx.play("ui_click")
	if not next.is_valid():
		return
	if jobs.is_empty():
		next.call()
		return
	var go_on := func():
		_marta_close()
		next.call()
	_show_marta(Screens.jobs_done(jobs, int(Game.state.get("bounty_paid_here", 0)), go_on))
	Sfx.play("ui_buy")


func _show_marta(c: Control) -> void:
	marta_dlg = c
	marta_yes = c.get_meta("accept") if c.has_meta("accept") else null
	marta_no = c.find_child("No", true, false) as Button
	_margin.visible = false   # the hangar shows behind her window, as in the concept
	c.tree_exited.connect(func():
		if marta_dlg == c:
			marta_dlg = null
			_margin.visible = true)
	dialog_open.emit(c)


func _marta_close() -> void:
	dialog_close.emit()
	focus_default()


func _marta_take() -> void:
	if not Contracts.errand_take(_offer):
		return
	_marta_close()
	tut_text.text = ("Груз в трюме. Лети на «%s» — у тебя %s. Метка на стекле покажет путь. Удачи!" if Game.lang() == "ru" else
		"The load is aboard. Fly to %s - you have %s. The marker on the glass shows the way. Good luck!") % [
		Contracts.station_name(int(_offer["sys"]), int(_offer["to_st"])), Contracts._clock(float(_offer["time"]))]
	tut_bye.visible = true
	tut_box.visible = true
	show_tab(tab)


func _refresh_header() -> void:
	if station == null:
		return
	var ru := Game.lang() == "ru"
	header.text = Game.name_of(station.data).to_upper()
	header.tooltip_text = Game.name_of(station.data)
	# one line: a long name gets a smaller font (down to 14), past that an ellipsis
	var name_w := float(UiKit.px(LEFT_W)) - 16.0 - 2.0 * UiKit.px(10)
	var fs := UiKit.px(21)
	while fs > UiKit.px(14) and UiKit.bold().get_string_size(header.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > name_w:
		fs -= 1
	header.add_theme_font_size_override("font_size", fs)
	var kind := str(station.data.get("kind", "ring"))
	_st_kind.text = {"mining": "Горнорудная станция" if ru else "Mining station",
		"spaceport": "Космопорт" if ru else "Spaceport"}.get(kind, "Орбитальная станция" if ru else "Orbital station")
	header_sys.text = Game.sys_name(int(Game.state["system"])).to_upper()
	header_sys.tooltip_text = header_sys.text
	var pic := "res://assets/ui/stations/%s.jpg" % (kind if kind in ["mining", "spaceport"] else "ring")
	if _hero_img.get_meta("pic", "") != pic:
		_hero_img.texture = load(pic)
		_hero_img.set_meta("pic", pic)
	_cash_l.text = "%s: %s" % [Game.t("cash"), UiKit.money(int(Game.state["cash"]))]
	_bank_l.text = "%s: %s" % [Game.t("bank"), UiKit.money(int(Game.state["bank"]))]
	_cargo_l.text = "%s: %d/%d %s" % [Game.t("cargo"), Game.cargo_used(), int(Game.stat("cargo")), "т" if ru else "t"]


## The station card at the top of the sidebar (0.2.45, after the concepts): the station's picture with its name, kind
## and system over a dark fade, then cash, bank and hold with pictograms.
func _station_card() -> Control:
	var card := PanelContainer.new()
	var sb := UiKit.glow_style(Color(0.02, 0.08, 0.12, 0.92), UiKit.TEAL, 2, 9, 0.3)
	sb.set_content_margin_all(3)
	card.add_theme_stylebox_override("panel", sb)
	var v := UiKit.vbox(0)
	card.add_child(v)
	# the picture: a PanelContainer stacks the image, the fade and the text over each other
	var hero := PanelContainer.new()
	hero.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	hero.custom_minimum_size.y = UiKit.px(HERO_H)
	hero.clip_contents = true
	_hero = hero
	var img := TextureRect.new()
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_hero_img = img
	hero.add_child(img)
	var fade := TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(0.01, 0.04, 0.07, 0.0), Color(0.01, 0.04, 0.07, 0.15), Color(0.01, 0.04, 0.07, 0.95)])
	gt.gradient = g
	fade.texture = gt
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	hero.add_child(fade)
	var tm := MarginContainer.new()
	for side in ["left", "right"]:
		tm.add_theme_constant_override("margin_" + side, UiKit.px(10))
	tm.add_theme_constant_override("margin_bottom", UiKit.px(4))
	hero.add_child(tm)
	var tv := UiKit.vbox(0)
	tv.size_flags_vertical = Control.SIZE_SHRINK_END
	tm.add_child(tv)
	# at most two lines for the name; longer names end in "…" (full text in the tooltip) - a wrapped name used to push
	# LAUNCH off the screen
	header = UiKit.label("", 21, Color.WHITE)
	header.add_theme_font_override("font", UiKit.bold())
	header.clip_text = true
	header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_theme_constant_override("outline_size", UiKit.px(4))
	header.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	tv.add_child(header)
	header_sys = UiKit.label("", 16, UiKit.ORANGE)
	header_sys.add_theme_font_override("font", UiKit.bold())
	header_sys.clip_text = true
	header_sys.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header_sys.add_theme_constant_override("outline_size", UiKit.px(3))
	header_sys.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	tv.add_child(header_sys)
	_st_kind = UiKit.label("", 15, UiKit.TEXT)
	_st_kind.clip_text = true
	_st_kind.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tv.add_child(_st_kind)
	v.add_child(hero)
	# cash / bank / hold under a thin teal line
	var line := ColorRect.new()
	line.color = UiKit.TEAL_DIM
	line.custom_minimum_size.y = 2
	v.add_child(line)
	var rm := MarginContainer.new()
	for side in ["left", "right"]:
		rm.add_theme_constant_override("margin_" + side, UiKit.px(10))
	rm.add_theme_constant_override("margin_top", UiKit.px(5))
	rm.add_theme_constant_override("margin_bottom", UiKit.px(5))
	v.add_child(rm)
	var rows := UiKit.vbox(UiKit.px(1))
	rm.add_child(rows)
	_cash_l = _card_row(rows, "coins", GOLD)
	_bank_l = _card_row(rows, "bank", GOLD)
	_cargo_l = _card_row(rows, "box", UiKit.TEAL)
	return card


func _card_row(parent: Control, icon: String, col: Color) -> Label:
	var h := UiKit.hbox(UiKit.px(8))
	var ic := TextureRect.new()
	ic.texture = UiKit.pictogram(icon, UiKit.px(20), col)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	h.add_child(ic)
	var l := UiKit.label("", 16, UiKit.TEXT)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	parent.add_child(h)
	return l


## A sidebar button: pictogram, then the name in bold capitals, left-aligned (the concept's look for every tab).
func _side_button(text: String, icon: String, cb: Callable) -> Button:
	var b := UiKit.button(text.to_upper(), cb, 19)
	b.add_theme_font_override("font", UiKit.bold())
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_constant_override("h_separation", UiKit.px(12))
	b.add_theme_stylebox_override("normal", _side_style())
	b.set_meta("picto", icon)
	b.set_meta("isz", UiKit.px(28))
	_side_icon(b, false)
	return b


func _side_style() -> StyleBoxFlat:
	return UiKit.panel_style(Color(0.02, 0.1, 0.15, 0.9), Color(0.24, 0.9, 1.0, 0.45), 2)


## The button's pictogram: teal, or light orange on the open tab.
func _side_icon(b: Button, on: bool) -> void:
	b.icon = UiKit.pictogram(str(b.get_meta("picto", "info")), int(b.get_meta("isz", UiKit.px(28))),
		Color(1.0, 0.82, 0.55) if on else UiKit.TEAL)


## Gamepad / TV remote: the focus starts on the open tab's button.
func focus_default() -> void:
	var b: Button = _tabs.get(tab, launch_btn)
	if b and b.is_visible_in_tree():
		b.grab_focus()


## Focusable controls of the tab content (and the pinned footer) in reading order, without the rows being thrown
## away by a rebuild.
func _content_focusables() -> Array:
	var out: Array = []
	for c in content.get_children() + footer.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is Control and (c as Control).focus_mode == Control.FOCUS_ALL:
			out.append(c)
		for d in c.find_children("*", "Control", true, false):
			if (d as Control).focus_mode == Control.FOCUS_ALL:
				out.append(d)
	return out


func show_tab(t: String) -> void:
	# a button in the content (Buy, +1, Take...) rebuilds the tab: the gamepad focus returns to the same place
	var fo := get_viewport().gui_get_focus_owner()
	var fi := -1
	if fo and (content.is_ancestor_of(fo) or footer.is_ancestor_of(fo)):
		fi = _content_focusables().find(fo)
	if t != tab and _sc:
		_sc.scroll_vertical = 0   # a new tab starts at its top (0.2.40)
	tab = t
	var tt := _tutor_tab() if not bool(Game.state.get("tutorial_done", false)) else ""
	for k in _tabs:
		var tb := _tabs[k] as Button
		tb.add_theme_color_override("font_color", Color(1, 0.93, 0.8) if k == t else (UiKit.GREEN if k == tt else UiKit.TEXT))
		# the open tab is lit orange, as in the concept
		if k == t:
			tb.add_theme_stylebox_override("normal", UiKit.glow_style(Color(0.42, 0.17, 0.02, 0.96), UiKit.ORANGE, 2, 6, 0.45))
		else:
			tb.add_theme_stylebox_override("normal", _side_style())
		_side_icon(tb, k == t)
	for c in content.get_children():
		c.queue_free()
	for c in footer.get_children():
		c.queue_free()
	footer.visible = false
	_f_total = null
	match t:
		"market": _market()
		"shipyard": _shipyard()
		"services": _services()
		"bank": _bank()
		"bounties": _bounties()
		"jobs": _jobs()
		"news": _news()
	_refresh_header()
	if fi >= 0:
		_restore_focus.call_deferred(fi)


func _restore_focus(i: int) -> void:
	var f := _content_focusables()
	if f.is_empty():
		focus_default()
		return
	i = mini(i, f.size() - 1)
	# the same button, or the nearest one that can still be pressed ("Sell all" greys out once the hold is empty)
	for k in f.size():
		for j in [i + k, i - k]:
			if j >= 0 and j < f.size() and not (f[j] is BaseButton and (f[j] as BaseButton).disabled):
				(f[j] as Control).grab_focus()
				return
	(f[i] as Control).grab_focus()


func _row(cells: Array, widths: Array, colors: Array = []) -> HBoxContainer:
	var h := UiKit.hbox(8)
	for i in cells.size():
		var c = cells[i]
		var node: Control
		if c is Control:
			node = c
		else:
			var l := UiKit.label(str(c), 20, colors[i] if i < colors.size() else UiKit.TEXT)
			l.clip_text = true
			node = l
		node.custom_minimum_size.x = UiKit.px(widths[i])
		h.add_child(node)
	return h


func _small(text: String, cb: Callable, enabled := true) -> Button:
	var b := UiKit.button(text, func():
		cb.call()
		show_tab(tab), 18, 64)
	b.disabled = not enabled
	b.custom_minimum_size.y = UiKit.px(40)
	return b


# ------------------------------------------------------------------ market
## 0.2.39: the market after concept/ui/market.png: category chips, one row per good (icon, buy and sell price, the
## price against the galaxy norm, a quantity slider with - and +), the selected row lit orange; pinned below: the hold
## gauge, the deal (tonnes, cost / takings) and big BUY / SELL buttons for the selected good.
var _m_cat := "all"
var _m_sel := ""
var _m_qty: Dictionary = {}
var _m_rows: Dictionary = {}      # good id -> [PanelContainer, HSlider, Label]
var footer: HBoxContainer
var _f_total: Label
var _f_cost: Label
var _f_buy: Button
var _f_sell: Button
var _f_limit: Label

const CATS := [["all", "Все товары", "All goods"], ["ore", "Руды", "Ores"], ["industrial", "Промышленные", "Industrial"],
	["tech", "Техника", "Tech"], ["bio", "Медицина", "Medical"], ["contraband", "Оружие", "Weapons"]]
static var _goods_icons: Dictionary = {}


static func good_icon(id: String) -> Texture2D:
	if not _goods_icons.has(id):
		var path := "res://assets/ui/goods/%s.png" % id
		_goods_icons[id] = load(path) if ResourceLoader.exists(path) else null
	return _goods_icons[id]


## What caps a purchase of this good here: [tonnes, "illegal" | "stock" | "hold" | "cash"] (0.2.41).
func _buy_limit(sid: int, id: String) -> Array:
	if Game.is_illegal(sid, id):
		return [0, "illegal"]
	var st := Game.stock(sid, id)
	var free := Game.cargo_free()
	var afford := int(Game.state["cash"]) / maxi(Game.buy_price(sid, id), 1)
	var n := maxi(0, mini(mini(st, free), afford))
	if n == afford and afford < mini(st, free):
		return [n, "cash"]
	if n == free and free < st:
		return [n, "hold"]
	return [n, "stock"]


## The same in words, for the footer (short) and for the message when + hits the cap (long).
func _limit_text(sid: int, id: String, long: bool) -> String:
	var ru := Game.lang() == "ru"
	var lim := _buy_limit(sid, id)
	var n: int = lim[0]
	var t := "т" if ru else "t"
	if not long:
		match lim[1]:
			"illegal": return "запрещено здесь" if ru else "banned here"
			"cash": return ("макс. %d %s — деньги" if ru else "max %d %s - cash") % [n, t]
			"hold": return ("макс. %d %s — трюм" if ru else "max %d %s - hold") % [n, t]
			_: return ("макс. %d %s — склад" if ru else "max %d %s - stock") % [n, t]
	var g := {}
	for e in Game.economy.get("goods", []):
		if str(e["id"]) == id:
			g = e
	var nm := Game.name_of(g)
	var txt := ""
	match lim[1]:
		"illegal":
			txt = ("%s здесь запрещён — купить нельзя." if ru else "%s is banned here - you can't buy it.") % nm
		"cash":
			txt = ("Денег хватает на %d %s: %s стоит %s за тонну, наличными у вас %s." if ru else
				"You can afford %d %s: %s costs %s a tonne, you have %s in cash.") % [n, t, nm.to_lower(), UiKit.money(Game.buy_price(sid, id)), UiKit.money(int(Game.state["cash"]))]
			if int(Game.state.get("bank", 0)) > 0:
				txt += (" Деньги со счёта снимите во вкладке «Банк»." if ru else " Withdraw your savings in the Bank tab.")
		"hold":
			txt = ("В трюме места на %d %s. Продайте что-нибудь или купите трюм побольше на верфи." if ru else
				"The hold has room for %d %s. Sell something or buy a bigger hold at the shipyard.") % [n, t]
		_:
			txt = ("На складе станции только %d %s." if ru else "The station has only %d %s in stock.") % [n, t]
	return txt


func _max_buy(sid: int, id: String) -> int:
	if Game.is_illegal(sid, id):
		return 0
	return maxi(0, mini(mini(Game.stock(sid, id), Game.cargo_free()), int(Game.state["cash"]) / maxi(Game.buy_price(sid, id), 1)))


func _market() -> void:
	var ru := Game.lang() == "ru"
	var sid := int(Game.state["system"])
	_m_rows.clear()
	var head := UiKit.hbox(14)
	var title := UiKit.label("ТОВАРНЫЙ РЫНОК" if ru else "COMMODITY MARKET", 30, UiKit.TEXT)
	head.add_child(title)
	var eco := UiKit.label(str(Game.system_brief(sid).get("economy_ru" if ru else "economy", "")), 20, UiKit.ORANGE)
	eco.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(eco)
	content.add_child(head)
	# category chips (only those with goods; weapons only where they are sold or carried)
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", UiKit.px(8))
	chips.add_theme_constant_override("v_separation", UiKit.px(6))
	var cats_here := {"all": true}
	for g in Game.economy.get("goods", []):
		cats_here[str(g.get("category", ""))] = true
	for c in CATS:
		if not cats_here.has(c[0]):
			continue
		var on: bool = _m_cat == c[0]
		var key: String = c[0]
		var b := UiKit.button(c[1] if ru else c[2], func():
			_m_cat = key
			show_tab("market"), 18)
		b.custom_minimum_size = Vector2(UiKit.px(96), UiKit.px(40))
		if on:
			b.add_theme_stylebox_override("normal", UiKit.glow_style(Color(0.35, 0.15, 0.02, 0.95), UiKit.ORANGE, 2, 6, 0.4))
			b.add_theme_color_override("font_color", Color(1, 0.9, 0.75))
		chips.add_child(b)
	content.add_child(chips)
	# the table
	var w := [214, 86, 86, 96, 236]
	var hdr := _row(["   " + ("Товар" if ru else "Goods"), "Купить" if ru else "Buy", "Продать" if ru else "Sell",
		"К норме" if ru else "Trend", "Количество, т" if ru else "Quantity, t"], w, [UiKit.DIM, UiKit.DIM, UiKit.DIM, UiKit.DIM, UiKit.DIM])
	for i in range(1, hdr.get_child_count()):
		(hdr.get_child(i) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for l in hdr.get_children():
		(l as Label).add_theme_font_size_override("font_size", UiKit.px(16))
	content.add_child(hdr)
	var ids: Array = []
	for g in Game.economy.get("goods", []):
		if _m_cat == "all" or str(g.get("category", "")) == _m_cat:
			ids.append(str(g["id"]))
	if _m_sel == "" or not ids.has(_m_sel):
		_m_sel = ""
		for id in ids:   # select a good in the hold first (selling is the usual reason to dock), else the first one
			if int(Game.state["cargo"].get(id, 0)) > 0:
				_m_sel = id
				break
		if _m_sel == "" and not ids.is_empty():
			_m_sel = ids[0]
	for g in Game.economy.get("goods", []):
		if ids.has(str(g["id"])):
			content.add_child(_market_row(g, sid, w, ru))
	content.add_child(_note(("Цена к норме галактики: ▼ зелёная — дешевле обычного (выгодно купить), ▲ красная — дороже (выгодно продать). "
		+ "Новости (дефицит, затоваривание) — значок у названия." if ru else
		"Price against the galaxy norm: green ▼ - cheaper than usual (good to buy), red ▲ - dearer (good to sell). "
		+ "News (a shortage, a glut) - a mark by the name."), 15, UiKit.DIM))
	if Game.contraband_t(sid) > 0 or _has_banned(sid):
		content.add_child(_note(("(!) — запрещено в этой системе: купить нельзя, а продать можно только на чёрном рынке — оранжевая цена, в 1,4 раза выше. "
			+ "Полицейский патруль сканирует трюм в полёте, таможня — часть кораблей при стыковке: контрабанду конфискуют и штрафуют на половину её цены.") if ru else
			("(!) - banned in this system: you can't buy it, and it sells only on the black market - the orange price, 1.4 times higher. "
			+ "Police patrols scan holds in flight and customs check some ships at docking: contraband is confiscated with a fine of half its value."), 15, UiKit.ORANGE))
	_market_footer(sid, ru)
	_m_restyle()
	_m_show_sel()


## Scrolls the chosen good's row into view (it may be lower down, e.g. the machines in the hold on a phone).
func _m_show_sel() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if _sc != null and _m_rows.has(_m_sel) and is_instance_valid(_m_rows[_m_sel][0]):
		_sc.ensure_control_visible(_m_rows[_m_sel][0])


func _market_row(g: Dictionary, sid: int, w: Array, ru: bool) -> Control:
	var id := str(g["id"])
	var illegal := Game.is_illegal(sid, id)
	var have := int(Game.state["cargo"].get(id, 0))
	var mx := maxi(_max_buy(sid, id), have)
	if not _m_qty.has(id):
		_m_qty[id] = have if have > 0 else mini(10, mx)
	_m_qty[id] = clampi(int(_m_qty[id]), 0, mx)
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	var h := UiKit.hbox(8)
	pc.add_child(h)
	# icon + name + stock / hold line
	var nm := UiKit.hbox(8)
	nm.custom_minimum_size.x = UiKit.px(w[0])
	var ic := TextureRect.new()
	ic.texture = good_icon(id)
	ic.custom_minimum_size = Vector2(UiKit.px(44), UiKit.px(44))
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	nm.add_child(ic)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 0)
	nv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var name := Game.name_of(g) + ("  (!)" if illegal else "")
	var ev := Game.event_price_mult(sid, id)
	if ev > 1.0:
		name += "  ▲"
	elif ev < 1.0:
		name += "  ▼"
	var nl := UiKit.label(name, 20, UiKit.RED if illegal else (UiKit.GREEN if ev != 1.0 else UiKit.TEXT))
	nl.clip_text = true
	nl.custom_minimum_size.x = UiKit.px(w[0] - 56)
	nv.add_child(nl)
	var hold_txt := ""
	if have > 0:
		hold_txt = ("   в трюме %d" if ru else "   hold %d") % have
	var sub := UiKit.label(("склад %d" if ru else "stock %d") % Game.stock(sid, id) + hold_txt, 14,
		UiKit.TEAL if have > 0 else UiKit.DIM)
	nv.add_child(sub)
	nm.add_child(nv)
	h.add_child(nm)
	var bp := Game.buy_price(sid, id)
	var spv := Game.black_price(sid, id) if illegal else Game.sell_price(sid, id)
	for v in [["—" if illegal else _num(bp), UiKit.TEXT, w[1]], [_num(spv), UiKit.ORANGE if illegal else UiKit.TEXT, w[2]]]:
		var l := UiKit.label(v[0], 22, v[1])
		l.custom_minimum_size.x = UiKit.px(v[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.add_child(l)
	var pct := int(round((Game.price(sid, id) / maxf(float(g["base"]), 1.0) - 1.0) * 100.0))
	var tr := UiKit.label(("▲ +%d%%" % pct) if pct > 0 else (("▼ %d%%" % pct) if pct < 0 else "= 0%"), 20,
		UiKit.RED if pct >= 8 else (UiKit.GREEN if pct <= -8 else UiKit.DIM))
	tr.custom_minimum_size.x = UiKit.px(w[3])
	tr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(tr)
	# quantity: - [slider] + [n]
	var q := UiKit.hbox(4)
	q.custom_minimum_size.x = UiKit.px(w[4])
	var minus := _qty_btn("minus", func(): _set_qty(id, int(_m_qty[id]) - 1))
	var sl := HSlider.new()
	sl.min_value = 0
	sl.max_value = maxi(mx, 1)
	sl.step = 1
	sl.value = int(_m_qty[id])
	sl.editable = mx > 0
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size = Vector2(UiKit.px(90), UiKit.px(44 if Game.use_touch() else 30))   # a finger-sized strip
	sl.focus_mode = Control.FOCUS_ALL
	sl.value_changed.connect(func(v: float): _set_qty(id, int(v), false))
	var plus := _qty_btn("plus", func(): _set_qty(id, int(_m_qty[id]) + 1))
	plus.set_meta("qty_plus", id)
	var ql := UiKit.label(str(_m_qty[id]), 20, UiKit.TEXT)
	ql.custom_minimum_size = Vector2(UiKit.px(46), 0)
	ql.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var qp := PanelContainer.new()
	var qs := UiKit.panel_style(Color(0, 0.03, 0.05, 0.8), UiKit.TEAL_DIM, 1, 3)
	qs.content_margin_left = 4
	qs.content_margin_right = 4
	qs.content_margin_top = 2
	qs.content_margin_bottom = 2
	qp.add_theme_stylebox_override("panel", qs)
	qp.add_child(ql)
	for c in [minus, sl, plus, qp]:
		q.add_child(c)
	minus.disabled = mx <= 0
	plus.disabled = mx <= 0
	h.add_child(q)
	pc.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_select_good(id))
	for c in [minus, sl, plus]:
		(c as Control).focus_entered.connect(func(): _select_good(id))
	_m_rows[id] = [pc, sl, ql, plus]
	return pc


func _qty_btn(kind: String, cb: Callable) -> Button:
	var b := Button.new()
	b.icon = UiKit.pictogram(kind, UiKit.px(18), UiKit.TEAL)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(UiKit.px(38), UiKit.px(38))
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func():
		Sfx.play("ui_click")
		cb.call())
	return b


func _select_good(id: String) -> void:
	if _m_sel == id:
		return
	_m_sel = id
	_m_restyle()
	_market_footer_refresh()


func _set_qty(id: String, v: int, move_slider := true) -> void:
	if not _m_rows.has(id):
		return
	var sl: HSlider = _m_rows[id][1]
	var cap := int(sl.max_value) if sl.editable else 0
	if v > cap and move_slider:
		# + at the cap: say what stops it (money, hold space, stock) instead of just not moving
		Game.notify(_limit_text(int(Game.state["system"]), id, true), "warn")
	v = clampi(v, 0, cap)
	_m_qty[id] = v
	(_m_rows[id][2] as Label).text = str(v)
	if move_slider and int(sl.value) != v:
		sl.set_value_no_signal(v)
	_m_sel = id
	_m_restyle()
	_market_footer_refresh()


func _m_restyle() -> void:
	for id in _m_rows:
		var pc: PanelContainer = _m_rows[id][0]
		var on: bool = id == _m_sel
		var st := UiKit.glow_style(Color(0.16, 0.08, 0.02, 0.9), UiKit.ORANGE, 2, 6, 0.45) if on else \
			UiKit.panel_style(Color(0.02, 0.08, 0.11, 0.55), Color(UiKit.TEAL, 0.22), 1, 6)
		st.content_margin_top = 4
		st.content_margin_bottom = 4
		pc.add_theme_stylebox_override("panel", st)


func _market_footer(sid: int, ru: bool) -> void:
	# the hold gauge
	var cp := PanelContainer.new()
	cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cv := UiKit.vbox(4)
	cp.add_child(cv)
	var ch := UiKit.hbox(8)
	var bi := TextureRect.new()
	bi.texture = UiKit.pictogram("box", UiKit.px(24), UiKit.TEAL)
	bi.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ch.add_child(bi)
	var ct := UiKit.label("ТРЮМ" if ru else "CARGO HOLD", 18, UiKit.TEXT)
	ct.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(ct)
	ch.add_child(UiKit.label("%d / %d %s" % [Game.cargo_used(), int(Game.stat("cargo")), "т" if ru else "t"], 18, UiKit.TEAL))
	cv.add_child(ch)
	var gauge := Control.new()
	gauge.custom_minimum_size = Vector2(UiKit.px(170), UiKit.px(16))
	gauge.draw.connect(func():
		UiKit.bar(gauge, Rect2(Vector2.ZERO, gauge.size), float(Game.cargo_used()) / maxf(Game.stat("cargo"), 1.0), UiKit.TEAL, 16))
	cv.add_child(gauge)
	_f_limit = UiKit.label("", 14, UiKit.DIM)
	_f_limit.clip_text = true
	cv.add_child(_f_limit)
	footer.add_child(cp)
	# the deal
	var tp := PanelContainer.new()
	tp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tv := UiKit.vbox(0)
	tp.add_child(tv)
	_f_total = UiKit.label("", 17, UiKit.TEXT)
	_f_total.clip_text = true
	tv.add_child(_f_total)
	_f_cost = UiKit.label("", 15, UiKit.DIM)
	_f_cost.clip_text = true
	tv.add_child(_f_cost)
	footer.add_child(tp)
	_f_buy = UiKit.big_button("КУПИТЬ" if ru else "BUY", func(): _trade(true), UiKit.TEAL, "cart", 24)
	_f_sell = UiKit.big_button("ПРОДАТЬ" if ru else "SELL", func(): _trade(false), UiKit.ORANGE, "coins", 24)
	for b in [_f_buy, _f_sell]:
		b.custom_minimum_size.x = UiKit.px(150)
		footer.add_child(b)
	footer.visible = true
	# 0.2.50: nothing focusable lies right of a row's "+", so the D-pad's right went nowhere: it leads to the deal
	for id in _m_rows:
		var pl: Control = _m_rows[id][3]
		if is_instance_valid(pl):
			pl.focus_neighbor_right = pl.get_path_to(_f_buy)
	_market_footer_refresh()


func _market_footer_refresh() -> void:
	if _f_total == null or not is_instance_valid(_f_total) or _m_sel == "":
		return
	var ru := Game.lang() == "ru"
	var sid := int(Game.state["system"])
	var id := _m_sel
	var q := int(_m_qty.get(id, 0))
	var have := int(Game.state["cargo"].get(id, 0))
	var illegal := Game.is_illegal(sid, id)
	var nb := mini(q, _max_buy(sid, id))
	var ns := mini(q, have)
	var unit_s := Game.black_price(sid, id) if illegal else Game.sell_price(sid, id)
	var g := {}
	for e in Game.economy.get("goods", []):
		if str(e["id"]) == id:
			g = e
	_f_total.text = "%s · %d %s" % [Game.name_of(g), q, "т" if ru else "t"]
	_f_total.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_f_cost.text = ("купить −%s
продать +%s" if ru else "buy −%s
sell +%s") % [UiKit.money(nb * Game.buy_price(sid, id)), UiKit.money(ns * unit_s)]
	if _f_limit and is_instance_valid(_f_limit):
		var lim := _buy_limit(sid, id)
		_f_limit.text = _limit_text(sid, id, false)
		_f_limit.add_theme_color_override("font_color", UiKit.ORANGE if lim[1] in ["cash", "hold", "illegal"] else UiKit.DIM)
	_f_buy.disabled = nb <= 0
	_f_sell.disabled = ns <= 0
	_f_buy.text = ("КУПИТЬ %d" if ru else "BUY %d") % nb if nb > 0 else ("КУПИТЬ" if ru else "BUY")
	_f_sell.text = ("ПРОДАТЬ %d" if ru else "SELL %d") % ns if ns > 0 else ("ПРОДАТЬ" if ru else "SELL")


func _trade(buying: bool) -> void:
	var id := _m_sel
	if id == "":
		return
	var q := int(_m_qty.get(id, 0))
	if buying:
		Game.buy(id, q)
	else:
		Game.sell(id, mini(q, int(Game.state["cargo"].get(id, 0))))
	Game.rumble(0.25, 0.06)
	_m_qty.erase(id)   # the next default: what is left in the hold, or 10
	show_tab("market")


func _has_banned(sid: int) -> bool:
	for g in Game.economy.get("goods", []):
		if Game.is_illegal(sid, str(g["id"])):
			return true
	return false


# ------------------------------------------------------------------ shipyard
var _y_sec := "upgrades"   # the shipyard's section: upgrades, ships, paint (0.2.40)
const YARD_SECS := [["upgrades", "Улучшения", "Upgrades", "wrench"], ["ships", "Корабли", "Ships", "ship"], ["paint", "Окраска", "Paint", "brush"]]
## title ru, title en, what it does ru, en, unit ru, en
const UPG := {
	"engine": ["Двигатель", "Engine", "Тяга и скорость", "Thrust and top speed", "м/с", "m/s"],
	"thrusters": ["Маневровые", "Thrusters", "Скорость поворота", "Turn rate", "×", "×"],
	"hyperdrive": ["Гипердвигатель", "Hyperdrive", "Дальность прыжка", "Jump range", "св. лет", "ly"],
	"shields": ["Щиты", "Shields", "Защита корабля", "Ship protection", "", ""],
	"hull": ["Броня корпуса", "Hull armour", "Прочность корпуса", "Hull strength", "", ""],
	"energy": ["Генератор", "Generator", "Запас энергии", "Energy store", "", ""],
	"laser": ["Лазерные пушки", "Laser cannons", "Основное оружие: урон", "Primary weapon: damage", "×", "×"],
	"cooling": ["Охлаждение", "Cooling", "Лазер греется медленнее", "Lasers heat up slower", "×", "×"],
	"missiles": ["Ракетная подвеска", "Missile rack", "Самонаводящиеся ракеты", "Homing missiles", "шт", ""],
	"cargo": ["Трюм", "Cargo hold", "Вместимость", "Cargo capacity", "т", "t"],
	"docking_computer": ["Стыковочный компьютер", "Docking computer", "Автостыковка с 20 км", "Auto-docking from 20 km", "", ""],
	"scanner": ["Сканер цен", "Price scanner", "Цены соседей на карте", "Neighbour prices on the map", "", ""],
}


## The shipyard (0.2.40, after concept/ui/shipyard.png): section chips; Upgrades - the ship on a holo pad and a card per
## upgrade (painted icon, level bar, value now -> next, price, a big Upgrade); Ships and Paint as before; the ship's
## stats pinned underneath, with the gain the upgrades give.
func _shipyard() -> void:
	var ru := Game.lang() == "ru"
	var head := UiKit.hbox(14)
	head.add_child(UiKit.label("ВЕРФЬ" if ru else "SHIPYARD", 30, UiKit.TEXT))
	var sn := UiKit.label(Game.name_of(Game.SHIPS[Game.state["ship"]]), 20, UiKit.ORANGE)
	sn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(sn)
	content.add_child(head)
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", UiKit.px(8))
	chips.add_theme_constant_override("v_separation", UiKit.px(6))
	for c in YARD_SECS:
		var on: bool = _y_sec == c[0]
		var key: String = c[0]
		var b := UiKit.button(c[1] if ru else c[2], func():
			_y_sec = key
			_sc.scroll_vertical = 0
			show_tab("shipyard"), 18)
		b.icon = UiKit.pictogram(c[3], UiKit.px(20), Color(1, 0.85, 0.6) if on else UiKit.TEAL)
		b.custom_minimum_size = Vector2(UiKit.px(150), UiKit.px(42))
		if on:
			b.add_theme_stylebox_override("normal", UiKit.glow_style(Color(0.35, 0.15, 0.02, 0.95), UiKit.ORANGE, 2, 6, 0.4))
			b.add_theme_color_override("font_color", Color(1, 0.9, 0.75))
		chips.add_child(b)
	content.add_child(chips)
	match _y_sec:
		"ships": _ships(ru)
		"paint": _paints(ru)
		_: _upgrades(ru)
	_yard_footer(ru)


func _upgrades(ru: bool) -> void:
	# the ship on its holo pad, what it is, and the note that upgrades move with the pilot
	var hero := PanelContainer.new()
	hero.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.01, 0.05, 0.08, 0.75), Color(UiKit.TEAL, 0.6), 2, 12, 0.2))
	var hh := UiKit.hbox(16)
	hero.add_child(hh)
	var sid: String = Game.state.get("ship", "sparrow")
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(UiKit.px(300), UiKit.px(150))
	pad.draw.connect(func():
		var c := Vector2(pad.size.x * 0.5, pad.size.y * 0.8)
		var g := UiKit.glow_texture()
		pad.draw_texture_rect(g, Rect2(c - Vector2(pad.size.x * 0.5, pad.size.y * 0.3), Vector2(pad.size.x, pad.size.y * 0.6)), false, Color(UiKit.TEAL, 0.55))
		for k in 3:
			var rx := pad.size.x * (0.42 - k * 0.1)
			var pts := PackedVector2Array()
			for i in 49:
				var an := i * TAU / 48.0
				pts.append(c + Vector2(cos(an) * rx, sin(an) * rx * 0.18))
			pad.draw_polyline(pts, Color(UiKit.TEAL, 0.8 - k * 0.2), 2.0, true))
	var tr := TextureRect.new()
	var path := "res://assets/ui/ships/%s.png" % sid
	if ResourceLoader.exists(path):
		tr.texture = load(path)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	UiKit.full(tr)
	tr.offset_bottom = -UiKit.px(14)
	tr.mouse_filter = Control.MOUSE_FILTER_STOP
	tr.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tr.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and not _fdrag:
			open_ship_look.call_deferred(sid))
	pad.add_child(tr)
	hh.add_child(pad)
	var hv := UiKit.vbox(6)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	var nm := UiKit.label(Game.name_of(Game.SHIPS[sid]).to_upper(), 28, UiKit.ORANGE)
	nm.add_theme_font_override("font", UiKit.bold())
	hv.add_child(nm)
	hv.add_child(_note(str(Game.SHOP.get(sid, {}).get("role_ru" if ru else "role_en", "")), 16, UiKit.DIM))
	hv.add_child(_note("Улучшения — ваши навсегда: они переходят на любой новый корабль." if ru else
		"Upgrades are yours for good: they move to any new ship.", 16, UiKit.TEAL))
	var lb := UiKit.button("Осмотреть 3D" if ru else "Look in 3D", func(): open_ship_look(sid), 18, 64)
	lb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	hv.add_child(lb)
	hh.add_child(hv)
	content.add_child(hero)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", UiKit.px(10))
	grid.add_theme_constant_override("v_separation", UiKit.px(10))
	content.add_child(grid)
	for u in Game.economy.get("upgrades", []):
		grid.add_child(_upgrade_card(u, ru))
	grid.add_child(_missile_card(ru))


func _upgrade_card(u: Dictionary, ru: bool) -> Control:
	var id := str(u["id"])
	var lv := Game.upgrade_level(id)
	var levels: Array = u["levels"]
	var top := levels.size() - 1
	var maxed := lv >= top
	var nxt: Dictionary = levels[mini(lv + 1, top)]
	var price := int(nxt["price"])
	var meta: Array = UPG.get(id, [id, id, "", "", "", ""])
	var unit: String = meta[4] if ru else meta[5]
	var on_off := top == 1
	var val := ""
	if on_off:
		val = ("установлен" if ru else "installed") if maxed else ("нет" if ru else "none")
	else:
		val = _num(levels[lv]["value"]) + ("" if maxed else " → " + _num(nxt["value"])) + ((" " + unit) if unit != "" and unit != "×" else "")
		if unit == "×":
			val = "×" + val.replace(" → ", " → ×")
	var card := _yard_card(maxed)
	card.name = "Upg_" + id
	var v := UiKit.vbox(6)
	card.add_child(v)
	var h := UiKit.hbox(12)
	v.add_child(h)
	var ic := TextureRect.new()
	var ip := "res://assets/ui/upgrades/%s.png" % id
	if ResourceLoader.exists(ip):
		ic.texture = load(ip)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(UiKit.px(76), UiKit.px(76))
	h.add_child(ic)
	var tv := UiKit.vbox(3)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	var t := UiKit.label(str(meta[0] if ru else meta[1]).to_upper(), 19, UiKit.TEXT)
	t.add_theme_font_override("font", UiKit.bold())
	t.clip_text = true
	tv.add_child(t)
	var sub := UiKit.label(str(meta[2] if ru else meta[3]), 15, UiKit.DIM)
	sub.clip_text = true
	tv.add_child(sub)
	var ph := UiKit.hbox(8)
	ph.add_child(_level_bar(lv, top))
	ph.add_child(UiKit.label(("Ур. %d/%d" if ru else "Lv %d/%d") % [lv, top], 15, UiKit.TEXT))
	tv.add_child(ph)
	var vl := UiKit.label(val, 16, UiKit.TEAL)
	vl.clip_text = true
	tv.add_child(vl)
	var bh := UiKit.hbox(8)
	v.add_child(bh)
	if maxed:
		var ml := UiKit.label(("✓ МАКСИМУМ" if ru else "✓ MAXED") if not on_off else ("✓ УСТАНОВЛЕН" if ru else "✓ INSTALLED"), 17, UiKit.GREEN)
		ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		bh.add_child(ml)
	else:
		bh.add_child(_price_tag(price))
		var b := UiKit.big_button(("УСТАНОВИТЬ" if ru else "INSTALL") if on_off else ("УЛУЧШИТЬ" if ru else "UPGRADE"), func():
			_buy_upgrade(id, price)
			show_tab(tab), UiKit.ORANGE, "jump", 17)
		b.custom_minimum_size = Vector2(UiKit.px(150), UiKit.px(42))
		b.disabled = int(Game.state["cash"]) < price
		b.set_meta("upgrade", id)
		bh.add_child(b)
	return card


func _missile_card(ru: bool) -> Control:
	var slots := int(Game.stat("missile_slots"))
	var have := int(Game.state.get("missiles", 0))
	var mp := int(Game.economy["services"]["missile_cr"])
	var fill := mini(slots - have, int(Game.state["cash"]) / maxi(mp, 1))
	var card := _yard_card(false)
	var v := UiKit.vbox(6)
	card.add_child(v)
	var h := UiKit.hbox(12)
	v.add_child(h)
	var ic := TextureRect.new()
	ic.texture = load("res://assets/ui/upgrades/missiles.png") if ResourceLoader.exists("res://assets/ui/upgrades/missiles.png") else null
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(UiKit.px(76), UiKit.px(76))
	h.add_child(ic)
	var tv := UiKit.vbox(3)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	var t := UiKit.label(("РАКЕТЫ" if ru else "MISSILES"), 19, UiKit.TEXT)
	t.add_theme_font_override("font", UiKit.bold())
	tv.add_child(t)
	tv.add_child(UiKit.label("Боезапас подвески" if ru else "Rack ammunition", 15, UiKit.DIM))
	var ph := UiKit.hbox(8)
	ph.add_child(_level_bar(have, maxi(slots, 1)))
	ph.add_child(UiKit.label("%d / %d" % [have, slots], 15, UiKit.TEXT))
	tv.add_child(ph)
	if slots == 0:
		tv.add_child(_note("Сначала купите ракетную подвеску." if ru else "Buy a missile rack first.", 15, UiKit.DIM))
	var bh := UiKit.hbox(8)
	v.add_child(bh)
	bh.add_child(_price_tag(mp, "за шт." if ru else "each"))
	bh.add_child(_small("+1", func(): _buy_missile(mp), have < slots and int(Game.state["cash"]) >= mp))
	bh.add_child(_small(("Все (+%d)" if ru else "Fill (+%d)") % maxi(fill, 0), func(): _buy_missile(mp, fill), fill > 1))
	return card


func _yard_card(done: bool) -> PanelContainer:
	var pc := PanelContainer.new()
	var st := UiKit.glow_style(Color(0.02, 0.07, 0.1, 0.88), Color(UiKit.GREEN, 0.55) if done else Color(UiKit.TEAL, 0.7), 2, 10, 0.18)
	st.set_content_margin_all(UiKit.px(10))
	pc.add_theme_stylebox_override("panel", st)
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return pc


## Segments like the concept's level bar: lit (teal) up to the level, dark after.
func _level_bar(lv: int, top: int) -> Control:
	var c := Control.new()
	var n := maxi(top, 1)
	c.custom_minimum_size = Vector2(UiKit.px(minf(18.0 * n, 110.0)), UiKit.px(14))
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.draw.connect(func():
		var gap := 3.0
		var w := (c.size.x - gap * (n - 1)) / n
		for k in n:
			var x := k * (w + gap)
			var pts := PackedVector2Array([Vector2(x + 3, 0), Vector2(x + w, 0), Vector2(x + w - 3, c.size.y), Vector2(x, c.size.y)])
			c.draw_colored_polygon(pts, Color(0.45, 0.95, 1.0) if k < lv else Color(1, 1, 1, 0.12)))
	return c


func _price_tag(price: int, suffix := "") -> Control:
	var h := UiKit.hbox(6)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ic := TextureRect.new()
	ic.texture = UiKit.pictogram("coins", UiKit.px(22), Color(1.0, 0.82, 0.3))
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var l := UiKit.label(UiKit.money(price) + ((" " + suffix) if suffix != "" else ""), 18, Color(1.0, 0.84, 0.35))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h


## What the current ship can do with the upgrades, and how much the upgrades add (the concept's bottom bar).
func _yard_footer(ru: bool) -> void:
	var tiles := [
		["gauge", "СКОРОСТЬ" if ru else "SPEED", "speed", "%d " + ("м/с" if ru else "m/s")],
		["shield", "ЩИТ / КОРПУС" if ru else "SHIELD / HULL", "shield", ""],
		["box", "ТРЮМ" if ru else "CARGO", "cargo", "%d " + ("т" if ru else "t")],
		["jump", "ПРЫЖОК" if ru else "JUMP", "jump", "%.0f " + Game.t("ly")],
	]
	var base := _stats_bare()
	for tdef in tiles:
		var key: String = tdef[2]
		var now := Game.stat(key)
		var txt := ""
		var gain := 0.0
		if key == "shield":
			txt = "%d / %d" % [int(Game.stat("shield")), int(Game.stat("hull"))]
			gain = (Game.stat("shield") + Game.stat("hull")) / maxf(float(base["shield"]) + float(base["hull"]), 1.0) - 1.0
		else:
			txt = str(tdef[3]) % now
			gain = now / maxf(float(base[key]), 0.001) - 1.0
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.01, 0.05, 0.08, 0.9), Color(UiKit.TEAL, 0.6), 2, 8, 0.15))
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h := UiKit.hbox(10)
		pc.add_child(h)
		var ic := TextureRect.new()
		ic.texture = UiKit.pictogram(tdef[0], UiKit.px(30), UiKit.TEAL)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
		var v := UiKit.vbox(0)
		v.add_child(UiKit.label(tdef[1], 13, UiKit.DIM))
		var vh := UiKit.hbox(6)
		vh.add_child(UiKit.label(txt, 18, UiKit.TEXT))
		if gain > 0.005:
			vh.add_child(UiKit.label("+%d%%" % roundi(gain * 100.0), 15, UiKit.GREEN))
		v.add_child(vh)
		h.add_child(v)
		footer.add_child(pc)
	footer.visible = true


## The ship's stats with no upgrades at all (to show what the upgrades add).
func _stats_bare() -> Dictionary:
	var keep: Dictionary = Game.state.get("upgrades", {})
	Game.state["upgrades"] = {}
	var out := {}
	for k in ["speed", "shield", "hull", "cargo", "jump"]:
		out[k] = Game.stat(k)
	Game.state["upgrades"] = keep
	return out


# ------------------------------------------------------------------ paint schemes (0.2.34)
## Swatches: the hull colour with a livery stripe, the name, and Buy / Apply / "On the ship". A scheme is bought
## once and fits every ship. "Look in 3D" shows the current ship in it.
func _paints(ru: bool) -> void:
	var cur := Game.paint()
	var head := UiKit.hbox(12)
	var t := UiKit.label("Окраска" if ru else "Paint", 22, UiKit.ORANGE)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(UiKit.button("Осмотреть 3D" if ru else "Look in 3D", func(): open_ship_look(str(Game.state.get("ship", "sparrow"))), 18, 64))
	content.add_child(head)
	content.add_child(_note("Купленная окраска остаётся вашей и подходит к любому кораблю." if ru else "A scheme you buy stays yours and fits any ship.", 16, UiKit.DIM))
	# a grid, not a flow container: in a scroll area a flow container keeps its first (too wide) width
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", UiKit.px(8))
	grid.add_theme_constant_override("v_separation", UiKit.px(8))
	content.add_child(grid)
	for id in Game.PAINT_ORDER:
		var card := _paint_card(id, cur, ru)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)


func _paint_card(id: String, cur: String, ru: bool) -> Control:
	var pd: Dictionary = Game.PAINTS[id]
	var on := id == cur
	var owned := Game.owns_paint(id)
	var pc := PanelContainer.new()
	pc.name = "Paint_" + id
	pc.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.16, 0.08, 0.02, 0.88) if on else Color(0.02, 0.07, 0.1, 0.88), UiKit.ORANGE if on else Color(UiKit.TEAL, 0.6), 2, 8, 0.35 if on else 0.12))
	var v := UiKit.vbox(4)
	pc.add_child(v)
	var sw := Control.new()
	sw.custom_minimum_size = Vector2(UiKit.px(120), UiKit.px(42))
	var hull: Color = pd.get("hull", Color(0.84, 0.8, 0.74))
	var liv: Color = pd.get("livery", Color(0.9, 0.42, 0.12))
	sw.draw.connect(func():
		var r := Rect2(Vector2.ZERO, sw.size)
		sw.draw_rect(r, hull)
		sw.draw_rect(Rect2(0, r.size.y * 0.42, r.size.x, r.size.y * 0.22), liv)
		sw.draw_rect(Rect2(r.size.x * 0.7, 0, r.size.x * 0.08, r.size.y), liv)
		sw.draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0))
	v.add_child(sw)
	v.add_child(UiKit.label(str(pd["name_ru" if ru else "name_en"]), 18, UiKit.ORANGE if on else UiKit.TEXT))
	if on:
		v.add_child(UiKit.label("✓ на корабле" if ru else "✓ on the ship", 16, UiKit.GREEN))
	elif owned:
		v.add_child(_small("Нанести" if ru else "Apply", func(): Game.choose_paint(id)))
	elif bool(pd.get("gift", false)):
		var gl := UiKit.label("Подарок — ищите на Авроре" if ru else "A gift - look for it at Aurora", 14, Easter.COL)
		gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(gl)
	else:
		var pr := int(pd["price"])
		v.add_child(_small(UiKit.money(pr), func(): Game.choose_paint(id), int(Game.state["cash"]) >= pr))
	return pc


# ------------------------------------------------------------------ ships for sale
## The ship market: a card per ship with a picture, its role, the stats it would have with your upgrades, and the price
## after the part exchange of the current ship. Above the cards: how far the next ship is.
func _ships(ru: bool) -> void:
	var cur: String = Game.state.get("ship", "sparrow")
	var credit := _trade_in(cur)
	var cash := int(Game.state["cash"])
	var goal := ""
	for id in Game.SHOP_ORDER:
		var net := int(Game.SHOP[id]["price"]) - credit
		if id != cur and Game.SHOP_ORDER.find(id) > Game.SHOP_ORDER.find(cur) and net > cash:
			goal = ("До «%s» осталось %s" if ru else "%s: %s to go") % [Game.name_of(Game.SHIPS[id]), UiKit.money(net - cash)]
			break
	content.add_child(UiKit.label("Корабли" if ru else "Ships", 22, UiKit.ORANGE))
	content.add_child(_note((("Ваш корабль возьмут в зачёт за %s. " if ru else "Your ship is taken in part exchange for %s. ") % UiKit.money(credit)) + goal, 16, UiKit.TEAL))
	for id in _ship_ids():
		content.add_child(_ship_card(id, cur, credit, ru))


## The ships on sale, plus the player's own if the yard no longer sells it (Mule, Wanderer from 0.2.23).
func _ship_ids() -> Array:
	var ids: Array = Game.SHOP_ORDER.duplicate()
	var cur: String = Game.state.get("ship", "sparrow")
	if not cur in ids:
		ids.push_front(cur)
	return ids


## "hold 32 t · shield/hull 182/182 · ..." for a ship with the player's upgrades.
func _ship_line(id: String, ru: bool) -> String:
	var guns := int(Game.SHIPS[id].get("lasers", 1))
	var dps := float(Game.SHIPS[id]["laser_dmg"]) * guns * Game.stat("laser_mult")
	return "%s %d %s · %s %d/%d · %s %d · %s %.0f %s · %s %d, %s %.0f · %s %d" % [
		"трюм" if ru else "hold", int(Game.stat_for(id, "cargo")), "т" if ru else "t",
		"щит/корпус" if ru else "shield/hull", int(Game.stat_for(id, "shield")), int(Game.stat_for(id, "hull")),
		"скорость" if ru else "speed", int(Game.stat_for(id, "speed")),
		"прыжок" if ru else "jump", Game.stat_for(id, "jump"), Game.t("ly"),
		"пушки" if ru else "guns", guns, "залп" if ru else "volley", dps,
		"ракет" if ru else "missiles", int(Game.stat_for(id, "missile_slots"))]


func _price_text(id: String, credit: int, ru: bool) -> String:
	var net := int(Game.SHOP[id]["price"]) - credit
	var txt := UiKit.money(int(Game.SHOP[id]["price"]))
	if net >= 0:
		txt += ("  (−%s в зачёт = %s)" if ru else "  (-%s exchange = %s)") % [UiKit.money(credit), UiKit.money(net)]
	else:   # a cheaper ship: the yard pays the difference
		txt += ("  (вам доплатят %s)" if ru else "  (you get %s back)") % UiKit.money(-net)
	return txt


func _trade_in(id: String) -> int:
	return int(float(Game.SHOP.get(id, {}).get("price", 0)) * Game.TRADE_IN)


func _ship_card(id: String, cur: String, credit: int, ru: bool) -> Control:
	var sh: Dictionary = Game.SHOP[id]
	var mine := id == cur
	var pc := PanelContainer.new()
	var sb := UiKit.glow_style(Color(0.16, 0.08, 0.02, 0.88) if mine else Color(0.02, 0.07, 0.1, 0.88), UiKit.ORANGE if mine else Color(UiKit.TEAL, 0.7), 2, 10, 0.3 if mine else 0.15)
	sb.set_content_margin_all(UiKit.px(10))
	pc.add_theme_stylebox_override("panel", sb)
	var h := UiKit.hbox(12)
	pc.add_child(h)
	var tr := TextureRect.new()
	var path := "res://assets/ui/ships/%s.png" % id
	if ResourceLoader.exists(path):
		tr.texture = load(path)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(UiKit.px(224), UiKit.px(126))
	h.add_child(tr)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var title := Game.name_of(Game.SHIPS[id]) + ("  —  ваш корабль" if mine and ru else ("  -  your ship" if mine else ""))
	var tl := UiKit.label(title, 22, UiKit.ORANGE if mine else UiKit.TEXT)
	tl.add_theme_font_override("font", UiKit.bold())
	v.add_child(tl)
	v.add_child(_note(str(sh["role_ru" if ru else "role_en"]), 16, UiKit.DIM))
	var line := _ship_line(id, ru)
	v.add_child(_note(line, 16, UiKit.TEAL))
	# the price on its own line: in one row with the buttons it pushed the card wider than the panel
	if mine:
		v.add_child(_note(("Сдать в зачёт: %s" if ru else "Part exchange: %s") % UiKit.money(credit), 18, UiKit.DIM))
	else:
		v.add_child(_note(_price_text(id, credit, ru), 18, UiKit.ORANGE))
	var hb := UiKit.hbox(12)
	v.add_child(hb)
	hb.add_child(UiKit.button("Осмотреть 3D" if ru else "Look in 3D", func(): open_ship_look(id), 18, 64))
	if not mine:
		var net := int(sh["price"]) - credit
		var why := _ship_blocker(id, net, ru)
		var b := UiKit.big_button(("КУПИТЬ" if ru else "BUY") if why == "" else why, func():
			_buy_ship(id, net)
			show_tab(tab), UiKit.ORANGE, "cart" if why == "" else "", 17)
		b.custom_minimum_size = Vector2(UiKit.px(150), UiKit.px(42))
		b.disabled = why != ""
		hb.add_child(b)
	# the picture opens the 3D look too
	tr.mouse_filter = Control.MOUSE_FILTER_STOP
	tr.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tr.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and not _fdrag:
			open_ship_look.call_deferred(id))
	return pc


# ------------------------------------------------------------------ 3D look at a ship
var look: Control           # the overlay, while open
var look_view: ShipViewer
var _look_id := ""
var _look_title: Label
var _look_role: Label
var _look_line: Label
var _look_price: Label
var _look_buy: Button


## A full-screen look at a ship from the yard: the real model turning under a nebula sky, drag to turn, wheel / pinch /
## +- to zoom, ‹ › for the next ship, Buy right there. Esc / B / Back closes it.
func open_ship_look(id: String) -> void:
	var ru := Game.lang() == "ru"
	if look == null or not is_instance_valid(look):
		look = Control.new()
		look.name = "ShipLook"
		look.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(look)
		look.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var bg := ColorRect.new()
		bg.color = Color(0.0, 0.01, 0.02, 1.0)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		look.add_child(bg)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var m := MarginContainer.new()
		var ins := UiKit.safe_insets(self)
		for side in ["left", "top", "right", "bottom"]:
			m.add_theme_constant_override("margin_" + side, UiKit.px(14))
		m.add_theme_constant_override("margin_left", UiKit.px(14) + int(ins.x))
		m.add_theme_constant_override("margin_right", UiKit.px(14) + int(ins.z))
		look.add_child(m)
		m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var v := UiKit.vbox(6)
		m.add_child(v)
		var top := UiKit.hbox(12)
		v.add_child(top)
		_look_title = UiKit.label("", 28, UiKit.ORANGE)
		_look_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(_look_title)
		top.add_child(UiKit.button("✕  " + ("Закрыть" if ru else "Close"), close_ship_look, 20, 120))
		_look_role = UiKit.label("", 18, UiKit.DIM)
		v.add_child(_look_role)
		look_view = ShipViewer.new()
		look_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		look_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(look_view)
		_look_line = UiKit.label("", 17, UiKit.TEAL)
		_look_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(_look_line)
		var bot := UiKit.hbox(10)
		v.add_child(bot)
		bot.add_child(UiKit.button("‹", func(): _look_step(-1), 26, 64))
		bot.add_child(UiKit.button("−", func(): look_view.zoom(1.15), 26, 56))
		bot.add_child(UiKit.button("+", func(): look_view.zoom(1.0 / 1.15), 26, 56))
		_look_price = UiKit.label("", 19, UiKit.ORANGE)
		_look_price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_look_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bot.add_child(_look_price)
		_look_buy = UiKit.accent_button("Купить" if ru else "Buy", _look_buy_pressed, 22)
		bot.add_child(_look_buy)
		bot.add_child(UiKit.button("›", func(): _look_step(1), 26, 64))
		v.add_child(UiKit.label("Тяните, чтобы повернуть · колесо или щипок — приближение" if ru else
			"Drag to turn · wheel or pinch to zoom", 14, UiKit.DIM))
	look.visible = true
	# the hangar behind the opaque overlay is not drawn while the look is open: the phone's GPU is all the ship's
	get_viewport().disable_3d = true
	if not visibility_changed.is_connected(_on_vis_changed):
		visibility_changed.connect(_on_vis_changed)
	_look_show(id)
	if _look_buy.visible and not _look_buy.disabled:
		_look_buy.grab_focus()
	else:
		(look.find_children("*", "Button", true, false)[0] as Button).grab_focus()


func _look_show(id: String) -> void:
	var ru := Game.lang() == "ru"
	_look_id = id
	var cur: String = Game.state.get("ship", "sparrow")
	var credit := _trade_in(cur)
	_look_title.text = Game.name_of(Game.SHIPS[id]) + ("  —  ваш корабль" if id == cur and ru else ("  -  your ship" if id == cur else ""))
	_look_role.text = str(Game.SHOP[id]["role_ru" if ru else "role_en"])
	_look_line.text = _ship_line(id, ru)
	look_view.show_ship(id, Game.paint())
	if id == cur:
		_look_price.text = ("Сдать в зачёт: %s" if ru else "Part exchange: %s") % UiKit.money(credit)
		_look_buy.visible = false
	else:
		var net := int(Game.SHOP[id]["price"]) - credit
		_look_price.text = _price_text(id, credit, ru)
		var why := _ship_blocker(id, net, ru)
		_look_buy.visible = true
		_look_buy.text = ("Купить" if ru else "Buy") if why == "" else why
		_look_buy.disabled = why != ""


func _look_step(d: int) -> void:
	var ids := _ship_ids()
	_look_show(ids[posmod(ids.find(_look_id) + d, ids.size())])


func _look_buy_pressed() -> void:
	var net := int(Game.SHOP[_look_id]["price"]) - _trade_in(Game.state.get("ship", "sparrow"))
	if _ship_blocker(_look_id, net, Game.lang() == "ru") != "":
		return
	_buy_ship(_look_id, net)
	_look_show(_look_id)
	show_tab(tab)


func _look_open() -> bool:
	return look != null and is_instance_valid(look) and look_view != null


func _on_vis_changed() -> void:
	if not visible and _look_open():
		close_ship_look()


func close_ship_look() -> void:
	if look and is_instance_valid(look):
		look.queue_free()
	look = null
	look_view = null
	get_viewport().disable_3d = false
	show_tab(tab)
	focus_default()


func _unhandled_input(e: InputEvent) -> void:
	if look and is_instance_valid(look) and visible and (e.is_action_pressed("ui_cancel") or e.is_action_pressed("pause") or e.is_action_pressed("back")):
		get_viewport().set_input_as_handled()
		close_ship_look()


func _ship_blocker(id: String, net: int, ru: bool) -> String:
	if int(Game.state["cash"]) < net:
		return "Не хватает денег" if ru else "Not enough cash"
	if Game.cargo_used() > int(Game.stat_for(id, "cargo")):
		return "Освободите трюм" if ru else "Empty the hold"
	return ""


func _buy_ship(id: String, net: int) -> void:
	if _ship_blocker(id, net, Game.lang() == "ru") != "":
		return
	Game.add_cash(-net)
	Game.state["ship"] = id
	var owned: Array = Game.state.get("ships_owned", ["sparrow"])
	if not id in owned:
		owned.append(id)
	Game.state["ships_owned"] = owned
	Game.state["hull"] = Game.stat("hull")
	Game.state["fuel_ly"] = minf(float(Game.state["fuel_ly"]), Game.stat("jump"))
	Game.state["missiles"] = mini(int(Game.state.get("missiles", 0)), int(Game.stat("missile_slots")))
	World.inst.swap_player_ship()
	Sfx.play("ui_buy")
	Game.notify(("Новый корабль: «%s»! Улучшения перенесены." if Game.lang() == "ru" else "New ship: %s! Your upgrades moved over.") %
		Game.name_of(Game.SHIPS[id]), "reward")
	Game.save_game()


## 220.0 -> "220", 1.35 -> "1.35"
func _num(v) -> String:
	var f := float(v)
	return str(int(f)) if is_equal_approx(f, roundf(f)) else str(snappedf(f, 0.01))


func _buy_upgrade(id: String, price: int) -> void:
	if int(Game.state["cash"]) < price:
		return
	Game.add_cash(-price)
	Game.state["upgrades"][id] = Game.upgrade_level(id) + 1
	if id == "hyperdrive":
		Game.state["fuel_ly"] = minf(float(Game.state["fuel_ly"]), Game.stat("jump"))
	if id == "hull":
		Game.state["hull"] = Game.stat("hull")
	Sfx.play("ui_buy")
	World.inst.player.refresh_stats()
	Game.save_game()


func _buy_missile(price: int, n := 1) -> void:
	n = mini(n, int(Game.stat("missile_slots")) - int(Game.state.get("missiles", 0)))
	if n <= 0 or int(Game.state["cash"]) < price * n:
		return
	Game.add_cash(-price * n)
	Game.state["missiles"] = int(Game.state.get("missiles", 0)) + n
	World.inst.player.missiles = int(Game.state["missiles"])
	Sfx.play("ui_buy")


# ------------------------------------------------------------------ services
## 0.2.44, after a ChatGPT concept: the dock chief's header, a "service all" strip with the launch checklist and the
## total, three cards (hull, fuel, missiles) with a drawing, the gauge and big buttons, and the price digest strip.
func _services() -> void:
	var ru := Game.lang() == "ru"
	var sv: Dictionary = Game.economy["services"]
	var cash := int(Game.state["cash"])
	content.add_child(_npc_header("res://assets/ui/portraits/mechanic.jpg", Game.t("services"),
		"Док станции: заделаем пробоины, зальём баки для гиперпрыжков и пополним ракеты перед вылетом." if ru else
		"The station dock: we patch the hull, fill the tanks for hyperspace jumps and reload missiles before you launch.",
		"tools", UiKit.ORANGE))
	var hull_max := Game.stat("hull")
	var hull := float(Game.state["hull"])
	var rate_h := float(sv["repair_cr_per_hull_point"])
	var missing := maxf(0.0, hull_max - hull)
	var rc := int(ceil(missing * rate_h)) if missing > 0.5 else 0
	var fuel_max := Game.stat("jump")
	var fuel := float(Game.state["fuel_ly"])
	var rate_f := float(sv["fuel_cr_per_ly"])
	var need := maxf(0.0, fuel_max - fuel)
	var fc := int(ceil(need * rate_f)) if need > 0.05 else 0
	var slots := int(Game.stat("missile_slots"))
	var have := int(Game.state.get("missiles", 0))
	var mp := int(sv["missile_cr"])
	var mc := maxi(0, slots - have) * mp
	var total := rc + fc + mc
	# --- service everything: the checklist, the total, one button
	var all_ok := total == 0
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.03, 0.09, 0.05, 0.9), UiKit.GREEN, 2, 9, 0.3) if all_ok else
		UiKit.glow_style(Color(0.2, 0.09, 0.02, 0.92), UiKit.ORANGE, 2, 9, 0.45))
	var sh := UiKit.hbox(14)
	strip.add_child(sh)
	var cv := UiKit.vbox(2)
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ccap := UiKit.label("ГОТОВНОСТЬ К ВЫЛЕТУ" if ru else "READY TO LAUNCH", 15, UiKit.GREEN if all_ok else Color(1, 0.75, 0.45))
	ccap.add_theme_font_override("font", UiKit.bold())
	cv.add_child(ccap)
	var checks := UiKit.hbox(18)
	checks.add_child(_check_chip("Корпус" if ru else "Hull", rc == 0))
	checks.add_child(_check_chip("Топливо" if ru else "Fuel", fc == 0))
	checks.add_child(_check_chip("Ракеты" if ru else "Missiles", mc == 0))
	cv.add_child(checks)
	sh.add_child(cv)
	sh.add_child(_vline(UiKit.GREEN if all_ok else UiKit.ORANGE))
	var tv := UiKit.vbox(0)
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tcap := UiKit.label(("КОРАБЛЬ ГОТОВ" if ru else "ALL SET") if all_ok else ("ОБСЛУЖИТЬ ВСЁ" if ru else "SERVICE ALL"), 15, UiKit.TEXT)
	tcap.add_theme_font_override("font", UiKit.bold())
	tv.add_child(tcap)
	tv.add_child(UiKit.label(("Можно лететь" if ru else "Clear to launch") if all_ok else UiKit.money(total), 26 if all_ok else 30,
		UiKit.GREEN if all_ok else GOLD))
	sh.add_child(tv)
	if not all_ok:
		var all_b := _dock_button(("Обслужить" if ru else "Service") if cash >= total else
			(("На все деньги · %s" if ru else "All I can afford · %s") % UiKit.money(cash)), func(): _service_all())
		all_b.disabled = cash <= 0
		all_b.custom_minimum_size.x = UiKit.px(220)
		all_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sh.add_child(all_b)
	content.add_child(strip)
	# --- the three cards
	var cards := UiKit.hbox(12)
	var hf := hull / maxf(hull_max, 1.0)
	var hcol := GOLD if hf > 0.33 else UiKit.RED
	if hf > 0.995:
		hcol = UiKit.GREEN
	var hb: Array = []
	if rc > 0:
		hb.append(_dock_button(("Починить · %s" if ru else "Repair · %s") % UiKit.money(rc), func(): _repair_by(missing, rc), cash >= rc))
		var pts := floorf(float(cash) / rate_h)
		if cash < rc and pts >= 1.0:
			hb.append(_small(("На %s · +%d ед." if ru else "%s · +%d pts") % [UiKit.money(int(ceil(pts * rate_h))), int(pts)],
				func(): _repair_by(pts, int(ceil(pts * rate_h)))))
	cards.add_child(_dock_card("hull", "Корпус" if ru else "Hull", "%d / %d" % [int(hull), int(hull_max)], hcol,
		("Без повреждений" if ru else "No damage") if rc == 0 else (("Пробоины: %d ед. · %s за единицу" if ru else "%d damage points · %s per point")
		% [int(ceil(missing)), UiKit.money(int(rate_h))]), hf, _gauge(hf, hcol), hb))
	var reach := _systems_within(fuel)
	var fb: Array = []
	if fc > 0:
		fb.append(_dock_button(("Заправить · %s" if ru else "Refuel · %s") % UiKit.money(fc), func(): _refuel_by(need, fc), cash >= fc))
		var ly := floorf(float(cash) / rate_f * 10.0) / 10.0
		if cash < fc and ly >= 0.1:
			fb.append(_small(("На %s · +%.1f св. лет" if ru else "%s · +%.1f ly") % [UiKit.money(int(ceil(ly * rate_f))), ly],
				func(): _refuel_by(ly, int(ceil(ly * rate_f)))))
	var fsub := ("В досягаемости: %d %s" if ru else "%d system%s in range now") % [reach, _plural_sys(reach) if ru else ("" if reach == 1 else "s")]
	if fc > 0:
		fsub += ("\nс полным баком: %d" if ru else "\n%d with a full tank") % _systems_within(fuel_max)
	var ff := fuel / maxf(fuel_max, 0.1)
	cards.add_child(_dock_card("fuel", "Топливо" if ru else "Fuel", "%.1f / %.0f" % [fuel, fuel_max], UiKit.TEAL,
		fsub, ff, _gauge(ff, UiKit.TEAL), fb, Game.t("ly")))
	var mb: Array = []
	if slots == 0:
		mb.append(_dock_button("Подвеска на верфи" if ru else "Racks: shipyard", func(): show_tab.call_deferred("shipyard")))
		cards.add_child(_dock_card("missile", "Ракеты" if ru else "Missiles", "—", UiKit.ORANGE,
			"Сначала купите ракетную подвеску на верфи" if ru else "Buy a missile rack at the shipyard first", 0.0, _missile_slots(0, 0), mb))
	else:
		var fill := mini(slots - have, cash / maxi(mp, 1))
		if have < slots:
			var row := UiKit.hbox(8)
			var one := _dock_button("+1 · %s" % UiKit.money(mp), func(): _buy_missile(mp), cash >= mp)
			row.add_child(one)
			if slots - have > 1:
				row.add_child(_dock_button(("Все +%d" if ru else "Fill +%d") % maxi(fill, 0), func(): _buy_missile(mp, fill), fill > 1))
			mb.append(row)
		cards.add_child(_dock_card("missile", "Ракеты" if ru else "Missiles", "%d / %d" % [have, slots], UiKit.ORANGE,
			("Подвеска полна" if ru else "Racks full") if have >= slots else (("%s за ракету" if ru else "%s per missile") % UiKit.money(mp)),
			float(have) / float(slots), _missile_slots(have, slots), mb))
	content.add_child(cards)
	# --- price digest
	var dc := int(sv["price_digest_cr"])
	var near := 0
	var sid := int(Game.state["system"])
	for sy in Game.galaxy.get("systems", []):
		if int(sy["id"]) != sid and Game.distance_ly(sid, int(sy["id"])) <= 12.0:
			near += 1
	var dp := PanelContainer.new()
	dp.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.02, 0.06, 0.1, 0.88), Color(UiKit.TEAL, 0.5), 2, 9))
	var dh := UiKit.hbox(14)
	dp.add_child(dh)
	var di := TextureRect.new()
	di.texture = UiKit.pictogram("chart", UiKit.px(52), UiKit.TEAL)
	di.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dh.add_child(di)
	dh.add_child(_vline(UiKit.TEAL))
	var dv := UiKit.vbox(0)
	dv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var dcap := UiKit.label("СВОДКА ЦЕН" if ru else "PRICE DIGEST", 17, UiKit.TEXT)
	dcap.add_theme_font_override("font", UiKit.bold())
	dv.add_child(dcap)
	dv.add_child(UiKit.label(UiKit.money(dc), 28, UiKit.TEAL))
	dh.add_child(dv)
	dh.add_child(_vline(UiKit.TEAL))
	var dn := _note(("Цены всех %d систем в пределах 12 св. лет появятся на карте галактики — видно, где что выгодно продать." if ru else
		"Prices of all %d systems within 12 ly go onto the galaxy map, so you can see where to sell.") % near, 15, UiKit.DIM)
	dn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dh.add_child(dn)
	var db := _dock_button(("Купить · %s" if ru else "Buy · %s") % UiKit.money(dc), func(): _digest(dc), cash >= dc)
	db.custom_minimum_size.x = UiKit.px(200)
	db.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dh.add_child(db)
	content.add_child(dp)


## A big orange dock button that rebuilds the tab after its action.
func _dock_button(text: String, cb: Callable, enabled := true) -> Button:
	var b := UiKit.big_button(text, func():
		cb.call()
		show_tab(tab), UiKit.ORANGE, "", 20)
	b.custom_minimum_size.y = UiKit.px(50)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = not enabled
	return b


## One item of the launch checklist: a green tick or an orange warning sign and its name.
func _check_chip(text: String, ok: bool) -> Control:
	var h := UiKit.hbox(6)
	var ic := TextureRect.new()
	ic.texture = UiKit.pictogram("check" if ok else "warn", UiKit.px(24), UiKit.GREEN if ok else UiKit.ORANGE)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var l := UiKit.label(text.to_upper(), 18, UiKit.TEXT if ok else Color(1, 0.85, 0.65))
	l.add_theme_font_override("font", UiKit.bold())
	h.add_child(l)
	return h


## A segmented gauge for a dock card.
func _gauge(frac: float, col: Color) -> Control:
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, UiKit.px(18))
	var f := clampf(frac, 0.0, 1.0)
	bar.draw.connect(func(): UiKit.bar(bar, Rect2(Vector2.ZERO, bar.size), f, col, 12))
	return bar


## The missile racks: one small missile per filled slot, a dashed empty frame per free one.
func _missile_slots(have: int, slots: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, UiKit.px(40) if slots > 0 else 0)
	c.draw.connect(func():
		if slots <= 0:
			return
		var per_row := mini(slots, 12)
		var rows := int(ceil(float(slots) / per_row))
		var cell := minf(c.size.x / per_row, c.size.y / rows * 1.6)
		var ch := c.size.y / rows
		var x0 := (c.size.x - cell * per_row) * 0.5
		for i in slots:
			var r := Rect2(x0 + (i % per_row) * cell + cell * 0.12, floorf(float(i) / per_row) * ch + ch * 0.08, cell * 0.76, ch * 0.84)
			if i < have:
				var cx := r.position.x + r.size.x * 0.5
				var w := r.size.x * 0.22
				var top := r.position.y
				var bot := r.end.y
				c.draw_colored_polygon(PackedVector2Array([Vector2(cx, top), Vector2(cx + w, top + r.size.y * 0.25),
					Vector2(cx + w, bot - r.size.y * 0.15), Vector2(cx + w * 2.0, bot), Vector2(cx - w * 2.0, bot),
					Vector2(cx - w, bot - r.size.y * 0.15), Vector2(cx - w, top + r.size.y * 0.25)]), UiKit.ORANGE)
			else:
				var dash := maxf(3.0, r.size.y / 7.0)
				var col := Color(UiKit.DIM, 0.7)
				for side in [[r.position, Vector2(r.end.x, r.position.y)], [Vector2(r.end.x, r.position.y), r.end],
						[r.end, Vector2(r.position.x, r.end.y)], [Vector2(r.position.x, r.end.y), r.position]]:
					c.draw_dashed_line(side[0], side[1], col, 1.5, dash)
				var m := r.get_center()
				var k := minf(r.size.x, r.size.y) * 0.18
				c.draw_line(m - Vector2(k, 0), m + Vector2(k, 0), col, 1.5)
				c.draw_line(m - Vector2(0, k), m + Vector2(0, k), col, 1.5))
	return c


## A dock card: a drawing (the hull, the tank, the missiles), a divider, the name and the big value, a line of detail,
## the gauge and the buttons (or a green "all good").
func _dock_card(kind: String, title: String, value: String, col: Color, sub: String, frac: float, gauge: Control, buttons: Array,
		unit := "") -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.02, 0.07, 0.11, 0.9), Color(col, 0.75), 2, 9, 0.2))
	var v := UiKit.vbox(8)
	pc.add_child(v)
	var top := UiKit.hbox(12)
	var art := Control.new()
	var s := float(UiKit.px(72))
	art.custom_minimum_size = Vector2(s, s)
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.draw.connect(_draw_dock_art.bind(art, kind, col, frac, s))
	top.add_child(art)
	top.add_child(_vline(col))
	var tv := UiKit.vbox(0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var th := UiKit.hbox(6)
	var tl := UiKit.label(title.to_upper(), 20, UiKit.TEXT)
	tl.add_theme_font_override("font", UiKit.bold())
	th.add_child(tl)
	if unit != "":
		var ul := UiKit.label(unit, 15, Color(col, 0.75))
		ul.size_flags_vertical = Control.SIZE_SHRINK_END
		th.add_child(ul)
	tv.add_child(th)
	tv.add_child(UiKit.label(value, 30, col))
	top.add_child(tv)
	v.add_child(top)
	var sl := UiKit.label(sub, 15, UiKit.DIM)
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.custom_minimum_size.x = UiKit.px(180)
	sl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sl)
	v.add_child(gauge)
	if buttons.is_empty():
		var ok := UiKit.hbox(8)
		ok.alignment = BoxContainer.ALIGNMENT_CENTER
		ok.custom_minimum_size.y = UiKit.px(50)
		var ic := TextureRect.new()
		ic.texture = UiKit.pictogram("check", UiKit.px(26), UiKit.GREEN)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ok.add_child(ic)
		var ol := UiKit.label(("В порядке" if Game.lang() == "ru" else "All good").to_upper(), 18, UiKit.GREEN)
		ol.add_theme_font_override("font", UiKit.bold())
		ol.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ok.add_child(ol)
		v.add_child(ok)
	for b in buttons:
		(b as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(b)
	return pc


## The card drawings: a ship seen from above (cracks when damaged), a fuel tank filled to the level, two missiles.
func _draw_dock_art(c: Control, kind: String, col: Color, frac: float, s: float) -> void:
	var w := maxf(2.0, s / 30.0)
	match kind:
		"hull":
			var pts := PackedVector2Array()
			for p in [[0.5, 0.04], [0.62, 0.4], [0.94, 0.7], [0.92, 0.86], [0.62, 0.78], [0.57, 0.95], [0.43, 0.95], [0.38, 0.78],
					[0.08, 0.86], [0.06, 0.7], [0.38, 0.4]]:
				pts.append(Vector2(p[0], p[1]) * s)
			c.draw_colored_polygon(pts, Color(col, 0.14))
			pts.append(pts[0])
			c.draw_polyline(pts, col, w, true)
			c.draw_line(Vector2(0.5, 0.22) * s, Vector2(0.5, 0.5) * s, Color(col, 0.7), w * 0.7)
			var dmg := clampf(1.0 - frac, 0.0, 1.0)
			if dmg > 0.02:
				var cracks := [[[0.3, 0.72], [0.38, 0.66], [0.34, 0.6], [0.42, 0.55]], [[0.62, 0.48], [0.68, 0.56], [0.64, 0.6], [0.74, 0.66]],
					[[0.46, 0.84], [0.52, 0.76], [0.48, 0.7]]]
				var n := clampi(int(ceil(dmg * 3.0)), 1, 3)
				for i in n:
					var cp := PackedVector2Array()
					for q in cracks[i]:
						cp.append(Vector2(q[0], q[1]) * s)
					c.draw_polyline(cp, UiKit.RED if frac < 0.34 else UiKit.ORANGE, w * 0.8, true)
		"fuel":
			var body := Rect2(Vector2(0.24, 0.16) * s, Vector2(0.52, 0.8) * s)
			c.draw_rect(Rect2(Vector2(0.38, 0.04) * s, Vector2(0.24, 0.12) * s), col, false, w)
			c.draw_rect(body, Color(col, 0.08))
			var bands := 5
			var bh := (body.size.y - w * 2.0) / bands
			var lit := int(round(clampf(frac, 0.0, 1.0) * bands))
			for i in bands:
				var r := Rect2(body.position.x + w * 1.5, body.end.y - w - (i + 1) * bh + 1.5, body.size.x - w * 3.0, bh - 3.0)
				c.draw_rect(r, Color(col, 0.85) if i < lit else Color(col, 0.12))
			c.draw_rect(body, col, false, w)
		"missile":
			for x in [0.32, 0.68]:
				var mw := 0.1
				var poly := PackedVector2Array()
				for p in [[x, 0.04], [x + mw, 0.2], [x + mw, 0.72], [x + mw * 1.9, 0.92], [x - mw * 1.9, 0.92], [x - mw, 0.72], [x - mw, 0.2]]:
					poly.append(Vector2(p[0], p[1]) * s)
				if frac > 0.0:
					c.draw_colored_polygon(poly, Color(col, 0.35))
				poly.append(poly[0])
				c.draw_polyline(poly, col, w, true)
				c.draw_line(Vector2(x - mw, 0.3) * s, Vector2(x + mw, 0.3) * s, Color(col, 0.7), w * 0.6)


func _systems_within(ly: float) -> int:
	var sid := int(Game.state["system"])
	var n := 0
	for sy in Game.galaxy.get("systems", []):
		if int(sy["id"]) != sid and Game.distance_ly(sid, int(sy["id"])) <= ly + 0.01:
			n += 1
	return n


func _plural_sys(n: int) -> String:
	if n % 100 >= 11 and n % 100 <= 14:
		return "систем"
	if n % 10 == 1:
		return "система"
	if n % 10 in [2, 3, 4]:
		return "системы"
	return "систем"


func _repair_by(points: float, cost: int) -> void:
	if points <= 0.0 or int(Game.state["cash"]) < cost:
		return
	Game.add_cash(-cost)
	Game.state["hull"] = minf(Game.stat("hull"), float(Game.state["hull"]) + points)
	World.inst.player.refresh_stats()
	Sfx.play("ui_buy")


func _refuel_by(ly: float, cost: int) -> void:
	if ly <= 0.0 or int(Game.state["cash"]) < cost:
		return
	Game.add_cash(-cost)
	Game.state["fuel_ly"] = minf(Game.stat("jump"), float(Game.state["fuel_ly"]) + ly)
	Sfx.play("ui_buy")


## Everything the money allows, in order of need: the hull, then fuel, then missiles.
func _service_all() -> void:
	var sv: Dictionary = Game.economy["services"]
	var rate_h := float(sv["repair_cr_per_hull_point"])
	var missing := maxf(0.0, Game.stat("hull") - float(Game.state["hull"]))
	var pts := minf(missing, floorf(float(Game.state["cash"]) / rate_h)) if missing > 0.5 else 0.0
	if pts >= missing - 0.001 and missing > 0.5:
		_repair_by(missing, int(ceil(missing * rate_h)))
	elif pts >= 1.0:
		_repair_by(pts, int(ceil(pts * rate_h)))
	var rate_f := float(sv["fuel_cr_per_ly"])
	var need := maxf(0.0, Game.stat("jump") - float(Game.state["fuel_ly"]))
	if need > 0.05:
		var ly := minf(need, floorf(float(Game.state["cash"]) / rate_f * 10.0) / 10.0)
		if ly >= need - 0.001:
			_refuel_by(need, int(ceil(need * rate_f)))
		elif ly >= 0.1:
			_refuel_by(ly, int(ceil(ly * rate_f)))
	var mp := int(sv["missile_cr"])
	var n := mini(int(Game.stat("missile_slots")) - int(Game.state.get("missiles", 0)), int(Game.state["cash"]) / maxi(mp, 1))
	if n > 0:
		_buy_missile(mp, n)


func _digest(c: int) -> void:
	Game.add_cash(-c)
	var sid := int(Game.state["system"])
	for s in Game.galaxy.get("systems", []):
		if Game.distance_ly(sid, int(s["id"])) <= 12.0:
			Game.remember_prices(int(s["id"]))
	Game.notify("Цены соседей добавлены на карту" if Game.lang() == "ru" else "Neighbour prices added to the map", "good")
	Sfx.play("ui_buy")


# ------------------------------------------------------------------ bank
var _bank_amt := {1: -1, -1: -1}   # the amount chip picked in each panel (0.2.44): -1 is "all"
const BANK_CHIPS := [1000, 10000, 100000, -1]


## 0.2.44, after a ChatGPT concept: the clerk's header with the vault, two balance cards (cash on board / in the bank),
## the total with a cash-vs-savings bar and the ransom risk, Deposit and Withdraw panels (chips pick the amount, a big
## button moves it) and a tip strip.
func _bank() -> void:
	var ru := Game.lang() == "ru"
	var cash := int(Game.state["cash"])
	var bank := int(Game.state["bank"])
	var r := Game.ransom_now()
	content.add_child(_npc_header("res://assets/ui/portraits/banker.jpg", "Галактический банк" if ru else "Galactic bank",
		"Храните кредиты в надёжном месте. Наличные на борту пираты берут в выкуп, деньги на счёте в сохранности и доступны на любой станции." if ru else
		"Keep your credits safe. Pirates take their ransom from the cash on board; money in the bank is secure and available at any station.",
		"vault", UiKit.TEAL))
	var bal := UiKit.hbox(12)
	bal.add_child(_balance_card("wallet", "Наличные на борту" if ru else "Cash on board", UiKit.money(cash), UiKit.TEAL,
		(("Под угрозой: %s при плене" if ru else "At risk: %s if captured") % UiKit.money(r)) if cash > 0 else
		("Пусто — пиратам нечего взять с борта" if ru else "Empty - nothing on board for pirates"), UiKit.RED if cash > 0 else UiKit.DIM))
	bal.add_child(_balance_card("safe", "На счёте" if ru else "In the bank", UiKit.money(bank), UiKit.GREEN,
		"В сохранности от пиратов" if ru else "Safe from pirates", UiKit.GREEN))
	content.add_child(bal)
	# --- the total, the split bar and the ransom
	var mid := UiKit.hbox(12)
	var tp := PanelContainer.new()
	tp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tp.size_flags_stretch_ratio = 2.0
	tp.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.02, 0.06, 0.1, 0.88), Color(UiKit.TEAL, 0.5), 2, 9))
	var th := UiKit.hbox(16)
	tp.add_child(th)
	var tv := UiKit.vbox(0)
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var trow := UiKit.hbox(10)
	var tcap := UiKit.label("ВСЕГО" if ru else "TOTAL", 20, UiKit.TEXT)
	tcap.add_theme_font_override("font", UiKit.bold())
	tcap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	trow.add_child(tcap)
	trow.add_child(UiKit.label(UiKit.money(cash + bank), 28, GOLD))
	tv.add_child(trow)
	tv.add_child(UiKit.label("наличные / счёт" if ru else "cash vs savings", 14, UiKit.DIM))
	th.add_child(tv)
	var total := cash + bank
	var frac := float(cash) / float(total) if total > 0 else 0.0
	var split := Control.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.custom_minimum_size = Vector2(UiKit.px(120), UiKit.px(26))
	split.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	split.draw.connect(func():
		var sz := split.size
		var rr := Rect2(Vector2.ZERO, sz)
		split.draw_rect(rr, Color(0, 0, 0, 0.45))
		if total > 0:
			var cw := sz.x * frac
			if cw > 0.5:
				split.draw_rect(Rect2(0, 0, cw, sz.y), Color(UiKit.TEAL, 0.9))
			if cw < sz.x - 0.5:
				split.draw_rect(Rect2(cw, 0, sz.x - cw, sz.y), Color(UiKit.GREEN, 0.85))
			split.draw_rect(Rect2(0, 0, sz.x, sz.y * 0.35), Color(1, 1, 1, 0.12))
		split.draw_rect(rr, Color(UiKit.TEAL, 0.6), false, 1.5))
	th.add_child(split)
	mid.add_child(tp)
	var rp := PanelContainer.new()
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hot := cash > 0
	rp.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.2, 0.04, 0.04, 0.9), UiKit.RED, 2, 9, 0.35) if hot else
		UiKit.panel_style(Color(0.03, 0.06, 0.09, 0.85), Color(UiKit.DIM, 0.35), 2, 9))
	var rh := UiKit.hbox(12)
	rp.add_child(rh)
	var sk := TextureRect.new()
	sk.texture = UiKit.pictogram("skull", UiKit.px(48), UiKit.RED if hot else UiKit.DIM)
	sk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rh.add_child(sk)
	var rv := UiKit.vbox(0)
	var rcap := UiKit.label("РИСК ВЫКУПА" if ru else "PIRATE RANSOM RISK", 15, Color(1, 0.6, 0.55) if hot else UiKit.DIM)
	rcap.add_theme_font_override("font", UiKit.bold())
	rv.add_child(rcap)
	rv.add_child(UiKit.label(UiKit.money(r), 28, UiKit.RED if hot else UiKit.DIM))
	rh.add_child(rv)
	mid.add_child(rp)
	content.add_child(mid)
	# --- deposit / withdraw
	var acts := UiKit.hbox(12)
	acts.add_child(_money_panel("Положить на счёт" if ru else "Deposit", cash, 1, ru))
	acts.add_child(_money_panel("Снять со счёта" if ru else "Withdraw", bank, -1, ru))
	content.add_child(acts)
	content.add_child(_tip("Совет: перед вылетом в дикий космос положите деньги на счёт, на покупки снимайте сколько нужно." if ru else
		"Tip: bank your cash before flying into wild space, draw what you need for shopping."))


## The header of a station service (0.2.44): the person behind the counter, the title in capitals, one line of what
## the place does and a large emblem.
func _npc_header(portrait: String, title: String, sub: String, emblem: String, col: Color, extra: Control = null) -> Control:
	var hp := PanelContainer.new()
	hp.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.02, 0.07, 0.11, 0.9), Color(col, 0.7), 2, 9, 0.22))
	var head := UiKit.hbox(16)
	hp.add_child(head)
	var tp := TextureRect.new()
	tp.texture = load(portrait)
	tp.custom_minimum_size = Vector2(UiKit.px(112), UiKit.px(112))
	tp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	head.add_child(tp)
	var tv := UiKit.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	var tl := UiKit.label(title.to_upper(), 34, UiKit.TEXT)
	tl.add_theme_font_override("font", UiKit.bold())
	tv.add_child(tl)
	tv.add_child(_note(sub, 16, UiKit.DIM))
	head.add_child(tv)
	if extra:
		head.add_child(extra)
	var em := TextureRect.new()
	em.texture = UiKit.pictogram(emblem, UiKit.px(84), col)
	em.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(em)
	return hp


## A balance card: a big pictogram, a divider, the caption in capitals, the amount and a coloured line under it.
func _balance_card(icon: String, caption: String, value: String, col: Color, sub: String, sub_col: Color) -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.02, 0.07, 0.11, 0.9), Color(col, 0.75), 2, 9, 0.2))
	var h := UiKit.hbox(14)
	pc.add_child(h)
	var ic := TextureRect.new()
	ic.texture = UiKit.pictogram(icon, UiKit.px(64), col)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	h.add_child(_vline(col))
	var v := UiKit.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cl := UiKit.label(caption.to_upper(), 17, UiKit.TEXT)
	cl.add_theme_font_override("font", UiKit.bold())
	v.add_child(cl)
	v.add_child(UiKit.label(value, 36, col))
	var sl := UiKit.label(sub, 15, sub_col)
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sl)
	h.add_child(v)
	return pc


## A thin vertical divider in a card.
func _vline(col: Color) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(2, UiKit.px(56))
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.draw.connect(func(): c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(col, 0.45)))
	return c


## Deposit (dir 1) or Withdraw (dir -1): amount chips (1 000 / 10 000 / 100 000 / all) and one big button that moves it.
func _money_panel(title: String, have: int, dir: int, ru: bool) -> Control:
	var col := UiKit.GREEN if dir > 0 else UiKit.TEAL
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.02, 0.06, 0.1, 0.88), Color(col, 0.55), 2, 9))
	var v := UiKit.vbox(10)
	pc.add_child(v)
	var hh := UiKit.hbox(10)
	var ic := TextureRect.new()
	ic.texture = UiKit.pictogram("safe" if dir > 0 else "wallet", UiKit.px(34), GOLD)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hh.add_child(ic)
	var tl := UiKit.label(title.to_upper(), 22, UiKit.TEXT)
	tl.add_theme_font_override("font", UiKit.bold())
	tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hh.add_child(tl)
	v.add_child(hh)
	var pick := int(_bank_amt[dir])
	if pick > have:
		pick = -1
	var chips := UiKit.hbox(8)
	for amt in BANK_CHIPS:
		var a := int(amt)
		var b := _small(("Всё" if ru else "All") if a < 0 else ("%dK" % (a / 1000)), func():
			_bank_amt[dir] = a, a < 0 or have >= a)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if a == pick:
			b.add_theme_stylebox_override("normal", UiKit.glow_style(Color(col.r * 0.25, col.g * 0.25, col.b * 0.25, 0.95), col, 2, 6, 0.4))
			b.add_theme_color_override("font_color", Color.WHITE)
		chips.add_child(b)
	v.add_child(chips)
	var amount := have if pick < 0 else pick
	var go := UiKit.big_button(("%s · %s" % ["Положить" if ru else "Deposit", UiKit.money(amount)]) if dir > 0 else
		("%s · %s" % ["Снять" if ru else "Withdraw", UiKit.money(amount)]), func():
		_move(amount * dir)
		show_tab(tab), UiKit.ORANGE, "", 22)
	go.disabled = amount <= 0
	v.add_child(go)
	return pc


func _move(v: int) -> void:
	Game.state["cash"] = int(Game.state["cash"]) - v
	Game.state["bank"] = int(Game.state["bank"]) + v
	Game.money_changed.emit()
	Sfx.play("ui_buy")


## A tab heading with a one-line explanation under it.
func _tab_title(title: String, sub: String) -> Control:
	var v := UiKit.vbox(2)
	v.add_child(UiKit.label(title, 26, UiKit.ORANGE))
	if sub != "":
		v.add_child(_note(sub, 16, UiKit.DIM))
	return v


## A stat tile (0.2.43): a pictogram, the value and a two-line caption in capitals.
func _stat_tile(value: String, caption: String, col: Color, icon: String) -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UiKit.panel_style(Color(0.03, 0.07, 0.1, 0.88), Color(UiKit.TEAL, 0.35), 1, 7)
	sb.content_margin_left = 10
	sb.content_margin_right = 8
	pc.add_theme_stylebox_override("panel", sb)
	var h := UiKit.hbox(8)
	pc.add_child(h)
	var ic := TextureRect.new()
	ic.texture = UiKit.pictogram(icon, UiKit.px(36), col)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var v := UiKit.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var val := UiKit.label(value, 22, col)
	val.add_theme_font_override("font", UiKit.bold())
	v.add_child(val)
	var cl := UiKit.label(caption.to_upper(), 12, UiKit.DIM)
	cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cl.custom_minimum_size.x = UiKit.px(70)
	v.add_child(cl)
	return pc


## Combat or trade rank (0.2.43, after concept/ui/bounties.png): a hex emblem, the rank's name, a segmented bar to
## the next rank and how much is left.
func _rank_card(kind: String, ru: bool) -> Control:
	var rp := Game.rank_progress(kind)
	var combat := kind == "combat"
	var col := UiKit.ORANGE if combat else UiKit.TEAL
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.03, 0.08, 0.11, 0.9), Color(col, 0.65), 2, 9, 0.18))
	var h := UiKit.hbox(14)
	pc.add_child(h)
	var em := Control.new()
	em.custom_minimum_size = Vector2(UiKit.px(76), UiKit.px(76))
	em.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	em.draw.connect(func(): UiKit.draw_hex_badge(em, em.size * 0.5, em.size.y * 0.48, col, "skull" if combat else "box"))
	h.add_child(em)
	var v := UiKit.vbox(3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var cap := UiKit.label(Game.t("rank_combat" if combat else "rank_trade").to_upper(), 16, UiKit.TEXT)
	cap.add_theme_font_override("font", UiKit.bold())
	v.add_child(cap)
	v.add_child(UiKit.label(Game.combat_rank() if combat else Game.trade_rank(), 28, col))
	var nxt := int(rp[3])
	var frac := 1.0 if nxt < 0 else clampf(float(int(rp[1]) - int(rp[2])) / float(maxi(1, nxt - int(rp[2]))), 0.0, 1.0)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, UiKit.px(14))
	bar.draw.connect(func(): UiKit.bar(bar, Rect2(Vector2.ZERO, bar.size), frac, col, 12))
	v.add_child(bar)
	var left := nxt - int(rp[1])
	var txt := ""
	if nxt < 0:
		txt = "Высший ранг" if ru else "Top rank"
	elif combat:
		var word := "пиратов"
		if left % 100 < 11 or left % 100 > 14:
			if left % 10 == 1:
				word = "пират"
			elif left % 10 in [2, 3, 4]:
				word = "пирата"
		txt = ("Ещё %d %s до «%s»" % [left, word, str(rp[4])]) if ru else ("%d more pirate%s to %s" % [left, "" if left == 1 else "s", str(rp[4])])
	else:
		txt = ("Ещё %s прибыли до «%s»" if ru else "%s more profit to %s") % [UiKit.money(left), str(rp[4])]
	v.add_child(UiKit.label(txt, 15, UiKit.DIM))
	return pc



# ------------------------------------------------------------------ jobs (Contracts)
## 0.2.46, after concept/ui/jobs.png: the dispatcher's header with the active-jobs counter, Marta's urgent errand as an
## orange strip, MY JOBS and OFFERS as contract cards (a picture of the job, type chips, the target, the distance, the
## reward and a big button), the oddities log and a tip strip.
func _jobs() -> void:
	var ru := Game.lang() == "ru"
	var act := Contracts.active()
	content.add_child(_npc_header("res://assets/ui/portraits/dispatcher.jpg", Game.t("jobs"),
		"Контракты станции: доставка, разведка и охота на пиратских асов. Одновременно — до трёх." if ru else
		"Station contracts: deliveries, scouting and pirate-ace hunts. Up to three at a time.", "clipboard", UiKit.TEAL,
		_header_chip("Активные" if ru else "Active", "%d / %d" % [act.size(), Contracts.MAX_ACTIVE], GOLD)))
	var er := Contracts.errand()
	if not er.is_empty():
		content.add_child(_errand_strip(er, ru))
	content.add_child(_section("Мои задания" if ru else "My jobs", "clipboard", UiKit.TEAL))
	if act.is_empty():
		content.add_child(_empty_strip("Пока нет. Возьмите задание из предложений ниже." if ru else "None yet. Take one of the offers below."))
	for c in act:
		content.add_child(_job_card(c, true))
	_odd_journal(ru)
	content.add_child(_section("Предложения" if ru else "Offers", "box", UiKit.TEAL))
	var offs := Contracts.offers(int(Game.state["system"]), int(Game.state.get("station", 0)))
	if offs.is_empty():
		content.add_child(_empty_strip("Новых заданий нет — загляните позже." if ru else "Nothing new - check back later."))
	for c in offs:
		content.add_child(_job_card(c, false))
	content.add_child(_tip(("Доставку засчитывают при стыковке на нужной станции, если товар в трюме; разведку — при стыковке в той системе; " +
		"аса ищите в полёте по его системе, награда — при стыковке. Дальние системы платят в полтора раза больше, предложения меняются каждые 15 минут.") if ru else
		("A delivery counts when you dock at the right station with the goods aboard; scouting - when you dock in that system; " +
		"the ace shows up while you fly in their system, paid when you dock. Far systems pay half as much again; offers change every 15 minutes.")))


## Marta's urgent errand (0.2.46): her portrait, URGENT ERRAND, what goes where, the clock and the fee.
func _errand_strip(er: Dictionary, ru: bool) -> Control:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.14, 0.06, 0.01, 0.92), UiKit.ORANGE, 2, 9, 0.4))
	var h := UiKit.hbox(14)
	pc.add_child(h)
	var tp := TextureRect.new()
	tp.texture = load("res://assets/ui/portraits/instructor.jpg")
	tp.custom_minimum_size = Vector2(UiKit.px(72), UiKit.px(72))
	tp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(tp)
	var v1 := UiKit.vbox(0)
	v1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var th := UiKit.hbox(8)
	th.add_child(_icon("warn", 26, UiKit.ORANGE))
	var tl := UiKit.label("Срочное поручение" if ru else "Urgent errand", 22, UiKit.ORANGE)
	tl.text = tl.text.to_upper()
	tl.add_theme_font_override("font", UiKit.bold())
	th.add_child(tl)
	v1.add_child(th)
	v1.add_child(UiKit.label(Game.name_of(Game.tutorial_data.get("instructor", {})), 15, UiKit.TEXT))
	h.add_child(v1)
	h.add_child(_vline(UiKit.ORANGE))
	var v2 := UiKit.vbox(4)
	v2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var what := _note(("%d т «%s» → «%s»" if ru else "%d t of %s → %s") % [int(er["qty"]), Contracts.good_name(str(er["good"])),
		Contracts.station_name(int(er["sys"]), int(er["to_st"]))], 18, UiKit.TEXT)
	what.add_theme_font_override("font", UiKit.bold())
	v2.add_child(what)
	v2.add_child(_meta("clock", ("Осталось %s" if ru else "%s left") % Contracts._clock(Contracts.errand_left()), UiKit.ORANGE))
	h.add_child(v2)
	h.add_child(_vline(UiKit.ORANGE))
	h.add_child(_reward_box(int(er["reward"]), GOLD, ru))
	return pc


## A contract (0.2.46): the job's picture, type chips (and FAR SYSTEM), the target, where and how far, the reward and
## TAKE (an offer) or DROP (one of yours).
func _job_card(c: Dictionary, mine: bool) -> Control:
	var ru := Game.lang() == "ru"
	var kind := str(c["type"])
	var sid := int(c["sys"])
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.02, 0.08, 0.12, 0.9), Color(UiKit.TEAL, 0.85), 2, 8, 0.25) if mine else
		UiKit.panel_style(Color(0.02, 0.07, 0.1, 0.86), Color(UiKit.TEAL, 0.4), 2, 8))
	var h := UiKit.hbox(14)
	pc.add_child(h)
	var art := _icon({"delivery": "box", "scout": "radar", "hunt": "target"}.get(kind, "box"), 54, UiKit.TEAL)
	h.add_child(art)
	h.add_child(_vline(UiKit.TEAL))
	var v := UiKit.vbox(3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	var chips := UiKit.hbox(8)
	chips.add_child(_chip({"delivery": "Доставка" if ru else "Delivery", "scout": "Разведка" if ru else "Scouting",
		"hunt": "Охота" if ru else "Hunt"}.get(kind, kind), UiKit.TEAL))
	if bool(Game.system_brief(sid).get("deep", false)):
		chips.add_child(_chip("Дальняя система" if ru else "Far system", GOLD))
	v.add_child(chips)
	var title := ""
	match kind:
		"delivery":
			title = ("%d т «%s» → %s" if ru else "%d t of %s → %s") % [int(c["qty"]), Contracts.good_name(str(c["good"])),
				Contracts.station_name(sid, int(c["station"]))]
		"scout":
			title = ("Разведать %s и пристыковаться" if ru else "Scout %s and dock there") % Game.sys_name(sid)
		"hunt":
			var a := Contracts.ace_name(int(c["ace"]))
			title = ("Уничтожить пиратского аса «%s»" if ru else "Destroy the pirate ace \"%s\"") % (a[0] if ru else a[1])
	var tl := _note(title, 19, UiKit.TEXT)
	tl.add_theme_font_override("font", UiKit.bold())
	v.add_child(tl)
	var here := int(Game.state["system"]) == sid
	var where := "%s · %s" % [Game.sys_name(sid), ("здесь" if ru else "here") if here else
		"%.0f %s" % [Game.distance_ly(int(Game.state["system"]), sid), Game.t("ly")]]
	var mh := UiKit.hbox(UiKit.px(18))
	mh.add_child(_meta("pin", where, UiKit.DIM))
	if mine and kind == "delivery":
		var have := int(Game.state["cargo"].get(str(c["good"]), 0))
		var need := int(c["qty"])
		mh.add_child(_meta("box", ("В трюме %d / %d т" if ru else "In the hold %d / %d t") % [mini(have, need), need],
			UiKit.GREEN if have >= need else UiKit.ORANGE))
	v.add_child(mh)
	if kind == "hunt":
		v.add_child(_meta("check", "Награда — при стыковке после победы" if ru else "Paid when you dock after the kill", UiKit.DIM))
	h.add_child(_vline(UiKit.TEAL))
	h.add_child(_reward_box(int(c["reward"]), UiKit.GREEN if mine else GOLD, ru))
	var b: Button
	if mine:
		b = UiKit.big_button("Отказаться" if ru else "Drop", func():
			Contracts.abandon(str(c["id"]))
			show_tab(tab), UiKit.RED, "", 18)
	else:
		b = UiKit.big_button("Взять" if ru else "Take", func():
			Contracts.take(c)
			show_tab(tab), UiKit.ORANGE, "", 20)
		b.disabled = Contracts.active().size() >= Contracts.MAX_ACTIVE
	b.custom_minimum_size = Vector2(UiKit.px(124), UiKit.px(50))
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(b)
	return pc


## REWARD over the amount, in a column of its own.
func _reward_box(amount: int, col: Color, ru: bool) -> Control:
	var v := UiKit.vbox(0)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.custom_minimum_size.x = UiKit.px(118)
	var cl := UiKit.label("НАГРАДА" if ru else "REWARD", 13, col)
	cl.add_theme_font_override("font", UiKit.bold())
	v.add_child(cl)
	var vl := UiKit.label(UiKit.money(amount), 22, col)
	vl.add_theme_font_override("font", UiKit.bold())
	v.add_child(vl)
	return v


## Strange finds far from home (Oddities): the Echo investigation and the latest entries of the journal.
func _odd_journal(ru: bool) -> void:
	var lg: Array = Oddities.journal()
	var step := Oddities.echo_step()
	var es := Oddities.echo_system()
	if lg.is_empty() and es < 0:
		return
	content.add_child(UiKit.label("Журнал странностей" if ru else "Log of oddities", 20, Oddities.COL))
	if es >= 0:
		var what := ("Врата" if ru else "the Gate") if step >= 4 else (("маяк «Эхо» %d из 4" if ru else "Echo beacon %d of 4") % (step + 1))
		content.add_child(_note(("Расследование «Эхо»: %s — в системе %s (знак «?» на карте)." if ru else "The Echo: %s is in the %s system (\"?\" on the map).") % [what, Game.sys_name(es)], 18, Oddities.COL))
	elif step >= 5:
		content.add_child(_note("«Эхо»: Врата пройдены, резонатор в гипердвигателе (+2 св. года)." if ru else "The Echo: the Gate is behind you, the resonator is in the hyperdrive (+2 ly).", 18, Oddities.COL))
	var shown := 0
	for i in range(lg.size() - 1, -1, -1):
		var e: Dictionary = lg[i]
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.06, 0.03, 0.1, 0.8), Color(Oddities.COL, 0.5), 1))
		var v := UiKit.vbox(2)
		v.add_child(UiKit.label("%s  ·  %s" % [str(e.get("t", "")), Game.sys_name(int(e.get("sys", 0)))], 16, Oddities.COL))
		v.add_child(_note(str(e.get("x", "")), 16, UiKit.TEXT))
		pc.add_child(v)
		content.add_child(pc)
		shown += 1
		if shown >= 5:
			break
	var pay := int(Oddities.st()["pay"])
	if pay > 0:
		content.add_child(_note(("Институт заплатит %s при следующей стыковке." if ru else "The institute pays %s at your next docking.") % UiKit.money(pay), 16, UiKit.GREEN))


## A paragraph that wraps to the panel width (a plain label made the whole tab scroll sideways).
func _note(text: String, size: int = 16, col: Color = UiKit.DIM) -> Label:
	var l := UiKit.label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(UiKit.px(200), 0)
	return l


# ------------------------------------------------------------------ galaxy news (0.2.34; 0.2.46 after concept/ui/news.png)
## The anchor's header with the time to the next board, the three stories of the moment as cards (a picture of the good
## or the pirate ship, the tag, the headline, the price change, where, how long and a COURSE button), then the pirate
## bases, each with its state, distance and a course.
func _news() -> void:
	var ru := Game.lang() == "ru"
	var cur := int(Game.state["system"])
	var stories := Game.news()
	var next := 0
	for e in stories:
		var s := maxi(int(e["ends"]) - Game.news_now(), 0)
		next = s if next == 0 else mini(next, s)
	content.add_child(_npc_header("res://assets/ui/portraits/anchor.jpg", "Новости галактики" if ru else "Galaxy news",
		"Сводка меняется каждые 40 минут, у всех пилотов одна и та же." if ru else "The board changes every 40 minutes - every pilot sees the same.",
		"antenna", UiKit.TEAL, _header_chip("Обновление" if ru else "Next update", _span(next, ru), GOLD)))
	for e in stories:
		content.add_child(_news_card(e, cur, ru))
	# --- the pirate bases
	var bp := PanelContainer.new()
	bp.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.02, 0.07, 0.11, 0.88), Color(UiKit.TEAL, 0.5), 2, 9))
	var bv := UiKit.vbox(8)
	bp.add_child(bv)
	var bh := UiKit.hbox(14)
	bh.add_child(_icon("fortress", 52, UiKit.TEAL))
	var btv := UiKit.vbox(2)
	btv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bt := UiKit.label(("Пиратские базы" if ru else "Pirate bases").to_upper(), 24, UiKit.TEXT)
	bt.add_theme_font_override("font", UiKit.bold())
	btv.add_child(bt)
	btv.add_child(_note(("Цитадель в дальней системе: 4 турели держат её щит, потом вылетает главарь. Награда %s + трофеи, база отстраивается за 3 часа. Штурмовать можно вместе с другими пилотами." if ru else
		"A citadel in a far system: 4 turrets hold its shield, then the chief flies out. Bounty %s plus spoils; rebuilt in 3 hours. Storm it together with other pilots.") % UiKit.money(PirateBase.CORE_BOUNTY), 16, UiKit.DIM))
	bh.add_child(btv)
	bv.add_child(bh)
	for sid in PirateBase.SYSTEMS:
		bv.add_child(_base_row(int(sid), cur, ru))
	content.add_child(bp)


func _news_card(e: Dictionary, cur: int, ru: bool) -> Control:
	var tx := Game.news_text(e)
	var kind := str(e["kind"])
	var col: Color = {"shortage": UiKit.GREEN, "glut": UiKit.TEAL, "pirates": UiKit.RED}.get(kind, UiKit.TEXT)
	var sid := int(e["sys"])
	var pc := PanelContainer.new()
	pc.set_meta("news", true)
	pc.add_theme_stylebox_override("panel", UiKit.glow_style(Color(col.r * 0.08, col.g * 0.08 + 0.03, col.b * 0.08 + 0.06, 0.9), Color(col, 0.85), 2, 9, 0.25))
	var h := UiKit.hbox(14)
	pc.add_child(h)
	# the picture: the good itself, or a pirate ship
	var pic := TextureRect.new()
	pic.texture = load("res://assets/ui/ships/pirate_raider.png" if kind == "pirates" else "res://assets/ui/goods/%s.png" % str(e.get("good", "")))
	pic.custom_minimum_size = Vector2(UiKit.px(108), UiKit.px(72))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(pic)
	var v := UiKit.vbox(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	var th := UiKit.hbox(12)
	th.add_child(_chip({"shortage": "Дефицит" if ru else "Shortage", "glut": "Затоваривание" if ru else "Glut",
		"pirates": "Пираты" if ru else "Pirate outbreak"}.get(kind, ""), col))
	var hl := _note(str(tx[0]).to_upper(), 19, UiKit.TEXT)
	hl.add_theme_font_override("font", UiKit.bold())
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(hl)
	v.add_child(th)
	var mh := HFlowContainer.new()
	mh.add_theme_constant_override("h_separation", UiKit.px(22))
	match kind:
		"shortage": mh.add_child(_meta("trend_up", "Цена ×1,6" if ru else "Price x1.6", col))
		"glut": mh.add_child(_meta("trend_down", "Цена ×0,6" if ru else "Price x0.6", col))
		_: mh.add_child(_meta("skull", "Награды ×1,5" if ru else "Bounties x1.5", col))
	if e.has("good"):
		mh.add_child(_meta("coins", ("Сейчас ~%d кр" if ru else "Now ~%d cr") % Game.sell_price(sid, str(e["good"])), UiKit.TEXT))
	mh.add_child(_meta("pin", (("Здесь" if ru else "Here") if sid == cur else "%.1f %s" % [Game.distance_ly(cur, sid), Game.t("ly")]), UiKit.TEXT))
	mh.add_child(_meta("clock", Game.news_left(e), col))
	v.add_child(mh)
	if sid != cur:
		h.add_child(_course_button(sid, ru))
	return pc


## A pirate base: the system, STANDING or DESTROYED (and when it is back), the distance and a course.
func _base_row(sid: int, cur: int, ru: bool) -> Control:
	var left := PirateBase.down_for(sid)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.02, 0.06, 0.09, 0.85), Color(UiKit.TEAL, 0.3), 1, 7))
	var h := UiKit.hbox(14)
	pc.add_child(h)
	h.add_child(_icon("target", 30, UiKit.RED if left == 0 else UiKit.DIM))
	var nv := HFlowContainer.new()
	nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nv.add_theme_constant_override("h_separation", UiKit.px(16))
	var nl := UiKit.label(Game.sys_name(sid).to_upper(), 20, UiKit.TEXT)
	nl.add_theme_font_override("font", UiKit.bold())
	nl.custom_minimum_size.x = UiKit.px(200)
	nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nv.add_child(nl)
	nv.add_child(_chip("Стоит" if ru else "Standing", UiKit.RED) if left == 0 else
		_chip(("Разрушена — отстроят через %s" if ru else "Destroyed - rebuilt in %s") % _span(left, ru), UiKit.DIM))
	h.add_child(nv)
	var dl := _meta("pin", ("Здесь" if ru else "Here") if sid == cur else "%.1f %s" % [Game.distance_ly(cur, sid), Game.t("ly")], UiKit.TEXT)
	dl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(dl)
	if sid != cur:
		h.add_child(_course_button(sid, ru))
	return pc


func _course_button(sid: int, ru: bool) -> Button:
	var b := UiKit.big_button("Курс" if ru else "Course", func(): _course(sid), UiKit.ORANGE, "", 19)
	b.custom_minimum_size = Vector2(UiKit.px(112), UiKit.px(46))
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


## "1 Ч 06 МИН" / "25 МИН" for the header chip and the base row.
func _span(s: int, ru: bool) -> String:
	if s >= 3600:
		return ("%d ч %02d мин" if ru else "%dh %02dm") % [s / 3600, (s % 3600) / 60]
	return ("%d мин" if ru else "%d min") % maxi(s / 60, 1)


## Sets the course to a system and opens the galaxy map on it.
func _course(sid: int) -> void:
	Game.state["jump_target"] = sid
	open_map.emit()


# ------------------------------------------------------------------ shared bits of the 0.2.43+ tabs
## A small capital tag in a coloured frame (DELIVERY, FAR SYSTEM, SHORTAGE, STANDING).
func _chip(text: String, col: Color) -> Control:
	var pc := PanelContainer.new()
	var sb := UiKit.panel_style(Color(col.r * 0.12, col.g * 0.12, col.b * 0.12, 0.9), Color(col, 0.85), 2, 5)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	pc.add_theme_stylebox_override("panel", sb)
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var l := UiKit.label(text.to_upper(), 14, col.lightened(0.25))
	l.add_theme_font_override("font", UiKit.bold())
	pc.add_child(l)
	return pc


## A pictogram with a few words after it (the meta line of a card).
func _meta(icon: String, text: String, col: Color) -> Control:
	var h := UiKit.hbox(6)
	h.add_child(_icon(icon, 20, col))
	h.add_child(UiKit.label(text, 16, col))
	return h


func _icon(kind: String, sz: int, col: Color) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UiKit.pictogram(kind, UiKit.px(sz), col)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return t


## A section title: pictogram and bold capitals.
func _section(title: String, icon: String, col: Color) -> Control:
	var h := UiKit.hbox(10)
	h.add_child(_icon(icon, 28, col))
	var l := UiKit.label(title.to_upper(), 22, UiKit.TEXT)
	l.add_theme_font_override("font", UiKit.bold())
	h.add_child(l)
	return h


## A muted strip with one line ("none yet").
func _empty_strip(text: String) -> Control:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.02, 0.06, 0.09, 0.7), Color(UiKit.TEAL, 0.2), 1, 7))
	pc.add_child(_note(text, 17, UiKit.DIM))
	return pc


## The caption-over-value box in a header (ACTIVE 1 / 3, NEXT UPDATE 25 MIN).
func _header_chip(caption: String, value: String, col: Color) -> Control:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.02, 0.08, 0.12, 0.9), Color(UiKit.TEAL, 0.7), 2, 7, 0.2))
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := UiKit.vbox(0)
	pc.add_child(v)
	var cl := UiKit.label(caption.to_upper(), 14, UiKit.TEXT)
	cl.add_theme_font_override("font", UiKit.bold())
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cl)
	var vl := UiKit.label(value.to_upper(), 26, col)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(vl)
	return pc


## The tip strip at the foot of a tab: an info pictogram and one paragraph.
func _tip(text: String) -> Control:
	var tip := PanelContainer.new()
	tip.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.02, 0.06, 0.1, 0.8), Color(UiKit.TEAL, 0.35), 1, 7))
	var tiph := UiKit.hbox(12)
	tip.add_child(tiph)
	tiph.add_child(_icon("info", 30, UiKit.TEAL))
	var tl := _note(text, 16, UiKit.TEXT)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tiph.add_child(tl)
	return tip


# ------------------------------------------------------------------ bounties & ranks
## 0.2.43, after concept/ui/bounties.png: a header (the police officer, the title, the police emblem and what is paid
## or still to collect), the two ranks with hex emblems, six stat tiles with pictograms, then the wanted cards (a picture
## of each pirate ship and its price per zone) beside the galaxy leaderboard (pirates / trade).
func _bounties() -> void:
	var ru := Game.lang() == "ru"
	# --- header
	var hp := PanelContainer.new()
	hp.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.02, 0.07, 0.11, 0.9), Color(UiKit.TEAL, 0.7), 2, 9, 0.22))
	var head := UiKit.hbox(16)
	hp.add_child(head)
	var tp := TextureRect.new()
	tp.texture = load("res://assets/ui/portraits/police.jpg")
	tp.custom_minimum_size = Vector2(UiKit.px(112), UiKit.px(112))
	tp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	head.add_child(tp)
	var tv := UiKit.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	var tl := UiKit.label(Game.t("bounties").to_upper(), 34, UiKit.TEXT)
	tl.add_theme_font_override("font", UiKit.bold())
	tv.add_child(tl)
	tv.add_child(_note("Полиция Конфедерации платит за каждого сбитого пирата на любой станции при стыковке. Помощь другому пилоту — половина награды." if ru else
		"The Confederation police pay for every pirate you shoot down, at any station when you dock. Helping another pilot pays half.", 16, UiKit.DIM))
	head.add_child(tv)
	var em := TextureRect.new()
	em.texture = UiKit.pictogram("police", UiKit.px(72), UiKit.TEAL)
	em.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(em)
	head.add_child(_payout_card(ru))
	content.add_child(hp)
	fine_btn = null
	if bool(Game.state.get("wanted", false)):
		content.add_child(_fine_card(ru))
	# --- ranks
	var ranks := UiKit.hbox(12)
	ranks.add_child(_rank_card("combat", ru))
	ranks.add_child(_rank_card("trade", ru))
	content.add_child(ranks)
	# --- the pilot's numbers
	var cw := content.size.x if content.size.x > 0.0 else get_viewport_rect().size.x * 0.68
	var grid := GridContainer.new()
	grid.columns = 6 if cw >= UiKit.px(1000) else 3
	grid.add_theme_constant_override("h_separation", UiKit.px(8))
	grid.add_theme_constant_override("v_separation", UiKit.px(8))
	grid.add_child(_stat_tile(str(Game.state.get("kills", 0)), "сбито пиратов" if ru else "pirates destroyed", UiKit.ORANGE, "skull"))
	grid.add_child(_stat_tile(UiKit.money(int(Game.state.get("bounty_total", 0))), "получено наград" if ru else "bounties collected", GOLD, "coins"))
	grid.add_child(_stat_tile(str(Game.state.get("jobs_done", 0)), "заданий выполнено" if ru else "jobs done", UiKit.TEAL, "clipboard"))
	grid.add_child(_stat_tile(UiKit.money(int(Game.state.get("trade_profit", 0))), "прибыль от торговли" if ru else "trade profit", UiKit.GREEN, "chart"))
	grid.add_child(_stat_tile("%d / %d" % [Game.state["visited"].size(), Game.galaxy["systems"].size()], "систем посещено" if ru else "systems visited", UiKit.TEAL, "pin"))
	grid.add_child(_stat_tile(str(Game.state.get("deaths", 0)), "раз в плену" if ru else "times captured", UiKit.DIM, "cuffs"))
	content.add_child(grid)
	# --- wanted, then the leaderboard, each across the whole width (0.2.59: twenty places)
	content.add_child(_wanted(ru))
	content.add_child(_leaderboard(ru, cw))


const GOLD := Color(1.0, 0.8, 0.28)


## 0.2.55: a wanted pilot's red card - the ways out (the fine here and now, Marta's errand, a pirate base) and the
## button that pays the fine.
func _fine_card(ru: bool) -> Control:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.2, 0.03, 0.03, 0.94), UiKit.RED, 2, 9, 0.45))
	var h := UiKit.hbox(16)
	pc.add_child(h)
	var ic := TextureRect.new()
	ic.texture = UiKit.pictogram("cuffs", UiKit.px(58), UiKit.RED)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var v := UiKit.vbox(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var tl := UiKit.label("ВЫ В РОЗЫСКЕ" if ru else "YOU ARE WANTED", 24, UiKit.RED)
	tl.add_theme_font_override("font", UiKit.bold())
	v.add_child(tl)
	v.add_child(_note("Полиция нападает на вас во всех системах с законом. Розыск снимут, если заплатить штраф здесь, выполнить срочное поручение Марты или уничтожить пиратскую базу." if ru else
		"The police attack you in every lawful system. You are cleared if you pay the fine here, finish one of Marta's urgent errands or destroy a pirate base.", 16, UiKit.TEXT))
	var can := int(Game.state["cash"]) >= World.FINE
	var bv := UiKit.vbox(4)
	bv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(bv)
	fine_btn = UiKit.button(("Заплатить штраф %s" if ru else "Pay the %s fine") % UiKit.money(World.FINE), _pay_fine, 20)
	fine_btn.custom_minimum_size.y = UiKit.px(48 if not Game.use_touch() else 56)
	fine_btn.disabled = not can
	bv.add_child(fine_btn)
	if not can:
		bv.add_child(_note("не хватает денег" if ru else "not enough cash", 14, UiKit.DIM))
	return pc


func _pay_fine() -> void:
	if int(Game.state["cash"]) < World.FINE or World.inst == null:
		return
	Game.add_cash(-World.FINE)
	World.inst.pardon("fine")
	Sfx.play("ui_buy")
	Game.save_game()
	show_tab("bounties")


## The header's right card: the bounties the station just paid (they are paid on docking), or the ones still to collect
## (a pilot's bounty can arrive while docked), or an empty card.
func _payout_card(ru: bool) -> Control:
	var pend := int(Game.state.get("pending_bounty", 0))
	var paid := int(Game.state.get("bounty_paid_here", 0))
	var on := pend > 0 or paid > 0
	var pc := PanelContainer.new()
	pc.custom_minimum_size.x = UiKit.px(290)
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if on:
		pc.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.24, 0.11, 0.02, 0.94), UiKit.ORANGE, 2, 10, 0.55))
	else:
		pc.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.03, 0.06, 0.09, 0.85), Color(UiKit.DIM, 0.35), 1, 10))
	var h := UiKit.hbox(12)
	pc.add_child(h)
	var ic := TextureRect.new()
	ic.texture = UiKit.pictogram("coins", UiKit.px(50), GOLD if on else Color(UiKit.DIM, 0.6))
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var v := UiKit.vbox(0)
	h.add_child(v)
	var cap := ""
	var amount := ""
	var sub := ""
	if pend > 0:
		cap = "К ПОЛУЧЕНИЮ" if ru else "BOUNTIES TO COLLECT"
		amount = UiKit.money(pend)
		sub = "выплатят при следующей стыковке" if ru else "paid at your next docking"
	elif paid > 0:
		cap = "ВЫПЛАЧЕНО ПРИ СТЫКОВКЕ" if ru else "PAID ON DOCKING"
		amount = "+" + UiKit.money(paid)
		sub = "переведено на ваш счёт" if ru else "added to your cash"
	else:
		cap = "К ПОЛУЧЕНИЮ" if ru else "BOUNTIES TO COLLECT"
		amount = UiKit.money(0)
		sub = "сбейте пирата — полиция заплатит" if ru else "shoot down a pirate to earn one"
	var cl := UiKit.label(cap, 15, Color(1, 0.75, 0.45) if on else UiKit.DIM)
	cl.add_theme_font_override("font", UiKit.bold())
	v.add_child(cl)
	v.add_child(UiKit.label(amount, 32, GOLD if on else UiKit.DIM))
	v.add_child(UiKit.label(sub, 14, UiKit.TEXT if on else UiKit.DIM))
	return pc


## "Wanted": a card per pirate ship - its picture in a bracketed frame, the name, the bounty in each zone.
func _wanted(ru: bool) -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.02, 0.06, 0.1, 0.88), Color(UiKit.TEAL, 0.5), 2, 9))
	var v := UiKit.vbox(8)
	pc.add_child(v)
	var hh := UiKit.hbox(8)
	hh.add_child(Screens._stripes(20))
	var ht := UiKit.label("РОЗЫСК" if ru else "WANTED", 22, UiKit.TEXT)
	ht.add_theme_font_override("font", UiKit.bold())
	hh.add_child(ht)
	v.add_child(hh)
	var bt: Dictionary = Game.economy.get("bounty", {})
	var mult: Dictionary = bt.get("security_mult", {"0": 1.0, "1": 1.2, "2": 1.5})
	var cards := UiKit.hbox(8)
	for id in ["pirate_hulk", "pirate_raider", "pirate_interceptor"]:
		cards.add_child(_wanted_card(id, float(bt.get(id, 0)), mult, ru))
	v.add_child(cards)
	v.add_child(UiKit.label("Асы из заданий и главари пиратских баз стоят дороже." if ru else "Aces from jobs and pirate base chiefs are worth more.", 14, UiKit.DIM))
	return pc


func _wanted_card(id: String, base: float, mult: Dictionary, ru: bool) -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UiKit.panel_style(Color(0.03, 0.07, 0.11, 0.95), Color(UiKit.TEAL, 0.45), 2, 7)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 6
	pc.add_theme_stylebox_override("panel", sb)
	var v := UiKit.vbox(4)
	pc.add_child(v)
	var tex: Texture2D = load("res://assets/ui/ships/%s.png" % id)
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(UiKit.px(150), UiKit.px(92))
	pic.clip_contents = true
	var seed_ := hash(id)
	pic.draw.connect(func():
		var r := Rect2(Vector2.ZERO, pic.size)
		pic.draw_rect(r, Color(0.04, 0.035, 0.11))
		pic.draw_texture_rect(UiKit.glow_texture(), Rect2(r.size * Vector2(0.05, -0.5), r.size * Vector2(1.1, 1.7)), false, Color(0.5, 0.22, 0.75, 0.55))
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_
		for k in 26:
			pic.draw_rect(Rect2(Vector2(rng.randf() * r.size.x, rng.randf() * r.size.y), Vector2.ONE * (1.0 + rng.randf())), Color(1, 1, 1, rng.randf_range(0.3, 0.9)))
		var hgt := r.size.y * 1.3
		var wid := hgt * 16.0 / 9.0
		if wid > r.size.x * 1.25:
			wid = r.size.x * 1.25
			hgt = wid * 9.0 / 16.0
		pic.draw_texture_rect(tex, Rect2((r.size - Vector2(wid, hgt)) * 0.5, Vector2(wid, hgt)), false)
		var L := float(UiKit.px(14))
		var o := float(UiKit.px(5))
		for cn in [[o, o, 1.0, 1.0], [r.size.x - o, o, -1.0, 1.0], [o, r.size.y - o, 1.0, -1.0], [r.size.x - o, r.size.y - o, -1.0, -1.0]]:
			var p := Vector2(cn[0], cn[1])
			pic.draw_line(p, p + Vector2(L * cn[2], 0), UiKit.ORANGE, 2.0)
			pic.draw_line(p, p + Vector2(0, L * cn[3]), UiKit.ORANGE, 2.0))
	v.add_child(pic)
	var nh := UiKit.hbox(6)
	var sk := TextureRect.new()
	sk.texture = UiKit.pictogram("skull", UiKit.px(22), UiKit.RED)
	sk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nh.add_child(sk)
	var nm := UiKit.label(Game.name_of(Game.SHIPS[id]).to_upper(), 16, UiKit.TEXT)
	nm.add_theme_font_override("font", UiKit.bold())
	nm.clip_text = true
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(nm)
	v.add_child(nh)
	var zones := [["0", "Центр" if ru else "Core", UiKit.TEAL], ["1", "Окраины" if ru else "Frontier", UiKit.TEAL],
		["2", "Дикий" if ru else "Wild", UiKit.GREEN]]
	for z in zones:
		var row := UiKit.hbox(5)
		var ci := TextureRect.new()
		ci.texture = UiKit.pictogram("coins", UiKit.px(16), GOLD)
		ci.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ci)
		var zl := UiKit.label(str(z[1]), 15, UiKit.DIM)
		zl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(zl)
		var pl := UiKit.label(UiKit.money(int(base * float(mult.get(z[0], 1.0)))), 16, z[2])
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(pl)
		v.add_child(row)
	return pc


var _lb_key := "profit"   # 0.2.49: trade first - more pilots trade than hunt pirates
const MEDALS := [Color(1.0, 0.8, 0.25), Color(0.8, 0.85, 0.9), Color(0.85, 0.55, 0.3)]


## The galaxy leaderboard: trade profit or pirates destroyed (two chips, trade by default), the top twenty in two
## columns (one on a narrow screen), the player's own place in orange.
const TOP_N := 20


func _leaderboard(ru: bool, cw: float) -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.02, 0.06, 0.1, 0.88), Color(UiKit.TEAL, 0.5), 2, 9))
	var v := UiKit.vbox(5)
	pc.add_child(v)
	var hh := UiKit.hbox(8)
	var tr := TextureRect.new()
	tr.texture = UiKit.pictogram("trophy", UiKit.px(28), GOLD)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hh.add_child(tr)
	var ht := UiKit.label("РЕЙТИНГ ГАЛАКТИКИ" if ru else "GALAXY LEADERBOARD", 18, UiKit.TEXT)
	ht.add_theme_font_override("font", UiKit.bold())
	ht.clip_text = true
	ht.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hh.add_child(ht)
	v.add_child(hh)
	var two := cw >= UiKit.px(620)
	if not Net.online:
		v.add_child(_note("Нет связи с сервером — рейтинги недоступны." if ru else "Offline - the leaderboard is unavailable.", 16, UiKit.DIM))
		return pc
	var now := Time.get_ticks_msec() / 1000.0
	if now - _top_asked > 10.0:
		_top_asked = now
		Net.request_top()
	var chips := UiKit.hbox(6)
	for k in [["profit", "Торговля" if ru else "Trade"], ["kills", "Пираты" if ru else "Pirates"]]:
		var key: String = k[0]
		var b := UiKit.button(str(k[1]), func():
			_lb_key = key
			show_tab("bounties"), 16)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(UiKit.px(130), UiKit.px(36 if not Game.use_touch() else 44))
		if key == _lb_key:
			b.add_theme_stylebox_override("normal", UiKit.panel_style(Color(0.3, 0.13, 0.02, 0.95), UiKit.ORANGE, 2))
			b.add_theme_color_override("font_color", Color(1, 0.85, 0.6))
		chips.add_child(b)
	(hh if two else v).add_child(chips)   # next to the title when there is room
	var rows: Array = (Net.top.get(_lb_key, []) as Array).slice(0, TOP_N)
	if rows.is_empty():
		v.add_child(UiKit.label("—", 17, UiKit.DIM))
	var half := ceili(rows.size() / 2.0) if two and rows.size() > 5 else rows.size()
	var cols := UiKit.hbox(14)
	v.add_child(cols)
	for from in range(0, rows.size(), maxi(half, 1)):
		var col := UiKit.vbox(5)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(_lb_head(ru))
		for i in range(from, mini(from + half, rows.size())):
			col.add_child(_lb_row(i, rows[i], str(rows[i]["name"]) == Net.pilot, ru))
		cols.add_child(col)
	v.add_child(_note(("Вы — %s · пилотов: %d · в игре: %d" if ru else "You are %s · pilots: %d · online: %d") %
		[Net.pilot, Net.pilots_total, Net.players_online], 14, UiKit.DIM))
	return pc


func _lb_head(ru: bool) -> Control:
	var ch := UiKit.hbox(8)
	var c0 := UiKit.label("#", 14, UiKit.DIM)
	c0.custom_minimum_size.x = UiKit.px(26)
	ch.add_child(c0)
	var c1 := UiKit.label("ПИЛОТ" if ru else "PILOT", 14, UiKit.DIM)
	c1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(c1)
	ch.add_child(UiKit.label(("СБИТО" if ru else "KILLS") if _lb_key == "kills" else ("ПРИБЫЛЬ" if ru else "PROFIT"), 14, UiKit.DIM))
	return ch


func _lb_row(i: int, r: Dictionary, me: bool, ru: bool) -> Control:
	var pc := PanelContainer.new()
	var sb: StyleBoxFlat
	if me:
		sb = UiKit.glow_style(Color(0.32, 0.15, 0.02, 0.95), UiKit.ORANGE, 2, 6, 0.4)
	else:
		sb = UiKit.panel_style(Color(0.03, 0.08, 0.12, 0.6), Color(UiKit.TEAL, 0.15), 1, 5)
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	pc.add_theme_stylebox_override("panel", sb)
	var h := UiKit.hbox(8)
	pc.add_child(h)
	var n := UiKit.label("%d" % (i + 1), 17, MEDALS[i] if i < 3 else (UiKit.ORANGE if me else UiKit.DIM))
	n.add_theme_font_override("font", UiKit.bold())
	n.custom_minimum_size.x = UiKit.px(26)
	h.add_child(n)
	var nm := UiKit.label(str(r["name"]) + (("  (вы)" if ru else "  (you)") if me else ""), 17, Color(1, 0.8, 0.5) if me else UiKit.TEXT)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	h.add_child(nm)
	var val := UiKit.label(str(r["v"]) if _lb_key == "kills" else UiKit.money(int(r["v"])), 17, Color(1, 0.8, 0.5) if me else UiKit.GREEN)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(val)
	return pc
