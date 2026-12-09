class_name PirateBase
extends Node3D
## A pirate fortress in a few wild systems (0.2.34): a hollowed asteroid (the citadel) with four gun turrets.
## The citadel's red shield holds while any turret stands; when the last turret falls the base's chief flies out.
## Destroying the citadel pays a big bounty and spills its stores. The base is rebuilt three hours later
## (Game.state["base_down"]). Every pilot has the same base at the same place; in co-op the damage each pilot does
## is sent to the others (Net "bhit"), so the parts fall together.

## 0.2.51: two more in the Wild Heart (95 Nara, 97 Yrcas Reach) and two on the Concord's wild rim (71, 81)
const SYSTEMS := [20, 33, 37, 42, 46, 95, 97, 71, 81]
const RESPAWN_S := 3 * 3600
const TURRET_BOUNTY := 1500
const CORE_BOUNTY := 25000
const GUARD_KM := 9.0
const LOOT := ["weapons", "rare_metals", "electronics", "medicine", "uranium"]

var sys_id := -1
var true_at := Vector3.ZERO
var parts: Array = []        # BaseGun, index = net id; 0 is the citadel
var bubble: MeshInstance3D
var _told := false
var _guards := 0
var _guard_t := 0.0
var _chief_out := false
var _shield_note := 0.0
var _down := false
var _pend: Dictionary = {}    # part -> our damage not sent yet
var _flush_t := 0.0


static func has_base(sid: int) -> bool:
	return sid in SYSTEMS


## Seconds until the base in `sid` is rebuilt (0 = it stands).
static func down_for(sid: int) -> int:
	var t := int(Game.state.get("base_down", {}).get(str(sid), 0))
	return maxi(t + RESPAWN_S - int(Time.get_unix_time_from_system()), 0)


static func alive_in(sid: int) -> bool:
	return has_base(sid) and down_for(sid) == 0


## Where the base sits: 30 km off the arrival point, to the side of the way in, away from stations and belts.
static func place(sys: Dictionary) -> Vector3:
	var jin := Vector3.ZERO
	var fwd := Vector3.FORWARD
	for m in sys.get("markers", []):
		if str(m["id"]) == "jump_in":
			jin = Vector3(m["position"][0], m["position"][1], m["position"][2])
			if m.has("forward"):
				fwd = Vector3(m["forward"][0], m["forward"][1], m["forward"][2]).normalized()
	var best := Vector3.ZERO
	var best_clear := -1.0
	for k in 8:
		var dir := fwd.rotated(Vector3.UP, deg_to_rad(70.0 + 45.0 * k))
		var p := jin + dir * 30000.0 + Vector3(0, 2500.0, 0)
		var clear := 1e12
		for st in sys.get("stations", []):
			clear = minf(clear, p.distance_to(Vector3(st["position"][0], st["position"][1], st["position"][2])))
		for f in sys.get("asteroid_fields", []):
			var c := Vector3(f["center"][0], f["center"][1], f["center"][2])
			clear = minf(clear, p.distance_to(c) - float(f.get("radius", 0)) * 1.2)
		if clear > 20000.0:
			return p
		if clear > best_clear:
			best_clear = clear
			best = p
	return best


func build(world: World, sid: int) -> void:
	sys_id = sid
	name = "PirateBase"
	true_at = place(world.sys)
	position = true_at
	var core := _part(world, "pirate_core", 0)
	core.position = true_at
	core.basis = Basis(Vector3.UP, 0.6)
	core.bounty = CORE_BOUNTY
	core.max_shield = 0.0
	core.shield = 0.0
	var mounts: Array = []
	for n in core.model.find_children("MOUNT_*", "", true, false):
		mounts.append(n)
	mounts.sort_custom(func(a, b): return String(a.name) < String(b.name))
	for i in mounts.size():
		var m := mounts[i] as Node3D
		var t := _part(world, "pirate_turret", i + 1)
		var at: Vector3 = core.basis * core.to_local(m.global_position)
		var up := at.normalized()
		var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		t.position = true_at + at
		t.basis = Basis(side, up, side.cross(up)).orthonormalized()
		t.bounty = TURRET_BOUNTY
	# the shield bubble around the citadel, while the turrets stand
	bubble = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 72.0 * BaseGun.CORE_SCALE
	sm.height = 144.0 * BaseGun.CORE_SCALE
	sm.radial_segments = 32
	sm.rings = 16
	bubble.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.3, 0.18, 0.09)
	bubble.material_override = mat
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.add_child(bubble)


