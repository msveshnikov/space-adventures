class_name Screens
extends RefCounted
## Title, settings, pause and "captured" screens (built in code with UiKit).


## Title: the painted concept art with invisible buttons over its PLAY / SETTINGS / EXIT.
static func title(on_play: Callable, on_new: Callable, on_settings: Callable, on_exit: Callable) -> Control:
	var root := Control.new()
	root.theme = UiKit.theme()
	UiKit.full(root)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	UiKit.full(bg)
	root.add_child(bg)
	var tex: Texture2D = load("res://assets/ui/title.jpg")
	var img := TextureRect.new()
	img.texture = tex
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	UiKit.full(img)
	root.add_child(img)
	# painted button rects in image fractions
	var rects := {"play": Rect2(0.057, 0.44, 0.29, 0.1), "settings": Rect2(0.06, 0.58, 0.255, 0.092), "exit": Rect2(0.06, 0.71, 0.225, 0.09)}
	var cbs := {"play": on_play, "settings": on_settings, "exit": on_exit}
	var btns := {}
	for k in rects:
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "pressed", "disabled"]:
			b.add_theme_stylebox_override(st, empty)
		var hov := UiKit.panel_style(Color(1, 1, 1, 0.06), Color(1, 0.8, 0.4, 0.8), 2, 10)
		b.add_theme_stylebox_override("hover", hov)
		b.add_theme_stylebox_override("focus", hov)
		var cb: Callable = cbs[k]
		b.pressed.connect(func():
			Sfx.play("ui_click")
			cb.call())
		root.add_child(b)
		btns[k] = b
	var sub := UiKit.label("КОСМИЧЕСКИЕ ПРИКЛЮЧЕНИЯ" if Game.lang() == "ru" else "", 26, Color(1.0, 0.72, 0.3))
	sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	sub.add_theme_constant_override("outline_size", 8)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(sub)
	var extra := UiKit.hbox(10)
	root.add_child(extra)
	if Game.has_save():
		extra.add_child(UiKit.button(Game.t("new_game"), on_new, 18))
	var lang_b := UiKit.button("EN" if Game.lang() == "ru" else "RU", func():
		Game.settings["lang"] = "en" if Game.lang() == "ru" else "ru"
		Game.save_settings()
		root.get_tree().reload_current_scene(), 18)
	extra.add_child(lang_b)
	var ver := UiKit.label("v" + str(ProjectSettings.get_setting("application/config/version", "")) + "  ·  © 2026 MaxSoft", 14, UiKit.DIM)
	root.add_child(ver)
	var place := func():
		var vs := root.size
		var ts := tex.get_size()
		var s := maxf(vs.x / ts.x, vs.y / ts.y)
		var drawn := ts * s
		var off := (vs - drawn) * 0.5
		for k in rects:
			var r: Rect2 = rects[k]
			var b: Button = btns[k]
			b.position = off + r.position * drawn
			b.size = r.size * drawn
		sub.position = off + Vector2(0.07, 0.355) * drawn
		sub.size = Vector2(0.46 * drawn.x, 40)
		extra.position = off + Vector2(0.065, 0.83) * drawn
		ver.position = Vector2(vs.x - 330, vs.y - 30)
	root.resized.connect(place)
	root.ready.connect(func(): place.call_deferred())
	return root


