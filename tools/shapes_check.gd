extends SceneTree
func _init() -> void:
	for id in ["sparrow", "police", "pirate_hulk", "pirate_raider", "pirate_interceptor", "trader"]:
		var sc: Node = (load("res://assets/ships/%s.gltf" % id) as PackedScene).instantiate()
		var bodies := sc.find_children("*", "StaticBody3D", true, false)
		var info := []
		for b in bodies:
			for c in b.get_children():
				if c is CollisionShape3D:
					var sh: Shape3D = (c as CollisionShape3D).shape
					var n := 0
					if sh is ConvexPolygonShape3D:
						n = (sh as ConvexPolygonShape3D).points.size()
					info.append("%s %s pts=%d" % [b.name, sh.get_class(), n])
		print("SHAPES ", id, " ", info)
		sc.free()
	quit()
