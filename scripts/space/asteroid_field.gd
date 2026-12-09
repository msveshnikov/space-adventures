class_name AsteroidField
extends Node3D
## Asteroid belt from system JSON (same mulberry32 placement as build_system.py).
## Far rocks = 16 MultiMeshes of LOD2 meshes; rocks near the player are promoted to LOD0 MeshInstances with
## sphere collision. Rock chips (MultiMesh) swirl around the camera while inside the field.
## Mining: some rocks carry ore (tinted by it). Player lasers chip 2 t ore chunks off them (World.spawn_ore);
## rocks up to BREAK_SIZE shatter, bigger ones give chunks until their vein runs out.

const ROCKS := {"stone": [0, 1, 2, 3, 4], "metal": [5, 6, 7], "ice": [8, 9, 10], "carbon": [11, 12, 13], "iron": [14, 15]}
const NEAR := 2600.0
const CHIP_R := 900.0
## ore per rock material: [ore, chance] tried in order; the rest is barren rock
const ORE_BY_KIND := {"iron": [["iron", 1.0]], "metal": [["rare_metals", 0.15], ["titanium", 1.0]],
	"stone": [["uranium", 0.1], ["copper", 0.22]], "carbon": [["copper", 0.35]], "ice": []}
const ORE_TINT := {"iron": Color(0.92, 0.52, 0.4), "copper": Color(1.0, 0.6, 0.32), "titanium": Color(0.7, 0.86, 1.0),
	"uranium": Color(0.2, 0.5, 0.2), "rare_metals": Color(1.0, 0.86, 0.4)}
## the HUD's text colour for an ore: the rock tint, uranium's dark green lifted so the label reads
static func ui_tint(ore: String, fallback: Color) -> Color:
	if ore == "uranium":
		return Color(0.45, 0.85, 0.42)
	return ORE_TINT.get(ore, fallback)


const BREAK_SIZE := 140.0    # rocks up to this size (m) shatter; bigger ones only shed chunks
const CHUNK_DMG := 70.0      # damage per chunk chipped off a big rock
const CHUNK_T := 2           # tonnes of ore per chunk
static var _ore_mats: Dictionary = {}   # "shape:ore" / "chunk:ore" -> material

static var _lod0: Array = []
static var _lod2: Array = []
static var _chip_meshes: Array = []

var data: Dictionary
var rocks: Array = []        # [{pos (field-local), basis, scale, shape, radius}]
var _mm: Array = []          # MultiMeshInstance3D per shape
var _mm_index: Array = []    # per rock: [multimesh, instance]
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
	var sz: Array = d.get("size", [30, 380])
	var ro := Mulberry.new(int(d["seed"]) ^ 0x5BD1E995)   # ore dice: separate stream keeps placement = Blender
	var groups: Dictionary = {}   # "shape:ore" -> rock indices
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
		var ore := ""
		var dice := ro.next()
		for oc in ORE_BY_KIND.get(k, []):
			if dice < float(oc[1]):
				ore = oc[0]
				break
			dice -= float(oc[1])
		rocks.append({"pos": p, "basis": rot, "scale": s, "shape": shape, "radius": s * 9.0, "ore": ore,
			"size": size, "hp": 20.0 + size, "dmg": 0.0, "veins": clampi(int(size / 40.0), 3, 9), "dead": false,
			"spin": Vector3(r.rng(-1, 1), r.rng(-1, 1), r.rng(-1, 1)).normalized() * r.rng(0.01, 0.08)})
		var key := "%d:%s" % [shape, ore]
		if not groups.has(key):
			groups[key] = []
		_mm_index.append([0, groups[key].size()])
		groups[key].append(i)
	for key in groups:
		var idx: Array = groups[key]
		var sh := int(str(key).get_slice(":", 0))
		var ore := str(key).get_slice(":", 1)
		var mmi := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _lod2[sh]
		mm.instance_count = idx.size()
		for j in idx.size():
			var rk: Dictionary = rocks[idx[j]]
			mm.set_instance_transform(j, Transform3D(rk["basis"].scaled(Vector3.ONE * rk["scale"]), rk["pos"]))
			_mm_index[idx[j]][0] = _mm.size()
		mmi.multimesh = mm
		if ore != "":
			mmi.material_override = ore_material(sh, ore)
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
		if rk["dead"]:
			continue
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
	body.set_meta("rock", i)
	var mi := MeshInstance3D.new()
	mi.mesh = _lod0[rk["shape"]]
	if rk["ore"] != "":
		mi.material_override = ore_material(rk["shape"], rk["ore"])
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


