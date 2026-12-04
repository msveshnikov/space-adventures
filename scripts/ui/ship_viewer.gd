class_name ShipViewer
extends SubViewportContainer
## The shipyard's 3D look at a ship: the real game model (with engine plumes and lights) in its own little world under
## a nebula sky, turning slowly. Drag to turn it (mouse or finger), wheel or the +/- buttons to zoom.

var vp: SubViewport
var pivot: Node3D
var cam: Camera3D
var ship: Ship
var yaw := -2.3
var pitch := -0.32
var dist := 30.0
var size_m := 14.0
var _idle := 0.0          # seconds since the last drag: auto-turn starts again after a moment
var _drag := false


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED if OS.get_name() == "Android" else Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var pm := PanoramaSkyMaterial.new()
	var L: Dictionary = Game.system_data(0).get("lighting", {})
	pm.panorama = load("res://assets/textures/" + str(L.get("sky", "skies/sky_0.jpg")))
	pm.energy_multiplier = 0.55
	env.sky.sky_material = pm
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.32, 0.42)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 1.0
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.6
	key.light_color = Color(1.0, 0.95, 0.86)
	key.rotation_degrees = Vector3(-38, -35, 0)
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.9
	rim.light_color = Color(0.6, 0.78, 1.0)
	rim.rotation_degrees = Vector3(-15, 150, 0)
	vp.add_child(rim)
	pivot = Node3D.new()
	vp.add_child(pivot)
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.near = 0.2
	cam.far = 5000.0
	vp.add_child(cam)
	cam.current = true


func show_ship(id: String) -> void:
	if ship and is_instance_valid(ship):
		ship.queue_free()
	ship = Ship.new()
	pivot.add_child(ship)
	ship.setup_ship(id, "player")
	ship.collision_layer = 0
	ship.collision_mask = 0
	for e in ship.engines:      # engines at cruise-ish power, for the look
		var pl: MeshInstance3D = e[1]
		pl.scale = Vector3(1.0, 1.1, 1.0)
		pl.position = Vector3(0, 0, float(e[2]) * 5.0 * 1.1 * 0.5)
	size_m = float(Game.SHIPS[id].get("length", 14.0))
	dist = size_m * 1.3
	_place_cam()


func zoom(f: float) -> void:
	dist = clampf(dist * f, size_m * 0.7, size_m * 4.0)
	_place_cam()


func _place_cam() -> void:
	if cam == null:
		return
	var dir := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch))
	cam.position = dir * dist
	cam.look_at(Vector3.ZERO, Vector3.UP)


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	_idle += dt
	if not _drag and _idle > 2.5:
		yaw += dt * 0.35
		_place_cam()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_drag = mb.pressed
			_idle = 0.0
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(0.9)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.1)
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		var rel := (e as InputEventMouseMotion).relative
		yaw -= rel.x * 0.008
		pitch = clampf(pitch + rel.y * 0.006, -1.3, 1.3)
		_idle = 0.0
		_place_cam()
		accept_event()
	elif e is InputEventMagnifyGesture:
		zoom(1.0 / (e as InputEventMagnifyGesture).factor)
		accept_event()
