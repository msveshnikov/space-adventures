class_name Projectiles
extends Node3D
## Laser bolts (pooled, segment raycasts) and homing missiles.

const BOLT_LIFE := 1.6
const BOLT_LEN := 30.0
var _bolts: Array = []      # {node, vel, owner, dmg, life, age}
var _pool: Array[MeshInstance3D] = []
var _missiles: Array = []   # {node, vel, owner, target, life, spd}
var _bolt_mesh: QuadMesh
var _dot_mesh: QuadMesh
var _mats: Dictionary = {}  # colour -> [ribbon material, head material]
var player_hits := 0
var player_shots := 0
var _plume_tex: Texture2D


func _ready() -> void:
	# camera-facing ribbon (shaders/laser.gdshader): local +Y is the flight direction, the head sits at the origin
	_bolt_mesh = QuadMesh.new()
	_bolt_mesh.size = Vector2(1.0, BOLT_LEN)
	_bolt_mesh.center_offset = Vector3(0, -BOLT_LEN * 0.5, 0)
	_bolt_mesh.custom_aabb = AABB(Vector3(-4, -BOLT_LEN - 2, -4), Vector3(8, BOLT_LEN + 4, 8))
	_dot_mesh = QuadMesh.new()
	_dot_mesh.size = Vector2.ONE
	_dot_mesh.custom_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	_plume_tex = load("res://assets/textures/fx/laser_beam.png")


func _materials(color: Color) -> Array:
	var key := color.to_html()
	if not _mats.has(key):
		var rm := ShaderMaterial.new()
		rm.shader = preload("res://shaders/laser.gdshader")
		rm.set_shader_parameter("color", color)
		var dm := ShaderMaterial.new()
		dm.shader = preload("res://shaders/glow_dot.gdshader")
		dm.set_shader_parameter("color", color)
		_mats[key] = [rm, dm]
	return _mats[key]


func _get_bolt(color: Color) -> MeshInstance3D:
	var mi: MeshInstance3D
	if _pool.is_empty():
		mi = MeshInstance3D.new()
		mi.mesh = _bolt_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var head := MeshInstance3D.new()
		head.mesh = _dot_mesh
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(head)
		add_child(mi)
	else:
		mi = _pool.pop_back()
		mi.visible = true
	var mats := _materials(color)
	mi.material_override = mats[0]
	(mi.get_child(0) as MeshInstance3D).material_override = mats[1]
	return mi


## Orient a bolt along its velocity; the ribbon grows out of the gun over the first metres (no smear behind it),
## the head flares for a moment at the muzzle.
func _orient(mi: MeshInstance3D, vel: Vector3, age: float, rel_speed: float) -> void:
	var d := vel.normalized()
	var b := Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.99 else Vector3.RIGHT) * Basis(Vector3.RIGHT, -PI / 2.0)
	var grow := clampf((age * rel_speed + 2.0) / BOLT_LEN, 0.06, 1.0)
	mi.global_basis = b * Basis.from_scale(Vector3(1.0, grow, 1.0))
	var head := mi.get_child(0) as MeshInstance3D
	var flare := 1.0 + 2.2 * clampf(1.0 - age / 0.06, 0.0, 1.0)
	head.scale = Vector3(1.0, 1.0 / grow, 1.0) * 3.2 * flare


func bolt(from: Vector3, vel: Vector3, owner_: Node3D, dmg: float, color: Color) -> void:
	if owner_ is PlayerShip:
		player_shots += 1
	var mi := _get_bolt(color)
	mi.global_position = from
	var ov: Vector3 = (owner_ as Ship).velocity if owner_ is Ship else Vector3.ZERO
	var rs := (vel - ov).length()
	_orient(mi, vel, 0.0, rs)
	_bolts.append({"node": mi, "vel": vel, "owner": owner_, "dmg": dmg, "life": BOLT_LIFE, "age": 0.0, "rs": rs})


func missile(from: Vector3, vel: Vector3, dir: Vector3, owner_: Node3D, target: Node3D) -> void:
	var n := Node3D.new()
	add_child(n)
	n.global_position = from
	n.global_basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.25
	cm.bottom_radius = 0.3
	cm.height = 2.6
	body.mesh = cm
	body.basis = Basis(Vector3.RIGHT, PI / 2.0)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.8, 0.8, 0.82)
	bm.metallic = 0.6
	body.material_override = bm
	n.add_child(body)
	var holder := Node3D.new()
	holder.position = Vector3(0, 0, 1.3)
	n.add_child(holder)
	SpaceFx.plume(holder, 0.5, 5.0, Color(1.0, 0.6, 0.25))
	_missiles.append({"node": n, "vel": vel, "owner": owner_, "target": target, "life": 14.0, "spd": vel.length()})


