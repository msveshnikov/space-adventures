// Engine plume / laser bolt glow: additive, texture alpha from fx/engine_plume.png (V = from the nozzle).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear;
uniform vec3 color : source_color = vec3(0.22, 0.94, 1.0);
uniform float intensity = 1.0;
uniform float flicker = 0.0;

void fragment() {
	vec4 t = texture(tex, vec2(UV.x, UV.y));
	float f = 1.0 + flicker * sin(TIME * 47.0 + UV.y * 9.0) * 0.15;
	ALBEDO = color * t.a * intensity * f * 1.6 + vec3(t.a * t.a) * intensity * 0.6;
}