static func settings(on_back: Callable, on_code := Callable(), on_login := Callable()) -> Control:
	var root := _modal()
	var v := root.get_meta("box") as VBoxContainer
	var ru := Game.lang() == "ru"
	var close := func():
		Game.save_settings()
		on_back.call()
	# header: title + a close cross that is always in the top row
	var head := UiKit.hbox(12)
	var title := UiKit.label(Game.t("settings"), 30, UiKit.ORANGE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var x := UiKit.button("✕", close, 24)
	x.custom_minimum_size = Vector2(UiKit.px(52), UiKit.px(44))
	head.add_child(x)
	v.add_child(head)
	# two columns so the window is wide rather than tall (phones in landscape)
	var cols := UiKit.hbox(UiKit.px(28))
	var left := UiKit.vbox(8)
	var right := UiKit.vbox(8)
	cols.add_child(left)
	cols.add_child(right)
	v.add_child(cols)
	var first: Control = null
	for k in [["music", 0.0, 1.0], ["sfx", 0.0, 1.0], ["sensitivity", 0.4, 2.0]]:
		var h := UiKit.hbox(12)
		var l := UiKit.label(Game.t(k[0]), 20)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var s := HSlider.new()
		s.min_value = k[1]
		s.max_value = k[2]
		s.step = 0.05
		s.value = float(Game.settings.get(k[0], 1.0))
		s.custom_minimum_size = Vector2(UiKit.px(220), UiKit.px(30))
		var key: String = k[0]
		s.value_changed.connect(func(val: float):
			Game.settings[key] = val
			Sfx.refresh_volume())
		h.add_child(s)
		left.add_child(h)
		if first == null:
			first = s
	for k in (["invert_y", "aim_assist", "third_person", "vibration"] if Game.is_tv else ["invert_y", "gyro", "aim_assist", "third_person", "vibration"]):
		var cb := CheckButton.new()
		cb.text = Game.t({"invert_y": "invert", "gyro": "gyro", "aim_assist": "aim_assist", "third_person": "third_person", "vibration": "vibration"}[k])
		cb.button_pressed = bool(Game.settings.get(k, k == "vibration"))
		cb.add_theme_font_size_override("font_size", UiKit.px(20))
		var key2: String = k
		cb.toggled.connect(func(on: bool): Game.settings[key2] = on)
		left.add_child(cb)
	var opts := [["touch", ["auto", "on", "off"]], ["quality", ["auto", "low", "high"]], ["lang", ["ru", "en"]]]
	if Game.is_tv:
		opts.pop_front()
	for opt in opts:
		var h2 := UiKit.hbox(12)
		var l2 := UiKit.label(Game.t({"touch": "touch", "quality": "quality", "lang": "language"}[opt[0]]), 20)
		l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h2.add_child(l2)
		var ob := OptionButton.new()
		ob.add_theme_font_size_override("font_size", UiKit.px(20))
		ob.custom_minimum_size.x = UiKit.px(110)
		for item in opt[1]:
			ob.add_item(str(item))
		ob.selected = maxi(0, (opt[1] as Array).find(str(Game.settings.get(opt[0], opt[1][0]))))
		var key3: String = opt[0]
		var items: Array = opt[1]
		ob.item_selected.connect(func(i: int): Game.settings[key3] = items[i])
		h2.add_child(ob)
		right.add_child(h2)
	var onl := CheckButton.new()
	onl.text = ("Онлайн" if ru else "Online") + ("" if Net.pilot == "" else "  ·  " + Net.pilot)
	onl.button_pressed = not bool(Game.settings.get("offline", false))
	onl.add_theme_font_size_override("font_size", UiKit.px(20))
	onl.toggled.connect(func(on: bool):
		Game.settings["offline"] = not on
		if not on:
			Net.stop()
		elif Net.has_account():
			Net.start())
	right.add_child(onl)
	# 0.2.60: the same pilot on another device
	if Net.has_account() and on_code.is_valid():
		right.add_child(UiKit.button("Код для другого устройства" if ru else "Code for another device", func():
			Game.save_settings()
			on_code.call(), 20))
	if on_login.is_valid():
		right.add_child(UiKit.button("Войти по коду" if ru else "Sign in with a code", func():
			Game.save_settings()
			on_login.call(), 20))
	var back := UiKit.accent_button(Game.t("back"), close, 22)
	right.add_child(back)
	if Game.pad_mode or Game.is_tv:
		var ph := UiKit.label(pad_help(), 15, UiKit.DIM)
		ph.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ph.custom_minimum_size.x = UiKit.px(620)
		v.add_child(ph)
	elif not (Game.is_mobile() or Game.use_touch()):
		var help := UiKit.label(("Управление: мышь — поворот (виртуальный джойстик от центра), W/S — газ, A/D — крен, стрелки — тангаж/рыскание, " +
			"ЛКМ/Пробел — огонь, ПКМ/R — ракета, T — цель, J — маршевый, H — прыжок, M — карта, F — стыковка, Enter — фразы пилотам, 1/2/3 — энергия в щиты/двигатели/оружие, 4 — поровну, V — вид из кабины / сзади, Esc — пауза.") if ru else
			("Controls: mouse steers (virtual stick from the centre), W/S throttle, A/D roll, arrows pitch/yaw, LMB/Space fire, RMB/R missile, " +
			"T target, J cruise, H jump, M map, F dock, Enter phrases to pilots, 1/2/3 power to shields/engines/weapons, 4 even, V cockpit / outside view, Esc pause."), 15, UiKit.DIM)
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		help.custom_minimum_size.x = UiKit.px(620)
		v.add_child(help)
	root.set_meta("on_cancel", close)
	root.set_meta("focus", first)
	return root


## Gamepad layout (settings, pause): what every button does.
static func pad_help() -> String:
	if Game.lang() == "ru":
		return ("Геймпад: левый стик — курс, правый — крен (←→) и газ (↑↓). RT — лазеры, LT или B — ракета, A — стыковка, "
			+ "X — маршевый двигатель, Y — гиперпрыжок, LB/RB — следующая цель. Крестовина: ↑↓ — газ, ← — энергия в щиты, "
			+ "→ — в оружие; L3 — в двигатели, R3 — поровну. Select — карта, Start — пауза. На станции: Y — взлёт, Select — карта."
			+ ("\nПульт телевизора: стрелки — курс, OK — огонь, «Назад» — меню паузы со всеми командами." if Game.is_tv else ""))
	return ("Gamepad: left stick - course, right stick - roll (left/right) and throttle (up/down). RT lasers, LT or B missile, "
		+ "A dock, X cruise drive, Y hyperjump, LB/RB next target. D-pad: up/down throttle, left - power to shields, "
		+ "right - to weapons; L3 - to engines, R3 - even. Select - map, Start - pause. Docked: Y - launch, Select - map."
		+ ("\nTV remote: arrows steer, OK fires, Back opens the pause menu with every command." if Game.is_tv else ""))


static func pause(on_resume: Callable, on_settings: Callable, on_menu: Callable, on_skip_tut: Callable, actions: Array = [],
		on_chat := Callable()) -> Control:
	var root := _modal()
	var v := root.get_meta("box") as VBoxContainer
	v.add_child(UiKit.label(Game.t("pause"), 32, UiKit.ORANGE))
	v.add_child(UiKit.label("%s: %s   ·   %s: %s" % [Game.t("rank_combat"), Game.combat_rank(), Game.t("rank_trade"), Game.trade_rank()], 18, UiKit.TEAL))
	var res := UiKit.accent_button(Game.t("resume"), on_resume, 24)
	v.add_child(res)
	if not actions.is_empty():
		# TV remote: the flight commands in a grid (three per row)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", UiKit.px(8))
		grid.add_theme_constant_override("v_separation", UiKit.px(8))
		for a in actions:
			var b := UiKit.button(str(a[0]), a[1], 20)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(b)
		v.add_child(grid)
	if on_chat.is_valid():
		v.add_child(UiKit.button("Сказать пилотам" if Game.lang() == "ru" else "Talk to pilots", on_chat, 22))
	v.add_child(UiKit.button(Game.t("settings"), on_settings, 22))
	if not bool(Game.state.get("tutorial_done", false)):
		v.add_child(UiKit.button(Game.t("skip_tutorial"), on_skip_tut, 20))
	v.add_child(UiKit.button(Game.t("to_menu"), on_menu, 22))
	if Game.pad_mode and not Game.is_tv:
		var ph := UiKit.label(pad_help(), 15, UiKit.DIM)
		ph.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ph.custom_minimum_size.x = UiKit.px(560)
		v.add_child(ph)
	root.set_meta("on_cancel", on_resume)
	root.set_meta("focus", res)
	return root


## The ready-made phrases as buttons (0.2.62), for the gamepad and the TV remote. on_pick gets the phrase id.
static func phrases(on_pick: Callable, on_back: Callable) -> Control:
	var root := _modal()
	var v := root.get_meta("box") as VBoxContainer
	v.add_child(UiKit.label("Сказать пилотам в системе" if Game.lang() == "ru" else "Tell the pilots in this system", 28, UiKit.ORANGE))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", UiKit.px(8))
	grid.add_theme_constant_override("v_separation", UiKit.px(8))
	for p in Chat.PHRASES:
		var id := str(p[0])
		var b := UiKit.button(Chat.text(id), func(): on_pick.call(id), 22, 210)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
	v.add_child(grid)
	v.add_child(UiKit.button(Game.t("back"), on_back, 22))
	root.set_meta("on_cancel", on_back)
	root.set_meta("focus", grid.get_child(0))
	return root


## Shot down: captured by pirates, or arrested by the Confederation police (arrested = true). 0.2.40: laid out after
## concept/ui/captured.png - the captain (or the officer) on the left, on the right the ransom, the cargo that is gone
## (goods icons, tonnes, value), the ship that is gone (its picture and price), what is kept, and a big Continue.
## cargo: good id -> tonnes taken.
static func captured(ransom: int, cargo: Dictionary, arrested: bool, ship_lost: String, on_continue: Callable) -> Control:
	var ru := Game.lang() == "ru"
	var acc := Color(0.45, 0.7, 1.0) if arrested else Color(1.0, 0.27, 0.22)
	var root := Control.new()
	root.theme = UiKit.theme()
	UiKit.full(root)
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	root.set_meta("arrested", arrested)
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.03, 0.1, 0.9) if arrested else Color(0.1, 0.01, 0.01, 0.9)
	UiKit.full(bg)
	root.add_child(bg)
	var box := HBoxContainer.new()
	box.anchor_left = 0.04
	box.anchor_right = 0.96
	box.anchor_top = 0.05
	box.anchor_bottom = 0.95
	box.add_theme_constant_override("separation", UiKit.px(18))
	root.add_child(box)
	# the portrait, framed and glowing in the accent colour
	var pf := PanelContainer.new()
	var pst := UiKit.glow_style(Color(0, 0, 0, 0.6), acc, 2, 12, 0.5)
	pst.set_content_margin_all(3)
	pf.add_theme_stylebox_override("panel", pst)
	pf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pf.size_flags_stretch_ratio = 0.62
	var tr := TextureRect.new()
	var full := "res://assets/ui/portraits/pirate_captain_full.jpg"
	tr.texture = load("res://assets/ui/portraits/police.jpg" if arrested else (full if ResourceLoader.exists(full) else "res://assets/ui/portraits/pirate_captain.jpg"))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.custom_minimum_size = Vector2(UiKit.px(150), 0)
	pf.add_child(tr)
	box.add_child(pf)
	# the right side scrolls on short screens, so Continue is always reachable
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.follow_focus = true
	box.add_child(sc)
	var v := UiKit.vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	# title plate
	var tp := PanelContainer.new()
	tp.add_theme_stylebox_override("panel", UiKit.glow_style(Color(acc.r * 0.3, acc.g * 0.3, acc.b * 0.3, 0.95), acc, 2, 14, 0.6))
	var th := UiKit.hbox(14)
	th.alignment = BoxContainer.ALIGNMENT_CENTER
	th.add_child(_picto("badge" if arrested else "skull", 40, acc.lightened(0.3)))
	var tl := UiKit.label(Game.t("arrested" if arrested else "captured"), 34, acc.lightened(0.45))
	tl.add_theme_font_override("font", UiKit.bold())
	th.add_child(tl)
	tp.add_child(th)
	v.add_child(tp)
	var say: Label
	if arrested:
		say = UiKit.label(("«Пилот, вы задержаны за нападение на мирных граждан. Штраф списан, корабль конфискован. "
			+ "Розыск снят — и впредь без глупостей».") if ru else
			("\"Pilot, you are under arrest for attacking lawful citizens. The fine is paid, your ship is impounded. "
			+ "Your record is cleared - no more nonsense.\""), 18, UiKit.TEXT)
	else:
		say = UiKit.label(("«Хороший кораблик был. Был. Плати — и проваливай на ближайшую станцию».") if ru else
			"\"Nice little ship you had. Had. Pay up and get lost to the nearest station.\"", 18, UiKit.TEXT)
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	say.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sp := PanelContainer.new()
	sp.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.01, 0.03, 0.05, 0.8), Color(UiKit.TEAL, 0.3), 1, 8))
	sp.add_child(say)
	v.add_child(sp)
	# the ransom (the fine)
	var rp := PanelContainer.new()
	rp.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.14, 0.03, 0.02, 0.92) if not arrested else Color(0.02, 0.05, 0.12, 0.92), acc, 2, 12, 0.45))
	var rh := UiKit.hbox(16)
	rh.alignment = BoxContainer.ALIGNMENT_CENTER
	rh.add_child(_picto("coins", 44, Color(1.0, 0.82, 0.3)))
	rh.add_child(UiKit.label((Game.t("fine" if arrested else "ransom")).to_upper(), 22, UiKit.TEXT))
	var rl := UiKit.label(UiKit.money(ransom), 38, Color(1.0, 0.84, 0.35))
	rl.add_theme_font_override("font", UiKit.bold())
	rh.add_child(rl)
	rp.add_child(rh)
	v.add_child(rp)
	# what is gone: the cargo and the ship, side by side
	var lr := UiKit.hbox(10)
	v.add_child(lr)
	var cp := _loss_panel("box", Game.t("seized_cargo" if arrested else "lost_cargo"))
	var cv: VBoxContainer = cp.get_meta("body")
	var total := 0
	var tons := "т" if ru else "t"
	for g in Game.economy["goods"]:
		var id := str(g["id"])
		var q := int(cargo.get(id, 0))
		if q <= 0:
			continue
		var val := q * int(g.get("base", 0))
		total += val
		var r := UiKit.hbox(8)
		var gi := TextureRect.new()
		gi.texture = StationUi.good_icon(id)
		gi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gi.custom_minimum_size = Vector2(UiKit.px(30), UiKit.px(30))
		r.add_child(gi)
		var nl := UiKit.label(Game.name_of(g), 17, UiKit.TEXT)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(nl)
		r.add_child(UiKit.label("%d %s" % [q, tons], 17, UiKit.TEXT))
		cv.add_child(r)
	if total == 0:
		cv.add_child(UiKit.label("Трюм был пуст" if ru else "The hold was empty", 17, UiKit.DIM))
	cv.add_child(_hline(acc))
	var tot := UiKit.hbox(8)
	var tt := UiKit.label("НА СУММУ" if ru else "TOTAL VALUE", 16, acc)
	tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tot.add_child(tt)
	tot.add_child(UiKit.label("≈ " + UiKit.money(total), 17, acc))
	cv.add_child(tot)
	lr.add_child(cp)
	var shp := _loss_panel("ship", Game.t("seized_ship" if arrested else "lost_ship"))
	var shv: VBoxContainer = shp.get_meta("body")
	var si := TextureRect.new()
	var spath := "res://assets/ui/ships/%s.png" % ship_lost
	if ResourceLoader.exists(spath):
		si.texture = load(spath)
	si.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	si.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	si.custom_minimum_size = Vector2(UiKit.px(190), UiKit.px(96))
	si.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shv.add_child(si)
	var sn := UiKit.label(Game.name_of(Game.SHIPS.get(ship_lost, {})), 19, UiKit.TEXT)
	sn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shv.add_child(sn)
	var sv := UiKit.label(UiKit.money(int(Game.SHOP.get(ship_lost, {}).get("price", 0))), 18, acc)
	sv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shv.add_child(sv)
	lr.add_child(shp)
	# what is kept: the upgrades and a free Sparrow (the concept's "insurance payout" plate)
	var kp := PanelContainer.new()
	kp.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.02, 0.1, 0.12, 0.92), UiKit.TEAL, 2, 12, 0.35))
	var kh := UiKit.hbox(14)
	kh.add_child(_picto("shield", 42, UiKit.TEAL))
	var kv := UiKit.vbox(2)
	kv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var k1 := UiKit.label("ВСЕ УЛУЧШЕНИЯ СОХРАНЕНЫ" if ru else "ALL UPGRADES KEPT", 21, UiKit.TEAL)
	k1.add_theme_font_override("font", UiKit.bold())
	kv.add_child(k1)
	var k2 := UiKit.label("Они ваши навсегда. Новый «Воробей» ждёт на станции — бесплатно." if ru else
		"They are yours for good. A new Sparrow waits at the station, free of charge.", 16, UiKit.TEXT)
	k2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	kv.add_child(k2)
	kh.add_child(kv)
	kp.add_child(kh)
	v.add_child(kp)
	var cont := UiKit.big_button(Game.t("continue").to_upper(), on_continue, UiKit.ORANGE, "jump", 26)
	cont.custom_minimum_size = Vector2(UiKit.px(320), UiKit.px(62))
	cont.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(cont)
	root.set_meta("focus", cont)
	return root


