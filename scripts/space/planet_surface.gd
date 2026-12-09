class_name PlanetSurface
extends Node3D
## 0.2.36: the land round a spaceport, built when the ship enters the atmosphere of a planet with a spaceport (or
## when a game loads docked there). It sits at the world origin; the space part of the system is put aside meanwhile
## (World.enter_surface). Frame: +Y up, the runway runs along -Z from its threshold at the origin to the hangar door
## at z = -1240; the approach comes in from +Z down a 6 degree glide path marked by holographic gates.
## Terrain: a warped grid (about 10 m apart at the runway, 400 m at the edge) of procedural heights flattened round
## the spaceport and kept under the glide path; biome textures, a forest mask, water / lava / ice in the hollows;
## trees and rocks from planet_props.gltf scattered by MultiMesh in chunks that appear as you come down.

const L := 14000.0             # half size of the terrain square
const N := 192                 # grid cells per side
const WARP := 0.07             # share of the linear part of the grid warp (the rest is cubic)
const TG := 0.1051             # tan(6 deg): the glide path
const CENTER := Vector3(0, 0, -600)
const RUNWAY_HW := 35.0
const RUNWAY_END := -1200.0
const DOOR_Z := -1240.0
const PAD_Z := -1300.0
const SPAWN_S := 9000.0
const EXIT_ALT := 2600.0
const EXIT_R := 11000.0
const GATE_FIRST := 6000.0
const GATE_STEP := 400.0
const GATE_W := 76.0
const GATE_H := 46.0

