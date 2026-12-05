class_name BaseGun
extends AiShip
## A part of a pirate base (0.2.34): a turret that turns its head and fires twin lasers at the player, or the
## citadel (is_core), whose shield holds while any turret stands. It sits in World.ships, so targeting, the HUD,
## the radar and missiles treat it like a pirate; PirateBase pays for it when it dies.

var base: PirateBase
var index := 0            # place in base.parts (shared with the other pilots for co-op damage)
var is_core := false
var head: Node3D
var _aim_err := 0.0
const CORE_SCALE := 2.2
const TURRET_SCALE := 1.8


func setup_gun(id: String, b: PirateBase, i: int) -> void:
	base = b
	index = i
	is_core = id == "pirate_core"
	setup_ship(id, "pirate")
	# the models are built small; the base is scaled up here, its convex collision hulls with it
	var k := CORE_SCALE if is_core else TURRET_SCALE
	model.scale = Vector3.ONE * k
	for c in get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is ConvexPolygonShape3D:
			var cs := c as CollisionShape3D
			var sh := cs.shape.duplicate() as ConvexPolygonShape3D
			var pts := sh.points
			for j in pts.size():
				pts[j] = cs.basis * pts[j] * k
			sh.points = pts
			cs.shape = sh
			cs.transform = Transform3D(Basis.IDENTITY, cs.position * k)
	radius *= k
	mode = "base"
	drift = 0.0
	name = "BaseGun_%d" % i
	head = model.find_child("TURRET_head", true, false) as Node3D


func hostile_to_player() -> bool:
	return true


func take_damage(amount: float, by: Node, at: Vector3, collision := false) -> void:
	if dead:
		return
	if is_core and base and base.turrets_alive() > 0:
		# the shield of the citadel: the turrets feed it
		if World.inst:
			World.inst.fx.shield_flash(at, 60.0)
		if by is PlayerShip:
			base.shield_hit()
		return
	if by is PlayerShip and amount > 0.0 and base:
		base.send_hit(index, amount)
	super.take_damage(amount, by, at, collision)


func _physics_process(dt: float) -> void:
	if dead or World.inst == null:
		return
	velocity = Vector3.ZERO
	tick_systems(dt)
	if is_core or head == null:
		return
	var w := World.inst
	var p := w.player
	if p == null or p.dead or w.docked_at != null:
		return
	var from := head.global_position
	if from.distance_to(p.global_position) > 3000.0:
		return
	var lead := Ship.lead_point(from, Vector3.ZERO, p, 1250.0)
	var want := (lead - from).normalized()
	var up := global_basis.y.normalized()
	if want.dot(up) < -0.15:
		return      # under the turret's horizon: the rock is in the way
	var cur := -head.global_basis.z
	var ang := cur.angle_to(want)
	var step := minf(1.0, deg_to_rad(70.0) * dt / maxf(ang, 0.0001))
	var nd := cur.slerp(want, step).normalized()
	if absf(nd.dot(up)) < 0.98:
		head.global_basis = Basis.looking_at(nd, up)
	if ang < deg_to_rad(5.0):
		_aim_err = deg_to_rad(1.6)
		var dir := want.rotated(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf_range(-_aim_err, _aim_err))
		fire_lasers(dir)