static func _picto(kind: String, sz: int, col: Color) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UiKit.pictogram(kind, UiKit.px(sz), col)
	t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return t


static func _hline(col: Color) -> Control:
	var r := ColorRect.new()
	r.color = Color(col, 0.45)
	r.custom_minimum_size = Vector2(0, 1)
	return r


## A teal glass panel with a pictogram and a title; its body (meta "body") takes the rows.
static func _loss_panel(kind: String, title: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.01, 0.05, 0.08, 0.92), Color(UiKit.TEAL, 0.7), 2, 10, 0.2))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UiKit.vbox(6)
	p.add_child(v)
	var h := UiKit.hbox(10)
	h.add_child(_picto(kind, 28, UiKit.TEAL))
	var l := UiKit.label(title.to_upper(), 19, UiKit.TEAL)
	l.add_theme_font_override("font", UiKit.bold())
	h.add_child(l)
	v.add_child(h)
	v.add_child(_hline(UiKit.TEAL))
	var body := UiKit.vbox(5)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	p.set_meta("body", body)
	return p


## 0.2.41, after concept/ui/dialogue.png: Marta's call as a window of its own over the hangar. Her portrait on the left;
## her name, what happened and three answers (take it / tell me more / not now) in the middle; on the right the reward
## panel (fee, clock, the load, the route, the danger) and a big Accept. `o` is the offer (Contracts.errand_offer), or
## with `paid` set the finished errand: then it is her thank-you with what was paid and one button.
static func marta(o: Dictionary, need: int, paid: bool, text: String, on_take: Callable, on_no: Callable) -> Control:
	var ru := Game.lang() == "ru"
	var root := Control.new()
	root.theme = UiKit.theme()
	UiKit.full(root)
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	root.set_meta("marta", "thanks" if paid else "offer")
	root.set_meta("on_cancel", on_no)
	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.02, 0.05, 0.45)
	UiKit.full(bg)
	root.add_child(bg)
	var touch := Game.use_touch() or Game.is_mobile()
	var win := PanelContainer.new()
	win.anchor_left = 0.04
	win.anchor_right = 0.96
	win.anchor_top = 0.04 if touch else 0.14
	win.anchor_bottom = 0.96 if touch else 0.92
	var wst := UiKit.glow_style(Color(0.01, 0.06, 0.09, 0.93), UiKit.TEAL, 2, 16, 0.5)
	wst.set_content_margin_all(UiKit.px(12))
	win.add_theme_stylebox_override("panel", wst)
	root.add_child(win)
	var wv := UiKit.vbox(UiKit.px(8))
	win.add_child(wv)
	# title bar: /// URGENT CALL ......... [target] MEDICAL · URGENT
	var hb := UiKit.hbox(UiKit.px(10))
	hb.add_child(_stripes(26))
	var tl := UiKit.label(("ПОРУЧЕНИЕ ВЫПОЛНЕНО" if ru else "ERRAND DONE") if paid else ("СРОЧНЫЙ ВЫЗОВ" if ru else "URGENT CALL"), 28, UiKit.TEXT)
	tl.add_theme_font_override("font", UiKit.bold())
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(tl)
	var tag := PanelContainer.new()
	tag.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.12, 0.06, 0.01, 0.9), UiKit.ORANGE, 2, 10, 0.3))
	var tgh := UiKit.hbox(UiKit.px(8))
	tgh.add_child(_picto("star" if paid else "target", 22, UiKit.ORANGE.lightened(0.2)))
	tgh.add_child(UiKit.label(("СТАНЦИЯ СПАСЕНА" if ru else "STATION SAVED") if paid else Contracts.errand_tag(o), 17, UiKit.TEXT))
	tag.add_child(tgh)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(tag)
	wv.add_child(hb)
	wv.add_child(_hline(UiKit.TEAL))
	var body := UiKit.hbox(UiKit.px(14))
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wv.add_child(body)
	# the portrait
	var pf := PanelContainer.new()
	var pst := UiKit.glow_style(Color(0, 0, 0, 0.6), UiKit.TEAL, 2, 12, 0.35)
	pst.set_content_margin_all(3)
	pf.add_theme_stylebox_override("panel", pst)
	pf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pf.size_flags_stretch_ratio = 0.62
	var por := TextureRect.new()
	var full := "res://assets/ui/portraits/instructor_full.jpg"
	por.texture = load(full if ResourceLoader.exists(full) else "res://assets/ui/portraits/instructor.jpg")
	por.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	por.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	por.custom_minimum_size = Vector2(UiKit.px(120), 0)
	pf.add_child(por)
	body.add_child(pf)
	# the middle: name, words, answers
	var mid := UiKit.vbox(UiKit.px(6))
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_stretch_ratio = 1.3
	body.add_child(mid)
	var nh := UiKit.hbox(UiKit.px(8))
	nh.add_child(_stripes(20))
	var nl := UiKit.label(Game.name_of(Game.tutorial_data.get("instructor", {})).to_upper(), 22, UiKit.TEXT)
	nl.add_theme_font_override("font", UiKit.bold())
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nh.add_child(nl)
	mid.add_child(nh)
	mid.add_child(_hline(UiKit.TEAL))
	var tsc := ScrollContainer.new()
	tsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tsc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_child(tsc)
	var say := UiKit.label(text, 19, UiKit.TEXT)
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	say.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tsc.add_child(say)
	root.set_meta("text", say)
	var focus: Control = null
	if paid:
		var ok := _answer("chat", "Спасибо, Марта!" if ru else "Thanks, Marta!", on_no, true)
		mid.add_child(ok)
		focus = ok
	else:
		var take := _answer("jump", "Берусь!" if ru else "I'll take it!", on_take, true)
		take.disabled = need > 0
		take.name = "Take"
		mid.add_child(take)
		var story := text
		# (a lambda copies the locals it sees when it is made, so the button is looked up through the root)
		var more := _answer("chat", "Расскажи подробнее" if ru else "Tell me more", func():
			var det := Contracts.errand_details(o)
			var mb: Button = root.get_meta("more")
			if say.text == det:
				say.text = story
				mb.text = "Расскажи подробнее" if ru else "Tell me more"
			else:
				say.text = det
				mb.text = "А что случилось?" if ru else "What happened again?", false)
		more.name = "More"
		mid.add_child(more)
		var no := _answer("cross", "Не сейчас" if ru else "Not right now", on_no, false)
		no.name = "No"
		mid.add_child(no)
		focus = take if need <= 0 else more
		root.set_meta("take", take)
		root.set_meta("more", more)
	# the right: the reward
	var rp := PanelContainer.new()
	rp.add_theme_stylebox_override("panel", UiKit.glow_style(Color(0.01, 0.05, 0.08, 0.92), Color(UiKit.TEAL, 0.8), 2, 12, 0.25))
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rp.size_flags_stretch_ratio = 0.95
	body.add_child(rp)
	var rv := UiKit.vbox(UiKit.px(6))
	rp.add_child(rv)
	var rh := UiKit.hbox(UiKit.px(8))
	rh.add_child(_stripes(20))
	var rt := UiKit.label(("НАГРАДА ПОЛУЧЕНА" if ru else "REWARD PAID") if paid else ("НАГРАДА" if ru else "MISSION REWARD"), 21, UiKit.TEXT)
	rt.add_theme_font_override("font", UiKit.bold())
	rh.add_child(rt)
	rv.add_child(rh)
	rv.add_child(_hline(UiKit.ORANGE))
	var tons := "т" if ru else "t"
	var gold := Color(1.0, 0.84, 0.35)
	if paid:
		rv.add_child(_reward_row(UiKit.pictogram("coins", UiKit.px(30), gold), "+" + UiKit.money(int(o.get("reward", 0))), UiKit.GREEN, 23))
		rv.add_child(_reward_row(StationUi.good_icon(str(o.get("good", ""))), "%s · %d %s %s" % [Contracts.good_name(str(o.get("good", ""))),
			int(o.get("qty", 0)), tons, "доставлено" if ru else "delivered"], UiKit.TEXT))
		rv.add_child(_reward_row(UiKit.pictogram("station", UiKit.px(30), UiKit.TEAL),
			Contracts.station_name(int(o.get("sys", 0)), int(o.get("to_st", 0))), UiKit.TEXT))
		rv.add_child(_reward_row(UiKit.pictogram("star", UiKit.px(30), gold), ("Поручений Марты: %d" if ru else "Marta's errands: %d") %
			int(Game.state.get("errands_done", 0)), UiKit.TEXT))
	else:
		rv.add_child(_reward_row(UiKit.pictogram("coins", UiKit.px(30), gold), UiKit.money(int(o["reward"])), gold, 23))
		rv.add_child(_reward_row(UiKit.pictogram("clock", UiKit.px(30), UiKit.TEAL), ("%s на доставку" if ru else "%s to deliver") %
			Contracts._clock(float(o["time"])), UiKit.TEXT))
		rv.add_child(_reward_row(StationUi.good_icon(str(o["good"])), "%s · %d %s %s" % [Contracts.good_name(str(o["good"])), int(o["qty"]),
			tons, "бесплатно" if ru else "free"], UiKit.TEXT))
		rv.add_child(_reward_row(UiKit.pictogram("route", UiKit.px(30), UiKit.TEAL), "%.0f %s → %s" % [float(o["km"]), "км" if ru else "km",
			Contracts.station_name(int(o["sys"]), int(o["to_st"]))], UiKit.TEXT))
		var hi := Contracts.errand_risk(o) >= 0.9
		rv.add_child(_reward_row(UiKit.pictogram("skull", UiKit.px(30), UiKit.RED if hi else UiKit.ORANGE),
			(("Засада почти наверняка" if hi else "Засада возможна") if ru else ("Ambush almost certain" if hi else "Ambush possible")),
			UiKit.RED.lightened(0.2) if hi else UiKit.ORANGE))
		if need > 0:
			rv.add_child(_reward_row(UiKit.pictogram("box", UiKit.px(30), UiKit.ORANGE), ("Освободи в трюме ещё %d т" if ru else
				"Free %d more t in your hold") % need, UiKit.ORANGE))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(gap)
	if not paid:
		var acc := UiKit.big_button("ПРИНЯТЬ" if ru else "ACCEPT", on_take, UiKit.ORANGE, "jump", 24)
		acc.disabled = need > 0
		acc.name = "Accept"
		rv.add_child(acc)
		root.set_meta("accept", acc)
	root.set_meta("focus", focus)
	return root