func _part(world: World, id: String, i: int) -> BaseGun:
	var g := BaseGun.new()
	world.universe.add_child(g)
	g.setup_gun(id, self, i)
	g.died.connect(world._on_ai_died)
	g.hit.connect(world._on_ai_hit)
	world.ships.append(g)
	parts.append(g)
	return g


func core() -> BaseGun:
	return parts[0] if not parts.is_empty() and is_instance_valid(parts[0]) and not (parts[0] as Ship).dead else null


func turrets_alive() -> int:
	var n := 0
	for i in range(1, parts.size()):
		if is_instance_valid(parts[i]) and not (parts[i] as Ship).dead:
			n += 1
	return n


## True position of the citadel (for the HUD marker and the map).
func marker_pos() -> Vector3:
	return true_at


func label() -> String:
	var ru := Game.lang() == "ru"
	var n := turrets_alive()
	if n > 0:
		return ("Пиратская база · турелей: %d" if ru else "Pirate base · turrets: %d") % n
	return "Пиратская база · щит снят" if ru else "Pirate base · shield down"


func shield_hit() -> void:
	if Time.get_ticks_msec() / 1000.0 - _shield_note > 12.0:
		_shield_note = Time.get_ticks_msec() / 1000.0
		Game.notify(("Щит цитадели держится — сначала уничтожьте турели (%d)" if Game.lang() == "ru" else
			"The citadel's shield holds - destroy the turrets first (%d)") % turrets_alive(), "warn")


func tick(world: World, dt: float) -> void:
	_flush(dt)
	if _down or world.player == null or world.docked_at != null:
		return
	var d := world.to_global_from_true(true_at).distance_to(world.player.global_position)
	if not _told and d < 28000.0:
		_told = true
		Game.notify("Пиратская база прямо по курсу: 4 турели питают щит цитадели. Уничтожьте их, потом саму цитадель." if Game.lang() == "ru"
			else "A pirate base ahead: 4 turrets feed the citadel's shield. Destroy them, then the citadel itself.", "danger")
	_guard_t -= dt
	if d < GUARD_KM * 1000.0 and _guards < 2 and _guard_t <= 0.0 and world.shared_pirates_near(World.SHARE_NEAR) == 0:
		_guards += 1
		_guard_t = 70.0
		world.spawn_pirates(false, true_at + Vector3(0, 400, 0))
	if not _chief_out and turrets_alive() == 0 and core() != null:
		_chief_out = true
		_chief(world)
	if bubble:
		bubble.visible = turrets_alive() > 0
		if bubble.visible:
			var k := 0.07 + 0.03 * sin(Time.get_ticks_msec() * 0.004)
			(bubble.material_override as StandardMaterial3D).albedo_color.a = k


## The base's chief: an ace on the best interceptor, tougher than a hunted ace.
func _chief(world: World) -> void:
	var c := core()
	var at := true_at + (world.true_pos(world.player) - true_at).normalized() * 800.0
	var ai := world.spawn_ai_near("pirate_interceptor", "pirate", at)
	ai.basis = Basis.looking_at((world.true_pos(world.player) - ai.position).normalized(), Vector3.UP)
	ai.set_hunt(world.player)
	var idx := (sys_id * 7) % Contracts.ACE_NAMES.size()
	ai.set_meta("ace", world._ace_label(idx))
	ai.max_hull *= 2.6
	ai.hull = ai.max_hull
	ai.max_shield *= 2.0
	ai.shield = ai.max_shield
	ai.missiles = 6
	ai.bounty = int(Game.economy.get("bounty", {}).get("pirate_interceptor", 4500)) * 4
	Game.notify(("Щит цитадели пал! Главарь базы %s вылетел на перехват" if Game.lang() == "ru" else
		"The citadel's shield is down! The base chief %s is coming for you") % world._ace_label(idx), "danger")
	Sfx.play("alarm", -2.0)
	world.mark_combat()
	if c:
		world.fx.explosion(c.global_position + Vector3(0, 60, 0), 40.0)