## The rock's own material tinted by its ore (uranium: dark green, 0.2.51 - it used to glow bright), shared by all rocks of that shape and ore.
static func ore_material(shape: int, ore: String) -> Material:
	var key := "%d:%s" % [shape, ore]
	if not _ore_mats.has(key):
		var base := (_lod0[shape] as Mesh).surface_get_material(0) as BaseMaterial3D
		var m: BaseMaterial3D = base.duplicate() if base else StandardMaterial3D.new()
		var tint: Color = ORE_TINT[ore]
		m.albedo_color = tint
		if ore in ["titanium", "rare_metals", "copper"]:
			m.metallic = 0.7
			m.roughness = 0.45
		# faint self-glow through the rock texture, so the ore colour reads on the night side too
		m.emission_enabled = true
		m.emission = tint
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = 0.22
		_ore_mats[key] = m
	return _ore_mats[key]


## Glowing material for a loose ore chunk.
static func chunk_material(ore: String) -> Material:
	var key := "chunk:" + ore
	if not _ore_mats.has(key):
		var m := StandardMaterial3D.new()
		var tint: Color = ORE_TINT.get(ore, Color.WHITE)
		m.albedo_color = tint
		m.metallic = 0.6
		m.roughness = 0.35
		m.emission_enabled = true
		m.emission = tint
		m.emission_energy_multiplier = 0.6 if ore == "uranium" else 1.2
		_ore_mats[key] = m
	return _ore_mats[key]


static func chunk_mesh() -> Mesh:
	_load_meshes()
	return _chip_meshes[randi() % _chip_meshes.size()] if not _chip_meshes.is_empty() else SphereMesh.new()


func rock_at(i: int) -> Dictionary:
	return rocks[i] if i >= 0 and i < rocks.size() else {}


## A laser bolt or missile hit rock i at `pos` (global). Only the player's shots mine.
func hit_rock(i: int, dmg: float, pos: Vector3, nrm: Vector3, by_player: bool) -> void:
	var rk: Dictionary = rocks[i]
	if rk["dead"] or not by_player:
		return
	var ore: String = rk["ore"]
	var body: Node3D = _near.get(i)
	var centre: Vector3 = body.global_position if body else to_global(rk["pos"])
	var out := (pos - centre).normalized() if nrm == Vector3.ZERO else nrm
	rk["dmg"] = float(rk["dmg"]) + dmg
	if float(rk["size"]) <= BREAK_SIZE:
		if float(rk["dmg"]) >= float(rk["hp"]):
			_shatter(i, centre)
		return
	if ore == "" or int(rk["veins"]) <= 0:
		return
	if float(rk["dmg"]) >= CHUNK_DMG:
		rk["dmg"] = 0.0
		rk["veins"] = int(rk["veins"]) - 1
		World.inst.spawn_ore(ore, CHUNK_T, pos + out * 4.0, out * randf_range(8.0, 14.0))
		World.inst.fx.sparks(pos, out, 24, 50.0)
		if int(rk["veins"]) <= 0:
			Game.notify("Жила выработана" if Game.lang() == "ru" else "Vein exhausted", "info")


func _shatter(i: int, centre: Vector3) -> void:
	var rk: Dictionary = rocks[i]
	rk["dead"] = true
	var size := float(rk["size"])
	var ore: String = rk["ore"]
	if _near.has(i):
		(_near[i] as Node).queue_free()
		_near.erase(i)
	var mm: MultiMesh = _mm[_mm_index[i][0]].multimesh
	mm.set_instance_transform(_mm_index[i][1], Transform3D(Basis().scaled(Vector3.ONE * 0.0001), rk["pos"]))
	var fx: SpaceFx = World.inst.fx
	fx.explosion(centre, size * 0.9)
	# rubble flying apart
	var mat: Material = chunk_material(ore) if ore != "" else (_lod0[rk["shape"]] as Mesh).surface_get_material(0)
	for k in 8:
		var d := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
		var mi := MeshInstance3D.new()
		mi.mesh = chunk_mesh()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3.ONE * size * randf_range(0.04, 0.09)
		fx.add_child(mi)
		mi.global_position = centre + d * size * 0.2
		fx.throw_debris(mi, d * randf_range(10.0, 30.0), randf_range(3.0, 6.0))
	if ore != "":
		var n := clampi(int(round(size / 45.0)), 1, 3)
		for k in n:
			var d := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
			World.inst.spawn_ore(ore, CHUNK_T, centre + d * size * 0.25, d * randf_range(4.0, 9.0))