## What this docking paid (0.2.56): the delivered and scouting jobs, the pirate bounties. It comes before Marta's
## window, which used to cover the "Job done!" toasts. on_ok goes on to her.
static func jobs_done(jobs: Array, bounty: int, on_ok: Callable) -> Control:
	var ru := Game.lang() == "ru"
	var root := _modal(Color(0, 0.02, 0.05, 0.55))
	root.set_meta("marta", "jobs")
	root.set_meta("on_cancel", on_ok)
	var v := root.get_meta("box") as VBoxContainer
	var hb := UiKit.hbox(UiKit.px(10))
	hb.add_child(_stripes(26))
	var one := jobs.size() == 1
	var tl := UiKit.label((("ЗАДАНИЕ ВЫПОЛНЕНО" if one else "ЗАДАНИЯ ВЫПОЛНЕНЫ") if ru else ("JOB DONE" if one else "JOBS DONE")), 28, UiKit.GREEN)
	tl.add_theme_font_override("font", UiKit.bold())
	hb.add_child(tl)
	v.add_child(hb)
	v.add_child(_hline(UiKit.TEAL))
	var gold := Color(1.0, 0.84, 0.35)
	var tons := "т" if ru else "t"
	var total := bounty
	var rows := UiKit.vbox(UiKit.px(6))
	rows.custom_minimum_size.x = UiKit.px(560)
	v.add_child(rows)
	for j in jobs:
		var r := int(j.get("reward", 0))
		total += r
		var line := ""
		var icon: Texture2D
		if str(j.get("type", "")) == "delivery":
			icon = StationUi.good_icon(str(j["good"]))
			line = ("Доставка: %d %s «%s» → %s" if ru else "Delivery: %d %s of %s → %s") % [int(j["qty"]), tons,
				Contracts.good_name(str(j["good"])), Contracts.station_name(int(j["sys"]), int(j["station"]))]
		else:
			icon = UiKit.pictogram("route", UiKit.px(30), UiKit.TEAL)
			line = ("Разведка: карты системы %s" if ru else "Scouting: charts of %s") % Game.sys_name(int(j["sys"]))
		rows.add_child(_reward_row(icon, "%s   +%s" % [line, UiKit.money(r)], UiKit.TEXT))
	if bounty > 0:
		rows.add_child(_reward_row(UiKit.pictogram("skull", UiKit.px(30), UiKit.ORANGE), ("Награды за пиратов   +%s" if ru else
			"Pirate bounties   +%s") % UiKit.money(bounty), UiKit.TEXT))
	rows.add_child(_reward_row(UiKit.pictogram("coins", UiKit.px(30), gold), ("Итого: +%s" if ru else "Total: +%s") % UiKit.money(total),
		UiKit.GREEN, 23))
	var ok := UiKit.accent_button("Отлично!" if ru else "Great!", on_ok, 24)
	ok.name = "Ok"
	v.add_child(ok)
	root.set_meta("ok", ok)
	root.set_meta("focus", ok)
	return root