func _physics_process(dt: float) -> void:
	var space := get_world_3d().direct_space_state
	for i in range(_bolts.size() - 1, -1, -1):
		var b: Dictionary = _bolts[i]
		var mi: MeshInstance3D = b["node"]
		var from := mi.global_position
		var to := from + (b["vel"] as Vector3) * dt
		var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2)
		if is_instance_valid(b["owner"]) and b["owner"] is CollisionObject3D:
			q.exclude = [(b["owner"] as CollisionObject3D).get_rid()]
		var res := space.intersect_ray(q)
		b["life"] = float(b["life"]) - dt
		if not res.is_empty():
			var col: Object = res["collider"]
			var pos: Vector3 = res["position"]
			if col is Ship and float(b["dmg"]) <= 0.0:
				# another pilot's shot (or a shared pirate's): only a flash here, its damage arrives over the net
				World.inst.fx.shield_flash(pos, (col as Ship).radius * 1.4)
			elif col is Ship:
				var own: Object = b["owner"] if is_instance_valid(b["owner"]) else null   # the shooter may be dead by now
				if own is PlayerShip:
					player_hits += 1
				(col as Ship).take_damage(float(b["dmg"]), own, pos)
				if own is PlayerShip:
					Sfx.play("lock_beep", -14.0, 0.7)
			else:
				World.inst.fx.sparks(pos, res["normal"], 8, 40.0)
				if col is Node and (col as Node).has_meta("odd") and is_instance_valid(b["owner"]) and b["owner"] is PlayerShip:
					World.inst.odd.on_shot((col as Node).get_meta("odd"))
				if col is Node and (col as Node).has_meta("rock"):
					var af := (col as Node).get_parent() as AsteroidField
					af.hit_rock(int((col as Node).get_meta("rock")), float(b["dmg"]), pos, res["normal"],
						is_instance_valid(b["owner"]) and b["owner"] is PlayerShip)
			_release(i)
			continue
		mi.global_position = to
		b["age"] = float(b["age"]) + dt
		if float(b["age"]) < 0.1:
			_orient(mi, b["vel"], float(b["age"]), float(b["rs"]))
		if float(b["life"]) <= 0.0:
			_release(i)
	for i in range(_missiles.size() - 1, -1, -1):
		var m: Dictionary = _missiles[i]
		var n: Node3D = m["node"]
		var t = m["target"]
		m["life"] = float(m["life"]) - dt
		var dir := -n.global_basis.z
		if is_instance_valid(t):
			var to_t: Vector3 = ((t as Node3D).global_position - n.global_position)
			var want := to_t.normalized()
			var ang := dir.angle_to(want)
			var maxr := 1.7 * dt
			if ang > 0.0001:
				dir = dir.slerp(want, minf(1.0, maxr / ang)).normalized()
			if to_t.length() < 28.0:
				_explode_missile(i, t)
				continue
		m["spd"] = minf(float(m["spd"]) + 160.0 * dt, 440.0)
		var vel := dir * float(m["spd"])
		var to := n.global_position + vel * dt
		var q := PhysicsRayQueryParameters3D.create(n.global_position, to, 1 | 2)
		if is_instance_valid(m["owner"]) and m["owner"] is CollisionObject3D:
			q.exclude = [(m["owner"] as CollisionObject3D).get_rid()]
		var res := space.intersect_ray(q)
		if not res.is_empty():
			_explode_missile(i, res["collider"])
			continue
		n.global_position = to
		n.global_basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
		if float(m["life"]) <= 0.0:
			_explode_missile(i, null)


func _explode_missile(i: int, hit_obj) -> void:
	var m: Dictionary = _missiles[i]
	var n: Node3D = m["node"]
	World.inst.fx.explosion(n.global_position, 18.0)
	if hit_obj is Ship:
		(hit_obj as Ship).take_damage(60.0, m["owner"] if is_instance_valid(m["owner"]) else null, n.global_position)
	elif hit_obj is Node and (hit_obj as Node).has_meta("rock"):
		((hit_obj as Node).get_parent() as AsteroidField).hit_rock(int((hit_obj as Node).get_meta("rock")), 60.0,
			n.global_position, Vector3.ZERO, is_instance_valid(m["owner"]) and m["owner"] is PlayerShip)
	n.queue_free()
	_missiles.remove_at(i)


func _release(i: int) -> void:
	var mi: MeshInstance3D = _bolts[i]["node"]
	mi.visible = false
	_pool.append(mi)
	_bolts.remove_at(i)


func missiles_targeting(t: Node3D) -> int:
	var n := 0
	for m in _missiles:
		if m["target"] == t:
			n += 1
	return n


func clear() -> void:
	for b in _bolts:
		(b["node"] as Node).queue_free()
	_bolts.clear()
	for m in _missiles:
		(m["node"] as Node).queue_free()
	_missiles.clear()
