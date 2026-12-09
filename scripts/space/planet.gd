class_name Planet
extends Node3D
## A planet drawn in the far layer: surface + clouds + atmosphere + rings. World.update_far() places it
## camera-relative and scales it down past FAR_LIMIT so the angular size stays right (no depth problems).

const ATMO := {"terran": Color(0.42, 0.66, 1.0), "ocean": Color(0.45, 0.8, 1.0), "desert": Color(1.0, 0.68, 0.42),
	"ice": Color(0.7, 0.86, 1.0), "volcanic": Color(1.0, 0.45, 0.2), "toxic": Color(0.75, 0.9, 0.3),
	"gas_orange": Color(1.0, 0.78, 0.55), "gas_blue": Color(0.55, 0.9, 1.0),
	# 0.2.51: the Azure Concord's worlds
	"crystal": Color(0.72, 0.56, 1.0), "jungle": Color(0.45, 0.95, 0.85), "gas_violet": Color(0.85, 0.6, 1.0),
	"gas_teal": Color(0.5, 1.0, 0.8)}

var data: Dictionary
var true_pos := Vector3.ZERO
var radius := 10000.0
var surface: MeshInstance3D
var clouds: MeshInstance3D
var atmo: MeshInstance3D
var ring: MeshInstance3D
var _spin := 0.0
var _period := 1800.0
var _tilt := Basis()
var _frozen := false          # 0.2.36: a planet with a spaceport keeps still, so the port stays where the map shows it
var beacon: MeshInstance3D    # pulsing light over the spaceport, seen from orbit
var _port_dir := Vector3.UP
var _beacon_t := 0.0


func setup(d: Dictionary, low: bool) -> void:
	data = d
	radius = float(d["radius"])
	var p: Array = d["position"]
	true_pos = Vector3(p[0], p[1], p[2])
	_period = float(d.get("rotation_period", 1800))
	_tilt = Basis(Vector3.FORWARD, deg_to_rad(float(d.get("axial_tilt", 0.0))))
	if bool(d.get("spaceport", false)) and bool(d.get("solid", true)):
		_frozen = true
		_spin = Spaceport.frozen_spin(d)
		_port_dir = Spaceport.world_up(d)
		beacon = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		beacon.mesh = q
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		bm.billboard_keep_scale = true   # without it the billboard ignores the node scale: a 1 m dot nobody sees
		bm.no_depth_test = false
		bm.albedo_color = Color(0.25, 1.0, 0.5)
		bm.albedo_texture = _glow_tex()
		beacon.material_override = bm
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(beacon)
	var kind := str(d["type"])
	var segs := 64 if low else 128
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = segs
	sm.rings = segs / 2
	surface = MeshInstance3D.new()
	surface.mesh = sm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/planet.gdshader")
	var tex := str(d["texture"])
	mat.set_shader_parameter("albedo_tex", load("res://assets/textures/%s_albedo.png" % tex))
	mat.set_shader_parameter("data_tex", load("res://assets/textures/%s_data.png" % tex))
	mat.set_shader_parameter("hue_shift", float(d.get("hue_shift", 0.0)))
	mat.set_shader_parameter("lava", 1.0 if kind == "volcanic" else 0.0)
	mat.set_shader_parameter("bump", 0.6 if kind.begins_with("gas") or kind == "toxic" else 2.5)
	mat.set_shader_parameter("tex_px", 2048.0)
	if kind == "volcanic":
		mat.set_shader_parameter("night_color", Color(1.0, 0.45, 0.12))
		mat.set_shader_parameter("night_strength", 1.6)
	elif kind == "crystal":   # 0.2.51: the crystal fields glow cyan, faintly by day too
		mat.set_shader_parameter("night_color", Color(0.35, 0.85, 1.0))
		mat.set_shader_parameter("night_strength", 1.8)
		mat.set_shader_parameter("lava", 0.25)
	surface.material_override = mat
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)
	var ci := int(d.get("clouds", -1))
	if ci >= 0:
		clouds = MeshInstance3D.new()
		clouds.mesh = sm
		clouds.scale = Vector3.ONE * 1.012
		var cm := ShaderMaterial.new()
		cm.shader = load("res://shaders/clouds.gdshader")
		cm.set_shader_parameter("clouds_tex", load("res://assets/textures/planets/clouds_%d.png" % ci))
		cm.set_shader_parameter("opacity", 0.55 if kind == "volcanic" else 0.72)
		if kind == "volcanic":
			cm.set_shader_parameter("tint", Color(0.35, 0.32, 0.3))
		cm.render_priority = 0   # clouds, then the glow, then the rings: they share a centre, so depth sorting can flip
		clouds.material_override = cm
		clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(clouds)
	if bool(d.get("atmosphere", true)):
		atmo = MeshInstance3D.new()
		var am := SphereMesh.new()
		am.radius = 1.0
		am.height = 2.0
		am.radial_segments = 64
		am.rings = 32
		atmo.mesh = am
		atmo.scale = Vector3.ONE * 1.045
		var amat := ShaderMaterial.new()
		amat.shader = load("res://shaders/atmosphere.gdshader")
		amat.set_shader_parameter("color", ATMO.get(kind, Color(0.5, 0.7, 1.0)))
		amat.set_shader_parameter("strength", 1.6 if kind.begins_with("gas") else 1.3)
		amat.render_priority = 1
		atmo.material_override = amat
		atmo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(atmo)
	var ri := int(d.get("ring", -1))
	if ri >= 0:
		ring = MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(2, 2)
		ring.mesh = pm
		ring.scale = Vector3.ONE * 2.3
		var rm := ShaderMaterial.new()
		rm.shader = load("res://shaders/ring.gdshader")
		rm.set_shader_parameter("ring_tex", load("res://assets/textures/planets/ring_%d.png" % ri))
		rm.set_shader_parameter("inner", 1.3 / 2.3)
		rm.render_priority = 2
		ring.material_override = rm
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.basis = _tilt * Basis(Vector3.RIGHT, deg_to_rad(12.0))
		add_child(ring)