## The orange "///" in front of a title.
static func _stripes(size: int) -> Label:
	var l := UiKit.label("///", size, UiKit.ORANGE)
	l.add_theme_font_override("font", UiKit.bold())
	return l


## An answer in Marta's dialog: a wide glass button with a pictogram on the left (the first one rimmed in orange).
static func _answer(kind: String, text: String, cb: Callable, main: bool) -> Button:
	var b := UiKit.button(text, cb, 20)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var rim := UiKit.ORANGE if main else Color(UiKit.TEAL, 0.55)
	b.add_theme_stylebox_override("normal", UiKit.glow_style(Color(0.02, 0.12 if main else 0.07, 0.15 if main else 0.1, 0.92), rim, 2, 8, 0.35 if main else 0.0))
	var hov := UiKit.glow_style(Color(0.04, 0.2, 0.24, 0.96), UiKit.ORANGE.lightened(0.2) if main else UiKit.TEAL, 2, 8, 0.6)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("focus", hov)
	b.add_theme_stylebox_override("disabled", UiKit.panel_style(Color(0.02, 0.05, 0.07, 0.6), Color(rim, 0.3), 2, 8))
	b.icon = UiKit.pictogram(kind, UiKit.px(24), UiKit.ORANGE.lightened(0.2) if main else UiKit.TEAL)
	b.add_theme_constant_override("h_separation", UiKit.px(12))
	b.custom_minimum_size.y = UiKit.px(48)
	return b