const BIOMES := {
	"terran": {"low": "grass", "mid": "dirt", "rock": "rock", "top": "snow", "beach": "sand",
		"c_low": Color(1, 1, 1), "c_mid": Color(0.95, 0.9, 0.85), "c_rock": Color(0.95, 0.95, 0.97), "c_top": Color(1, 1, 1),
		"c_beach": Color(1.0, 0.96, 0.88), "c_forest": Color(0.26, 0.36, 0.17), "c_dry": Color(1.18, 1.06, 0.72), "canopy": Color(0.9, 1.0, 0.9), "hills": 230.0, "mountains": 1350.0, "top_h": 950.0,
		"water": -55.0, "water_kind": 0, "deep": Color(0.03, 0.16, 0.3), "shallow": Color(0.12, 0.5, 0.55),
		"sky_top": Color(0.2, 0.42, 0.82), "sky_hor": Color(0.66, 0.79, 0.95), "fog": Color(0.67, 0.78, 0.9),
		"sun": Color(1.0, 0.95, 0.86), "clouds": Color(1, 1, 1), "forest": 0.6,
		"props": [["pine", 7500, 1.0, 2.0, Color(1, 1, 1), "tree", 5200.0], ["broadleaf", 2600, 1.1, 1.9, Color(1, 1, 1), "tree", 4500.0],
			["boulder_a", 420, 0.6, 2.2, Color(0.85, 0.85, 0.86), "rock", 3000.0], ["boulder_c", 160, 0.8, 2.6, Color(0.8, 0.8, 0.8), "rock", 3500.0],
			["bush", 1600, 0.8, 1.8, Color(1, 1, 1), "small", 1800.0]]},
	"ocean": {"low": "grass", "mid": "grass", "rock": "rock", "top": "grass", "beach": "sand",
		"c_low": Color(0.85, 1.05, 0.75), "c_mid": Color(0.72, 0.95, 0.66), "c_rock": Color(0.85, 0.8, 0.72), "c_top": Color(0.7, 0.95, 0.6),
		"c_beach": Color(1.1, 1.22, 1.5), "c_forest": Color(0.18, 0.4, 0.15), "c_dry": Color(1.12, 1.08, 0.8), "canopy": Color(0.85, 1.1, 0.8), "hills": 160.0, "mountains": 700.0, "top_h": 5000.0,
		"water": -12.0, "water_kind": 0, "deep": Color(0.02, 0.17, 0.38), "shallow": Color(0.08, 0.62, 0.66),
		"sky_top": Color(0.16, 0.44, 0.9), "sky_hor": Color(0.62, 0.82, 0.98), "fog": Color(0.64, 0.8, 0.95),
		"sun": Color(1.0, 0.97, 0.9), "clouds": Color(1, 1, 1), "forest": 0.7,
		"props": [["palm", 4500, 1.0, 1.8, Color(1, 1, 1), "tree", 4500.0], ["broadleaf", 1400, 1.0, 1.7, Color(0.9, 1.1, 0.85), "tree", 4500.0],
			["bush", 1600, 0.8, 1.9, Color(0.9, 1.1, 0.8), "small", 1800.0], ["boulder_b", 300, 0.8, 2.0, Color(0.85, 0.8, 0.72), "rock", 2500.0]]},
	"desert": {"low": "sand", "mid": "dirt", "rock": "rock", "top": "rock", "beach": "sand",
		"c_low": Color(1.0, 0.93, 0.86), "c_mid": Color(1.08, 0.9, 0.78), "c_rock": Color(1.12, 0.85, 0.7), "c_top": Color(1.12, 0.88, 0.74),
		"c_beach": Color(1, 0.92, 0.84), "c_forest": Color(0.5, 0.42, 0.32), "c_dry": Color(1.06, 1.0, 0.95), "hills": 120.0, "mountains": 900.0, "top_h": 99999.0,
		"water": -9999.0, "water_kind": -1, "deep": Color(0, 0, 0), "shallow": Color(0, 0, 0),
		"sky_top": Color(0.42, 0.52, 0.72), "sky_hor": Color(0.95, 0.75, 0.55), "fog": Color(0.92, 0.74, 0.56),
		"sun": Color(1.0, 0.88, 0.72), "clouds": Color(1.0, 0.92, 0.82), "forest": 0.25, "terraces": 110.0,
		"props": [["cactus", 1300, 0.9, 1.7, Color(1, 1, 1), "tree", 3500.0], ["shrub", 2200, 0.9, 2.0, Color(1, 1, 1), "small", 1800.0],
			["pillar", 160, 1.0, 3.2, Color(1.25, 0.62, 0.42), "rock", 9000.0], ["boulder_a", 500, 0.6, 2.2, Color(1.2, 0.68, 0.48), "rock", 3000.0],
			["deadtree", 220, 0.9, 1.5, Color(0.9, 0.8, 0.7), "tree", 3000.0]]},
	"ice": {"low": "snow", "mid": "snow", "rock": "rock", "top": "snow", "beach": "snow",
		"c_low": Color(1, 1, 1), "c_mid": Color(0.82, 0.9, 1.0), "c_rock": Color(0.62, 0.7, 0.82), "c_top": Color(1, 1, 1),
		"c_beach": Color(0.9, 0.95, 1.0), "c_forest": Color(0.75, 0.85, 1.0), "c_dry": Color(0.9, 0.95, 1.05), "hills": 200.0, "mountains": 1500.0, "top_h": 99999.0,
		"water": -30.0, "water_kind": 2, "deep": Color(0, 0, 0), "shallow": Color(0, 0, 0),
		"sky_top": Color(0.32, 0.55, 0.85), "sky_hor": Color(0.78, 0.88, 0.97), "fog": Color(0.8, 0.88, 0.96),
		"sun": Color(0.95, 0.97, 1.0), "clouds": Color(1, 1, 1), "forest": 0.0,
		"props": [["ice_shards", 600, 0.8, 3.0, Color(1, 1, 1), "rock", 4000.0], ["boulder_c", 350, 0.7, 2.4, Color(0.62, 0.7, 0.82), "rock", 3000.0],
			["boulder_a", 300, 0.6, 2.0, Color(0.7, 0.76, 0.86), "rock", 2500.0]]},
	"volcanic": {"low": "basalt", "mid": "rock", "rock": "basalt", "top": "rock", "beach": "basalt",
		"c_low": Color(1.35, 1.3, 1.3), "c_mid": Color(0.62, 0.5, 0.45), "c_rock": Color(1.2, 1.1, 1.1), "c_top": Color(0.5, 0.42, 0.4),
		"c_beach": Color(0.8, 0.6, 0.5), "c_forest": Color(0.5, 0.45, 0.42), "c_dry": Color(1.15, 0.95, 0.85), "hills": 200.0, "mountains": 1200.0, "top_h": 99999.0,
		"water": -35.0, "water_kind": 1, "deep": Color(0, 0, 0), "shallow": Color(0, 0, 0),
		"sky_top": Color(0.22, 0.13, 0.12), "sky_hor": Color(0.62, 0.36, 0.26), "fog": Color(0.45, 0.3, 0.26),
		"sun": Color(1.0, 0.78, 0.6), "clouds": Color(0.35, 0.32, 0.32), "forest": 0.2, "lava": Color(2.2, 0.6, 0.1),
		"props": [["basalt_cols", 600, 0.8, 2.4, Color(1, 1, 1), "rock", 4000.0], ["deadtree", 900, 0.9, 1.6, Color(1, 1, 1), "tree", 3500.0],
			["boulder_b", 450, 0.6, 2.2, Color(0.35, 0.32, 0.32), "rock", 2500.0]]},
	# 0.2.51: the Azure Concord's worlds (concept/concord/concord_landscapes.png)
	"crystal": {"low": "snow", "mid": "rock", "rock": "rock", "top": "snow", "beach": "sand",
		"c_low": Color(0.66, 0.54, 0.86), "c_mid": Color(0.74, 0.66, 0.92), "c_rock": Color(0.72, 0.66, 0.88), "c_top": Color(0.92, 0.88, 1.0),
		"c_beach": Color(0.82, 0.78, 1.0), "c_forest": Color(0.42, 0.3, 0.6), "c_dry": Color(0.92, 0.86, 1.12), "hills": 180.0, "mountains": 1300.0, "top_h": 1100.0,
		"water": -40.0, "water_kind": 0, "deep": Color(0.08, 0.04, 0.25), "shallow": Color(0.3, 0.2, 0.7),
		"sky_top": Color(0.45, 0.35, 0.78), "sky_hor": Color(0.9, 0.75, 0.95), "fog": Color(0.82, 0.7, 0.92),
		"sun": Color(1.0, 0.92, 0.95), "clouds": Color(1.0, 0.92, 1.0), "forest": 0.45,
		"props": [["crystal_spires", 1400, 1.0, 3.2, Color(1, 1, 1), "tree", 6000.0], ["crystal_small", 2200, 0.8, 2.2, Color(1, 1, 1), "small", 2000.0],
			["boulder_a", 500, 0.6, 2.2, Color(0.62, 0.56, 0.78), "rock", 3000.0], ["boulder_c", 200, 0.8, 2.4, Color(0.58, 0.52, 0.74), "rock", 3500.0]]},
	"jungle": {"low": "dirt", "mid": "dirt", "rock": "rock", "top": "rock", "beach": "sand",
		"c_low": Color(1.0, 0.62, 0.62), "c_mid": Color(0.95, 0.7, 0.65), "c_rock": Color(1.25, 1.2, 1.15), "c_top": Color(1.2, 1.15, 1.1),
		"c_beach": Color(1.15, 1.1, 1.0), "c_forest": Color(0.42, 0.1, 0.22), "c_dry": Color(1.35, 0.85, 0.45), "canopy": Color(1.25, 0.22, 0.6),
		"canopy_mono": true, "hills": 260.0, "mountains": 1100.0, "top_h": 99999.0,
		"water": -30.0, "water_kind": 0, "deep": Color(0.02, 0.25, 0.35), "shallow": Color(0.15, 0.78, 0.72),
		"sky_top": Color(0.25, 0.6, 0.7), "sky_hor": Color(0.7, 0.92, 0.88), "fog": Color(0.72, 0.9, 0.86),
		"sun": Color(1.0, 0.97, 0.9), "clouds": Color(1, 1, 1), "forest": 0.7,
		"props": [["alien_tree", 6000, 1.0, 1.9, Color(1, 1, 1), "tree", 5200.0], ["fern", 3000, 0.9, 2.2, Color(1, 1, 1), "small", 1800.0],
			["boulder_b", 300, 0.8, 2.2, Color(1.1, 1.05, 1.0), "rock", 2500.0], ["pillar", 120, 1.0, 2.8, Color(1.15, 1.1, 1.05), "rock", 9000.0]]},
	"toxic": {"low": "dirt", "mid": "sand", "rock": "rock", "top": "rock", "beach": "dirt",
		"c_low": Color(0.78, 0.85, 0.4), "c_mid": Color(0.95, 0.9, 0.5), "c_rock": Color(1.1, 0.82, 0.5), "c_top": Color(0.9, 0.75, 0.5),
		"c_beach": Color(0.55, 0.6, 0.25), "c_forest": Color(0.35, 0.38, 0.14), "c_dry": Color(1.15, 1.05, 0.6), "hills": 140.0, "mountains": 800.0, "top_h": 99999.0,
		"water": -20.0, "water_kind": 3, "deep": Color(0.05, 0.12, 0.02), "shallow": Color(0.32, 0.62, 0.08), "lava": Color(0.25, 0.6, 0.05),
		"sky_top": Color(0.42, 0.44, 0.22), "sky_hor": Color(0.82, 0.8, 0.52), "fog": Color(0.76, 0.74, 0.5),
		"sun": Color(1.0, 0.94, 0.68), "clouds": Color(0.9, 0.88, 0.55), "forest": 0.35,
		"props": [["fungus_tower", 900, 0.8, 2.2, Color(1, 1, 1), "tree", 5000.0], ["deadtree", 700, 0.9, 1.6, Color(0.6, 0.6, 0.55), "tree", 3500.0],
			["shrub", 1800, 0.9, 2.0, Color(0.8, 0.85, 0.5), "small", 1800.0], ["boulder_a", 400, 0.6, 2.2, Color(1.05, 0.78, 0.48), "rock", 3000.0]]},
}

var port: Spaceport
var port_style := "standard"   # 0.2.51: "concord" = the Azure Concord's buildings (read in build(): the port may go before the land is done)
var biome := "terran"
var B: Dictionary
var atmosphere := true
var hover := 3.0              # height of the ship's belly under its origin, set by World from the ship model
var model: Node3D
var turntable: Node3D
var radar: Node3D
var tt_angle := 0.0
var tt_target := 0.0
var water_h := -1000.0
var mask_img: Image
var gates: Array = []          # [MeshInstance3D, s, material]
var _gate_mat: StandardMaterial3D
var _anim: Array = []          # [material, kind, phase]
var _t := 0.0
var _n_base: FastNoiseLite
var _n_ridge: FastNoiseLite
var _n_forest: FastNoiseLite
var _n_mid: FastNoiseLite
var _n_dry: FastNoiseLite
var _wind: AudioStreamPlayer
var _ground_warn := 0.0
var takeoff_phase := 0
var _exit_roar := false   # the rush of the thin air on the climb out has played (0.2.50)
var _saved_env: Dictionary = {}
var lite := false              # phones and Graphics = Low: cheaper terrain shading, no light passes on the land
const LAND_LAYER := 8          # render layer of the land, water, plants and clouds: the spaceport's lamps skip it
## 0.2.41: the autoland is fast-forwarded (time scale) far out and on the taxiway, real time round the touchdown, so
## the whole landing from the surface spawn to the hangar takes about 20 s instead of 2 minutes.
const WARP_FAR := 6.0
const WARP_TAXI := 4.0
var _warp_on := false
var _sky: ProceduralSkyMaterial   # 0.2.41: darkens to space with height (and lightens on the way down)
var _sky_base := {}
var _env: Environment
var _td_t := 99.0              # seconds (game time) since the touchdown
## 0.2.47: built a slice per frame on the way in (budget_us of work per frame, 0 = all at once), so the approach to a
## planet does not stop for the second and a half the land takes to make.
var budget_us := 0
var _slice_t := 0
## 0.2.47: the web build lights the land, trees and rocks per vertex: in Chrome on Windows (WebGL on Direct3D) a
## per-pixel lit shader takes 4-7 s to compile, per-vertex about a quarter of that.
var vertex_lit := OS.has_feature("web") or Game.has_arg("--vertexlit")
## 0.2.47: shaders, scenes, textures and prop meshes kept for the whole session: freeing them with the land meant
## every landing compiled the same shaders again (seconds each in a browser) and reloaded the same files.
static var _res := {}


