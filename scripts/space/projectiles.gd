class_name Projectiles
extends Node3D
## Laser bolts (pooled, segment raycasts) and homing missiles.

const BOLT_LIFE := 1.6
var _bolts: Array = []      # {node, vel, owner, dmg, life}
var _pool: Array[MeshInstance3D] = []
var _missiles: Array = []   # {node, vel, owner, target, life, spd}
var _bolt_mesh: CylinderMesh
var player_hits := 0
var player_shots := 0
var _plume_tex: Texture2D


func _ready() -> void:
	_bolt_mesh = CylinderMesh.new()
	_bolt_mesh.top_radius = 0.35
	_bolt_mesh.bottom_radius = 0.35
	_bolt_mesh.height = 22.0
	_bolt_mesh.radial_segments = 6
	_bolt_mesh.rings = 1
	_plume_tex = load("res://assets/textures/fx/laser_beam.png")


func _get_bolt(color: Color) -> MeshInstance3D:
	var mi: MeshInstance3D
	if _pool.is_empty():
		mi = MeshInstance3D.new()
		mi.mesh = _bolt_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = m
		add_child(mi)
	else:
		mi = _pool.pop_back()
		mi.visible = true
	(mi.material_override as StandardMaterial3D).albedo_color = Color(color.r * 2.0, color.g * 2.0, color.b * 2.0, 1.0)
	return mi


func bolt(from: Vector3, vel: Vector3, owner_: Node3D, dmg: float, color: Color) -> void:
	if owner_ is PlayerShip:
		player_shots += 1
	var mi := _get_bolt(color)
	mi.global_position = from
	mi.global_basis = Basis.looking_at(vel.normalized(), Vector3.UP if absf(vel.normalized().y) < 0.99 else Vector3.RIGHT) * Basis(Vector3.RIGHT, PI / 2.0)
	_bolts.append({"node": mi, "vel": vel, "owner": owner_, "dmg": dmg, "life": BOLT_LIFE})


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
			if col is Ship:
				if b["owner"] is PlayerShip:
					player_hits += 1
				(col as Ship).take_damage(float(b["dmg"]), b["owner"] if is_instance_valid(b["owner"]) else null, pos)
				if b["owner"] is PlayerShip:
					Sfx.play("lock_beep", -14.0, 0.7)
			else:
				World.inst.fx.sparks(pos, res["normal"], 8, 40.0)
			_release(i)
			continue
		mi.global_position = to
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