## A reward line: an icon and a text on dark glass.
static func _reward_row(icon: Texture2D, text: String, col: Color, size: int = 18) -> PanelContainer:
	var p := PanelContainer.new()
	var st := UiKit.panel_style(Color(0.02, 0.09, 0.12, 0.85), Color(UiKit.TEAL, 0.3), 1, 6)
	st.content_margin_top = UiKit.px(4)
	st.content_margin_bottom = UiKit.px(4)
	p.add_theme_stylebox_override("panel", st)
	var h := UiKit.hbox(UiKit.px(10))
	var t := TextureRect.new()
	t.texture = icon
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(UiKit.px(30), UiKit.px(30))
	h.add_child(t)
	var l := UiKit.label(text, size, col)
	if size > 18:
		l.add_theme_font_override("font", UiKit.bold())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	p.add_child(h)
	return p


## Crashed into an asteroid, a station or a planet: Marta's rescue crew tows you home, nothing but the cargo is lost.
static func crashed(cargo_lost: int, on_continue: Callable) -> Control:
	var root := _modal(Color(0.01, 0.07, 0.09, 0.88))
	root.set_meta("crashed", true)
	var v := root.get_meta("box") as VBoxContainer
	var ru := Game.lang() == "ru"
	var h := UiKit.hbox(18)
	var tr := TextureRect.new()
	tr.texture = load("res://assets/ui/portraits/instructor.jpg")
	tr.custom_minimum_size = Vector2(UiKit.px(200), UiKit.px(200))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	h.add_child(tr)
	var col := UiKit.vbox(8)
	col.add_child(UiKit.label("КОРАБЛЬ РАЗБИТ" if ru else "SHIP WRECKED", 32, UiKit.ORANGE))
	var say := UiKit.label(("«Живой? Вот и славно. Спасатели вытащили тебя из обломков и дотащили до станции, "
		+ "страховка восстановила корабль. А груз разлетелся по космосу — его уже не собрать. "
		+ "И сбавляй ход возле камней, пилот».") if ru else
		("\"Still breathing? Good. The rescue crew pulled you out of the wreck and towed you to the station, "
		+ "the insurance rebuilt your ship. Your cargo is scattered across space though - that's gone. "
		+ "And ease off the throttle near rocks, pilot.\""), 19, UiKit.TEXT)
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	say.custom_minimum_size.x = UiKit.px(380)
	col.add_child(say)
	col.add_child(UiKit.label(("Корабль и улучшения сохранены, штрафа нет" if ru else "Ship and upgrades kept, no fine"), 20, UiKit.GREEN))
	col.add_child(UiKit.label("%s: %d %s" % [Game.t("lost_cargo"), cargo_lost, "т" if ru else "t"], 20, UiKit.TEXT))
	h.add_child(col)
	v.add_child(h)
	var cont := UiKit.accent_button(Game.t("continue"), on_continue, 24)
	v.add_child(cont)
	root.set_meta("focus", cont)
	return root


