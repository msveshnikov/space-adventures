class_name ShipViewer
extends SubViewportContainer
## The shipyard's 3D showroom: the real game model (engine plumes, lights) on a glowing display pad under a nebula sky.
## A new ship swoops in; then it turns slowly and floats a little. One finger (or the mouse) spins it with inertia,
## two fingers (or the wheel, or +/-) zoom smoothly.

var vp: SubViewport
var pivot: Node3D           # the ship floats on this
var pad: Node3D             # the display pad under the ship, turning slowly
var cam: Camera3D
var key: DirectionalLight3D
var ship: Ship
var size_m := 14.0
var yaw := -2.3
var pitch := 0.3            # camera above the ship
var yaw_vel := 0.0          # rad/s: spin from a flick, decays; auto-turn takes over when the hands are off
var pitch_vel := 0.0
var dist := 30.0
var dist_to := 30.0         # zoom target (the camera eases to it)
var _t := 0.0
var _idle := 9.0            # seconds since the last touch
var _touches := {}          # finger index -> position
var _pinch := 0.0
var _mouse_drag := false
const AUTO_SPIN := 0.22


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	vp = SubViewport.new()
	vp.own_world_3d = true
	var android := OS.get_name() == "Android"
	vp.msaa_3d = Viewport.MSAA_DISABLED if android else Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if android else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var pm := PanoramaSkyMaterial.new()
	var L: Dictionary = Game.system_data(0).get("lighting", {})
	pm.panorama = load("res://assets/textures/" + str(L.get("sky", "skies/sky_0.jpg")))
	pm.energy_multiplier = 0.5
	env.sky.sky_material = pm
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.4
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.9
	we.environment = env
	vp.add_child(we)
	key = DirectionalLight3D.new()       # warm key light from above-front
	key.light_energy = 1.7
	key.light_color = Color(1.0, 0.95, 0.86)
	key.rotation_degrees = Vector3(-42, -30, 0)
	vp.add_child(key)
	var rim := DirectionalLight3D.new()  # cold rim light from behind: an outline against the sky
	rim.light_energy = 1.3
	rim.light_color = Color(0.5, 0.75, 1.0)
	rim.rotation_degrees = Vector3(-10, 160, 0)
	vp.add_child(rim)
	var under := DirectionalLight3D.new()  # teal glow of the pad from below
	under.light_energy = 0.45
	under.light_color = Color(0.25, 0.9, 1.0)
	under.rotation_degrees = Vector3(80, 0, 0)
	vp.add_child(under)
	pivot = Node3D.new()
	vp.add_child(pivot)
	pad = _make_pad()
	vp.add_child(pad)
	cam = Camera3D.new()
	cam.fov = 38.0
	cam.near = 0.3
	cam.far = 6000.0
	vp.add_child(cam)
	cam.current = true


## Two glowing rings, tick marks and a faint disc under the ship: the display stand of a shipyard.
func _make_pad() -> Node3D:
	var root := Node3D.new()
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.3, 0.95, 1.0)
	glow.emission_enabled = true
	glow.emission = Color(0.25, 0.9, 1.0)
	glow.emission_energy_multiplier = 2.5
	for k in 2:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.985 - 0.25 * k
		tm.outer_radius = 1.0 - 0.25 * k
		tm.rings = 64
		tm.ring_segments = 6
		ring.mesh = tm
		ring.material_override = glow
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.95
	cm.bottom_radius = 0.95
	cm.height = 0.002
	cm.radial_segments = 48
	disc.mesh = cm
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.albedo_color = Color(0.2, 0.8, 1.0, 0.08)
	disc.material_override = dm
	root.add_child(disc)
	for i in 24:
		var tick := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.012, 0.004, 0.06 if i % 6 else 0.12)
		tick.mesh = bm
		tick.material_override = glow
		var a := TAU * i / 24.0
		tick.position = Vector3(sin(a), 0, cos(a)) * 1.06
		tick.rotation.y = a
		root.add_child(tick)
	return root


func show_ship(id: String) -> void:
	if ship and is_instance_valid(ship):
		ship.queue_free()
	ship = Ship.new()
	ship.process_mode = Node.PROCESS_MODE_DISABLED   # a model on a stand: no physics
	pivot.add_child(ship)
	ship.setup_ship(id, "player")
	ship.collision_layer = 0
	ship.collision_mask = 0
	size_m = float(Game.SHIPS[id].get("length", 14.0))
	pad.scale = Vector3.ONE * size_m * 0.62
	pad.position = Vector3(0, -size_m * 0.2, 0)
	# the swoop: from far away, spinning into place
	dist_to = size_m * 1.35
	dist = size_m * 3.4
	yaw_vel = 2.2
	pitch = 0.5
	_idle = 9.0
	_place_cam()