## A part died: bounties (full to whoever did a fifth of its damage, or the kill), loot and the end of the base.
func part_died(world: World, g: BaseGun, killer: Node) -> void:
	var mine := killer == world.player or g.player_dmg >= 0.2 * (g.max_hull + g.max_shield)
	var mult := 1.5 if Game.pirate_outbreak(sys_id) else 1.0
	var pay := int(g.bounty * mult)
	if mine:
		Game.state["kills"] = int(Game.state["kills"]) + 1
		var kb: Dictionary = Game.state.get("kills_by", {})
		kb[g.ship_id] = int(kb.get(g.ship_id, 0)) + 1
		Game.state["kills_by"] = kb
		Game.state["pending_bounty"] = int(Game.state["pending_bounty"]) + pay
	if not g.is_core:
		var n := turrets_alive()
		if mine:
			Game.notify((("Турель уничтожена: %d кр. Осталось турелей: %d" if Game.lang() == "ru" else "Turret destroyed: %d cr. Turrets left: %d") % [pay, n]), "reward")
		return
	_down = true
	var bd: Dictionary = Game.state.get("base_down", {})
	bd[str(sys_id)] = int(Time.get_unix_time_from_system())
	Game.state["base_down"] = bd
	Game.state["bases"] = int(Game.state.get("bases", 0)) + (1 if mine else 0)
	if mine:
		world.pardon("base")
	Game.notify(("Пиратская база уничтожена! Награда %d кр — получите на станции. Соберите трофеи" if Game.lang() == "ru" else
		"The pirate base is destroyed! Bounty %d cr - collect at a station. Scoop the spoils") % pay if mine else
		("Пиратская база уничтожена" if Game.lang() == "ru" else "The pirate base is destroyed"), "reward")
	for k in 3:
		world.fx.explosion(g.global_position + Vector3(randf_range(-40, 40), randf_range(-30, 30), randf_range(-40, 40)), 120.0)
	for i in 10:
		var lt := Loot.new()
		world.universe.add_child(lt)
		lt.setup(LOOT[randi() % LOOT.size()], randi_range(3, 6))
		lt.global_position = g.global_position + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(70.0, 110.0)
		lt.vel = (lt.global_position - g.global_position).normalized() * randf_range(4.0, 10.0)
		world.loot.append(lt)
	if bubble:
		bubble.visible = false
	Game.save_game()


## Our hit on part `i`: the other pilots in the system apply it to their copy (summed, four times a second).
func send_hit(i: int, dmg: float) -> void:
	if Net.online:
		_pend[i] = float(_pend.get(i, 0.0)) + dmg


func _flush(dt: float) -> void:
	_flush_t -= dt
	if _flush_t > 0.0 or _pend.is_empty():
		return
	_flush_t = 0.25
	for i in _pend:
		var left := float(_pend[i])
		while left > 0.0:
			Net.send_base_hit(int(i), minf(left, 70.0))
			left -= 70.0
	_pend.clear()


## Another pilot's hit on part `i`.
func net_hit(i: int, dmg: float) -> void:
	if i < 0 or i >= parts.size() or not is_instance_valid(parts[i]):
		return
	var g := parts[i] as BaseGun
	if g.dead or (g.is_core and turrets_alive() > 0):
		return
	g.take_damage(dmg, null, g.global_position + Vector3(0, g.radius * 0.5, 0))
