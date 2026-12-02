class_name Station
extends Node3D
## A space station from system JSON: glTF model (LOD0/1/2 + -colonly boxes), livery tint, spin around the
## docking axis (local Z; the slot opens toward -Z = JSON "forward"), blinking lights, a docking area in the slot.

var data: Dictionary
var id := 0
var spinner: Node3D
var model: Node3D
var dock_area: Area3D
var slot_local := Vector3.ZERO    # mouth centre (spinner space)
var pad_local := Vector3.ZERO
var spin_rad_s := 0.1
var _anim_mats: Array = []        # [material, kind]
var _t := 0.0
## Visual meshes live in `vis` (top level), apart from the collision bodies. Past PROXY_FROM the station is drawn
## PROXY_FROM metres from the camera and scaled down by the same factor, like the far-layer planets: it looks the
## same, but the depth buffer resolves it like a close object (on the GL Compatibility renderer of phones and the web
## a 24-bit depth buffer made the hull, bands and greebles z-fight and flicker from a few km away).
const PROXY_FROM := 1500.0
const LOD_D := [7000.0, 30000.0]
var vis: Node3D
var _lods: Array = [[], [], []]
var _lod := -1
var _lights: Array = []
var radius := 400.0               # bounding sphere of the visual model (spinner space), for autopilot detours


func setup(d: Dictionary) -> void:
	data = d
	id = int(d["id"])
	name = "Station_%d" % id
	var p: Array = d["position"]
	position = Vector3(p[0], p[1], p[2])
	var f: Array = d["forward"]
	var fwd := Vector3(f[0], f[1], f[2]).normalized()
	basis = Basis.looking_at(fwd, Vector3.UP)
	spin_rad_s = deg_to_rad(float(d.get("spin_deg_s", 4.0)))
	spinner = Node3D.new()
	add_child(spinner)
	var scene: PackedScene = load("res://assets/" + str(d["model"]))
	model = scene.instantiate()
	spinner.add_child(model)
	_prepare(model, Color(str(d.get("hull_tint", "#ffffff"))), Color(str(d.get("livery", "#e8762a"))))
	var slot := _find(model, "DOCK_slot")
	var pad := _find(model, "DOCK_pad")
	slot_local = spinner.to_local(slot.global_position) if slot else Vector3(0, 0, -130)
	pad_local = spinner.to_local(pad.global_position) if pad else Vector3(0, -14, 40)
	# docking area: from 25 m inside the mouth down to the pad, a bit smaller than the 90 x 40 slot
	dock_area = Area3D.new()
	dock_area.collision_layer = 0
	dock_area.collision_mask = 2
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var depth := absf(pad_local.z - slot_local.z) - 20.0
	box.size = Vector3(80, 34, maxf(depth, 40.0))
	cs.shape = box
	dock_area.add_child(cs)
	dock_area.position = Vector3(0, 0, slot_local.z + 25.0 + box.size.z * 0.5)
	spinner.add_child(dock_area)
	vis = Node3D.new()
	vis.name = "Visual"
	vis.top_level = true
	spinner.add_child(vis)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if _in_body(mi):
			continue
		var rel := _rel(mi, model)
		mi.get_parent().remove_child(mi)
		vis.add_child(mi)
		mi.transform = model.transform * rel
		var nm := String(mi.name)
		for k in 3:
			if nm.ends_with("_LOD%d" % k):
				_lods[k].append(mi)
	for l in vis.find_children("*", "OmniLight3D", true, false):
		_lights.append(l)
	var r := 0.0
	for mi in _lods[0]:
		var bb: AABB = (mi as MeshInstance3D).transform * (mi as MeshInstance3D).get_aabb()
		for i in 8:
			r = maxf(r, bb.get_endpoint(i).length())
	if r > 0.0:
		radius = r


func _in_body(n: Node) -> bool:
	var p := n.get_parent()
	while p != null and p != model:
		if p is CollisionObject3D:
			return true
		p = p.get_parent()
	return false


