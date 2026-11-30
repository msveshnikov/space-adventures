class_name AsteroidField
extends Node3D
## Asteroid belt from system JSON (same mulberry32 placement as build_system.py).
## Far rocks = 16 MultiMeshes of LOD2 meshes; rocks near the player are promoted to LOD0 MeshInstances with
## sphere collision. Rock chips (MultiMesh) swirl around the camera while inside the field.

const ROCKS := {"stone": [0, 1, 2, 3, 4], "metal": [5, 6, 7], "ice": [8, 9, 10], "carbon": [11, 12, 13], "iron": [14, 15]}
const NEAR := 2600.0
const CHIP_R := 900.0

static var _lod0: Array = []
static var _lod2: Array = []
static var _chip_meshes: Array = []

var data: Dictionary
var rocks: Array = []        # [{pos (field-local), basis, scale, shape, radius}]
var _mm: Array = []          # MultiMeshInstance3D per shape
var _mm_index: Array = []    # per rock: [shape, instance]
var _near: Dictionary = {}   # rock index -> StaticBody3D
var _chips: MultiMeshInstance3D
var _chip_pos: PackedVector3Array = []
var _t := 0.0
var normal := Vector3.FORWARD
var radius := 10000.0
var thickness := 3000.0


static func _load_meshes() -> void:
	if not _lod0.is_empty():
		return
	var sc: Node = (load("res://assets/props/asteroids.gltf") as PackedScene).instantiate()
	for i in 16:
		var l0 := sc.find_child("asteroid_%02d_LOD0" % i, true, false) as MeshInstance3D
		var l2 := sc.find_child("asteroid_%02d_LOD2" % i, true, false) as MeshInstance3D
		_lod0.append(l0.mesh if l0 else null)
		_lod2.append(l2.mesh if l2 else (l0.mesh if l0 else null))
	sc.free()
	var cs: Node = (load("res://assets/props/rock_chips.gltf") as PackedScene).instantiate()
	for i in 8:
		var c := cs.find_child("rock_chip_%d" % i, true, false) as MeshInstance3D
		if c:
			_chip_meshes.append(c.mesh)
	cs.free()


func setup(d: Dictionary, low: bool) -> void:
	_load_meshes()
	data = d
	var c: Array = d["center"]
	position = Vector3(c[0], c[1], c[2])
	var n: Array = d["normal"]
	normal = Vector3(n[0], n[1], n[2]).normalized()
	radius = float(d["radius"])
	thickness = float(d["thickness"])
	var a := normal.cross(Vector3.UP)
	if a.length() < 0.01:
		a = normal.cross(Vector3.RIGHT)
	a = a.normalized()
	var b := normal.cross(a).normalized()
	var r := Mulberry.new(int(d["seed"]))
	var mix: Dictionary = d.get("mix", {"stone": 1})
	var kinds: Array = []
	for k in mix:
		kinds.append([k, float(mix[k])])
	var count := int(d["count"])
	if low:
		count = int(count * 0.7)
	var per_shape: Array = []
	for i in 16:
		per_shape.append([])
	var sz: Array = d.get("size", [30, 380])
	for i in count:
		var ang := r.rng(0, TAU)
		var rad := radius * sqrt(r.next())
		var t := r.rng(-0.5, 0.5) * thickness * (1.0 - 0.6 * rad / radius)
		var p := a * cos(ang) * rad + b * sin(ang) * rad + normal * t
		var k: String = r.weighted(kinds)
		var shape: int = r.pick(ROCKS[k])
		var size := float(sz[0]) + pow(r.next(), 3.0) * (float(sz[1]) - float(sz[0]))
		var s := size / 20.0
		var rot := Basis.from_euler(Vector3(r.rng(0, TAU), r.rng(0, TAU), r.rng(0, TAU)))
		rocks.append({"pos": p, "basis": rot, "scale": s, "shape": shape, "radius": s * 9.0,
			"spin": Vector3(r.rng(-1, 1), r.rng(-1, 1), r.rng(-1, 1)).normalized() * r.rng(0.01, 0.08)})
		_mm_index.append([shape, per_shape[shape].size()])
		per_shape[shape].append(i)
	for sh in 16:
		var mmi := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _lod2[sh]
		mm.instance_count = per_shape[sh].size()
		for j in per_shape[sh].size():
			var rk: Dictionary = rocks[per_shape[sh][j]]
			mm.set_instance_transform(j, Transform3D(rk["basis"].scaled(Vector3.ONE * rk["scale"]), rk["pos"]))
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3.ONE * -radius * 1.3, Vector3.ONE * radius * 2.6)
		add_child(mmi)
		_mm.append(mmi)
	# chips
	_chips = MultiMeshInstance3D.new()
	var cm := MultiMesh.new()
	cm.transform_format = MultiMesh.TRANSFORM_3D
	cm.mesh = _chip_meshes[0] if not _chip_meshes.is_empty() else null
	cm.instance_count = 300 if low else 900
	_chips.multimesh = cm
	_chips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chips.visible = false
	add_child(_chips)
	for i in cm.instance_count:
		_chip_pos.append(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * CHIP_R)


