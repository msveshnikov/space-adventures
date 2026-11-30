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
}

void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float lit = smoothstep(-0.35, 0.45, dot(normalize(wnormal), normalize(sun_dir)));
	float a = pow(rim, power) * lit * strength;
	ALBEDO = color * a;
}
