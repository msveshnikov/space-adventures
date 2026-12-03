class_name Planet
extends Node3D
## A planet drawn in the far layer: surface + clouds + atmosphere + rings. World.update_far() places it
## camera-relative and scales it down past FAR_LIMIT so the angular size stays right (no depth problems).

const ATMO := {"terran": Color(0.42, 0.66, 1.0), "ocean": Color(0.45, 0.8, 1.0), "desert": Color(1.0, 0.68, 0.42),
	"ice": Color(0.7, 0.86, 1.0), "volcanic": Color(1.0, 0.45, 0.2), "toxic": Color(0.75, 0.9, 0.3),
	"gas_orange": Color(1.0, 0.78, 0.55), "gas_blue": Color(0.55, 0.9, 1.0)}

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


func setup(d: Dictionary, low: bool) -> void:
	data = d
	radius = float(d["radius"])
	var p: Array = d["position"]
	true_pos = Vector3(p[0], p[1], p[2])
	_period = float(d.get("rotation_period", 1800))
	_tilt = Basis(Vector3.FORWARD, deg_to_rad(float(d.get("axial_tilt", 0.0))))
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
	_spin += dt * TAU / _period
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