## Is a local point (field space) inside the belt volume (with margin)?
func contains_local(p: Vector3, margin: float = 0.0) -> bool:
	var h := p.dot(normal)
	var planar := (p - normal * h).length()
	return planar < radius + margin and absf(h) < thickness * 0.5 + margin


func update_near(player_global: Vector3) -> void:
	var pl := to_local(player_global)
	_t += 0.3
	# promote/demote
	for i in rocks.size():
		var rk: Dictionary = rocks[i]
		var d: float = (rk["pos"] as Vector3).distance_to(pl) - float(rk["radius"])
		if d < NEAR and not _near.has(i):
			_promote(i)
		elif d > NEAR * 1.2 and _near.has(i):
			_demote(i)
	var inside := contains_local(pl, 1500.0)
	_chips.visible = inside
	if inside:
		var mm := _chips.multimesh
		for i in _chip_pos.size():
			var p := _chip_pos[i]
			var rel := p - pl
			if rel.length() > CHIP_R:
				p = pl + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(CHIP_R * 0.5, CHIP_R)
				_chip_pos[i] = p
			var s := 0.6 + float(i % 7) * 0.55
			mm.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(i, i * 0.7 + _t * 0.1, i * 1.3)).scaled(Vector3.ONE * s), p))


func _promote(i: int) -> void:
	var rk: Dictionary = rocks[i]
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("asteroid", true)
	var mi := MeshInstance3D.new()
	mi.mesh = _lod0[rk["shape"]]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D((rk["basis"] as Basis).scaled(Vector3.ONE * rk["scale"]), Vector3.ZERO)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 7.6 * float(rk["scale"])   # mean radius of the 10 m model minus craters
	cs.shape = sph
	body.add_child(cs)
	body.position = rk["pos"]
	body.set_meta("radius", sph.radius)
	add_child(body)
	_near[i] = body
	var mm: MultiMesh = _mm[_mm_index[i][0]].multimesh
	mm.set_instance_transform(_mm_index[i][1], Transform3D(Basis().scaled(Vector3.ONE * 0.0001), rk["pos"]))


func _demote(i: int) -> void:
	var rk: Dictionary = rocks[i]
	(_near[i] as Node).queue_free()
	_near.erase(i)
	var mm: MultiMesh = _mm[_mm_index[i][0]].multimesh
	mm.set_instance_transform(_mm_index[i][1], Transform3D(rk["basis"].scaled(Vector3.ONE * rk["scale"]), rk["pos"]))


func nearest_rock_distance(player_global: Vector3) -> float:
	var pl := to_local(player_global)
	var best := INF
	for i in _near:
		var rk: Dictionary = rocks[i]
		best = minf(best, (rk["pos"] as Vector3).distance_to(pl) - float(rk["radius"]))
	return best
