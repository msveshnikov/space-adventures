class_name UiKit
extends RefCounted
## One UI style for every screen (concept/ui): dark translucent glass, thin teal lines, signal-orange accents.

const TEAL := Color(0.24, 0.9, 1.0)
const TEAL_DIM := Color(0.24, 0.9, 1.0, 0.35)
const ORANGE := Color(1.0, 0.55, 0.16)
const RED := Color(1.0, 0.27, 0.22)
const GREEN := Color(0.35, 1.0, 0.55)
const TEXT := Color(0.88, 0.96, 1.0)
const DIM := Color(0.6, 0.72, 0.8)
const GLASS := Color(0.02, 0.07, 0.11, 0.82)

static var _theme: Theme
static var _bold: FontVariation


## UI scale: everything built with label()/button()/px() grows with it (phones get more).
static func scale() -> float:
	return 1.5 if Game.is_mobile() or Game.use_touch() else 1.3


static func px(v: float) -> int:
	return int(round(v * scale()))


static func bold() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.7
		_bold.spacing_glyph = 1
	return _bold


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font_size = px(22)
	t.set_color("font_color", "Label", TEXT)
	var bn := panel_style(Color(0.03, 0.12, 0.17, 0.92), TEAL_DIM, 2)
	var bh := panel_style(Color(0.05, 0.2, 0.26, 0.95), TEAL, 2)
	var bp := panel_style(Color(0.35, 0.16, 0.03, 0.95), ORANGE, 2)
	var bd := panel_style(Color(0.03, 0.06, 0.08, 0.6), Color(0.3, 0.4, 0.45, 0.3), 1)
	# focus (gamepad / TV remote): a bright double frame over the normal look, so it stands apart from mouse hover
	var bf := panel_style(Color(0, 0, 0, 0), Color(1.0, 0.82, 0.45), 3)
	bf.draw_center = false
	bf.set_expand_margin_all(3)
	for st in [["normal", bn], ["hover", bh], ["pressed", bp], ["focus", bf], ["disabled", bd]]:
		t.set_stylebox(st[0], "Button", st[1])
	for ty in ["CheckButton", "OptionButton", "HSlider", "LineEdit"]:
		t.set_stylebox("focus", ty, bf)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color(1, 0.9, 0.75))
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.5, 0.55))
	t.set_stylebox("panel", "PanelContainer", panel_style(GLASS, TEAL_DIM, 2))
	t.set_stylebox("panel", "Panel", panel_style(GLASS, TEAL_DIM, 2))
	var sl := StyleBoxFlat.new()
	sl.bg_color = Color(0.1, 0.25, 0.3)
	sl.content_margin_top = 4
	sl.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", sl)
	var gr := StyleBoxFlat.new()
	gr.bg_color = TEAL
	t.set_stylebox("grabber_area", "HSlider", gr)
	# a slider has no focus frame: under the gamepad (or the mouse) its bar turns orange and the knob grows
	var grh := StyleBoxFlat.new()
	grh.bg_color = ORANGE
	t.set_stylebox("grabber_area_highlight", "HSlider", grh)
	t.set_icon("grabber_highlight", "HSlider", _knob(px(15), ORANGE))
	var tabsel := panel_style(Color(0.35, 0.16, 0.03, 0.95), ORANGE, 2)
	var tabun := panel_style(Color(0.03, 0.12, 0.17, 0.9), TEAL_DIM, 1)
	t.set_stylebox("tab_selected", "TabBar", tabsel)
	t.set_stylebox("tab_unselected", "TabBar", tabun)
	t.set_stylebox("tab_hovered", "TabBar", panel_style(Color(0.05, 0.2, 0.26, 0.95), TEAL, 1))
	t.set_color("font_selected_color", "TabBar", Color.WHITE)
	t.set_color("font_unselected_color", "TabBar", DIM)
	var sc := StyleBoxFlat.new()
	sc.bg_color = Color(0.1, 0.3, 0.35, 0.6)
	t.set_stylebox("scroll", "VScrollBar", sc)
	var gb := StyleBoxFlat.new()
	gb.bg_color = TEAL_DIM
	t.set_stylebox("grabber", "VScrollBar", gb)
	_theme = t
	return t


static func _knob(r: int, col: Color) -> ImageTexture:
	var n := r * 2 + 2
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() - r
			var c := Color(1, 1, 1) if d > -2.5 else col
			c.a = clampf(0.5 - d, 0.0, 1.0)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


static func panel_style(bg: Color, border: Color, w: int = 2, radius: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(w)
	s.set_corner_radius_all(radius)
	s.corner_detail = 3
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func label(text: String, size: int = 22, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px(size))
	l.add_theme_color_override("font_color", color)
	if size >= 24:
		l.add_theme_font_override("font", bold())
	return l


static func button(text: String, cb: Callable, size: int = 22, min_w: int = 0) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", px(size))
	b.custom_minimum_size = Vector2(px(min_w), px(46 if size >= 20 else 38))
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func():
		Sfx.play("ui_click")
		cb.call())
	return b


static func accent_button(text: String, cb: Callable, size: int = 24) -> Button:
	var b := button(text, cb, size)
	b.add_theme_stylebox_override("normal", panel_style(Color(0.3, 0.13, 0.02, 0.95), ORANGE, 2))
	b.add_theme_stylebox_override("hover", panel_style(Color(0.45, 0.2, 0.04, 0.98), Color(1, 0.75, 0.4), 2))
	return b


static func hbox(sep: int = 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


## Gamepad / remote: give the screen's preferred control (meta "focus") or its first focusable one the focus.
static func focus_first(root: Control) -> void:
	if not is_instance_valid(root) or not root.is_visible_in_tree() or root.is_queued_for_deletion():
		return
	for sc in root.find_children("*", "ScrollContainer", true, false):
		(sc as ScrollContainer).follow_focus = true
	var pref = root.get_meta("focus") if root.has_meta("focus") else null
	if pref is Control and is_instance_valid(pref) and (pref as Control).is_visible_in_tree():
		(pref as Control).grab_focus()
		return
	for c in root.find_children("*", "Control", true, false):
		var ctl := c as Control
		if ctl.focus_mode == Control.FOCUS_ALL and ctl.is_visible_in_tree() and not ctl.is_queued_for_deletion() \
				and not (ctl is BaseButton and (ctl as BaseButton).disabled):
			ctl.grab_focus()
			return


static func panel() -> PanelContainer:
	return PanelContainer.new()


## Insets (left, top, right, bottom) in canvas units that the OS marks unsafe: notch / camera hole, rounded corners.
static func safe_insets(n: Node) -> Vector4:
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		return Vector4.ZERO
	var win := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if win.x <= 0.0 or safe.size.x <= 0.0:
		return Vector4.ZERO
	var k := n.get_viewport().get_visible_rect().size.x / win.x
	return Vector4(safe.position.x, safe.position.y, win.x - safe.end.x, win.y - safe.end.y) * k


static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


static func money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out + " " + Game.t("credits")


static func bar(ci: CanvasItem, r: Rect2, frac: float, col: Color, segments: int = 12) -> void:
	ci.draw_rect(r, Color(0, 0, 0, 0.45))
	var gap := 2.0
	var w := (r.size.x - gap * (segments - 1)) / segments
	var n := int(ceil(clampf(frac, 0, 1) * segments))
	for i in segments:
		var c := col if i < n else Color(col.r, col.g, col.b, 0.12)
		ci.draw_rect(Rect2(r.position.x + i * (w + gap), r.position.y, w, r.size.y), c)
