class_name RemoteShip
extends Ship
## Another pilot in the shared galaxy. Its owner simulates it; NetTrack plays the received states back
## smoothly whatever the ping; we show a name tag, and our hits are sent to the server (the owner applies the damage).

var net_id := -1
var pilot := ""
var track := NetTrack.new()
var tag: Label3D
var net_throttle := 0.5
var bubble: Label3D          # what the pilot said (0.2.62), above the name
var _bubble_t := 0.0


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
	bubble = tag.duplicate()
	bubble.font_size = 36
	bubble.outline_size = 12
	bubble.modulate = Color(1.0, 0.95, 0.75)
	bubble.offset = Vector2(0, 46)      # pixels: above the name at any distance
	bubble.visible = false
	add_child(bubble)
	_refresh_tag()


func show_phrase(words: String) -> void:
	bubble.text = "«%s»" % words if Game.lang() == "ru" else "“%s”" % words
	_bubble_t = 7.0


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
	track.push(Time.get_ticks_msec(), Net.ts_of(m), Vector3(p[0], p[1], p[2]), Quaternion(q[0], q[1], q[2], q[3]).normalized(),
		Vector3(v[0], v[1], v[2]))
	_show_track()
	shield = float(m.get("sh", shield))
	hull = float(m.get("hu", hull))
	net_throttle = float(m.get("th", 0.5))
	var pt := str(m.get("pt", "factory"))
	if pt != paint_id:
		apply_paint(pt)
	_refresh_tag()


func _show_track() -> void:
	position = track.pos
	quaternion = track.rot
	velocity = track.vel


func _physics_process(dt: float) -> void:
	track.advance(Time.get_ticks_msec(), dt)
	_show_track()
	for d in track.due_shots():
		_show_shot(d)
	for e in engines:
		var pl: MeshInstance3D = e[1]
		var k := clampf(net_throttle, 0.08, 1.6)
		pl.scale = Vector3(1.0, 0.25 + k, 1.0)
		pl.position = Vector3(0, 0, float(e[2]) * 5.0 * (0.25 + k) * 0.5)
	var cam := get_viewport().get_camera_3d()
	if cam and tag:
		tag.visible = cam.global_position.distance_to(global_position) < 8000.0
	_bubble_t = maxf(0.0, _bubble_t - dt)
	bubble.visible = _bubble_t > 0.0 and tag.visible
	bubble.modulate.a = minf(1.0, _bubble_t)
	bubble.outline_modulate.a = bubble.modulate.a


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


func _show_shot(dir: Vector3) -> void:
	var from := lasers[0].global_position if not lasers.is_empty() else global_position
	World.inst.proj.bolt(from, dir * 1700.0 + velocity, self, 0.0, Color(0.3, 1.0, 0.9))
	Sfx.play_at("laser_enemy", from, -4.0)


## Pirates within 3 km of this pilot: we are fighting them together.
func _pirates_close() -> bool:
	for sh in World.inst.ships:
		if is_instance_valid(sh) and (sh as AiShip).faction == "pirate" and not (sh as Ship).dead and (sh as Node3D).global_position.distance_to(global_position) < 3000.0:
			return true
	return false
