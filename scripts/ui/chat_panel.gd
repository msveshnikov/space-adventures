class_name ChatPanel
extends Control
## The phrases over the view in flight (0.2.62): CHAT on the phone, Enter on the PC. The game goes on underneath. It
## takes fingers itself, like TouchControls: Godot's own buttons get only the first finger, and that one is usually on
## the stick. PC: a click or the keys 1-9, 0, - and =. The gamepad and the TV remote have the same phrases in the pause
## menu (Screens.phrases). Closes after a phrase or by itself.

const COLS := 3
const OPEN_S := 7.0
const KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL]
const KEY_NAMES := "1234567890-="

static var is_open := false      # the mouse picks a phrase: it neither steers nor fires (PlayerShip)

var _left := 0.0
var _hover := -1


func _ready() -> void:
	UiKit.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	is_open = false


func _exit_tree() -> void:
	is_open = false


func toggle() -> void:
	if is_open:
		close()
	elif Net.others() == 0:
		Game.notify("В системе сейчас нет других пилотов" if Game.lang() == "ru" else "No other pilots in this system now", "info")
	else:
		_left = OPEN_S
		_hover = -1
		is_open = true
		visible = true
		queue_redraw()


func close() -> void:
	is_open = false
	visible = false


func _process(dt: float) -> void:
	if not is_open:
		return
	_left -= dt / maxf(Engine.time_scale, 0.01)
	var w := World.inst
	if _left <= 0.0 or get_tree().paused or w == null or w.docked_at != null or w.player == null or w.player.dead or not (get_parent() as CanvasLayer).visible:
		close()


## Between the left edge of the view and the CRUISE / JUMP / DOCK column, above the cockpit screens.
func _panel() -> Rect2:
	return Rect2(size.x * 0.25, size.y * 0.24, size.x * 0.4, size.y * 0.42)


func _cell(i: int) -> Rect2:
	var p := _panel().grow(-size.y * 0.012)
	var top := size.y * 0.045
	var rows := ceili(Chat.PHRASES.size() / float(COLS))
	var gap := size.y * 0.012
	var c := Vector2((p.size.x - gap * (COLS - 1)) / COLS, (p.size.y - top - gap * (rows - 1)) / rows)
	return Rect2(p.position + Vector2((i % COLS) * (c.x + gap), top + (i / COLS) * (c.y + gap)), c)


func _at(pos: Vector2) -> int:
	for i in Chat.PHRASES.size():
		if _cell(i).has_point(pos):
			return i
	return -1


func _pick(i: int) -> void:
	close()
	Net.say(str(Chat.PHRASES[i][0]))


func _input(e: InputEvent) -> void:
	if not is_open:
		return
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed and _panel().has_point(t.position):
			get_viewport().set_input_as_handled()
			if _at(t.position) >= 0:
				_pick(_at(t.position))
	elif e is InputEventMouse and e.device != InputEvent.DEVICE_ID_EMULATION:
		var over := _at((e as InputEventMouse).position)
		if over != _hover:
			_hover = over
			queue_redraw()
		# on release: by then the button no longer counts as FIRE
		if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
			if not (e as InputEventMouseButton).pressed:
				if over >= 0:
					_pick(over)
				else:
					close()
	elif e is InputEventKey and (e as InputEventKey).pressed:
		var k := KEYS.find((e as InputEventKey).keycode)
		if k >= 0:
			get_viewport().set_input_as_handled()
			if not (e as InputEventKey).echo:
				_pick(k)
		elif e.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
			close()


func _draw() -> void:
	var f := ThemeDB.fallback_font
	var p := _panel()
	draw_rect(p, Color(0.01, 0.045, 0.06, 0.78))
	draw_rect(p, Color(UiKit.TEAL, 0.8), false, 2.0)
	var fs := int(clampf(size.y * 0.026, 14, 26))
	draw_string(f, p.position + Vector2(0, size.y * 0.04), "Сказать пилотам в системе" if Game.lang() == "ru" else "Tell the pilots in this system",
		HORIZONTAL_ALIGNMENT_CENTER, p.size.x, fs, UiKit.TEAL)
	for i in Chat.PHRASES.size():
		var r := _cell(i)
		draw_rect(r, Color(UiKit.TEAL, 0.32 if i == _hover else 0.14))
		draw_rect(r, Color(UiKit.TEAL, 0.7), false, 1.5)
		var s := Chat.text(str(Chat.PHRASES[i][0]))
		var n := phrase_size(i)
		draw_string(f, r.position + Vector2(0, r.size.y * 0.5 + n * 0.36), s, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, n, Color(1, 1, 1, 0.95))
		if not Game.use_touch():
			draw_string(f, r.position + Vector2(5, 15), KEY_NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(UiKit.TEAL, 0.9))


## The font size that keeps phrase `i` inside its cell (tablets have narrow cells).
func phrase_size(i: int) -> int:
	var n := int(clampf(size.y * 0.03, 16, 30))
	var s := Chat.text(str(Chat.PHRASES[i][0]))
	while n > 10 and ThemeDB.fallback_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x > _cell(i).size.x - 14.0:
		n -= 1
	return n
