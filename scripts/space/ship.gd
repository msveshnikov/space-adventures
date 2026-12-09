class_name Ship
extends CharacterBody3D
## Common ship: model (glTF from task 2), flight with inertia, shield/hull/energy, lasers with heat, missiles,
## damage, death (explosion, debris, loot). PlayerShip and AiShip drive it.

signal died(ship: Ship, killer: Node)
signal hit(ship: Ship, by: Node)

const ENGINE_COLORS := {"player": Color(0.22, 0.94, 1.0), "trader": Color(0.22, 0.94, 1.0), "police": Color(0.4, 0.7, 1.0),
	"pirate": Color(1.0, 0.36, 0.12)}
const BOLT_COLORS := {"player": Color(1.0, 0.18, 0.15), "police": Color(0.3, 0.55, 1.0), "pirate": Color(1.0, 0.55, 0.12),
	"trader": Color(1, 1, 1)}

var ship_id := "sparrow"
var faction := "trader"
var stats: Dictionary = {}
var max_speed := 200.0
var impacts := 0                 # collisions so far (the docking test counts them)
var turn := Vector3(60, 40, 90)     # deg/s pitch, yaw, roll
var shield := 100.0
var max_shield := 100.0
var hull := 100.0
var max_hull := 100.0
var energy := 100.0
var max_energy := 100.0
var regen := 12.0
var heat := 0.0                     # 0..1, overheated at 1 until it drops below 0.5
var overheated := false
var laser_dmg := 8.0
var missiles := 0
var throttle := 0.5
var cruise := 0.0                   # 0..1 cruise spool
var boost_mult := 1.0
var pips := Vector3(2, 2, 2)        # shields, engines, weapons (sum 6)
var drift := 1.1                    # how fast sideways velocity dies (1/s): lower = more inertia
var accel := 110.0
var target: Node3D = null
var dead := false
var model: Node3D
var lasers: Array[Node3D] = []
var missile_points: Array[Node3D] = []
var engines: Array = []             # [node, plume]
var smoke_point: Node3D
var radius := 8.0
var last_attacker: Node = null
var last_attacked_ms := 0       # when last_attacker last hit us (a crash long after a fight is not their kill)
var bounty := 0
var player_dmg := 0.0   # damage the player dealt: a pirate the police finish off still pays the bounty if the player did most of it
var _fire_cd := 0.0
var _missile_cd := 0.0
var _shield_regen_delay := 0.0
var _hit_flash := 0.0


func setup_ship(id: String, fac: String) -> void:
	ship_id = id
	faction = fac
	stats = Game.SHIPS[id]
	max_speed = float(stats["speed"])
	turn = stats["turn"]
	max_shield = float(stats["shield"])
	max_hull = float(stats["hull"])
	max_energy = float(stats["energy"])
	regen = float(stats["regen"])
	laser_dmg = float(stats["laser_dmg"])
	missiles = int(stats["missiles"])
	shield = max_shield
	hull = max_hull
	energy = max_energy
	radius = float(stats["length"]) * 0.5
	collision_layer = 2
	collision_mask = 1 | 2
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	var scene: PackedScene = load(str(stats.get("model", "res://assets/ships/%s.gltf" % id)))
	model = scene.instantiate()
	add_child(model)
	_prepare_model(model)
	if get_child_count() and not _has_shape():
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(radius * 0.8, radius * 0.3, radius * 2.0)
		cs.shape = box
		add_child(cs)


## Paint scheme (Game.PAINTS): tints the hull and livery materials of the model; "factory" puts the originals back.
var paint_id := "factory"
var _paint_slots: Array = []     # [MeshInstance3D, surface, "hull" | "livery"]


func apply_paint(id: String) -> void:
	if model == null:
		return
	if _paint_slots.is_empty():
		_find_paint_slots(model)
	paint_id = id if Game.PAINTS.has(id) else "factory"
	var p: Dictionary = Game.PAINTS[paint_id]
	var cache := {}
	for e in _paint_slots:
		var mi: MeshInstance3D = e[0]
		if not is_instance_valid(mi):
			continue
		if not p.has(e[2]):
			mi.set_surface_override_material(e[1], null)
			continue
		var orig := mi.mesh.surface_get_material(e[1])
		var key := orig.get_instance_id()
		if not cache.has(key):
			var m := orig.duplicate() as BaseMaterial3D
			m.albedo_color = p[e[2]]
			cache[key] = m
		mi.set_surface_override_material(e[1], cache[key])


func _find_paint_slots(n: Node) -> void:
	for c in n.get_children():
		_find_paint_slots(c)
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m is BaseMaterial3D:
				var rn := m.resource_name
				if rn.ends_with("_hull"):
					_paint_slots.append([mi, s, "hull"])
				elif rn.ends_with("_livery"):
					_paint_slots.append([mi, s, "livery"])


func _has_shape() -> bool:
	for c in get_children():
		if c is CollisionShape3D:
			return true
	return false


