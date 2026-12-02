shader_type spatial;
// Laser bolt: a camera-facing ribbon along the node's local Y (QuadMesh 1 x length), white-hot core inside a
// coloured glow, bright at the head (+Y), fading toward the tail. Additive, so it reads as light.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.3, 0.2, 1.0);
uniform float width = 2.2;
uniform float energy = 2.4;

void vertex() {
	vec3 axis = normalize(MODEL_MATRIX[1].xyz);
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 p = centre + MODEL_MATRIX[1].xyz * VERTEX.y;   // Y scale = how far the bolt has grown out of the gun
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 to_cam = cam - p;
	vec3 side = cross(axis, to_cam);
	float sl = length(side);
	side = sl > 1e-4 ? side / sl : normalize(cross(axis, vec3(0.0, 1.0, 0.31)));
	// seen almost end-on the ribbon collapses: widen it a little there so the bolt stays a glowing dot
	float endon = 1.0 - clamp(sl / max(length(to_cam), 1e-3), 0.0, 1.0);
	p += side * VERTEX.x * width * (1.0 + endon * 1.5);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);           // 0 in the middle of the ribbon, 1 at the edge
	float glow = pow(1.0 - x, 2.2);
	float core = pow(1.0 - x, 9.0);
	float along = 1.0 - UV.y;                  // QuadMesh UV.y = 0 at +Y (head)
	float fade = smoothstep(1.0, 0.55, along) * smoothstep(0.0, 0.04, along);
	float head = 1.0 + 1.2 * smoothstep(0.25, 0.0, along);
	vec3 c = color.rgb * glow * 1.1 + mix(color.rgb, vec3(1.0), 0.75) * core * 1.6;
	ALBEDO = c * fade * head * energy;
}
