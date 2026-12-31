class_name TouchControls
extends Control
## Phone controls: floating stick on the left half (pitch/yaw), FIRE + MISSILE + TARGET + CRUISE + JUMP + DOCK on
## the right, a vertical throttle slider at the right edge, VIEW / MAP / PAUSE top-right, power distribution
## (shields / engines / weapons / even, with the pips shown inside) bottom-left. Writes into PlayerShip.touch.

signal map_pressed
signal pause_pressed
signal chat_pressed

var player: PlayerShip
var _stick_id := -1
var _stick_c := Vector2.ZERO
var _stick_v := Vector2.ZERO
var _thr_id := -1
var _buttons: Array = []    # [name, rect (fraction of screen), label]
var _held: Dictionary = {}  # touch index -> button name
var throttle := 0.5
var _stick_y := 0.62        # the idle stick circle, fraction of the height


func _ready() -> void:
	UiKit.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ru := Game.lang() == "ru"
	_buttons = [
		["fire", Rect2(0.80, 0.64, 0.13, 0.24), "ОГОНЬ" if ru else "FIRE"],
		["missile", Rect2(0.80, 0.48, 0.13, 0.13), "РАКЕТА" if ru else "MISSILE"],
		["target", Rect2(0.80, 0.34, 0.13, 0.11), "ЦЕЛЬ" if ru else "TARGET"],
		["chat", Rect2(0.80, 0.17, 0.13, 0.1), "ЧАТ" if ru else "CHAT"],
		["cruise", Rect2(0.665, 0.14, 0.11, 0.1), "МАРШ" if ru else "CRUISE"],
		["jump", Rect2(0.665, 0.26, 0.11, 0.1), "ПРЫЖОК" if ru else "JUMP"],
		["dock", Rect2(0.665, 0.38, 0.11, 0.1), "СТЫКОВКА" if ru else "DOCK"],
		["view", Rect2(0.675, 0.03, 0.09, 0.09), "ВИД" if ru else "VIEW"],
		["map", Rect2(0.775, 0.03, 0.09, 0.09), "КАРТА" if ru else "MAP"],
		["pip0", Rect2(0.036, 0.835, 0.042, 0.115), "ЩИТ" if ru else "SHLD"],
		["pip1", Rect2(0.082, 0.835, 0.042, 0.115), "ДВИГ" if ru else "ENG"],
		["pip2", Rect2(0.128, 0.835, 0.042, 0.115), "ПУШ" if ru else "WPN"],
		["pip_reset", Rect2(0.174, 0.835, 0.028, 0.115), "="],
		["pause", Rect2(0.875, 0.03, 0.07, 0.09), "II"],
	]
	resized.connect(_place_pips)
	_place_pips()


## 0.2.61: the console sits lower, its left screen now reaches down to the power buttons. The screen keeps its place
## relative to the height (its frame starts 0.655 of the height left of the centre), so the room beside it depends on
## the shape of the display: 20:9 phones get one row, shorter ones a 2 x 2 block, tablets a row just above the console.
## The lower left corner stays inside a rounded display corner of 0.2 of the height, as in 0.2.31.
func _place_pips() -> void:
	if size.y < 1.0:
		return
	var room := 0.5 - 0.655 * size.y / size.x
	var rects: Array[Rect2] = []
	_stick_y = 0.62
	if room >= 0.198:
		rects = [Rect2(0.036, 0.835, 0.042, 0.115), Rect2(0.082, 0.835, 0.042, 0.115), Rect2(0.128, 0.835, 0.042, 0.115), Rect2(0.174, 0.835, 0.028, 0.115)]
	elif room >= 0.115:
		var x0 := minf(0.035, room - 0.114)
		var cw := minf((room - x0 - 0.01) / 2.0, 0.06)
		for k in 4:
			rects.append(Rect2(x0 + (k % 2) * (cw + 0.004), 0.749 + (k / 2) * 0.105, cw, 0.098))
	else:
		_stick_y = 0.42
		rects = [Rect2(0.026, 0.57, 0.05, 0.105), Rect2(0.081, 0.57, 0.05, 0.105), Rect2(0.136, 0.57, 0.05, 0.105), Rect2(0.191, 0.57, 0.034, 0.105)]
	for b in _buttons:
		var i := ["pip0", "pip1", "pip2", "pip_reset"].find(b[0])
		if i >= 0:
			b[1] = rects[i]
	queue_redraw()


func _rect(f: Rect2) -> Rect2:
	return Rect2(f.position * size, f.size * size)


