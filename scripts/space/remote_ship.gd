class_name RemoteShip
extends Ship
## Another pilot in the shared galaxy. Its owner simulates it; we interpolate the received state, show a name tag,
## and our hits are sent to the server (the owner applies the damage).

var net_id := -1
var pilot := ""
var _from_p := Vector3.ZERO
var _to_p := Vector3.ZERO
var _from_q := Quaternion.IDENTITY
var _to_q := Quaternion.IDENTITY
var _vel := Vector3.ZERO
var _t := 1.0
var _last := 0.0
var tag: Label3D
var net_throttle := 0.5


func setup_remote(id: int, name_: String, ship: String) -> void:
	net_id = id
	pilot = name_
	setup_ship(ship if Game.SHIPS.has(ship) else "sparrow", "remote")
	name = "Remote_%d" % id
	tag = Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.fixed_size = true
	tag.pixel_size = 0.0012
	tag.font_size = 28
	tag.outline_size = 8
	tag.position = Vector3(0, radius * 0.8 + 3.0, 0)
	add_child(tag)
	_refresh_tag()


func _refresh_tag() -> void:
	var w := Net.is_wanted(net_id)
	tag.text = pilot + ("  [РОЗЫСК]" if w and Game.lang() == "ru" else ("  [WANTED]" if w else ""))
	tag.modulate = UiKit.RED if w else Color(0.6, 0.95, 1.0)


func hostile_to_player() -> bool:
	return Net.is_wanted(net_id)


func apply_state(m: Dictionary, world: World) -> void:
	var p: Array = m.get("p", [0, 0, 0])
	var q: Array = m.get("q", [0, 0, 0, 1])
	var v: Array = m.get("v", [0, 0, 0])
	var tp := Vector3(p[0], p[1], p[2])
	_vel = Vector3(v[0], v[1], v[2])
	_from_p = position if _t < 1.0 or _last > 0.0 else tp
	_to_p = tp + _vel * 0.2
	_from_q = quaternion if _last > 0.0 else Quaternion(q[0], q[1], q[2], q[3]).normalized()
	_to_q = Quaternion(q[0], q[1], q[2], q[3]).normalized()
	_t = 0.0
	_last = 0.001
	shield = float(m.get("sh", shield))
	hull = float(m.get("hu", hull))
	net_throttle = float(m.get("th", 0.5))
	var pt := str(m.get("pt", "factory"))
	if pt != paint_id:
		apply_paint(pt)
	velocity = _vel
	_refresh_tag()


func _physics_process(dt: float) -> void:
	_last += dt
	_t = minf(1.0, _t + dt / 0.2)
	position = _from_p.lerp(_to_p, _t) if _t < 1.0 else _to_p + _vel * (_t - 1.0)
	quaternion = _from_q.slerp(_to_q, _t)
	for e in engines:
		var pl: MeshInstance3D = e[1]
		var k := clampf(net_throttle, 0.08, 1.6)
		pl.scale = Vector3(1.0, 0.25 + k, 1.0)
		pl.position = Vector3(0, 0, float(e[2]) * 5.0 * (0.25 + k) * 0.5)
	var cam := get_viewport().get_camera_3d()
	if cam and tag:
		tag.visible = cam.global_position.distance_to(global_position) < 8000.0


func take_damage(amount: float, by: Node, at: Vector3, collision := false) -> void:
	if by is PlayerShip:
		if not Net.is_wanted(net_id) and _pirates_close():
			# a stray shot in a fight with pirates around: friendly fire is off, no damage and no crime
			if World.inst:
				World.inst.fx.shield_flash(at, radius * 1.4)
			return
		Net.send_hit(net_id, amount)
		World.inst.mark_combat()
	elif by is AiShip and not (by is NetPirate) and (by as AiShip).faction == "pirate" and amount > 0.0:
		# one of our pirates hit this pilot (shared pirates): they take the damage in their game
		Net.send_pirate_hit(net_id, (by as AiShip).net_n, amount)
		last_attacker = by
		last_attacked_ms = Time.get_ticks_msec()
	if World.inst:
		World.inst.fx.shield_flash(at, radius * 1.4)


func show_fire(true_from: Vector3, dir: Vector3) -> void:
	var from := World.inst.to_global_from_true(true_from)
	World.inst.proj.bolt(from, dir * 1700.0 + velocity, self, 0.0, Color(0.3, 1.0, 0.9))
	Sfx.play_at("laser_enemy", from, -4.0)


## Pirates within 3 km of this pilot: we are fighting them together.
func _pirates_close() -> bool:
	for sh in World.inst.ships:
		if is_instance_valid(sh) and (sh as AiShip).faction == "pirate" and not (sh as Ship).dead and (sh as Node3D).global_position.distance_to(global_position) < 3000.0:
			return true
	return false
