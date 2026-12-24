class_name NetPirate
extends AiShip
## A copy of another pilot's pirate (shared pirates). The owner's game flies it; here NetTrack plays back the states
## it sends; we show its shots, and pass our hits back to the owner. It sits in World.ships so targeting, the HUD, the radar
## and the mass lock treat it like any pirate; it dies when the owner reports the kill.

var owner_id := -1
var track := NetTrack.new()
var _age := 0.0           # seconds since the last update (the owner stopped sending it: it fled or the owner left)


func setup_proxy(owner: int, n: int, ship: String, ace: String) -> void:
	owner_id = owner
	net_n = n
	setup_ship(ship if Game.SHIPS.has(ship) else "pirate_raider", "pirate")
	mode = "proxy"
	name = "NetPirate_%d_%d" % [owner, n]
	if ace != "":
		set_meta("ace", ace)


func hostile_to_player() -> bool:
	return true


## [n, ship, ace, px, py, pz, qx, qy, qz, qw, vx, vy, vz, sh, hu, msh, mhu]
func apply_net(a: Array, ts: float) -> void:
	var q := Quaternion(float(a[6]), float(a[7]), float(a[8]), float(a[9])).normalized()
	track.push(Time.get_ticks_msec(), ts, Vector3(float(a[3]), float(a[4]), float(a[5])), q, Vector3(float(a[10]), float(a[11]), float(a[12])))
	_show_track()
	_age = 0.0
	shield = float(a[13])
	hull = float(a[14])
	max_shield = maxf(float(a[15]), 1.0)
	max_hull = maxf(float(a[16]), 1.0)


func _show_track() -> void:
	position = track.pos
	quaternion = track.rot
	velocity = track.vel


func expired() -> bool:
	return _age > 3.0


func _physics_process(dt: float) -> void:
	if dead:
		return
	_age += dt
	track.advance(Time.get_ticks_msec(), dt)
	_show_track()
	for d in track.due_shots():
		_show_shot(d)
	for e in engines:
		var pl: MeshInstance3D = e[1]
		pl.scale = Vector3(1.0, 1.0, 1.0)
		pl.position = Vector3(0, 0, float(e[2]) * 2.5)


func take_damage(amount: float, by: Node, at: Vector3, collision := false) -> void:
	if dead or World.inst == null:
		return
	if by is PlayerShip and amount > 0.0:
		Net.send_npc_hit(owner_id, net_n, amount)
		player_dmg += amount
		last_attacker = by
		last_attacked_ms = Time.get_ticks_msec()
		World.inst.mark_combat()
	if shield > 0.0:
		World.inst.fx.shield_flash(at, radius * 1.4)
	else:
		World.inst.fx.sparks(at, (at - global_position).normalized(), 10, 40.0)


func _show_shot(dir: Vector3) -> void:
	var from := lasers[0].global_position if not lasers.is_empty() else global_position
	World.inst.proj.bolt(from, dir * 1250.0 + velocity, self, 0.0, BOLT_COLORS["pirate"])
	Sfx.play_at("laser_enemy", from, -2.0)
