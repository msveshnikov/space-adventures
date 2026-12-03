// Atmosphere glow: outer shell, additive rim light that follows the sun.
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;

uniform vec3 color : source_color = vec3(0.45, 0.7, 1.0);
uniform vec3 sun_dir = vec3(1.0, 0.0, 0.0);
uniform float strength = 1.4;
uniform float power = 3.0;

varying vec3 wnormal;

void vertex() {
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Pull the shell toward the camera in depth only (view-space scale keeps the screen position): it sits just
	// above the surface, and a 24-bit depth buffer (GL Compatibility: phones, web) at tens of km can't tell them apart,
	// so the layer flickered in and out of the surface frame to frame.
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vp.xyz *= 0.96;
	POSITION = PROJECTION_MATRIX * vp;
}

void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float lit = smoothstep(-0.35, 0.45, dot(normalize(wnormal), normalize(sun_dir)));
	float a = pow(rim, power) * lit * strength;
	ALBEDO = color * a;
}
