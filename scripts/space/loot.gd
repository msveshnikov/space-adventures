class_name Loot
extends Node3D
## A cargo container drifting after a ship explodes; the player scoops it by flying within 45 m (World._tick_loot).

static var _scene: PackedScene
var good := "iron"
var tonnes := 3
var vel := Vector3.ZERO
var life := 180.0
var warned := false
var ore := false        # an ore chunk from mining rather than a container
var _spin := Vector3.ONE
var _blink := 0.0
var _light: OmniLight3D


func setup(g: String, t: int) -> void:
	good = g
	tonnes = t
	if _scene == null:
		_scene = load("res://assets/props/cargo_container.gltf")
	var m: Node3D = _scene.instantiate()
	for sb in m.find_children("*", "StaticBody3D", true, false):
		sb.queue_free()
	m.scale = Vector3.ONE * 1.6
	add_child(m)
	_spin = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
	_light = OmniLight3D.new()
	_light.light_color = Color(0.4, 1.0, 0.6)
	_light.omni_range = 30.0
	_light.light_energy = 0.0
	add_child(_light)
	add_to_group("loot")


## A glowing ore chunk knocked off an asteroid (AsteroidField.hit_rock) instead of a container.
func setup_ore(g: String, t: int) -> void:
	good = g
	tonnes = t
	ore = true
	life = 240.0
	var mi := MeshInstance3D.new()
	mi.mesh = AsteroidField.chunk_mesh()
	mi.material_override = AsteroidField.chunk_material(g)
	mi.scale = Vector3.ONE * 3.2
	add_child(mi)
	_spin = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
	_light = OmniLight3D.new()
	_light.light_color = AsteroidField.ORE_TINT.get(g, Color.WHITE)
	_light.omni_range = 40.0
	_light.light_energy = 0.0
	add_child(_light)
	add_to_group("loot")


func _process(dt: float) -> void:
	position += vel * dt
	vel *= exp(-0.2 * dt)
	rotate(_spin, 0.4 * dt)
	life -= dt
	_blink += dt
	_light.light_energy = 3.0 if fmod(_blink, 1.2) < 0.15 else 0.0
	if life <= 0.0:
		queue_free()