func update_far(cam_global: Vector3, cam_true: Vector3, sun_dir_world: Vector3, far_limit: float, dt: float) -> void:
	var rel := true_pos - cam_true
	var dist := rel.length()
	var s := 1.0
	if dist > far_limit:
		s = far_limit / dist
	global_position = cam_global + rel * s
	var r := radius * s
	if not _frozen:
		_spin += dt * TAU / _period
	if beacon:
		_beacon_t += dt
		var pulse := 0.55 + 0.45 * absf(sin(_beacon_t * 2.2))
		# a fixed share of the view (~2.5 degrees, a bright blob on any screen), at least 150 m across close in;
		# lifted off the ground by a third of its size so the planet does not cut it in half
		var bs := maxf(dist * 0.07, 200.0) * s * pulse
		beacon.position = _port_dir * (r * 1.002 + bs * 0.35)
		beacon.scale = Vector3.ONE * bs
		beacon.visible = dist > radius * 1.02
	surface.basis = (_tilt * Basis(Vector3.UP, _spin)).scaled(Vector3.ONE * r)
	var sun := (-true_pos).normalized()  # the star sits at the system origin
	(surface.material_override as ShaderMaterial).set_shader_parameter("sun_dir", sun)
	if clouds:
		clouds.basis = (_tilt * Basis(Vector3.UP, _spin * 1.35 + 0.7)).scaled(Vector3.ONE * r * 1.012)
	if atmo:
		atmo.basis = Basis().scaled(Vector3.ONE * r * 1.045)
		(atmo.material_override as ShaderMaterial).set_shader_parameter("sun_dir", sun)
	if ring:
		ring.basis = (_tilt * Basis(Vector3.RIGHT, deg_to_rad(12.0))).scaled(Vector3.ONE * r * 2.3)
		var rm := ring.material_override as ShaderMaterial
		rm.set_shader_parameter("sun_dir", sun)
		rm.set_shader_parameter("planet_center", global_position)
		rm.set_shader_parameter("planet_radius", r)


static var _glow: Texture2D


static func _glow_tex() -> Texture2D:
	if _glow:
		return _glow
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			# a wide soft halo plus a solid core
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 1.4) * 0.75 + (1.0 - smoothstep(0.12, 0.28, d))
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	_glow = ImageTexture.create_from_image(img)
	return _glow
