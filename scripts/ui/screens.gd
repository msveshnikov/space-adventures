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


static func settings(on_back: Callable) -> Control:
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
	var back := UiKit.accent_button(Game.t("back"), close, 22)
	right.add_child(back)
	if Game.pad_mode or Game.is_tv:
		var ph := UiKit.label(pad_help(), 15, UiKit.DIM)
		ph.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ph.custom_minimum_size.x = UiKit.px(620)
		v.add_child(ph)
	elif not (Game.is_mobile() or Game.use_touch()):
		var help := UiKit.label(("Управление: мышь — поворот (виртуальный джойстик от центра), W/S — газ, A/D — крен, стрелки — тангаж/рыскание, " +
			"ЛКМ/Пробел — огонь, ПКМ/R — ракета, T — цель, J — маршевый, H — прыжок, M — карта, F — стыковка, 1/2/3 — энергия в щиты/двигатели/оружие, 4 — поровну, V — вид из кабины / сзади, Esc — пауза.") if ru else
			("Controls: mouse steers (virtual stick from the centre), W/S throttle, A/D roll, arrows pitch/yaw, LMB/Space fire, RMB/R missile, " +
			"T target, J cruise, H jump, M map, F dock, 1/2/3 power to shields/engines/weapons, 4 even, V cockpit / outside view, Esc pause."), 15, UiKit.DIM)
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


static func pause(on_resume: Callable, on_settings: Callable, on_menu: Callable, on_skip_tut: Callable, actions: Array = []) -> Control:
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


## Shot down: captured by pirates, or arrested by the Confederation police (arrested = true).
static func captured(ransom: int, cargo_lost: int, arrested: bool, ship_lost: String, on_continue: Callable) -> Control:
	var root := _modal(Color(0.01, 0.03, 0.12, 0.85) if arrested else Color(0.12, 0.01, 0.01, 0.85))
	root.set_meta("arrested", arrested)
	var v := root.get_meta("box") as VBoxContainer
	var ru := Game.lang() == "ru"
	var h := UiKit.hbox(18)
	var tr := TextureRect.new()
	tr.texture = load("res://assets/ui/portraits/police.jpg" if arrested else "res://assets/ui/portraits/pirate_captain.jpg")
	tr.custom_minimum_size = Vector2(UiKit.px(200), UiKit.px(200))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	h.add_child(tr)
	var col := UiKit.vbox(8)
	col.add_child(UiKit.label(Game.t("arrested" if arrested else "captured"), 32, Color(0.45, 0.7, 1.0) if arrested else UiKit.RED))
	var say: Label
	if arrested:
		say = UiKit.label(("«Пилот, вы задержаны за нападение на мирных граждан. Штраф списан, корабль конфискован. "
			+ "Розыск снят — и впредь без глупостей».") if ru else
			("\"Pilot, you are under arrest for attacking lawful citizens. The fine is paid, your ship is impounded. "
			+ "Your record is cleared - no more nonsense.\""), 19, UiKit.TEXT)
	else:
		say = UiKit.label(("«Хороший кораблик был. Был. Плати — и проваливай на ближайшую станцию».") if ru else
			"\"Nice little ship you had. Had. Pay up and get lost to the nearest station.\"", 19, UiKit.TEXT)
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	say.custom_minimum_size.x = UiKit.px(380)
	col.add_child(say)
	col.add_child(UiKit.label("%s: %s" % [Game.t("fine" if arrested else "ransom"), UiKit.money(ransom)], 22, UiKit.ORANGE))
	col.add_child(UiKit.label("%s: %d %s" % [Game.t("seized_cargo" if arrested else "lost_cargo"), cargo_lost, "т" if ru else "t"], 20, UiKit.TEXT))
	var sname := Game.name_of(Game.SHIPS.get(ship_lost, {}))
	col.add_child(UiKit.label(Game.t("seized_ship" if arrested else "lost_ship") + (" («%s») — новый «Воробей» ждёт на станции" % sname if ru else " (%s) - a new Sparrow waits at the station" % sname), 20, UiKit.TEXT))
	col.add_child(UiKit.label("Все улучшения сохранены — они ваши навсегда" if ru else "All your upgrades are kept - they are yours for good", 20, UiKit.GREEN))
	h.add_child(col)
	v.add_child(h)
	var cont := UiKit.accent_button(Game.t("continue"), on_continue, 24)
	v.add_child(cont)
	root.set_meta("focus", cont)
	return root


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


## First start: the pilot's name in the shared galaxy (or play offline).
static func pilot_name(on_ok: Callable, on_offline: Callable, on_back: Callable, error: String = "") -> Control:
	var root := _modal()
	var v := root.get_meta("box") as VBoxContainer
	var ru := Game.lang() == "ru"
	v.add_child(UiKit.label("Общая галактика" if ru else "Shared galaxy", 32, UiKit.ORANGE))
	var info := UiKit.label(("Другие пилоты летают рядом с вами: можно торговать на общем рынке, охотиться на пиратов "
		+ "и попадать в рейтинги. Напасть на мирного пилота в защищённой системе — значит попасть в розыск.") if ru else
		("Other pilots fly next to you: one shared market, pirate hunting and leaderboards. "
		+ "Attack a lawful pilot in secure space and you become WANTED."), 18, UiKit.TEXT)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = UiKit.px(520)
	v.add_child(info)
	v.add_child(UiKit.label("Позывной пилота:" if ru else "Pilot call sign:", 20, UiKit.TEAL))
	var le := LineEdit.new()
	le.max_length = 20
	le.placeholder_text = "Орёл-7" if ru else "Hawk-7"
	le.custom_minimum_size = Vector2(UiKit.px(520), UiKit.px(48))
	le.add_theme_font_size_override("font_size", UiKit.px(24))
	v.add_child(le)
	if error != "":
		v.add_child(UiKit.label(error, 18, UiKit.RED))
	var go := func():
		var n := le.text.strip_edges()
		if n.length() >= 2:
			on_ok.call(n)
	le.text_submitted.connect(func(_t: String): go.call())
	var h := UiKit.hbox(12)
	var fly := UiKit.accent_button("В галактику" if ru else "Fly online", go, 24)
	h.add_child(fly)
	h.add_child(UiKit.button("Играть офлайн" if ru else "Play offline", on_offline, 20))
	h.add_child(UiKit.button(Game.t("back"), on_back, 20))
	v.add_child(h)
	root.ready.connect(func(): le.grab_focus.call_deferred())
	root.set_meta("focus", le)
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
	return root