static func _keep(path: String) -> Resource:
	if not _res.has(path):
		_res[path] = load(path)
	return _res[path]


## Let the frame go if this slice of the build has used its budget.
func _slice() -> void:
	if budget_us > 0 and Time.get_ticks_usec() - _slice_t > budget_us:
		await (Engine.get_main_loop() as SceneTree).process_frame
		_slice_t = Time.get_ticks_usec()


# ------------------------------------------------------------------ build
func build(sp: Spaceport) -> void:
	port = sp
	port_style = str(sp.data.get("style", "standard"))
	name = "Surface"
	biome = sp.biome() if BIOMES.has(sp.biome()) else "terran"
	B = BIOMES[biome]
	lite = Game.low_quality() or OS.get_name() == "Android"
	atmosphere = bool(sp.data.get("atmosphere", true))
	water_h = float(B["water"])
	var seed := hash(str(sp.data.get("name_en", "")))
	_n_base = _noise(seed, 1.0 / 2600.0, 5, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_n_ridge = _noise(seed + 1, 1.0 / 5200.0, 4, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_n_forest = _noise(seed + 2, 1.0 / 1500.0, 3, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_n_mid = _noise(seed + 3, 1.0 / 700.0, 3, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_n_dry = _noise(seed + 4, 1.0 / 3800.0, 3, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_slice_t = Time.get_ticks_usec()
	await _build_mask()
	await _build_terrain()
	await _slice()
	if int(B["water_kind"]) >= 0:
		_build_water()
	_build_port()
	await _slice()
	await _build_props(seed)
	_build_gates()
	if atmosphere:
		_build_clouds(seed)
	_wind = AudioStreamPlayer.new()
	_wind.stream = Sfx.stream("wind_loop")
	_wind.volume_db = -80.0
	_wind.autoplay = atmosphere   # starts when the land joins the scene (it may be built away from it)
	add_child(_wind)


func _noise(seed: int, freq: float, oct: int, kind: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = kind
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = oct
	return n


static func _ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Distance outside the flattened spaceport ground (runway, apron, buildings) and the approach-light strip.
func _flat_dist(x: float, z: float) -> Vector2:
	var dx := maxf(absf(x) - 290.0, 0.0)
	var dz := maxf(maxf(z - 90.0, -1560.0 - z), 0.0)
	var mx := maxf(absf(x) - 45.0, 0.0)
	var mz := maxf(maxf(z - 1000.0, -z), 0.0)
	return Vector2(sqrt(dx * dx + dz * dz), sqrt(mx * mx + mz * mz))


## Terrain height (m) at (x, z), before water.
func height(x: float, z: float) -> float:
	var rd := Vector2(x - CENTER.x, z - CENTER.z).length()
	var h := _n_base.get_noise_2d(x, z) * float(B["hills"])
	var r := 1.0 - absf(_n_ridge.get_noise_2d(x, z))
	var mtn := r * r * float(B["mountains"]) * _ss(2500.0, 8500.0, rd)
	if B.has("terraces"):
		var step := float(B["terraces"])
		var k := mtn / step
		mtn = (floorf(k) + _ss(0.7, 1.0, k - floorf(k))) * step
	h += mtn
	match biome:
		"ocean":
			h = h * 0.6 + 110.0 - pow(rd / 5200.0, 2.0) * 260.0
		"terran":
			h -= _ss(2500.0, 8000.0, x) * 520.0
		"jungle":   # 0.2.51: a turquoise sea off the other side
			h -= _ss(2500.0, 8000.0, -x) * 480.0
		"toxic":    # 0.2.51: a low marsh, acid in every hollow
			h = h * 0.8 - 6.0
		"volcanic":
			var vd := Vector2(x - 5200.0, z + 6800.0).length()
			h += maxf(0.0, 1.0 - vd / 3200.0) * 1500.0 - maxf(0.0, 1.0 - vd / 420.0) * 260.0
	# keep the approach clear: under the glide path with 90 m to spare
	if z > 90.0:
		var w := 1.0 - _ss(260.0, 800.0, absf(x) - z * 0.05)
		h = lerpf(h, minf(h, maxf(z * TG - 90.0, -20.0)), w)
	var fd := _flat_dist(x, z)
	var flat := minf(_ss(0.0, 900.0, fd.x), _ss(0.0, 220.0, fd.y))
	return h * flat - 0.05 * (1.0 - flat)


## Ground under (x, z): concrete on the runway / apron / hangar floor, water or lava in the hollows.
func ground_at(x: float, z: float) -> float:
	if absf(x) < RUNWAY_HW + 12.0 and z < 20.0 and z > -1520.0 or absf(x) < 190.0 and z < -1190.0 and z > -1500.0:
		return 0.25
	return maxf(height(x, z), water_h)


func on_runway(p: Vector3) -> bool:
	return absf(p.x) < RUNWAY_HW + 4.0 and p.z < 60.0 and p.z > RUNWAY_END + 20.0


func _warp(u: float) -> float:
	return L * (WARP * u + (1.0 - WARP) * u * u * u)


func _build_mask() -> void:
	var S := 256
	mask_img = Image.create(S, S, false, Image.FORMAT_RGBA8)
	var fz := float(B["forest"])
	for j in S:
		await _slice()
		for i in S:
			var x := CENTER.x - L + (i + 0.5) / S * 2.0 * L
			var z := CENTER.z - L + (j + 0.5) / S * 2.0 * L
			var h := height(x, z)
			# 0.2.38: woods with clear edges at full density; the biome's "forest" sets how much land they cover
			var f := _ss(0.0, 0.12, _n_forest.get_noise_2d(x, z) + fz * 0.35 - 0.2) if fz > 0.0 else 0.0
			f *= 1.0 - _ss(float(B["top_h"]) - 250.0, float(B["top_h"]) - 60.0, h)
			f *= _ss(water_h + 4.0, water_h + 20.0, h)
			f *= _ss(150.0, 400.0, _flat_dist(x, z).x)
			var m := _n_mid.get_noise_2d(x, z) * 0.5 + 0.5
			# b: wide lush / dry swing of the ground colour; a: brightness patches (both against a uniform carpet)
			var dry := clampf(_n_dry.get_noise_2d(x, z) * 0.9 + 0.5, 0.0, 1.0)
			var br := clampf(_n_mid.get_noise_2d(x * 2.7 + 913.0, z * 2.7 - 377.0) * 0.8 + 0.5, 0.0, 1.0)
			mask_img.set_pixel(i, j, Color(f, m, dry, br))


func forest_at(x: float, z: float) -> float:
	var S := mask_img.get_width()
	var i := clampi(int((x - CENTER.x + L) / (2.0 * L) * S), 0, S - 1)
	var j := clampi(int((z - CENTER.z + L) / (2.0 * L) * S), 0, S - 1)
	return mask_img.get_pixel(i, j).r


func _build_terrain() -> void:
	var n1 := N + 1
	var verts := PackedVector3Array()
	verts.resize(n1 * n1)
	var uvs := PackedVector2Array()
	uvs.resize(n1 * n1)
	for j in n1:
		await _slice()
		var z := CENTER.z + _warp(-1.0 + 2.0 * j / N)
		for i in n1:
			var x := CENTER.x + _warp(-1.0 + 2.0 * i / N)
			verts[j * n1 + i] = Vector3(x, height(x, z), z)
	var norms := PackedVector3Array()
	norms.resize(n1 * n1)
	for j in n1:
		for i in n1:
			var a := verts[j * n1 + mini(i + 1, N)] - verts[j * n1 + maxi(i - 1, 0)]
			var b := verts[mini(j + 1, N) * n1 + i] - verts[maxi(j - 1, 0) * n1 + i]
			norms[j * n1 + i] = b.cross(a).normalized()
	var idx := PackedInt32Array()
	idx.resize(N * N * 6)
	var k := 0
	for j in N:
		for i in N:
			var a := j * n1 + i
			idx[k] = a
			idx[k + 1] = a + 1
			idx[k + 2] = a + n1
			idx[k + 3] = a + 1
			idx[k + 4] = a + n1 + 1
			idx[k + 5] = a + n1
			k += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = LAND_LAYER
	var m := ShaderMaterial.new()
	m.shader = _terrain_shader()
	m.set_shader_parameter("one_scale", lite)
	var G := "res://assets/textures/ground/%s_%s.png"
	m.set_shader_parameter("t_low", _keep(G % [B["low"], "albedo"]))
	m.set_shader_parameter("t_mid", _keep(G % [B["mid"], "albedo"]))
	m.set_shader_parameter("t_rock", _keep(G % [B["rock"], "albedo"]))
	m.set_shader_parameter("t_top", _keep(G % [B["top"], "albedo"]))
	m.set_shader_parameter("t_beach", _keep(G % [B["beach"], "albedo"]))
	m.set_shader_parameter("n_low", _keep(G % [B["low"], "normal"]))
	m.set_shader_parameter("n_rock", _keep(G % [B["rock"], "normal"]))
	m.set_shader_parameter("mask", ImageTexture.create_from_image(mask_img))
	m.set_shader_parameter("mask_rect", Vector4(CENTER.x - L, CENTER.z - L, 2.0 * L, 2.0 * L))
	for c in ["c_low", "c_mid", "c_rock", "c_top", "c_beach", "c_forest"]:
		m.set_shader_parameter(c, B[c])
	m.set_shader_parameter("c_dry", B.get("c_dry", Color(1, 1, 1)))
	if B.has("canopy"):
		m.set_shader_parameter("t_canopy", _keep(G % ["canopy", "albedo"]))
		m.set_shader_parameter("c_canopy", B["canopy"])
		m.set_shader_parameter("canopy_on", true)
		m.set_shader_parameter("canopy_mono", bool(B.get("canopy_mono", false)))
	m.set_shader_parameter("tile", float(B.get("tile", 9.0)))
	m.set_shader_parameter("top_h", float(B["top_h"]))
	m.set_shader_parameter("water_h", water_h)
	m.set_shader_parameter("detail_normals", not lite)
	m.set_shader_parameter("lava_glow", B.get("lava", Color(0, 0, 0)))
	_cheap_light(m)
	mi.material_override = m
	add_child(mi)


## The shader at `path`, on the web with CHEAP_LIGHT defined (kept for the session like the rest).
func _cheap(path: String) -> Shader:
	if not vertex_lit:
		return _keep(path)
	var key := path + "#cheap"
	if not _res.has(key):
		var sh := Shader.new()
		sh.code = (load(path) as Shader).code.replace("shader_type spatial;", "shader_type spatial;\n#define CHEAP_LIGHT")
		_res[key] = sh
	return _res[key]


## The light a CHEAP_LIGHT shader works out itself: the same sun and sky light apply_env() sets up.
func _cheap_light(m: ShaderMaterial) -> void:
	if not vertex_lit:
		return
	m.set_shader_parameter("cheap_sun_dir", SUN_DIR)
	# matched by eye and by the mean colour of the ground in the same views lit both ways (the --vertexlit shots)
	m.set_shader_parameter("cheap_sun", (B["sun"] as Color) * SUN_ENERGY * 1.05)
	var amb: Color = (B["sky_hor"] as Color).lerp(Color.WHITE, 0.2) * AMB_ENERGY if atmosphere else AIRLESS_AMB * AIRLESS_AMB_E
	m.set_shader_parameter("cheap_amb", amb * 1.75)
	m.set_shader_parameter("cheap_sky", (B["sky_hor"] as Color) * 0.22 if atmosphere else Color(0, 0, 0))


func _build_water() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0 * L, 2.0 * L)
	mi.mesh = pm
	mi.position = Vector3(CENTER.x, water_h, CENTER.z)
	mi.layers = LAND_LAYER
	var m := ShaderMaterial.new()
	m.shader = _cheap("res://shaders/surface_water.gdshader")
	_cheap_light(m)
	m.set_shader_parameter("kind", int(B["water_kind"]))
	m.set_shader_parameter("deep", B["deep"])
	m.set_shader_parameter("shallow", B["shallow"])
	if not _res.has("water_noise"):
		var nt := NoiseTexture2D.new()
		nt.width = 256
		nt.height = 256
		nt.seamless = true
		nt.noise = _noise(7, 1.0 / 24.0, 3, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
		_res["water_noise"] = nt
	m.set_shader_parameter("noise_tex", _res["water_noise"])
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = LAND_LAYER
	add_child(mi)


func _build_port() -> void:
	# 0.2.51: the Azure Concord's ports have their own buildings on the same layout
	model = (_keep("res://assets/architecture/spaceport_concord.gltf" if port_style == "concord" else "res://assets/architecture/spaceport.gltf") as PackedScene).instantiate()
	add_child(model)
	_prepare(model)
	turntable = _find(model, "TURNTABLE")
	radar = _find(model, "ANIM_radar")
	for i in 15:
		var a := _find(model, "APPR_%02d" % i)
		if a and a is MeshInstance3D:
			var mi := a as MeshInstance3D
			var mt := mi.get_active_material(0)
			if mt is BaseMaterial3D:
				var d := (mt as BaseMaterial3D).duplicate() as BaseMaterial3D
				mi.set_surface_override_material(0, d)
				_anim.append([d, "appr", i])


func _find(n: Node, nm: String) -> Node3D:
	if String(n.name).begins_with(nm):
		return n as Node3D
	for c in n.get_children():
		var r := _find(c, nm)
		if r:
			return r
	return null


func _prepare(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if m == null or not m is BaseMaterial3D:
				continue
			var mn := m.resource_name
			if vertex_lit:
				(m as BaseMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			if mn.begins_with("EMITANIM_"):
				var c := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				mi.set_surface_override_material(s, c)
				_anim.append([c, mn, 0])
			elif mn.begins_with("EMIT"):
				(m as BaseMaterial3D).emission_energy_multiplier = maxf((m as BaseMaterial3D).emission_energy_multiplier, 2.0)
	if n is StaticBody3D:
		(n as StaticBody3D).collision_layer = 1
		(n as StaticBody3D).collision_mask = 0
	if n is OmniLight3D:
		var l := n as OmniLight3D
		l.omni_range = 80.0
		l.light_energy = 2.5
		l.shadow_enabled = false
		# the hangar lamps light the hangar and the ship, never the land: on the Compatibility renderer every lamp
		# touching the 28 km terrain would draw it once more
		l.light_cull_mask = 0xFFFFF & ~LAND_LAYER
	for c in n.get_children():
		_prepare(c)


# ------------------------------------------------------------------ nature
## 0.2.38: crowns get leaves: the canopy photo mapped triplanar over them, tinted per kind (the flat colours of the
## models looked like toys).
const LEAF_TINT := {"leaf_round": Color(0.95, 1.0, 0.8), "leaf_pine": Color(0.68, 0.82, 0.62), "leaf_palm": Color(1.2, 1.25, 0.7),
	"leaf_bush": Color(0.95, 1.05, 0.75)}


func _prop_meshes() -> Dictionary:
	if _res.has("props"):
		return _res["props"]
	var out := {}
	var leaves: Texture2D = _keep("res://assets/textures/ground/canopy_albedo.png")
	var sc: Node = (load("res://assets/props/planet_props.gltf") as PackedScene).instantiate()
	for mi in sc.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (mi as MeshInstance3D).mesh.duplicate()
		for s in m.get_surface_count():
			var mt := (mi as MeshInstance3D).get_active_material(s)
			if mt is BaseMaterial3D:
				var d := (mt as BaseMaterial3D).duplicate() as BaseMaterial3D
				d.vertex_color_use_as_albedo = true   # MultiMesh instance colours tint each copy
				if vertex_lit:
					d.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
				if LEAF_TINT.has(mt.resource_name) and leaves:
					d.albedo_texture = leaves
					d.albedo_color = LEAF_TINT[mt.resource_name]
					d.uv1_triplanar = true
					d.uv1_scale = Vector3.ONE * 0.09
				m.surface_set_material(s, d)
		out[String(mi.name)] = m
	sc.free()
	_res["props"] = out
	return out


## Phones: the same terrain shader with plain trilinear filtering instead of anisotropic (8x anisotropic on ten
## textures per pixel is a lot for a mobile GPU), one texture scale instead of two.
func _terrain_shader() -> Shader:
	var key := "terrain_shader_%s_%s" % [lite, vertex_lit]
	if _res.has(key):
		return _res[key]
	var sh: Shader = load("res://shaders/terrain.gdshader")
	if lite or vertex_lit:
		var code := sh.code
		if lite:
			code = code.replace("filter_linear_mipmap_anisotropic", "filter_linear_mipmap")
		if vertex_lit:
			code = code.replace("shader_type spatial;", "shader_type spatial;\n#define CHEAP_LIGHT")
		sh = Shader.new()
		sh.code = code
	_res[key] = sh
	return sh


func _build_props(seed: int) -> void:
	var meshes := _prop_meshes()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var scale_n := 0.3 if lite else 1.0
	var CH := 900.0 if lite else 1000.0   # 0.2.38: smaller chunks: the far ones drop to a low LOD or out of range sooner
	for spec in B["props"]:
		var mesh: Mesh = meshes.get(str(spec[0]))
		if mesh == null:
			continue
		var count := int(int(spec[1]) * scale_n)
		var kind := str(spec[5])
		var reach := 7500.0 if kind != "small" else 3500.0
		var cells: Dictionary = {}
		var tries := 0
		var placed := 0
		while placed < count and tries < count * 14:
			tries += 1
			if tries % 32 == 0:
				await _slice()
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf()) * reach
			var x := cos(a) * r
			var z := CENTER.z + sin(a) * r
			if kind == "tree" and rng.randf() < 0.6:
				# 0.2.38: most trees where they are seen: along the glide path and round the runway
				x = rng.randf_range(-3800.0, 3800.0)
				z = rng.randf_range(-3800.0, 9800.0)
			var fd := _flat_dist(x, z)
			if fd.x < (90.0 if kind == "small" else 140.0) or fd.y < 40.0:
				continue
			if z > 90.0 and absf(x) < 90.0 + z * 0.05 and z < 9000.0 and kind == "tree":
				continue
			if kind == "tree" and rng.randf() > maxf(forest_at(x, z), 0.04):
				continue
			var h := height(x, z)
			if h < water_h + 3.0:
				continue
			var hx := height(x + 4.0, z) - h
			var hz := height(x, z + 4.0) - h
			var nrm := Vector3(-hx, 4.0, -hz).normalized()
			if kind == "tree":
				if nrm.y < 0.8 or h > float(B["top_h"]) - 80.0:
					continue
			elif nrm.y < 0.55:
				continue
			var s := rng.randf_range(float(spec[2]), float(spec[3]))
			var up := Vector3.UP if kind == "tree" else Vector3.UP.lerp(nrm, 0.6).normalized()
			var bas := Basis(Vector3.UP, rng.randf() * TAU)
			if up != Vector3.UP:
				bas = Basis(Quaternion(Vector3.UP, up)) * bas
			var key := Vector2i(int(floor(x / CH)), int(floor(z / CH)))
			if not cells.has(key):
				cells[key] = []
			var tint: Color = spec[4]
			var br := rng.randf_range(0.82, 1.1)
			cells[key].append([Transform3D(bas.scaled(Vector3.ONE * s), Vector3(x, h - 0.2 * s, z)), Color(tint.r * br, tint.g * br, tint.b * br)])
			placed += 1
		# 0.2.38: chunks beyond NEAR_LOD draw a simplified copy of the mesh (MultiMesh does not pick the imported LODs)
		var range_end := float(spec[6]) * (0.55 if lite else 1.0)
		var far_mesh: Mesh = null
		if kind != "small" and range_end > NEAR_LOD + 300.0:
			var fk := "far_" + str(spec[0])
			if not _res.has(fk):
				_res[fk] = _far_mesh(mesh)
			far_mesh = _res[fk]
		for key in cells:
			await _slice()
			var list: Array = cells[key]
			var c := Vector3((key.x + 0.5) * CH, 0, (key.y + 0.5) * CH)
			for lod in ([0, 1] if far_mesh else [0]):
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.mesh = mesh if lod == 0 else far_mesh
				mm.instance_count = list.size()
				for i in list.size():
					var t: Transform3D = list[i][0]
					t.origin -= c
					mm.set_instance_transform(i, t)
					mm.set_instance_color(i, list[i][1])
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				mmi.position = c
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind != "small" and lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if far_mesh and lod == 0:
					mmi.visibility_range_end = NEAR_LOD
				else:
					mmi.visibility_range_begin = NEAR_LOD if lod == 1 else 0.0
					mmi.visibility_range_end = range_end
					mmi.visibility_range_end_margin = 300.0
					# fading turns a whole chunk into a transparent draw: only where it is cheap
					mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED if lite else GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				mmi.layers = LAND_LAYER
				add_child(mmi)


const NEAR_LOD := 1300.0


## A copy of a prop mesh with roughly a tenth of the triangles (meshoptimizer through ImporterMesh), for far chunks.
func _far_mesh(m: Mesh) -> Mesh:
	var im := ImporterMesh.new()
	for s in m.get_surface_count():
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(s), [], {}, m.surface_get_material(s))
	im.generate_lods(25.0, 60.0, [])
	var out := ArrayMesh.new()
	for s in im.get_surface_count():
		var arr := im.get_surface_arrays(s)
		var full: int = (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
		for l in im.get_surface_lod_count(s):
			var ix := im.get_surface_lod_indices(s, l)
			if ix.size() < full / 12 and l > 0:
				break          # not below ~1/12: a crown must stay a crown
			arr[Mesh.ARRAY_INDEX] = ix
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(s, im.get_surface_material(s))
	return out


func _build_clouds(seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 5
	var tex: Texture2D = _keep("res://assets/textures/fx/smoke_puff.png")
	var col: Color = B["clouds"]
	for i in 46:
		if lite and i % 2 == 1:
			continue   # half the puffs on phones: the descent goes through the cloud deck, layer on layer of blending
		var q := QuadMesh.new()
		var sz := rng.randf_range(260.0, 620.0)
		q.size = Vector2(sz * 1.6, sz)
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex
		m.albedo_color = Color(col.r, col.g, col.b, rng.randf_range(0.55, 0.85))
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 40.0
		m.distance_fade_max_distance = 380.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if not _res.has("cloud_mat"):
			_res["cloud_mat"] = m   # keeps this material kind's compiled shader for the next landing
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# a cloud deck the descent passes through (thicker along the way in), and scattered clouds round about
		var along := i < 26
		var s := rng.randf_range(6500.0, 10500.0) if along else 0.0
		var x := rng.randf_range(-900.0, 900.0) if along else rng.randf_range(-9000.0, 9000.0)
		var z := s if along else rng.randf_range(-11000.0, 9000.0)
		mi.position = Vector3(x, rng.randf_range(780.0, 1080.0) if along else rng.randf_range(900.0, 1900.0), z)
		mi.layers = LAND_LAYER
		add_child(mi)


func _build_gates() -> void:
	_gate_mat = StandardMaterial3D.new()
	_gate_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_gate_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_gate_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_gate_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_gate_mat.albedo_color = Color(0.25, 0.95, 1.0, 0.9)
	_gate_mat.no_depth_test = false
	if not _res.has("gate_mat"):
		_res["gate_mat"] = _gate_mat
	var mesh := _gate_mesh()
	var s := GATE_FIRST
	while s >= 300.0:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var m := _gate_mat.duplicate() as StandardMaterial3D
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0, path_y(s), s)
		add_child(mi)
		gates.append([mi, s, m])
		s -= GATE_STEP


## A rectangular frame with heavier corner brackets (as in the concept art), facing +Z.
func _gate_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := GATE_W * 0.5
	var h := GATE_H * 0.5
	var t := 1.4
	var bars := [[Vector2(-w, h - t), Vector2(w, h)], [Vector2(-w, -h), Vector2(w, -h + t)],
		[Vector2(-w, -h), Vector2(-w + t, h)], [Vector2(w - t, -h), Vector2(w, h)]]
	var c := 8.0
	var T := 3.2
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var cx: float = sx * w
			var cy: float = sy * h
			bars.append([Vector2(minf(cx, cx - sx * c), minf(cy, cy - sy * T)), Vector2(maxf(cx, cx - sx * c), maxf(cy, cy - sy * T))])
			bars.append([Vector2(minf(cx, cx - sx * T), minf(cy, cy - sy * c)), Vector2(maxf(cx, cx - sx * T), maxf(cy, cy - sy * c))])
	for b in bars:
		var a: Vector2 = b[0]
		var d: Vector2 = b[1]
		for v in [Vector2(a.x, a.y), Vector2(d.x, a.y), Vector2(d.x, d.y), Vector2(a.x, a.y), Vector2(d.x, d.y), Vector2(a.x, d.y)]:
			st.add_vertex(Vector3(v.x, v.y, 0))
	return st.commit()


## Height of the ship's origin on the glide path, `s` metres out from the threshold.
func path_y(s: float) -> float:
	return s * TG + hover + 2.0


# ------------------------------------------------------------------ environment
const SUN_DIR := Vector3(-0.6, 0.48, -0.55) / 0.94493386   # 0.2.38: lower sun, the hills get some shading (unit)
const SUN_ENERGY := 1.25
const AMB_ENERGY := 0.45
const AIRLESS_AMB := Color(0.5, 0.55, 0.65)
const AIRLESS_AMB_E := 0.4


func apply_env(env: Environment, sun: DirectionalLight3D) -> void:
	_saved_env = {"sky": env.sky.sky_material, "amb": env.ambient_light_color, "amb_e": env.ambient_light_energy,
		"fog": env.fog_enabled, "sun_c": sun.light_color, "sun_e": sun.light_energy, "sun_b": sun.global_basis,
		"shadow": sun.shadow_enabled, "glow": env.glow_intensity, "exp": env.tonemap_exposure}
	sun.global_basis = Basis.looking_at(-SUN_DIR, Vector3.UP)
	sun.light_color = B["sun"]
	sun.light_energy = SUN_ENERGY
	var hi_q := not Game.low_quality() and OS.get_name() != "Android" and OS.get_name() != "Web"
	sun.shadow_enabled = hi_q
	sun.directional_shadow_max_distance = 1400.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if atmosphere:
		var sky := ProceduralSkyMaterial.new()
		sky.sky_top_color = B["sky_top"]
		sky.sky_horizon_color = B["sky_hor"]
		sky.ground_horizon_color = B["fog"]
		sky.ground_bottom_color = (B["fog"] as Color).darkened(0.2)
		sky.sun_angle_max = 8.0
		sky.sky_energy_multiplier = 1.0
		env.sky.sky_material = sky
		_sky = sky
		_env = env
		_sky_base = {"top": sky.sky_top_color, "hor": sky.sky_horizon_color, "amb": 0.45}
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = B["fog"]
		env.fog_light_energy = 1.0
		env.fog_sun_scatter = 0.15
		env.fog_depth_begin = 1800.0
		env.fog_depth_end = 13000.0
		env.fog_depth_curve = 1.2
		env.fog_sky_affect = 0.0
		env.ambient_light_color = (B["sky_hor"] as Color).lerp(Color.WHITE, 0.2)
		env.ambient_light_energy = AMB_ENERGY
	else:
		env.fog_enabled = false
		env.ambient_light_color = AIRLESS_AMB
		env.ambient_light_energy = AIRLESS_AMB_E
	env.glow_intensity = 0.45
	env.tonemap_exposure = 1.0


func restore_env(env: Environment, sun: DirectionalLight3D) -> void:
	if _saved_env.is_empty():
		return
	env.sky.sky_material = _saved_env["sky"]
	env.ambient_light_color = _saved_env["amb"]
	env.ambient_light_energy = _saved_env["amb_e"]
	env.fog_enabled = _saved_env["fog"]
	env.glow_intensity = _saved_env["glow"]
	env.tonemap_exposure = _saved_env["exp"]
	sun.light_color = _saved_env["sun_c"]
	sun.light_energy = _saved_env["sun_e"]
	sun.global_basis = _saved_env["sun_b"]
	sun.shadow_enabled = _saved_env["shadow"]


# ------------------------------------------------------------------ places
func pad_transform() -> Transform3D:
	# the ship came in nose first (facing -Z); the turntable then turns it round to face the door (+Z)
	var b := Basis(Vector3.UP, tt_angle)
	return Transform3D(b, Vector3(0, 0.25 + hover - 2.0 + 0.6, PAD_Z))


func threshold() -> Vector3:
	return Vector3(0, hover, 0)


## Where a ship arriving from orbit appears: out on the extended centreline, above the glide path, heading in.
func spawn(p: PlayerShip) -> void:
	var pos := Vector3(0, path_y(SPAWN_S) + 320.0, SPAWN_S)
	p.global_position = pos
	p.global_basis = Basis.looking_at(Vector3(0, -0.14, -1).normalized(), Vector3.UP)
	p.velocity = p.forward() * 150.0
	p.throttle = 0.6
	p.throttle_target = 0.6


## Glide-path readout for the HUD: s (m out from the threshold), lateral and vertical deviation (m), altitude above
## the ground (m), and the target speed.
func approach_info(p: PlayerShip) -> Dictionary:
	var g := p.global_position
	var s := g.z
	var alt := g.y - ground_at(g.x, g.z) - hover
	return {"s": s, "lat": g.x, "vert": g.y - path_y(maxf(s, 0.0)), "alt": alt, "vs": p.velocity.y,
		"speed": p.speed(), "v_target": landing_speed(s)}


func landing_speed(s: float) -> float:
	return lerpf(65.0, 125.0, clampf((s - 500.0) / 5000.0, 0.0, 1.0))


# ------------------------------------------------------------------ per frame
func tick(dt: float, p: PlayerShip) -> void:
	_t += dt
	tt_angle = move_toward(tt_angle, tt_target, dt * PI / 5.0)
	if turntable:
		turntable.rotation.y = tt_angle
	if radar:
		radar.rotate_y(dt * 0.9)
	for a in _anim:
		var m: BaseMaterial3D = a[0]
		var k: String = a[1]
		var e := 1.0
		if k == "appr":
			# the "rabbit": a flash running toward the threshold twice a second
			var ph := fmod(_t * 2.0, 1.0) * 15.0
			e = 9.0 if absf(ph - (14 - int(a[2]))) < 0.8 else 0.6
		elif k.contains("dock"):
			e = 0.3 + 4.0 * maxf(0.0, sin(_t * 5.0))
		elif k.contains("beacon"):
			e = 7.0 if fmod(_t + float(a[2]) * 0.3, 1.4) < 0.18 else 0.15
		m.emission_energy_multiplier = e
	if p == null or not is_instance_valid(p) or p.dead:
		_set_warp(1.0, dt)
		return
	var docked := World.inst.docked_at == port
	_td_t += dt
	_set_warp(1.0 if docked else _autoland_warp(p), dt)
	_tick_gates(p, docked)
	if _wind:
		_wind.volume_db = -80.0 if docked else Sfx._vol_db(-22.0 + clampf(p.speed() / 160.0, 0.0, 1.0) * 14.0)
	if docked:
		return
	var g := p.global_position
	_tick_sky(g, p)
	if g.y > EXIT_ALT or Vector2(g.x - CENTER.x, g.z - CENTER.z).length() > EXIT_R:
		World.inst.leave_surface.call_deferred(true)
		return
	if p.autopilot == "taxi" or (p.autopilot == "takeoff" and takeoff_phase == 0):
		return
	_ground_warn = maxf(0.0, _ground_warn - dt)
	var alt := g.y - ground_at(g.x, g.z) - hover
	if alt < 2.5 and on_runway(g):
		var up := p.global_basis.y
		var fwd := p.forward()
		if p.velocity.y > -16.0 and p.speed() < 135.0 and fwd.z < -0.75 and up.y > 0.8:
			touchdown(p)
			return
	if alt < 0.0:
		var v := p.velocity
		var hard := -v.y + v.length() * 0.25
		g.y = ground_at(g.x, g.z) + hover + 0.6
		p.global_position = g
		p.velocity = Vector3(v.x * 0.6, absf(v.y) * 0.35 + 4.0, v.z * 0.6)
		# the nose comes up off the ground, so a ship held nose-down does not grind itself to death
		var fw := p.forward()
		if fw.y < 0.12:
			var flat := Vector3(fw.x, 0.0, fw.z)
			if flat.length() < 0.1:
				flat = Vector3.FORWARD
			p.global_basis = Basis.looking_at((flat.normalized() + Vector3(0, 0.2, 0)).normalized(), Vector3.UP)
		if hard > 12.0 and _ground_warn <= 0.0:
			p.take_damage((hard - 12.0) * 0.8 + 6.0, null, g, true)
			Game.notify(World.inst._t("ground_hit"), "danger")
			Game.rumble(1.0, 0.45)
			_ground_warn = 1.5


## How fast the autoland runs: x6 far out, easing to x2.5 near the runway and to real time for the last 200 m and the
## touchdown, then x4 on the taxiway after a second on the wheels. Flying by hand (or no autopilot) is always x1.
func _autoland_warp(p: PlayerShip) -> float:
	if p.autopilot == "land":
		var s := p.global_position.z
		if s > 1300.0:
			return WARP_FAR
		if s > 300.0:
			return lerpf(3.0, WARP_FAR, (s - 300.0) / 1000.0)
		if s > 0.0:
			return lerpf(1.0, 3.0, s / 300.0)
		return 1.0
	if p.autopilot == "taxi":
		return 1.0 if _td_t < 1.0 else WARP_TAXI
	return 1.0


func _set_warp(w: float, dt: float) -> void:
	if not _warp_on and w <= 1.0:
		return
	var pl := World.inst.player if World.inst else null
	if pl == null or not (pl.autopilot in ["land", "taxi"]):
		_end_warp()   # the pilot took the stick (or the ship docked / died): real time at once, no slow-down tail
		return
	var real_dt := dt / maxf(Engine.time_scale, 0.01)
	Engine.time_scale = move_toward(Engine.time_scale, w, real_dt * (6.0 if w > Engine.time_scale else 12.0))
	_warp_on = Engine.time_scale > 1.001 or w > 1.0
	# a slow device would hit the 8-steps-a-frame cap and never reach x6: allow more physics steps while warping
	Engine.max_physics_steps_per_frame = 24 if _warp_on else 8
	if not _warp_on:
		Engine.time_scale = 1.0


func _end_warp() -> void:
	if _warp_on:
		Engine.time_scale = 1.0
		Engine.max_physics_steps_per_frame = 8
		_warp_on = false


func _exit_tree() -> void:
	_end_warp()


## Climbing out: the sky goes from the biome's blue to a black space with a thin glowing limb at the horizon, the
## air glow and the haze thin out; over the last few hundred metres a dark veil comes up and the ship shudders as it
## punches through, so the swap to orbit happens in the dark and the veil then clears over the stars (0.2.41).
func _tick_sky(g: Vector3, p: PlayerShip) -> void:
	var k := _ss(EXIT_ALT * 0.3, EXIT_ALT * 0.97, g.y)
	if _sky:
		_sky.sky_top_color = (_sky_base["top"] as Color).lerp(Color(0.004, 0.006, 0.018), k)
		_sky.sky_horizon_color = (_sky_base["hor"] as Color).lerp((_sky_base["hor"] as Color).darkened(0.55), k)
		_env.ambient_light_energy = lerpf(float(_sky_base["amb"]), 0.28, k)
		_env.fog_light_energy = lerpf(1.0, 0.55, k)
	var climbing := p.velocity.y > 5.0
	var v := _ss(EXIT_ALT * 0.82, EXIT_ALT, g.y) if climbing else 0.0
	World.inst.set_exit_fade(v * 0.92)
	# 0.2.50: punching out: a pale blue shock glow round the nose, the view widens with the speed, the ship shudders
	# harder (and the hands feel it) up to the dark at the top, where the swap to orbit happens
	var rise := _ss(EXIT_ALT * 0.35, EXIT_ALT * 0.9, g.y) if climbing else 0.0
	p.fov_add = move_toward(p.fov_add, rise * 12.0, get_physics_process_delta_time() * 12.0)
	if climbing and atmosphere:
		var sh := _ss(EXIT_ALT * 0.5, EXIT_ALT * 0.88, g.y) * (1.0 - v)
		p._shake = maxf(p._shake, sh * 0.75)
		World.inst.set_exit_glow(sh * (1.0 - _ss(EXIT_ALT * 0.86, EXIT_ALT * 0.97, g.y)) * 0.6)
		if sh > 0.05:
			Game.rumble_every("climb", lerpf(0.45, 0.22, sh), 0.2 + 0.55 * sh, 0.14)
		if sh > 0.1 and not _exit_roar:
			_exit_roar = true
			Sfx.play("atmo_entry", -7.0, 1.2)
	else:
		World.inst.set_exit_glow(0.0)
	if not climbing and g.y < EXIT_ALT * 0.4:
		_exit_roar = false


func _tick_gates(p: PlayerShip, docked: bool) -> void:
	var cam := p.cam.global_position if p.cam else p.global_position
	var show := not docked and p.autopilot != "taxi" and p.autopilot != "takeoff"
	for gt in gates:
		var mi: MeshInstance3D = gt[0]
		var s: float = gt[1]
		var m: StandardMaterial3D = gt[2]
		var passed := cam.z < s - 20.0
		mi.visible = show and not passed
		if mi.visible:
			var d := cam.distance_to(mi.position)
			var a := clampf(d / 250.0, 0.0, 1.0) * (1.0 - _ss(3500.0, 7000.0, d))
			var pulse := 0.75 + 0.25 * sin(_t * 4.0 - s * 0.004)
			m.albedo_color = Color(0.25, 0.95, 1.0, 0.95 * a * pulse)


func touchdown(p: PlayerShip) -> void:
	# 0.2.39: the wheels hit the concrete: a jolt by the sink rate (a firm landing shakes more)
	Game.rumble(clampf(0.35 + absf(p.velocity.y) / 12.0, 0.35, 1.0), 0.18)
	p.autopilot = "taxi"
	_td_t = 0.0
	p.input_vec = Vector3.ZERO
	Sfx.play("dock", -10.0, 0.6)
	Game.notify(World.inst._t("touchdown"), "reward")
	Game.state["landings"] = int(Game.state.get("landings", 0)) + 1


## Ground movement: rolling to the hangar after touchdown, or out of it and down the runway for takeoff.
## Returns true when it moved the ship (the flight model is skipped then).
func drive(p: PlayerShip, dt: float) -> bool:
	if p.autopilot == "taxi":
		var g := p.global_position
		var v := p.velocity.dot(Vector3.FORWARD)   # speed along -Z
		var want := 70.0   # 0.2.41: was 38, 14, 10
		if g.z < RUNWAY_END + 260.0:
			want = 22.0
		if g.z < DOOR_Z + 10.0:
			want = clampf((g.z - PAD_Z) * 0.35, 1.5, 14.0)
		v = move_toward(v, want, (16.0 if v > want else 6.0) * dt)
		g.x = move_toward(g.x, 0.0, maxf(absf(g.x) * 0.9, 1.0) * dt)
		g.y = move_toward(g.y, 0.25 + hover + 0.6, 6.0 * dt)
		g.z -= v * dt
		p.global_position = g
		p.velocity = Vector3.FORWARD * v
		p.global_basis = p.global_basis.slerp(Basis.looking_at(Vector3.FORWARD, Vector3.UP), minf(1.0, dt * 2.5)).orthonormalized()
		p.throttle = clampf(v / 60.0, 0.05, 0.5)
		if g.z <= PAD_Z + 1.0:
			tt_angle = 0.0
			tt_target = PI
			_end_warp()   # docked: the surface tick stops here, so real time comes back now
			World.inst.dock(port)
		return true
	if p.autopilot == "takeoff" and takeoff_phase == 0:
		var g := p.global_position
		var v := maxf(p.velocity.dot(Vector3.BACK), 0.0)
		var want := 10.0 if g.z < DOOR_Z + 30.0 else 100.0
		v = move_toward(v, want, (4.0 if want < 20.0 else 16.0) * dt)
		g.x = move_toward(g.x, 0.0, maxf(absf(g.x), 1.0) * dt)
		g.y = 0.25 + hover + 0.6
		g.z += v * dt
		p.global_position = g
		p.velocity = Vector3.BACK * v
		p.global_basis = p.global_basis.slerp(Basis.looking_at(Vector3.BACK, Vector3.UP), minf(1.0, dt * 3.0)).orthonormalized()
		p.throttle = clampf(v / 100.0, 0.1, 1.0)
		p.throttle_target = p.throttle
		if g.z > RUNWAY_END + 450.0 and v > 85.0:
			takeoff_phase = 1
			Game.notify(World.inst._t("liftoff"), "info")
		return true
	return false


## Autopilot steering in the air: "land" flies the glide path down to the runway, "takeoff" climbs out to orbit.
func guide(p: PlayerShip, dt: float) -> void:
	var g := p.global_position
	p.drift = 2.6
	if p.autopilot == "takeoff":
		var ahead := Vector3(g.x * 0.5, 0, g.z + 1200.0)
		var alt := g.y - ground_at(g.x, g.z)
		var climb := 260.0 if alt < 60.0 else 520.0
		p._steer_to(Vector3(ahead.x, g.y + climb, ahead.z), Vector3.UP, dt, 0.5)
		p.throttle_target = 1.0
		return
	var s := g.z
	var aligned := absf(g.x) < 120.0 + s * 0.08 and p.forward().z < -0.5
	if s < 0.0 and not on_runway(g) or (s < 1200.0 and not aligned and s > 150.0) or s < -50.0 and g.y - ground_at(g.x, g.z) > 40.0:
		# overshot or badly lined up: go round to the start of the gates
		var round_pt := Vector3(0, path_y(4800.0), 4800.0)
		if g.distance_to(round_pt) > 900.0:
			p._steer_to(round_pt, Vector3.UP, dt, 0.7)
			p.throttle_target = 0.75
			return
	var la := clampf(s * 0.12, 160.0, 650.0)
	var tgt := Vector3(0, path_y(maxf(s - la, 0.0)), s - la)
	if s < 260.0:
		# flare: level off and settle onto the concrete (0.2.41: aimed a little below it, so the wheels touch within
		# ~150 m instead of floating half a kilometre down the runway)
		tgt = Vector3(0, hover - 2.5, s - 300.0)
	p._steer_to(tgt, Vector3.UP, dt, 0.6)
	var top := p.max_speed * (0.85 + 0.075 * p.pips.y)
	# the computer flies faster than the speeds a pilot is shown: up to 175 m/s far out, 85 m/s over the threshold
	var vt := lerpf(85.0, 175.0, clampf((s - 300.0) / 3500.0, 0.0, 1.0))
	p.throttle_target = clampf(vt / maxf(top, 1.0), 0.15, 1.0)


## The dock command (F / A / DOCK) on the surface: the docking computer lands from anywhere; without it the tower takes over only
## inside the gates (the last 6 km of the approach, close to the glide path).
func request_land(p: PlayerShip) -> void:
	if p.autopilot == "land":
		p.autopilot = ""
		Game.notify(World.inst._t("land_off"), "info")
		return
	if p.autopilot == "taxi" or p.autopilot == "takeoff" and takeoff_phase == 0:
		return
	var g := p.global_position
	var in_gates := g.z > 250.0 and g.z < GATE_FIRST + 600.0 and absf(g.x) < 260.0 and absf(g.y - path_y(g.z)) < 260.0 \
		and p.forward().z < -0.6
	if Game.stat("docking_computer") < 1.0 and not p.auto_input and not in_gates:
		Game.notify(World.inst._t("land_gates"), "warn")
		return
	p.autopilot = "land"
	Game.notify(World.inst._t("land_on_pc" if Game.stat("docking_computer") >= 1.0 else "land_on_tower"), "info")