func _prepare_model(n: Node) -> void:
	for c in n.get_children():
		_prepare_model(c)
	var nm := String(n.name)
	if n is StaticBody3D:
		for c in n.get_children():
			if c is CollisionShape3D:
				var cs := CollisionShape3D.new()
				cs.shape = (c as CollisionShape3D).shape
				cs.transform = (n as Node3D).transform * (c as Node3D).transform
				add_child(cs)
		n.get_parent().remove_child(n)
		n.queue_free()
		return
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lodname := nm
		var p := mi.get_parent()
		if p and String(p.name).ends_with("_LOD0"):
			lodname = String(p.name)
		if lodname.ends_with("_LOD0") or nm.begins_with("DEBRIS"):
			mi.visibility_range_end = 450.0
			mi.visibility_range_end_margin = 50.0
		elif nm.ends_with("_LOD1"):
			mi.visibility_range_begin = 450.0
			mi.visibility_range_end = 2200.0
		elif nm.ends_with("_LOD2"):
			mi.visibility_range_begin = 2200.0
			mi.visibility_range_end = 14000.0
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if m is BaseMaterial3D and m.resource_name.begins_with("EMIT"):
				(m as BaseMaterial3D).emission_energy_multiplier = 3.0
	if nm.begins_with("HARDPOINT_laser"):
		lasers.append(n as Node3D)
	elif nm.begins_with("HARDPOINT_missile"):
		missile_points.append(n as Node3D)
	elif nm.begins_with("ENGINE_"):
		var e := n as Node3D
		var r: float = e.scale.x
		var holder := Node3D.new()
		e.add_child(holder)
		holder.scale = Vector3.ONE / maxf(r, 0.01)
		var pl := SpaceFx.plume(holder, r, r * 5.0, ENGINE_COLORS.get(faction, Color(0.2, 0.9, 1)))
		engines.append([e, pl, r])
	elif nm == "FX_smoke":
		smoke_point = n as Node3D


func hostile_to_player() -> bool:
	return false


func forward() -> Vector3:
	return -global_basis.z


func speed() -> float:
	return velocity.length()


## Turn with rates (-1..1 per axis) and push toward the throttle speed with inertia.
func fly(dt: float, pitch: float, yaw: float, roll: float, throttle_target: float) -> void:
	var tm := float(stats.get("turn_mult", 1.0))
	if self is PlayerShip:
		tm = Game.stat("turn_mult")
	var r := turn * tm * (1.0 - 0.55 * cruise)
	rotate_object_local(Vector3.RIGHT, deg_to_rad(r.x) * pitch * dt)
	rotate_object_local(Vector3.UP, deg_to_rad(r.y) * -yaw * dt)
	rotate_object_local(Vector3.FORWARD, deg_to_rad(r.z) * -roll * dt)
	global_basis = global_basis.orthonormalized()
	throttle = move_toward(throttle, throttle_target, dt * 0.9)
	var eng := 0.85 + 0.075 * pips.y
	var top := max_speed * eng * boost_mult
	var cruise_speed := max_speed * 25.0
	var want := lerpf(top * throttle, cruise_speed, cruise)
	var fwd := forward()
	var vf := velocity.dot(fwd)
	var lateral := velocity - fwd * vf
	var a := accel * (1.0 + cruise * 60.0)
	vf = move_toward(vf, want, a * dt)
	lateral = lateral * exp(-drift * (1.0 + cruise * 4.0) * dt)
	velocity = fwd * vf + lateral
	var col := move_and_collide(velocity * dt)
	if col:
		_on_impact(col)
	for e in engines:
		var pl: MeshInstance3D = e[1]
		var k := clampf(throttle + cruise, 0.08, 1.6)
		pl.scale = Vector3(1.0, 0.25 + k, 1.0)
		pl.position = Vector3(0, 0, float(e[2]) * 5.0 * (0.25 + k) * 0.5)


func _on_impact(col: KinematicCollision3D) -> void:
	var n := col.get_normal()
	var vn := velocity.dot(n)
	if vn < 0.0:
		var impact := -vn
		impacts += 1
		velocity -= n * vn * 1.6
		velocity *= 0.5
		if impact > 25.0:
			take_damage(impact * 0.35, null, col.get_position(), true)
			if World.inst:
				World.inst.fx.sparks(col.get_position(), n, 24, 60.0)
	global_position += n * 0.5


func tick_systems(dt: float) -> void:
	var sys := 0.5 + 0.4 * pips.x
	var wep := 1.3 - 0.1 * pips.z
	energy = minf(max_energy, energy + regen * dt)
	_shield_regen_delay -= dt
	if shield < max_shield and _shield_regen_delay <= 0.0 and energy > 1.0:
		# pirates recharge at half the rate: a fight is not reset each time one circles round (0.2.24)
		var rate := 0.025 if faction == "pirate" else 0.05
		var add := minf(max_shield * rate * sys * dt, max_shield - shield)
		shield += add
		energy -= add * 0.4
	var cool := 0.22 * (float(Game.stat("cooling")) if self is PlayerShip else 1.0) / wep
	heat = maxf(0.0, heat - cool * dt)
	if overheated and heat < 0.45:
		overheated = false
	_fire_cd -= dt
	_missile_cd -= dt
	_hit_flash = maxf(0.0, _hit_flash - dt)
	if smoke_point or hull < max_hull * 0.3:
		_smoke(dt)