## First start: the pilot's name in the shared galaxy (or play offline). The field and its button come first and, where
## the system brings up an on-screen keyboard, the window sits at the very top: the keyboard takes the lower half of a
## phone's screen, and pilots had to type their name blind under it (before 0.2.58).
static func pilot_name(on_ok: Callable, on_offline: Callable, on_back: Callable, error: String = "", on_login := Callable()) -> Control:
	var root := _modal()
	var v := root.get_meta("box") as VBoxContainer
	var ru := Game.lang() == "ru"
	_above_keyboard(root)
	v.add_child(UiKit.label("Ваш позывной в галактике" if ru else "Your pilot call sign", 28, UiKit.ORANGE))
	var row := UiKit.hbox(12)
	var le := LineEdit.new()
	le.max_length = 20
	le.placeholder_text = "Орёл-7" if ru else "Hawk-7"
	le.custom_minimum_size = Vector2(UiKit.px(330), UiKit.px(48))
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.add_theme_font_size_override("font_size", UiKit.px(24))
	row.add_child(le)
	var err := UiKit.label(error, 18, UiKit.RED)
	err.visible = error != ""
	var go := func():
		var n := le.text.strip_edges()
		if n.length() >= 2:
			DisplayServer.virtual_keyboard_hide()
			on_ok.call(n)
		else:
			err.text = "Введите имя: хотя бы 2 символа" if ru else "Type a name: at least 2 characters"
			err.visible = true
	le.text_submitted.connect(func(_t: String): go.call())
	row.add_child(UiKit.accent_button("В галактику" if ru else "Fly online", go, 24))
	v.add_child(row)
	v.add_child(err)
	var info := UiKit.label(("Другие пилоты летают рядом с вами: можно торговать на общем рынке, охотиться на пиратов "
		+ "и попадать в рейтинги. Напасть на мирного пилота в защищённой системе — значит попасть в розыск "
		+ "(снять его можно штрафом на станции, поручением Марты или уничтожив пиратскую базу).") if ru else
		("Other pilots fly next to you: one shared market, pirate hunting and leaderboards. "
		+ "Attack a lawful pilot in secure space and you become WANTED "
		+ "(a fine at a station, one of Marta's errands or a destroyed pirate base clears it)."), 18, UiKit.TEXT)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = UiKit.px(520)
	v.add_child(info)
	var h := UiKit.hbox(12)
	if on_login.is_valid():
		var lb := UiKit.button("У меня уже есть пилот" if ru else "I already have a pilot", on_login, 20)
		h.add_child(lb)
		root.set_meta("login", lb)
	h.add_child(UiKit.button("Играть офлайн" if ru else "Play offline", on_offline, 20))
	h.add_child(UiKit.button(Game.t("back"), on_back, 20))
	v.add_child(h)
	root.ready.connect(func(): le.grab_focus.call_deferred())
	root.set_meta("focus", le)
	root.set_meta("field", le)
	root.set_meta("on_cancel", on_back)
	return root


## A window with a text field sits at the top where the system brings up an on-screen keyboard.
static func _above_keyboard(root: Control) -> void:
	if Game.use_touch() or Game.is_mobile() or DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		var cc := root.get_meta("center") as CenterContainer
		cc.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		root.ready.connect(func(): cc.offset_top = UiKit.safe_insets(root).y + UiKit.px(6))


## 0.2.60: the one-time code that opens this pilot on another device. The code comes from the server (Net.link_code).
static func link_code(on_back: Callable) -> Control:
	var root := _modal()
	var v := root.get_meta("box") as VBoxContainer
	var ru := Game.lang() == "ru"
	v.add_child(UiKit.label("Код для другого устройства" if ru else "Code for another device", 28, UiKit.ORANGE))
	v.add_child(UiKit.label(("Пилот: %s" if ru else "Pilot: %s") % Net.pilot, 20, UiKit.TEAL))
	var row := UiKit.hbox(20)
	var big := UiKit.label("…", 54, UiKit.TEXT)
	big.add_theme_font_override("font", UiKit.bold())
	row.add_child(big)
	var copy := UiKit.button("Скопировать" if ru else "Copy", func(): DisplayServer.clipboard_set(str(root.get_meta("code", ""))), 20)
	copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	copy.visible = false
	row.add_child(copy)
	v.add_child(row)
	var left := UiKit.label("Получаем код…" if ru else "Getting the code…", 18, UiKit.DIM)
	v.add_child(left)
	var info := UiKit.label(("На другом устройстве откройте игру, нажмите «Играть» → «У меня уже есть пилот» "
		+ "(или «Настройки» → «Войти по коду») и введите эти цифры. Там откроется этот же пилот со всем прогрессом.\n"
		+ "Код работает один раз. Не показывайте его другим: кто его введёт, получит вашего пилота.") if ru else
		("On the other device open the game, press Play, then \"I already have a pilot\" (or Settings, \"Sign in with a code\") "
		+ "and type these digits. The same pilot opens there with all the progress.\n"
		+ "The code works once. Do not show it to others: whoever types it gets your pilot."), 18, UiKit.TEXT)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = UiKit.px(560)
	v.add_child(info)
	var back := UiKit.accent_button(Game.t("back"), on_back, 22)
	v.add_child(back)
	var fail := func(text: String):
		big.text = "—"
		copy.visible = false
		root.set_meta("code", "")
		left.text = text
		left.add_theme_color_override("font_color", UiKit.RED)
	root.set_meta("fail", fail)
	var show_left := func():
		var s := int((int(root.get_meta("until")) - Time.get_ticks_msec()) / 1000.0)
		if s > 0:
			left.text = ("Действует ещё %d:%02d" if ru else "Valid for %d:%02d") % [s / 60, s % 60]
		else:
			fail.call("Код устарел — откройте это окно ещё раз" if ru else "The code has expired - open this window again")
	var on_code := func(code: String, seconds: int):
		root.set_meta("code", code)
		root.set_meta("until", Time.get_ticks_msec() + seconds * 1000)
		big.text = code.substr(0, 4) + " " + code.substr(4)
		copy.visible = true
		show_left.call()
	var on_replaced := func():
		root.set_meta("code", "")
		copy.visible = false
		big.text = "✓"
		left.text = "Готово: пилот открыт на другом устройстве" if ru else "Done: the pilot is open on the other device"
		left.add_theme_color_override("font_color", UiKit.GREEN)
	Net.link_code.connect(on_code)
	Net.replaced.connect(on_replaced)
	root.tree_exiting.connect(func():
		Net.link_code.disconnect(on_code)
		Net.replaced.disconnect(on_replaced))
	var tick := Timer.new()
	tick.wait_time = 0.5
	tick.autostart = true
	tick.timeout.connect(func():
		if str(root.get_meta("code", "")) != "":
			show_left.call())
	root.add_child(tick)
	root.set_meta("label", big)
	root.set_meta("focus", back)
	root.set_meta("on_cancel", on_back)
	return root