func _input(e: InputEvent) -> void:
	if not visible or player == null:
		return
	# 0.2.50: the galaxy map and the pause menu pause the game but lie over this layer (which runs always, as part of
	# the HUD): a tap on them must not press JUMP or CRUISE underneath. Fingers held when they opened are let go.
	if get_tree().paused:
		_release_all()
		return
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			for b in _buttons:
				if not _shown(b[0]):
					continue
				if _rect(b[1]).has_point(t.position):
					_held[t.index] = b[0]
					_press(b[0], true)
					get_viewport().set_input_as_handled()
					queue_redraw()
					return
			if t.position.x > size.x * 0.94 and t.position.y > size.y * 0.2:
				_thr_id = t.index
				_set_throttle(t.position.y)
			elif t.position.x < size.x * 0.5 and _stick_id < 0:
				_stick_id = t.index
				_stick_c = t.position
				_stick_v = Vector2.ZERO
		else:
			if _held.has(t.index):
				_press(_held[t.index], false)
				_held.erase(t.index)
			if t.index == _stick_id:
				_stick_id = -1
				_stick_v = Vector2.ZERO
			if t.index == _thr_id:
				_thr_id = -1
		queue_redraw()
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		if d.index == _stick_id:
			var r := size.y * 0.13
			_stick_v = ((d.position - _stick_c) / r).limit_length(1.0)
		elif d.index == _thr_id:
			_set_throttle(d.position.y)
		queue_redraw()


## CHAT is there only while somebody else is in the system.
func _shown(n: String) -> bool:
	return n != "chat" or Net.others() > 0


func _release_all() -> void:
	if _held.is_empty() and _stick_id < 0 and _thr_id < 0:
		return
	for i in _held.keys():
		_press(_held[i], false)
	_held.clear()
	_stick_id = -1
	_stick_v = Vector2.ZERO
	_thr_id = -1
	queue_redraw()


func _set_throttle(y: float) -> void:
	throttle = clampf(1.0 - (y - size.y * 0.25) / (size.y * 0.6), 0.0, 1.0)


func _press(n: String, down: bool) -> void:
	match n:
		"fire":
			player.touch["fire"] = down
		"missile":
			if down: player.launch_missile()
		"target":
			if down: player.cycle_target()
		"cruise":
			if down: player.toggle_cruise()
		"jump":
			if down: World.inst.start_jump(int(Game.state.get("jump_target", -1)))
		"dock":
			if down: player.request_dock()
		"view":
			if down: player.toggle_view()
		"pip0", "pip1", "pip2":
			if down: player.add_pip(int(n.right(1)))
		"pip_reset":
			if down: player.reset_pips()
		"map":
			if down: map_pressed.emit()
		"chat":
			if down: chat_pressed.emit()
		"pause":
			if down: pause_pressed.emit()


func _process(_dt: float) -> void:
	if player and is_instance_valid(player):
		# hidden (desktop, docked) - hands off: _process runs anyway and must not pin the throttle against W / S
		if not visible:
			player.touch["stick"] = Vector2.ZERO
			player.touch["throttle"] = -1.0
			return
		player.touch["stick"] = _stick_v
		# the slider sets the throttle only while a finger is on it; otherwise it follows the ship (keyboard, gamepad,
		# launch, cruise, the pause menu's throttle commands)
		if _thr_id >= 0:
			player.touch["throttle"] = throttle
		else:
			player.touch["throttle"] = -1.0
			throttle = player.throttle_target
		queue_redraw()   # the power pips can change from elsewhere (a new ship, the keyboard)


func _draw() -> void:
	var f := ThemeDB.fallback_font
	for b in _buttons:
		if not _shown(b[0]):
			continue
		var r := _rect(b[1])
		var held := _held.values().has(b[0])
		var pip := str(b[0]).begins_with("pip")
		var col := UiKit.ORANGE if b[0] == "fire" or pip else UiKit.TEAL
		draw_rect(r, Color(col, 0.28 if held else 0.12))
		draw_rect(r, Color(col, 0.8), false, 2.0)
		var fs := int(clampf(r.size.y * 0.22, 14, 26))
		var ly := r.size.y * (0.42 if pip else 0.5) + 8
		draw_string(f, r.position + Vector2(0, ly), b[2], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs if not pip else mini(fs, 18), Color(1, 1, 1, 0.9))
		if pip and b[0] != "pip_reset" and player and is_instance_valid(player):
			# the current share of this system: four segments, like the cockpit screen
			var lvl := int(player.pips[int(str(b[0]).right(1))])
			var sw := r.size.x * 0.17
			for j in 4:
				var sr := Rect2(r.position.x + r.size.x * 0.1 + j * sw * 1.2, r.end.y - r.size.y * 0.25, sw, r.size.y * 0.12)
				draw_rect(sr, UiKit.ORANGE if j < lvl else Color(UiKit.ORANGE, 0.18))
	# throttle slider
	var tr := Rect2(size.x * 0.95, size.y * 0.25, size.x * 0.03, size.y * 0.6)
	draw_rect(tr, Color(UiKit.TEAL, 0.12))
	draw_rect(tr, Color(UiKit.TEAL, 0.7), false, 2.0)
	draw_rect(Rect2(tr.position.x, tr.end.y - tr.size.y * throttle, tr.size.x, tr.size.y * throttle), Color(UiKit.TEAL, 0.5))
	# stick
	if _stick_id >= 0:
		var r := size.y * 0.13
		draw_arc(_stick_c, r, 0, TAU, 32, Color(UiKit.TEAL, 0.6), 2.0)
		draw_circle(_stick_c + _stick_v * r, r * 0.35, Color(UiKit.TEAL, 0.35))
	else:
		var c := Vector2(size.x * 0.16, size.y * _stick_y)
		draw_arc(c, size.y * 0.13, 0, TAU, 32, Color(UiKit.TEAL, 0.25), 2.0)
