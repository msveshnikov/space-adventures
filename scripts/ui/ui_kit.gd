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
	var bh := glow_style(Color(0.05, 0.2, 0.26, 0.95), TEAL, 2, 6, 0.35)
	var bp := glow_style(Color(0.35, 0.16, 0.03, 0.95), ORANGE, 2, 6, 0.5)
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
	t.set_icon("grabber", "HSlider", _knob(px(12), TEAL))   # a knob you can see and hit with a finger (0.2.42)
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


## 0.2.39: the concept's sci-fi frames: two opposite corners cut at 45 degrees (a one-segment "rounded" corner is a
## bevel), the other two almost square. `radius` sets the size of the cut.
static func panel_style(bg: Color, border: Color, w: int = 2, radius: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(w)
	var cut := maxi(radius * 2, 10)
	s.corner_radius_top_left = cut
	s.corner_radius_bottom_right = cut
	s.corner_radius_top_right = 2
	s.corner_radius_bottom_left = 2
	s.corner_detail = 1
	s.anti_aliasing_size = 0.8
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


## A panel_style with a neon glow round it (the selected row, the main buttons).
static func glow_style(bg: Color, border: Color, w: int = 2, radius: int = 6, glow: float = 0.45) -> StyleBoxFlat:
	var s := panel_style(bg, border, w, radius)
	s.shadow_color = Color(border.r, border.g, border.b, glow)
	s.shadow_size = 7
	return s


## Big action buttons (Buy / Sell / Jump): teal or orange glass with a glow, a picture on the left.
static func big_button(text: String, cb: Callable, col: Color, icon_kind: String = "", size: int = 26) -> Button:
	var b := button(text, cb, size)
	b.add_theme_font_override("font", bold())
	var dark := Color(col.r * 0.22, col.g * 0.22, col.b * 0.22, 0.95)
	var mid := Color(col.r * 0.36, col.g * 0.36, col.b * 0.36, 0.97)
	b.add_theme_stylebox_override("normal", glow_style(dark, col, 2, 9, 0.35))
	b.add_theme_stylebox_override("hover", glow_style(mid, col.lightened(0.3), 2, 9, 0.6))
	b.add_theme_stylebox_override("pressed", glow_style(Color(col.r * 0.5, col.g * 0.5, col.b * 0.5, 1.0), Color.WHITE, 2, 9, 0.8))
	b.add_theme_stylebox_override("disabled", panel_style(Color(0.03, 0.06, 0.08, 0.6), Color(col.r, col.g, col.b, 0.25), 2, 9))
	b.add_theme_color_override("font_color", col.lightened(0.45))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.custom_minimum_size.y = px(58)
	if icon_kind != "":
		b.icon = pictogram(icon_kind, px(30), col.lightened(0.3))
		b.add_theme_constant_override("h_separation", px(12))
	return b


static var _picto: Dictionary = {}


## Small line pictograms drawn in code (cart, coins, jump chevrons, cargo box, crosshair...), white-on-transparent.
static func pictogram(kind: String, sz: int, col: Color) -> Texture2D:
	var key := "%s_%d_%s" % [kind, sz, col.to_html()]
	if _picto.has(key):
		return _picto[key]
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var lines: Array = []   # [x0, y0, x1, y1] in 0..1
	var circles: Array = [] # [cx, cy, r, filled]
	match kind:
		"cart":
			lines = [[0.05, 0.2, 0.2, 0.2], [0.2, 0.2, 0.32, 0.65], [0.32, 0.65, 0.82, 0.65], [0.26, 0.35, 0.92, 0.35], [0.92, 0.35, 0.82, 0.65]]
			circles = [[0.37, 0.82, 0.07, true], [0.76, 0.82, 0.07, true]]
		"coins":
			for k in 3:
				var y := 0.78 - k * 0.2
				lines.append([0.2, y, 0.8, y])
				lines.append([0.2, y - 0.1, 0.8, y - 0.1])
				lines.append([0.2, y - 0.1, 0.2, y])
				lines.append([0.8, y - 0.1, 0.8, y])
		"jump":
			lines = [[0.15, 0.2, 0.45, 0.5], [0.45, 0.5, 0.15, 0.8], [0.5, 0.2, 0.8, 0.5], [0.8, 0.5, 0.5, 0.8]]
		"box":
			lines = [[0.5, 0.1, 0.9, 0.3], [0.9, 0.3, 0.5, 0.5], [0.5, 0.5, 0.1, 0.3], [0.1, 0.3, 0.5, 0.1],
				[0.1, 0.3, 0.1, 0.72], [0.1, 0.72, 0.5, 0.92], [0.5, 0.92, 0.9, 0.72], [0.9, 0.72, 0.9, 0.3], [0.5, 0.5, 0.5, 0.92]]
		"target":
			circles = [[0.5, 0.5, 0.32, false], [0.5, 0.5, 0.07, true]]
			lines = [[0.5, 0.05, 0.5, 0.25], [0.5, 0.75, 0.5, 0.95], [0.05, 0.5, 0.25, 0.5], [0.75, 0.5, 0.95, 0.5]]
		"plus":
			lines = [[0.2, 0.5, 0.8, 0.5], [0.5, 0.2, 0.5, 0.8]]
		"minus":
			lines = [[0.2, 0.5, 0.8, 0.5]]
		"route":
			circles = [[0.18, 0.78, 0.1, true], [0.82, 0.22, 0.1, true]]
			lines = [[0.18, 0.78, 0.45, 0.6], [0.45, 0.6, 0.55, 0.4], [0.55, 0.4, 0.82, 0.22]]
		"pick":
			lines = [[0.22, 0.88, 0.68, 0.32], [0.3, 0.18, 0.6, 0.22], [0.6, 0.22, 0.8, 0.4], [0.8, 0.4, 0.86, 0.7]]
		"factory":
			lines = [[0.1, 0.86, 0.9, 0.86], [0.1, 0.86, 0.1, 0.5], [0.1, 0.5, 0.32, 0.62], [0.32, 0.62, 0.32, 0.5], [0.32, 0.5, 0.56, 0.62],
				[0.56, 0.62, 0.56, 0.2], [0.56, 0.2, 0.72, 0.2], [0.72, 0.2, 0.72, 0.62], [0.72, 0.62, 0.9, 0.62], [0.9, 0.62, 0.9, 0.86]]
		"leaf":
			lines = [[0.14, 0.86, 0.28, 0.48], [0.28, 0.48, 0.52, 0.24], [0.52, 0.24, 0.88, 0.12], [0.88, 0.12, 0.8, 0.46],
				[0.8, 0.46, 0.6, 0.7], [0.6, 0.7, 0.14, 0.86], [0.14, 0.86, 0.66, 0.34]]
		"chip":
			lines = [[0.28, 0.28, 0.72, 0.28], [0.72, 0.28, 0.72, 0.72], [0.72, 0.72, 0.28, 0.72], [0.28, 0.72, 0.28, 0.28]]
			for k in [0.38, 0.5, 0.62]:
				lines.append_array([[k, 0.1, k, 0.28], [k, 0.72, k, 0.9], [0.1, k, 0.28, k], [0.72, k, 0.9, k]])
			circles = [[0.5, 0.5, 0.08, true]]
		"star":
			circles = [[0.5, 0.5, 0.16, true]]
			for k in 8:
				var an := k * TAU / 8.0
				lines.append([0.5 + cos(an) * 0.28, 0.5 + sin(an) * 0.28, 0.5 + cos(an) * 0.42, 0.5 + sin(an) * 0.42])
		"planet":
			circles = [[0.5, 0.5, 0.24, false]]
			lines = [[0.06, 0.68, 0.94, 0.32]]
		"station":
			circles = [[0.5, 0.5, 0.3, false], [0.5, 0.5, 0.08, true]]
			lines = [[0.5, 0.06, 0.5, 0.94], [0.06, 0.5, 0.94, 0.5]]
		"shield":
			lines = [[0.5, 0.08, 0.86, 0.24], [0.86, 0.24, 0.8, 0.6], [0.8, 0.6, 0.5, 0.92], [0.5, 0.92, 0.2, 0.6], [0.2, 0.6, 0.14, 0.24], [0.14, 0.24, 0.5, 0.08]]
		"skull":
			circles = [[0.5, 0.4, 0.27, false], [0.39, 0.4, 0.07, true], [0.61, 0.4, 0.07, true]]
			lines = [[0.36, 0.64, 0.36, 0.76], [0.64, 0.64, 0.64, 0.76], [0.36, 0.76, 0.64, 0.76], [0.5, 0.66, 0.5, 0.76],
				[0.1, 0.84, 0.9, 0.96], [0.9, 0.84, 0.1, 0.96]]
		"ship":
			lines = [[0.06, 0.5, 0.4, 0.38], [0.4, 0.38, 0.94, 0.46], [0.94, 0.46, 0.94, 0.54], [0.94, 0.54, 0.4, 0.62], [0.4, 0.62, 0.06, 0.5],
				[0.5, 0.4, 0.7, 0.12], [0.7, 0.12, 0.84, 0.44], [0.5, 0.6, 0.7, 0.88], [0.7, 0.88, 0.84, 0.56]]
		"wrench":
			circles = [[0.7, 0.3, 0.17, false]]
			lines = [[0.58, 0.42, 0.16, 0.84], [0.66, 0.22, 0.78, 0.34]]
		"gauge":
			for k in 9:
				var a0 := PI * (0.85 + k * 1.3 / 9.0)
				var a1 := PI * (0.85 + (k + 1) * 1.3 / 9.0)
				lines.append([0.5 + cos(a0) * 0.4, 0.62 + sin(a0) * 0.4, 0.5 + cos(a1) * 0.4, 0.62 + sin(a1) * 0.4])
			lines.append([0.5, 0.62, 0.74, 0.34])
			circles = [[0.5, 0.62, 0.07, true]]
		"brush":
			lines = [[0.86, 0.12, 0.44, 0.56], [0.44, 0.56, 0.3, 0.52], [0.3, 0.52, 0.14, 0.88], [0.14, 0.88, 0.48, 0.7], [0.48, 0.7, 0.44, 0.56]]
		"badge":
			for k in 10:
				var r0 := 0.44 if k % 2 == 0 else 0.19
				var r1 := 0.19 if k % 2 == 0 else 0.44
				var a0 := -PI / 2 + k * TAU / 10.0
				var a1 := -PI / 2 + (k + 1) * TAU / 10.0
				lines.append([0.5 + cos(a0) * r0, 0.53 + sin(a0) * r0, 0.5 + cos(a1) * r1, 0.53 + sin(a1) * r1])
		"clock":
			circles = [[0.5, 0.5, 0.38, false], [0.5, 0.5, 0.05, true]]
			lines = [[0.5, 0.5, 0.5, 0.24], [0.5, 0.5, 0.7, 0.6]]
		"chat":
			lines = [[0.12, 0.18, 0.88, 0.18], [0.88, 0.18, 0.88, 0.66], [0.88, 0.66, 0.42, 0.66], [0.42, 0.66, 0.22, 0.86],
				[0.22, 0.86, 0.26, 0.66], [0.26, 0.66, 0.12, 0.66], [0.12, 0.66, 0.12, 0.18]]
			circles = [[0.32, 0.42, 0.05, true], [0.5, 0.42, 0.05, true], [0.68, 0.42, 0.05, true]]
		"cross":
			lines = [[0.22, 0.22, 0.78, 0.78], [0.78, 0.22, 0.22, 0.78]]
		# 0.2.43: the Bounties tab
		"police":
			lines = [[0.5, 0.06, 0.88, 0.2], [0.88, 0.2, 0.83, 0.6], [0.83, 0.6, 0.5, 0.94], [0.5, 0.94, 0.17, 0.6], [0.17, 0.6, 0.12, 0.2],
				[0.12, 0.2, 0.5, 0.06]]
			for k in 10:
				var r0 := 0.22 if k % 2 == 0 else 0.09
				var r1 := 0.09 if k % 2 == 0 else 0.22
				var a0 := -PI / 2 + k * TAU / 10.0
				var a1 := -PI / 2 + (k + 1) * TAU / 10.0
				lines.append([0.5 + cos(a0) * r0, 0.47 + sin(a0) * r0, 0.5 + cos(a1) * r1, 0.47 + sin(a1) * r1])
		"trophy":
			lines = [[0.28, 0.14, 0.72, 0.14], [0.28, 0.14, 0.32, 0.42], [0.72, 0.14, 0.68, 0.42], [0.32, 0.42, 0.5, 0.58], [0.68, 0.42, 0.5, 0.58],
				[0.5, 0.58, 0.5, 0.74], [0.36, 0.74, 0.64, 0.74], [0.36, 0.74, 0.32, 0.88], [0.64, 0.74, 0.68, 0.88], [0.32, 0.88, 0.68, 0.88],
				[0.28, 0.2, 0.12, 0.2], [0.12, 0.2, 0.16, 0.36], [0.16, 0.36, 0.3, 0.4], [0.72, 0.2, 0.88, 0.2], [0.88, 0.2, 0.84, 0.36], [0.84, 0.36, 0.7, 0.4]]
		"chart":
			lines = [[0.1, 0.88, 0.92, 0.88], [0.18, 0.88, 0.18, 0.62], [0.18, 0.62, 0.32, 0.62], [0.32, 0.62, 0.32, 0.88],
				[0.42, 0.88, 0.42, 0.42], [0.42, 0.42, 0.56, 0.42], [0.56, 0.42, 0.56, 0.88], [0.66, 0.88, 0.66, 0.18], [0.66, 0.18, 0.8, 0.18], [0.8, 0.18, 0.8, 0.88]]
		"cuffs":
			circles = [[0.28, 0.62, 0.18, false], [0.72, 0.62, 0.18, false], [0.36, 0.3, 0.07, false], [0.64, 0.3, 0.07, false]]
			lines = [[0.36, 0.37, 0.32, 0.44], [0.64, 0.37, 0.68, 0.44], [0.43, 0.3, 0.57, 0.3]]
		"pin":
			circles = [[0.5, 0.36, 0.22, false], [0.5, 0.36, 0.07, true]]
			lines = [[0.31, 0.47, 0.5, 0.8], [0.69, 0.47, 0.5, 0.8], [0.16, 0.86, 0.84, 0.86], [0.3, 0.78, 0.16, 0.86], [0.7, 0.78, 0.84, 0.86]]
		"clipboard":
			lines = [[0.2, 0.16, 0.8, 0.16], [0.8, 0.16, 0.8, 0.92], [0.8, 0.92, 0.2, 0.92], [0.2, 0.92, 0.2, 0.16],
				[0.38, 0.08, 0.62, 0.08], [0.38, 0.08, 0.38, 0.24], [0.62, 0.08, 0.62, 0.24], [0.38, 0.24, 0.62, 0.24],
				[0.32, 0.56, 0.45, 0.7], [0.45, 0.7, 0.7, 0.4]]
		# 0.2.44: the Bank and Repair & fuel tabs
		"wallet":
			lines = [[0.1, 0.34, 0.84, 0.34], [0.84, 0.34, 0.84, 0.86], [0.84, 0.86, 0.1, 0.86], [0.1, 0.86, 0.1, 0.34],
				[0.18, 0.34, 0.62, 0.12], [0.62, 0.12, 0.72, 0.34], [0.28, 0.34, 0.66, 0.2],
				[0.6, 0.5, 0.92, 0.5], [0.92, 0.5, 0.92, 0.7], [0.92, 0.7, 0.6, 0.7], [0.6, 0.7, 0.6, 0.5]]
			circles = [[0.7, 0.6, 0.04, true]]
		"safe":
			lines = [[0.1, 0.12, 0.9, 0.12], [0.9, 0.12, 0.9, 0.82], [0.9, 0.82, 0.1, 0.82], [0.1, 0.82, 0.1, 0.12],
				[0.2, 0.82, 0.2, 0.92], [0.8, 0.82, 0.8, 0.92]]
			circles = [[0.5, 0.47, 0.22, false], [0.5, 0.47, 0.06, true]]
			for k in 6:
				var an := k * TAU / 6.0
				lines.append([0.5 + cos(an) * 0.08, 0.47 + sin(an) * 0.08, 0.5 + cos(an) * 0.2, 0.47 + sin(an) * 0.2])
		"vault":
			circles = [[0.54, 0.5, 0.4, false], [0.54, 0.5, 0.3, false], [0.54, 0.5, 0.08, false]]
			for k in 8:
				var an := k * TAU / 8.0
				lines.append([0.54 + cos(an) * 0.1, 0.5 + sin(an) * 0.1, 0.54 + cos(an) * 0.22, 0.5 + sin(an) * 0.22])
			lines.append_array([[0.04, 0.26, 0.16, 0.26], [0.04, 0.26, 0.04, 0.4], [0.04, 0.4, 0.16, 0.4],
				[0.04, 0.6, 0.16, 0.6], [0.04, 0.6, 0.04, 0.74], [0.04, 0.74, 0.16, 0.74]])
		"info":
			circles = [[0.5, 0.5, 0.4, false], [0.5, 0.3, 0.05, true]]
			lines = [[0.5, 0.44, 0.5, 0.74]]
		"tools":
			circles = [[0.26, 0.24, 0.15, false]]
			lines = [[0.36, 0.34, 0.86, 0.84], [0.16, 0.14, 0.26, 0.24],
				[0.62, 0.1, 0.84, 0.1], [0.84, 0.1, 0.9, 0.2], [0.62, 0.1, 0.56, 0.24], [0.56, 0.24, 0.3, 0.6], [0.3, 0.6, 0.16, 0.86],
				[0.42, 0.68, 0.22, 0.9], [0.86, 0.2, 0.9, 0.36]]
			circles.append([0.9, 0.44, 0.04, true])
		"warn":
			lines = [[0.5, 0.1, 0.92, 0.86], [0.92, 0.86, 0.08, 0.86], [0.08, 0.86, 0.5, 0.1], [0.5, 0.36, 0.5, 0.6]]
			circles = [[0.5, 0.72, 0.045, true]]
		"check":
			lines = [[0.14, 0.52, 0.4, 0.78], [0.4, 0.78, 0.88, 0.24]]
		# 0.2.45: the station sidebar
		"rocket":
			lines = [[0.9, 0.1, 0.58, 0.18], [0.58, 0.18, 0.3, 0.46], [0.3, 0.46, 0.54, 0.7], [0.54, 0.7, 0.82, 0.42], [0.82, 0.42, 0.9, 0.1],
				[0.38, 0.38, 0.18, 0.38], [0.18, 0.38, 0.08, 0.52], [0.08, 0.52, 0.3, 0.5], [0.62, 0.62, 0.62, 0.82], [0.62, 0.82, 0.48, 0.92],
				[0.48, 0.92, 0.5, 0.7], [0.3, 0.62, 0.14, 0.78], [0.38, 0.7, 0.24, 0.86], [0.24, 0.56, 0.1, 0.66]]
			circles = [[0.66, 0.34, 0.07, false]]
		"hangar":
			for k in 8:
				var a0 := PI + k * PI / 8.0
				var a1 := PI + (k + 1) * PI / 8.0
				lines.append([0.5 + cos(a0) * 0.42, 0.58 + sin(a0) * 0.42, 0.5 + cos(a1) * 0.42, 0.58 + sin(a1) * 0.42])
			lines.append_array([[0.08, 0.58, 0.08, 0.88], [0.92, 0.58, 0.92, 0.88], [0.02, 0.88, 0.98, 0.88],
				[0.3, 0.88, 0.3, 0.56], [0.3, 0.56, 0.7, 0.56], [0.7, 0.56, 0.7, 0.88], [0.3, 0.67, 0.7, 0.67], [0.3, 0.78, 0.7, 0.78]])
		"pump":
			lines = [[0.14, 0.9, 0.14, 0.16], [0.14, 0.16, 0.56, 0.16], [0.56, 0.16, 0.56, 0.9], [0.04, 0.9, 0.66, 0.9],
				[0.23, 0.27, 0.47, 0.27], [0.47, 0.27, 0.47, 0.46], [0.47, 0.46, 0.23, 0.46], [0.23, 0.46, 0.23, 0.27],
				[0.56, 0.34, 0.74, 0.34], [0.74, 0.34, 0.84, 0.46], [0.84, 0.46, 0.84, 0.74], [0.84, 0.74, 0.92, 0.74],
				[0.92, 0.74, 0.92, 0.3], [0.92, 0.3, 0.8, 0.14]]
		"bank":
			lines = [[0.06, 0.34, 0.5, 0.08], [0.5, 0.08, 0.94, 0.34], [0.94, 0.34, 0.06, 0.34], [0.12, 0.42, 0.88, 0.42],
				[0.1, 0.8, 0.9, 0.8], [0.04, 0.9, 0.96, 0.9]]
			for x in [0.2, 0.4, 0.6, 0.8]:
				lines.append([x, 0.48, x, 0.74])
		"news":
			lines = [[0.1, 0.14, 0.9, 0.14], [0.9, 0.14, 0.9, 0.86], [0.9, 0.86, 0.1, 0.86], [0.1, 0.86, 0.1, 0.14], [0.2, 0.28, 0.8, 0.28],
				[0.2, 0.42, 0.46, 0.42], [0.46, 0.42, 0.46, 0.72], [0.46, 0.72, 0.2, 0.72], [0.2, 0.72, 0.2, 0.42],
				[0.56, 0.44, 0.8, 0.44], [0.56, 0.57, 0.8, 0.57], [0.56, 0.7, 0.8, 0.7]]
		# 0.2.46: the Jobs and News tabs
		"radar":
			circles = [[0.5, 0.5, 0.4, false], [0.5, 0.5, 0.22, false], [0.5, 0.5, 0.05, true], [0.66, 0.64, 0.05, true]]
			lines = [[0.5, 0.5, 0.82, 0.24]]
		"antenna":
			lines = [[0.5, 0.36, 0.28, 0.94], [0.5, 0.36, 0.72, 0.94], [0.4, 0.62, 0.6, 0.62], [0.34, 0.78, 0.66, 0.78], [0.3, 0.9, 0.7, 0.9]]
			circles = [[0.5, 0.3, 0.06, true]]
			for r in [0.17, 0.28]:
				for side in [0.0, PI]:
					for k in 4:
						var a0: float = side - 0.6 + k * 0.3
						var a1: float = side - 0.6 + (k + 1) * 0.3
						lines.append([0.5 + cos(a0) * r, 0.3 + sin(a0) * r, 0.5 + cos(a1) * r, 0.3 + sin(a1) * r])
		"fortress":
			lines = [[0.06, 0.9, 0.94, 0.9], [0.1, 0.9, 0.1, 0.3], [0.1, 0.3, 0.3, 0.3], [0.3, 0.3, 0.3, 0.9], [0.7, 0.9, 0.7, 0.3],
				[0.7, 0.3, 0.9, 0.3], [0.9, 0.3, 0.9, 0.9], [0.3, 0.52, 0.7, 0.52], [0.4, 0.52, 0.4, 0.16], [0.4, 0.16, 0.6, 0.16],
				[0.6, 0.16, 0.6, 0.52], [0.44, 0.9, 0.44, 0.72], [0.44, 0.72, 0.56, 0.72], [0.56, 0.72, 0.56, 0.9],
				[0.1, 0.3, 0.1, 0.2], [0.2, 0.3, 0.2, 0.2], [0.3, 0.3, 0.3, 0.2], [0.7, 0.3, 0.7, 0.2], [0.8, 0.3, 0.8, 0.2], [0.9, 0.3, 0.9, 0.2],
				[0.4, 0.16, 0.4, 0.08], [0.5, 0.16, 0.5, 0.08], [0.6, 0.16, 0.6, 0.08]]
		"trend_up":
			lines = [[0.08, 0.9, 0.92, 0.9], [0.12, 0.76, 0.4, 0.48], [0.4, 0.48, 0.56, 0.62], [0.56, 0.62, 0.88, 0.24],
				[0.88, 0.24, 0.68, 0.24], [0.88, 0.24, 0.88, 0.44]]
		"trend_down":
			lines = [[0.08, 0.9, 0.92, 0.9], [0.12, 0.2, 0.4, 0.48], [0.4, 0.48, 0.56, 0.34], [0.56, 0.34, 0.88, 0.72],
				[0.88, 0.72, 0.68, 0.72], [0.88, 0.72, 0.88, 0.52]]
		"galaxy":
			for k in 2:
				var off := PI * k
				var prev := Vector2(0.5, 0.5)
				for i in range(1, 12):
					var t := i / 11.0
					var an := off + t * 4.2
					var pt := Vector2(0.5 + cos(an) * t * 0.44, 0.5 + sin(an) * t * 0.36)
					lines.append([prev.x, prev.y, pt.x, pt.y])
					prev = pt
			circles = [[0.5, 0.5, 0.08, true]]
	var wpx := maxf(1.6, sz * 0.085)
	for y in sz:
		for x in sz:
			var p := Vector2((x + 0.5) / sz, (y + 0.5) / sz)
			var d := 9.0
			for l in lines:
				var a := Vector2(l[0], l[1])
				var b2 := Vector2(l[2], l[3])
				var t := clampf((p - a).dot(b2 - a) / maxf((b2 - a).length_squared(), 1e-6), 0.0, 1.0)
				d = minf(d, (p - (a + (b2 - a) * t)).length() * sz)
			for c in circles:
				var dc: float = (p - Vector2(c[0], c[1])).length() * sz
				d = minf(d, maxf(dc - c[2] * sz, 0.0) if c[3] else absf(dc - c[2] * sz))
			var al := clampf(wpx * 0.5 + 0.5 - d, 0.0, 1.0)
			if al > 0.0:
				img.set_pixel(x, y, Color(col.r, col.g, col.b, al))
	var tex := ImageTexture.create_from_image(img)
	_picto[key] = tex
	return tex


static var _glow_tex: Texture2D


## A soft round glow (white, alpha falling off from the centre), tinted when drawn: stars on the map.
static func glow_texture() -> Texture2D:
	if _glow_tex == null:
		var n := 64
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
				var a := pow(clampf(1.0 - d, 0.0, 1.0), 2.2)
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_glow_tex = ImageTexture.create_from_image(img)
	return _glow_tex


## A hexagon badge (dark glass, coloured rim, a pictogram inside) drawn on a canvas: economy marks on the map.
static func draw_hex_badge(ci: CanvasItem, c: Vector2, r: float, col: Color, kind: String) -> void:
	draw_hex_body(ci, c, r, col)
	draw_hex_icon(ci, c, r, col, kind)


## The badge in two halves, so a map with many badges can draw all bodies, then all icons (they batch).
static func draw_hex_body(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 6:
		var an := PI / 6.0 + k * TAU / 6.0
		pts.append(c + Vector2(cos(an), sin(an)) * r)
	ci.draw_colored_polygon(pts, Color(col.r * 0.25, col.g * 0.2, col.b * 0.15, 0.92))
	pts.append(pts[0])
	ci.draw_polyline(pts, col, maxf(1.5, r * 0.14), true)


static func draw_hex_icon(ci: CanvasItem, c: Vector2, r: float, col: Color, kind: String) -> void:
	var isz := int(r * 1.15)
	ci.draw_texture_rect(pictogram(kind, isz, col.lightened(0.25)), Rect2(c - Vector2(isz, isz) * 0.5, Vector2(isz, isz)), false)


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
		out = " " + s.substr(s.length() - 3) + out   # no-break spaces: "1 500 cr" never splits over two lines
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out + " " + Game.t("credits")


static func bar(ci: CanvasItem, r: Rect2, frac: float, col: Color, segments: int = 12) -> void:
	ci.draw_rect(r, Color(0, 0, 0, 0.45))
	var gap := 2.0
	var w := (r.size.x - gap * (segments - 1)) / segments
	var n := int(ceil(clampf(frac, 0, 1) * segments))
	for i in segments:
		var c := col if i < n else Color(col.r, col.g, col.b, 0.12)
		ci.draw_rect(Rect2(r.position.x + i * (w + gap), r.position.y, w, r.size.y), c)