func _rel(n: Node3D, root: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


func _find(n: Node, nm: String) -> Node3D:
	if n.name.begins_with(nm):
		return n as Node3D
	for c in n.get_children():
		var r := _find(c, nm)
		if r:
			return r
	return null


func _prepare(n: Node, hull: Color, livery: Color) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if m == null:
				continue
			var mn := m.resource_name
			if mn == "hull" or mn == "livery":
				var c := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				c.albedo_color = hull if mn == "hull" else livery
				mi.set_surface_override_material(s, c)
			elif mn.begins_with("EMITANIM_"):
				var c2 := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				mi.set_surface_override_material(s, c2)
				_anim_mats.append([c2, mn])
			elif mn.begins_with("EMIT") and m is BaseMaterial3D:
				(m as BaseMaterial3D).emission_energy_multiplier = maxf((m as BaseMaterial3D).emission_energy_multiplier, 2.0)
	if n is StaticBody3D:
		(n as StaticBody3D).collision_layer = 1
		(n as StaticBody3D).collision_mask = 0
	if n is OmniLight3D:
		(n as OmniLight3D).omni_range = 260.0
		(n as OmniLight3D).light_energy = 2.0
		(n as OmniLight3D).shadow_enabled = false
	for c in n.get_children():
		_prepare(c, hull, livery)


func _process(dt: float) -> void:
	_t += dt
	spinner.rotate_object_local(Vector3.BACK, spin_rad_s * dt)
	_place_visual()
	for pair in _anim_mats:
		var m: BaseMaterial3D = pair[0]
		var k: String = pair[1]
		var e := 1.0
		if k.contains("dock"):
			e = 0.2 + 4.0 * maxf(0.0, sin(_t * 6.0))          # guide lights pulse toward the slot
		elif k.contains("beacon"):
			e = 6.0 if fmod(_t, 1.0) < 0.15 else 0.1
		m.emission_energy_multiplier = e


func _place_visual() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or vis == null:
		return
	var cp := cam.global_position
	var o := spinner.global_position
	var d := cp.distance_to(o)
	# LOD by the true distance, with a 300 m hysteresis so it never flickers on the boundary
	var lod := _lod
	if lod < 0:
		lod = 0 if d < LOD_D[0] else (1 if d < LOD_D[1] else 2)
	elif lod < 2 and d > LOD_D[lod] + 300.0:
		lod += 1
	elif lod > 0 and d < LOD_D[lod - 1] - 300.0:
		lod -= 1
	if lod != _lod:
		_lod = lod
		for k in 3:
			for mi in _lods[k]:
				(mi as Node3D).visible = k == lod
	if d <= PROXY_FROM:
		vis.global_transform = spinner.global_transform
		vis.visible = true
		for l in _lights:
			(l as Node3D).visible = true
		return
	var k := PROXY_FROM / d
	vis.global_transform = Transform3D(spinner.global_basis.orthonormalized() * Basis.from_scale(Vector3.ONE * k), cp + (o - cp) * k)
	for l in _lights:
		(l as Node3D).visible = false
	vis.visible = not _behind_planet(cp, o, d)


## The proxy is drawn in front of everything farther than PROXY_FROM, so a planet between us and the station would
## not hide it: test the line of sight against the planets' true spheres.
func _behind_planet(cp: Vector3, o: Vector3, d: float) -> bool:
	if World.inst == null:
		return false
	var dir := (o - cp) / d
	for p in World.inst.planets:
		var c: Vector3 = World.inst.to_global_from_true(p.true_pos)
		var t := clampf((c - cp).dot(dir), 0.0, d)
		if (cp + dir * t).distance_to(c) < float(p.radius):
			return true
	return false


## World transform of the docking pad (moves with the spin).
func pad_transform() -> Transform3D:
	return spinner.global_transform * Transform3D(Basis(), pad_local)


func slot_transform() -> Transform3D:
	return spinner.global_transform * Transform3D(Basis(), slot_local)


## Approach point in front of the slot (world) and the axis direction out of the slot.
func approach_point(dist: float = 2000.0) -> Vector3:
	return global_position + (-global_basis.z) * (absf(slot_local.z) + dist)


func axis_out() -> Vector3:
	return -global_basis.z


## Geometric test (the physics Area lags a frame behind teleports): is a world point inside the slot volume?
func in_dock_zone(p: Vector3) -> bool:
	var l := dock_area.to_local(p)
	var b := ((dock_area.get_child(0) as CollisionShape3D).shape as BoxShape3D).size * 0.5
	return absf(l.x) < b.x and absf(l.y) < b.y and absf(l.z) < b.z


func is_mining() -> bool:
	return str(data.get("kind", "")) == "mining"
