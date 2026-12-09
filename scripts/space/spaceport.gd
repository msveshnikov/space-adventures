class_name Spaceport
extends Station
## 0.2.36: a spaceport on a planet, one of the system's "stations" (Game.system_data appends them after the space
## stations, kind "spaceport"). In space it is only a point on the planet's surface (a nav target and the beacon
## the planet draws); the runway, the hangar and the land around them live in PlanetSurface, built when the ship
## enters the atmosphere. Planets with a spaceport do not turn (the far planet keeps `frozen_spin`), so the point stays put.

var planet: Planet
var pdata: Dictionary
var up := Vector3.UP


## Direction of the spaceport in the planet's own frame, from spaceport_latlon (the SphereMesh UV layout).
static func local_dir(p: Dictionary) -> Vector3:
	var ll: Array = p.get("spaceport_latlon", [0.0, 0.0])
	var lat := deg_to_rad(float(ll[0]))
	var u := (float(ll[1]) + 180.0) / 360.0
	return Vector3(sin(u * TAU) * cos(lat), sin(lat), cos(u * TAU) * cos(lat))


static func tilt_of(p: Dictionary) -> Basis:
	return Basis(Vector3.FORWARD, deg_to_rad(float(p.get("axial_tilt", 0.0))))


## The fixed turn of a spaceport planet: the spaceport faces its star, a little toward the morning side.
static func frozen_spin(p: Dictionary) -> float:
	var pp: Array = p["position"]
	var s := tilt_of(p).inverse() * (-Vector3(pp[0], pp[1], pp[2])).normalized()
	var d := local_dir(p)
	return atan2(s.x, s.z) - atan2(d.x, d.z) - deg_to_rad(32.0)


## Outward surface normal at the spaceport (system frame).
static func world_up(p: Dictionary) -> Vector3:
	return (tilt_of(p) * Basis(Vector3.UP, frozen_spin(p)) * local_dir(p)).normalized()


## The station entry Game.system_data adds for a planet with a spaceport.
static func station_entry(p: Dictionary, idx: int) -> Dictionary:
	var pp: Array = p["position"]
	var n := world_up(p)
	var pos := Vector3(pp[0], pp[1], pp[2]) + n * float(p["radius"])
	return {"id": idx, "kind": "spaceport", "planet": int(p["id"]), "biome": str(p["type"]),
		"style": str(p.get("port_style", "standard")),
		"atmosphere": bool(p.get("atmosphere", true)),
		"name_en": "%s Spaceport" % str(p["name_en"]), "name_ru": "Космопорт %s" % str(p["name_ru"]),
		"position": [pos.x, pos.y, pos.z], "forward": [n.x, n.y, n.z], "up": [0, 1, 0],
		"services": ["market", "shipyard", "repair", "bank", "bounty", "price_digest"]}


func setup(d: Dictionary) -> void:
	data = d
	id = int(d["id"])
	name = "Spaceport_%d" % id
	var p: Array = d["position"]
	position = Vector3(p[0], p[1], p[2])
	var f: Array = d["forward"]
	up = Vector3(f[0], f[1], f[2]).normalized()
	var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	basis = Basis(side, up, side.cross(up)).orthonormalized()
	spin_rad_s = 0.0
	spinner = Node3D.new()
	add_child(spinner)
	radius = 60.0
	for pl in World.inst.planets:
		if int(pl.data["id"]) == int(d["planet"]):
			planet = pl
			pdata = pl.data


func _process(_dt: float) -> void:
	pass


func surface() -> PlanetSurface:
	var s: PlanetSurface = World.inst.surface if World.inst else null
	return s if s and s.port == self else null


func pad_transform() -> Transform3D:
	var s := surface()
	if s:
		return s.pad_transform()
	return Transform3D(basis, global_position)


func slot_transform() -> Transform3D:
	return Transform3D(basis, global_position)


func axis_out() -> Vector3:
	return up


func approach_point(dist: float = 2000.0) -> Vector3:
	return global_position + up * (dist + planet_radius() * 0.25)


func planet_radius() -> float:
	return float(pdata.get("radius", 9000.0))


func planet_center() -> Vector3:
	return World.inst.to_global_from_true(planet.true_pos) if planet else global_position - up * planet_radius()


func in_dock_zone(_p: Vector3) -> bool:
	return false


func is_mining() -> bool:
	return false


func atmosphere_on() -> bool:
	return bool(data.get("atmosphere", true))


func biome() -> String:
	return str(data.get("biome", "terran"))