## 0.2.60: sign in with the code from the pilot's other device.
static func enter_code(on_ok: Callable, on_back: Callable, error: String = "") -> Control:
	var root := _modal()
	var v := root.get_meta("box") as VBoxContainer
	var ru := Game.lang() == "ru"
	_above_keyboard(root)
	v.add_child(UiKit.label("Вход по коду" if ru else "Sign in with a code", 28, UiKit.ORANGE))
	var row := UiKit.hbox(12)
	var le := LineEdit.new()
	le.max_length = 12          # 8 digits, with room for pasted spaces
	le.placeholder_text = "1234 5678"
	le.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	le.custom_minimum_size = Vector2(UiKit.px(330), UiKit.px(48))
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.add_theme_font_size_override("font_size", UiKit.px(24))
	row.add_child(le)
	var err := UiKit.label(error, 18, UiKit.RED)
	err.visible = error != ""
	var go := func():
		var digits := ""
		for ch in le.text:
			if ch >= "0" and ch <= "9":
				digits += ch
		if digits.length() == 8:
			DisplayServer.virtual_keyboard_hide()
			on_ok.call(digits)
		else:
			err.text = "В коде 8 цифр" if ru else "The code has 8 digits"
			err.visible = true
	le.text_submitted.connect(func(_t: String): go.call())
	row.add_child(UiKit.accent_button("Войти" if ru else "Sign in", go, 24))
	v.add_child(row)
	v.add_child(err)
	var info := UiKit.label(("Код показывает игра на устройстве, где вы уже играете: «Настройки» → «Код для другого устройства». "
		+ "Обновите игру там, если такой кнопки нет.") if ru else
		("The game shows the code on the device you already play on: Settings, then \"Code for another device\". "
		+ "Update the game there if it has no such button."), 18, UiKit.TEXT)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = UiKit.px(520)
	v.add_child(info)
	if Net.has_account() or Game.has_save():
		var who := (" (%s)" % Net.pilot) if Net.pilot != "" else ""
		var warn := UiKit.label(("Внимание: пилот и прогресс, которые сейчас на этом устройстве%s, будут заменены." if ru else
			"Note: the pilot and progress now on this device%s will be replaced.") % who, 18, UiKit.ORANGE)
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn.custom_minimum_size.x = UiKit.px(520)
		v.add_child(warn)
	v.add_child(UiKit.button(Game.t("back"), on_back, 20))
	root.ready.connect(func(): le.grab_focus.call_deferred())
	root.set_meta("focus", le)
	root.set_meta("field", le)
	root.set_meta("error", err)
	root.set_meta("on_cancel", on_back)
	return root


## A newer version is out: what is new is on the site; the button gets it (or reloads the web page).
static func update(ver: String, on_get: Callable, on_later: Callable) -> Control:
	var root := _modal()
	var v := root.get_meta("box") as VBoxContainer
	var ru := Game.lang() == "ru"
	v.add_child(UiKit.label(("Вышла версия %s" if ru else "Version %s is out") % ver, 30, UiKit.ORANGE))
	var cur := str(ProjectSettings.get_setting("application/config/version", ""))
	var what := ""
	if OS.has_feature("web"):
		what = "Обновите страницу, чтобы играть в новой версии." if ru else "Reload the page to play the new version."
	elif OS.get_name() == "Android":
		what = "Скачайте новый APK и установите его поверх — прогресс сохранится." if ru else "Download the new APK and install it over this one - your progress stays."
	else:
		what = "Скачайте новую версию — прогресс хранится на сервере." if ru else "Download the new version - your progress lives on the server."
	var l := UiKit.label((("У вас %s. " if ru else "You have %s. ") % cur) + what +
		("
Без обновления не будет новых кораблей, общих пиратов и всего нового." if ru else
		"
Without it you miss the new ships, shared pirates and everything new."), 20, UiKit.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = UiKit.px(520)
	v.add_child(l)
	var h := UiKit.hbox(14)
	var dl := UiKit.accent_button(("Обновить страницу" if ru else "Reload") if OS.has_feature("web") else ("Скачать" if ru else "Download"), on_get, 24)
	h.add_child(dl)
	h.add_child(UiKit.button("Позже" if ru else "Later", on_later, 22))
	v.add_child(h)
	root.set_meta("focus", dl)
	root.set_meta("on_cancel", on_later)
	return root


static func connecting() -> Control:
	var root := _modal()
	var v := root.get_meta("box") as VBoxContainer
	v.add_child(UiKit.label("Связь с галактикой…" if Game.lang() == "ru" else "Connecting to the galaxy…", 28, UiKit.TEAL))
	return root


static func _modal(shade: Color = Color(0, 0.02, 0.05, 0.75)) -> Control:
	var root := Control.new()
	root.theme = UiKit.theme()
	UiKit.full(root)
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = shade
	UiKit.full(bg)
	root.add_child(bg)
	var cc := CenterContainer.new()
	UiKit.full(cc)
	root.add_child(cc)
	var p := UiKit.panel()
	cc.add_child(p)
	# content scrolls when it is taller than the screen (phones), so every button stays reachable
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	var v := UiKit.vbox(12)
	sc.add_child(v)
	var fit := func():
		var want := v.get_combined_minimum_size()
		var vs := root.size if root.size.y > 0.0 else root.get_viewport_rect().size
		var max_h := maxf(200.0, vs.y - UiKit.px(40))
		sc.custom_minimum_size = Vector2(want.x + (UiKit.px(14) if want.y > max_h else 0.0), minf(want.y, max_h))
	v.minimum_size_changed.connect(func(): fit.call_deferred())
	root.resized.connect(func(): fit.call_deferred())
	root.ready.connect(func(): fit.call_deferred())
	root.set_meta("box", v)
	root.set_meta("center", cc)
	return root
