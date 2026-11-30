class_name SpaceFx
extends Node3D
## Visual effects living in the universe (floating origin): explosions (8x8 flipbook), sparks, shield flashes,
## flying debris (no physics), engine plumes, space dust around the camera. Textures: assets/textures/fx (fx.md).

var _explosion_tex: Texture2D
var _shield_tex: Texture2D
var _spark_tex: Texture2D
var _dot_tex: Texture2D
var _debris: Array = []       # [node, vel, spin_axis, spin, life]
var _dust: MultiMeshInstance3D
var _dust_pos: PackedVector3Array = []
const DUST_R := 300.0


func _ready() -> void:
	_explosion_tex = load("res://assets/textures/fx/explosion_8x8.png")
	_shield_tex = load("res://assets/textures/fx/shield_hit.png")
	_spark_tex = load("res://assets/textures/fx/spark_streak.png")
	_dot_tex = load("res://assets/textures/fx/soft_dot.png")
	_make_dust()


static func additive(tex: Texture2D, color: Color, billboard: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = tex
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.disable_receive_shadows = true
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return m


func explosion(pos: Vector3, size: float, sound := true) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	var m := additive(_explosion_tex, Color(1, 1, 1))
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	m.uv1_scale = Vector3(0.125, 0.125, 1)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos
	var tw := mi.create_tween()
	tw.tween_method(func(f: float):
		var fi := int(f)
		m.uv1_offset = Vector3((fi % 8) * 0.125, (fi / 8) * 0.125, 0), 0.0, 63.0, 1.6)
	tw.tween_callback(mi.queue_free)
	# flash light
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.65, 0.3)
	l.light_energy = 8.0
	l.omni_range = size * 4.0
	add_child(l)
	l.global_position = pos
	var tl := l.create_tween()
	tl.tween_property(l, "light_energy", 0.0, 0.8)
	tl.tween_callback(l.queue_free)
	sparks(pos, Vector3.ZERO, 30, size * 2.0)
	if sound:
		Sfx.play_at("explosion" if size > 30.0 else "explosion_small", pos, 2.0)


func sparks(pos: Vector3, normal: Vector3, amount: int = 16, speed: float = 60.0) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = 0.6
	p.explosiveness = 0.95
	var pm := ParticleProcessMaterial.new()
	pm.direction = normal if normal != Vector3.ZERO else Vector3.UP
	pm.spread = 70.0 if normal != Vector3.ZERO else 180.0
	pm.initial_velocity_min = speed * 0.4
	pm.initial_velocity_max = speed
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(2.4, 0.4)
	var m := additive(_spark_tex, Color(1.0, 0.75, 0.4), false)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = m
	p.draw_pass_1 = q
	p.local_coords = false
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


func shield_flash(pos: Vector3, size: float, color := Color(0.35, 0.78, 1.0)) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	var m := additive(_shield_tex, color)
	mi.material_override = m
	add_child(mi)
	mi.global_position = pos
	var tw := mi.create_tween().set_parallel()
	tw.tween_property(mi, "scale", Vector3.ONE * 1.5, 0.3)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.3)
	tw.chain().tween_callback(mi.queue_free)


## Throw a node (debris part, already reparented here) with a velocity; it fades after `life` seconds.
func throw_debris(n: Node3D, vel: Vector3, life: float = 8.0) -> void:
	_debris.append([n, vel, Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf_range(0.5, 3.0), life])


func _process(dt: float) -> void:
	for i in range(_debris.size() - 1, -1, -1):
		var d: Array = _debris[i]
		var n: Node3D = d[0]
		if not is_instance_valid(n):
			_debris.remove_at(i)
			continue
		n.global_position += d[1] * dt
		n.rotate(d[2], d[3] * dt)
		d[4] -= dt
		if d[4] <= 0.0:
			n.queue_free()
			_debris.remove_at(i)
	_update_dust()


# ------------------------------------------------------------------ engine plumes
static func plume(parent: Node3D, radius: float, length: float, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius * 0.85
	cm.bottom_radius = radius * 0.15
	cm.height = length
	cm.radial_segments = 12
	cm.cap_top = false
	cm.cap_bottom = false
	mi.mesh = cm
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/plume.gdshader")
	sm.set_shader_parameter("tex", load("res://assets/textures/fx/engine_plume.png"))
	sm.set_shader_parameter("color", color)
	sm.set_shader_parameter("flicker", 1.0)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# cylinder axis = local Y; point it backward (+Z of the ship) with the wide end at the nozzle
	mi.basis = Basis(Vector3.RIGHT, -PI / 2.0)
	mi.position = Vector3(0, 0, length * 0.5)
	parent.add_child(mi)
	return mi


# ------------------------------------------------------------------ space dust (speed feel)
func _make_dust() -> void:
	_dust = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.35)
	q.material = additive(_dot_tex, Color(0.8, 0.85, 1.0, 0.55))
	mm.mesh = q
	mm.instance_count = 260 if Game.low_quality() else 500
	_dust.multimesh = mm
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust.top_level = true   # dust positions are global; World.shift() moves them with the universe
	_dust.custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6)
	add_child(_dust)
	for i in mm.instance_count:
		_dust_pos.append(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * DUST_R)


func _update_dust() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _dust == null:
		return
	var c := cam.global_position
	var mm := _dust.multimesh
	for i in _dust_pos.size():
		var p := _dust_pos[i]
		var rel := p - c
		if absf(rel.x) > DUST_R:
			p.x -= signf(rel.x) * DUST_R * 2.0
		if absf(rel.y) > DUST_R:
			p.y -= signf(rel.y) * DUST_R * 2.0
		if absf(rel.z) > DUST_R:
			p.z -= signf(rel.z) * DUST_R * 2.0
		_dust_pos[i] = p
		mm.set_instance_transform(i, Transform3D(Basis(), p))


## Called by World when the universe shifts (floating origin), so dust keeps its place relative to the ship.
func shift(delta: Vector3) -> void:
	for i in _dust_pos.size():
		_dust_pos[i] += delta