var _smoke_t := 0.0


func _smoke(dt: float) -> void:
	_smoke_t -= dt
	if _smoke_t > 0.0 or World.inst == null:
		return
	_smoke_t = 0.25
	var at: Vector3 = smoke_point.global_position if smoke_point else global_position
	if global_position.distance_to(get_viewport().get_camera_3d().global_position) < 1500.0:
		World.inst.fx.sparks(at, global_basis.z, 3, 8.0)


## Fire lasers along dir (world). Returns true if fired.
func fire_lasers(dir: Vector3) -> bool:
	if _fire_cd > 0.0 or overheated or lasers.is_empty() or energy < 3.0:
		return false
	var wep := 1.3 - 0.1 * pips.z
	_fire_cd = 0.16 if faction == "player" else 0.24
	energy -= 3.0 * wep
	var dmg := laser_dmg * (float(Game.stat("laser_mult")) if self is PlayerShip else 1.0)
	heat += 0.075 * wep
	if heat >= 1.0:
		heat = 1.0
		overheated = true
	var spd := 1700.0 if faction == "player" else 1250.0
	for hp in lasers:
		World.inst.proj.bolt(hp.global_position, dir * spd + velocity, self, dmg, BOLT_COLORS.get(faction, Color.WHITE))
	if faction == "player":
		Sfx.play("laser", -8.0, randf_range(0.94, 1.06))
		if Net.online:
			Net.send_fire(World.inst.true_pos(lasers[0]), dir)
	else:
		Sfx.play_at("laser_enemy", global_position, -2.0)
	return true


func fire_missile(t: Node3D) -> bool:
	if missiles <= 0 or _missile_cd > 0.0 or t == null:
		return false
	missiles -= 1
	_missile_cd = 1.2
	var from: Vector3 = missile_points[missiles % missile_points.size()].global_position if not missile_points.is_empty() else global_position
	World.inst.proj.missile(from, velocity + forward() * 40.0, forward(), self, t)
	if self is PlayerShip:
		Sfx.play("missile_launch", 2.0)   # 0.2.51: the player's own launch is loud and long, felt in the hands too
		Game.rumble(0.7, 0.3)
	else:
		Sfx.play_at("missile", from, 0.0)
	return true


func take_damage(amount: float, by: Node, at: Vector3, collision := false) -> void:
	if dead:
		return
	if by:
		last_attacker = by
		last_attacked_ms = Time.get_ticks_msec()
		if by is PlayerShip:
			player_dmg += amount
	_shield_regen_delay = 5.0 if faction == "pirate" else 2.5
	_hit_flash = 0.2
	if shield > 0.0:
		var s := minf(shield, amount)
		shield -= s
		amount -= s
		if World.inst and s > 0.0:
			World.inst.fx.shield_flash(at, radius * 1.4)
	if amount > 0.0:
		hull -= amount
		if World.inst:
			World.inst.fx.sparks(at, (at - global_position).normalized(), 10, 40.0)
	hit.emit(self, by)
	if hull <= 0.0:
		die(by)


func die(killer: Node) -> void:
	if dead:
		return
	dead = true
	var fx: SpaceFx = World.inst.fx
	fx.explosion(global_position, radius * 4.0)
	# debris parts fly apart
	var parts: Array = []
	_collect_debris(model, parts)
	for p in parts:
		var n := p as Node3D
		var gt := n.global_transform
		n.get_parent().remove_child(n)
		fx.add_child(n)
		n.global_transform = gt
		var out := (n.global_position - global_position).normalized()
		fx.throw_debris(n, velocity * 0.6 + out * randf_range(10.0, 40.0) + Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8)), randf_range(6.0, 12.0))
	died.emit(self, killer)
	queue_free()


func _collect_debris(n: Node, out: Array) -> void:
	for c in n.get_children():
		if String(c.name).begins_with("DEBRIS_") or String(c.name).ends_with("_body"):
			out.append(c)
		else:
			_collect_debris(c, out)


## Point to aim at to hit `t` with a bolt of speed `spd` (first-order lead).
static func lead_point(from: Vector3, from_vel: Vector3, t: Node3D, spd: float) -> Vector3:
	var tv := Vector3.ZERO
	if t is CharacterBody3D:
		tv = (t as CharacterBody3D).velocity
	var rel := t.global_position - from
	var rv := tv - from_vel
	var tt := rel.length() / maxf(spd, 1.0)
	for i in 2:
		tt = (rel + rv * tt).length() / maxf(spd, 1.0)
	return t.global_position + rv * tt
