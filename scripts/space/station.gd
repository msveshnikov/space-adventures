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
		var nm := String(mi.name)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if nm.ends_with("_LOD0"):
			mi.visibility_range_end = 7000.0
			mi.visibility_range_end_margin = 500.0
		elif nm.ends_with("_LOD1"):
			mi.visibility_range_begin = 7000.0
			mi.visibility_range_end = 30000.0
			mi.visibility_range_end_margin = 2000.0
		elif nm.ends_with("_LOD2"):
			mi.visibility_range_begin = 30000.0
			mi.visibility_range_end = 400000.0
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
	for pair in _anim_mats:
		var m: BaseMaterial3D = pair[0]
		var k: String = pair[1]
		var e := 1.0
		if k.contains("dock"):
			e = 0.2 + 4.0 * maxf(0.0, sin(_t * 6.0))          # guide lights pulse toward the slot
		elif k.contains("beacon"):
			e = 6.0 if fmod(_t, 1.0) < 0.15 else 0.1
		m.emission_energy_multiplier = e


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