func zoom(f: float) -> void:
	dist_to = clampf(dist_to * f, size_m * 0.75, size_m * 3.5)
	_idle = 0.0


func _place_cam() -> void:
	if cam == null:
		return
	var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	cam.position = dir * dist
	cam.look_at(Vector3(0, -size_m * 0.03, 0), Vector3.UP)


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	_t += dt
	_idle += dt
	if _touches.is_empty() and not _mouse_drag:
		# a flick keeps spinning and slows down; with the hands off for a moment the slow show-turn comes back
		var k := exp(-2.2 * dt)
		var auto := AUTO_SPIN if _idle > 1.5 else 0.0
		yaw_vel = auto + (yaw_vel - auto) * k
		pitch_vel *= exp(-4.0 * dt)
		yaw += yaw_vel * dt
		pitch = clampf(pitch + pitch_vel * dt, -0.9, 1.25)
		if _idle > 4.0:
			pitch = lerpf(pitch, 0.3, 1.0 - exp(-0.5 * dt))   # drifts back to the nice angle
	dist = lerpf(dist, dist_to, 1.0 - exp(-4.5 * dt))
	_place_cam()
	# alive on the stand: a slow float and sway, the pad turning, the engines breathing
	pivot.position.y = sin(_t * 0.9) * size_m * 0.012
	pivot.rotation.z = sin(_t * 0.6) * 0.025
	pivot.rotation.x = sin(_t * 0.45) * 0.015
	pad.rotation.y = _t * 0.15
	if ship and is_instance_valid(ship):
		for i in ship.engines.size():
			var e: Array = ship.engines[i]
			var pl: MeshInstance3D = e[1]
			var k2 := 0.85 + 0.08 * sin(_t * 19.0 + i * 1.7) + 0.05 * sin(_t * 31.0 + i)
			pl.scale = Vector3(1.0, k2, 1.0)
			pl.position = Vector3(0, 0, float(e[2]) * 5.0 * k2 * 0.5)


func _rotate_by(rel: Vector2, dt_hint: float) -> void:
	var dyaw := -rel.x * 0.007
	var dpitch := rel.y * 0.005
	yaw += dyaw
	pitch = clampf(pitch + dpitch, -0.9, 1.25)
	# the speed of the drag becomes the spin when the finger lets go
	var dt := maxf(dt_hint, 1.0 / 120.0)
	yaw_vel = clampf(lerpf(yaw_vel, dyaw / dt, 0.5), -5.0, 5.0)
	pitch_vel = clampf(lerpf(pitch_vel, dpitch / dt, 0.5), -2.0, 2.0)
	_idle = 0.0


func _gui_input(e: InputEvent) -> void:
	var dt := get_process_delta_time()
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
			yaw_vel = 0.0
			pitch_vel = 0.0
		else:
			_touches.erase(t.index)
		_pinch = 0.0
		_idle = 0.0
		accept_event()
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		_touches[d.index] = d.position
		if _touches.size() >= 2:
			var ks := _touches.keys()
			var span := (_touches[ks[0]] as Vector2).distance_to(_touches[ks[1]] as Vector2)
			if _pinch > 0.0 and span > 1.0:
				dist_to = clampf(dist_to * _pinch / span, size_m * 0.75, size_m * 3.5)
			_pinch = span
			yaw_vel = 0.0
			_idle = 0.0
		else:
			_rotate_by(d.relative, dt)
		accept_event()
	elif e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return   # a finger: handled above as a touch
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_drag = mb.pressed
			if mb.pressed:
				yaw_vel = 0.0
				pitch_vel = 0.0
			_idle = 0.0
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(0.88)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.14)
		accept_event()
	elif e is InputEventMouseMotion and _mouse_drag:
		if (e as InputEventMouseMotion).device == InputEvent.DEVICE_ID_EMULATION:
			return
		_rotate_by((e as InputEventMouseMotion).relative, dt)
		accept_event()
	elif e is InputEventMagnifyGesture:
		zoom(1.0 / (e as InputEventMagnifyGesture).factor)
		accept_event()


## Gamepad / TV remote: the right stick turns the ship, the triggers zoom (StationUi calls it while the look is open).
func pad_input(dt: float) -> void:
	var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if absf(rx) > 0.2 or absf(ry) > 0.2:
		yaw -= rx * 1.8 * dt
		pitch = clampf(pitch + ry * 1.2 * dt, -0.9, 1.25)
		yaw_vel = 0.0
		_idle = 0.0
	var zt := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
	if absf(zt) > 0.2:
		zoom(1.0 - zt * 1.2 * dt)
